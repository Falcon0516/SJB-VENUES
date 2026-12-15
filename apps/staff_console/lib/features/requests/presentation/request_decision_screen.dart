import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:staff_console/features/ai_assistant/principal_ai_panel.dart';
import 'package:staff_console/features/calendar/presentation/calendar_controller.dart';
import 'package:staff_console/features/requests/presentation/requests_controller.dart';
import 'package:staff_console/features/requests/presentation/widgets/document_preview_dialog.dart';
import 'package:staff_console/features/requests/presentation/widgets/stamp_seal.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';

/// Request Detail & Decision Screen (F-B3) — the most important screen in Staff Console.
///
/// Designed so a first-time Principal can read the plain-English summary, check automatic
/// verifications, and decide in under 30 seconds with clear consequences and 6-second Undo.
class RequestDecisionScreen extends ConsumerStatefulWidget {
  const RequestDecisionScreen({
    required this.bookingId,
    this.onBack,
    this.isOffline = false,
    super.key,
  });

  final String bookingId;
  final VoidCallback? onBack;
  final bool isOffline;

  @override
  ConsumerState<RequestDecisionScreen> createState() =>
      _RequestDecisionScreenState();
}

class _RequestDecisionScreenState extends ConsumerState<RequestDecisionScreen> {
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _deadlineController =
      TextEditingController(text: '24');
  final TextEditingController _inlineNoteController = TextEditingController();
  bool _deadlineSynced = false;
  bool _isSubmitting = false;
  bool _isVerifyingInline = false;
  StaffAiAskResponseDto? _inlineAiResult;
  String? _inlineAiError;

  @override
  void dispose() {
    _noteController.dispose();
    _deadlineController.dispose();
    _inlineNoteController.dispose();
    super.dispose();
  }

  int get _parsedDeadlineHours {
    final v = int.tryParse(_deadlineController.text.trim()) ?? 24;
    return v.clamp(1, 336);
  }

  bool _callerCanFinalize(AuthState auth, StaffConsoleBooking booking) {
    if (!auth.hasPermission(PermissionCode.bookingsApprove)) return false;
    final roles = auth.staffMe?.roles ?? const <String>[];
    final isPrincipalOrSuper =
        roles.contains(StaffRoleName.principal.wireValue) ||
            roles.contains(StaffRoleName.superAdmin.wireValue) ||
            auth.hasPermission(PermissionCode.bookingsOverride);
    if (booking.approvalProgress.blockAdminOnly && !isPrincipalOrSuper) {
      return false;
    }
    return true;
  }

  Future<void> _handleApprove(StaffConsoleBooking booking) async {
    final hours = _parsedDeadlineHours;
    final amountStr = formatInrFromPaise(booking.totalPayablePaise);
    final confirmed = await ConfirmationSheet.show(
      context,
      title: 'Approve this request?',
      consequenceText:
          'The renter will be asked to pay $amountStr within $hours hours.',
      confirmLabel: 'Confirm approval',
      details: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            booking.plainEnglishSummary,
            style: context.text.body.semibold,
          ),
          if (_noteController.text.trim().isNotEmpty) ...[
            SizedBox(height: context.space.xs),
            Text(
              'Note: ${_noteController.text.trim()}',
              style: context.text.caption,
            ),
          ],
        ],
      ),
    );
    if (!confirmed || !mounted) return;
    await _submitDecision(
      booking: booking,
      decision: ApprovalDecision.approve,
      paymentDeadlineHours: hours,
      note: _noteController.text.trim().isEmpty
          ? null
          : _noteController.text.trim(),
    );
  }

  Future<void> _handleApproveWithConditions(StaffConsoleBooking booking) async {
    final conditionCtrl = TextEditingController();
    final selectedPresets = <String>{};
    const presets = [
      (
        'AV safety check',
        'Audio-visual safety check required 2 hours before start'
      ),
      ('No hall food/drinks', 'No food or open beverages inside hall seating'),
      ('Quiet hours 8 pm', 'Campus quiet hours end strictly at 8:00 pm IST'),
      ('Gate security', 'Security personnel coordination required at gate'),
    ];

    final conditions = await showDialog<List<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final s = ctx.space;
          return AppDialog(
            title: 'Approve with conditions',
            icon: AppIcons.stampApproved,
            body: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'The renter must acknowledge these conditions and pay ${formatInrFromPaise(booking.totalPayablePaise)} within $_parsedDeadlineHours hours.',
                      style: ctx.text.body,
                    ),
                    SizedBox(height: s.md),
                    Wrap(
                      spacing: s.xs,
                      runSpacing: s.xs,
                      children: [
                        for (final p in presets)
                          AppFilterChip(
                            label: p.$1,
                            selected: selectedPresets.contains(p.$2),
                            onSelected: (v) {
                              setDialogState(() {
                                if (v) {
                                  selectedPresets.add(p.$2);
                                } else {
                                  selectedPresets.remove(p.$2);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                    SizedBox(height: s.md),
                    AppTextArea(
                      controller: conditionCtrl,
                      label: 'Additional condition (optional)',
                      hintText: 'Add a custom condition for the organiser...',
                      minLines: 2,
                      maxLines: 3,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              AppSecondaryButton(
                label: 'Cancel',
                onPressed: () => Navigator.of(ctx).pop(),
              ),
              AppPrimaryButton(
                label: 'Approve',
                onPressed: () {
                  final list = <String>[
                    ...selectedPresets,
                    if (conditionCtrl.text.trim().isNotEmpty)
                      conditionCtrl.text.trim(),
                  ];
                  if (list.isEmpty) {
                    list.add('Standard campus venue rules apply.');
                  }
                  Navigator.of(ctx).pop(list);
                },
              ),
            ],
          );
        },
      ),
    );
    conditionCtrl.dispose();
    if (conditions == null || !mounted) return;

    await _submitDecision(
      booking: booking,
      decision: ApprovalDecision.approveWithConditions,
      paymentDeadlineHours: _parsedDeadlineHours,
      conditions: conditions,
      note: _noteController.text.trim().isEmpty
          ? null
          : _noteController.text.trim(),
    );
  }

  Future<void> _handleRequestChanges(StaffConsoleBooking booking) async {
    final msgCtrl = TextEditingController();
    String? error;

    final message = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final s = ctx.space;
          return AppDialog(
            title: 'Request changes',
            icon: AppIcons.requestChanges,
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'The request will pause and the organiser will be asked to update and resubmit.',
                  style: ctx.text.body,
                ),
                SizedBox(height: s.md),
                AppTextArea(
                  controller: msgCtrl,
                  label: 'What should the organiser update?',
                  hintText:
                      'For example: Please attach a signed letter from the club secretary.',
                  requiredField: true,
                  errorText: error,
                  maxLines: 5,
                ),
              ],
            ),
            actions: [
              AppSecondaryButton(
                label: 'Cancel',
                onPressed: () => Navigator.of(ctx).pop(),
              ),
              AppPrimaryButton(
                label: 'Send request',
                onPressed: () {
                  final text = msgCtrl.text.trim();
                  if (text.length < 5) {
                    setDialogState(
                      () => error = 'Please write at least 5 characters.',
                    );
                    return;
                  }
                  Navigator.of(ctx).pop(text);
                },
              ),
            ],
          );
        },
      ),
    );
    msgCtrl.dispose();
    if (message == null || !mounted) return;

    await _submitDecision(
      booking: booking,
      decision: ApprovalDecision.requestChanges,
      reason: message,
      note: message,
    );
  }

  Future<void> _handleReject(StaffConsoleBooking booking) async {
    final reasonCtrl = TextEditingController();
    String? error;
    const quickReasons = [
      ('Exam schedule', 'Hall required for academic examination schedule.'),
      ('Over capacity', 'Attendance exceeds venue safety limits.'),
      ('Missing docs', 'Organiser authorisation documents are incomplete.'),
      ('Outside policy', 'Event format is outside campus policy.'),
    ];

    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final c = ctx.colors;
          final s = ctx.space;
          return AppDialog(
            title: 'Reject this request?',
            icon: AppIcons.alert,
            body: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(s.sm),
                      decoration: BoxDecoration(
                        color: c.dangerSoft,
                        borderRadius: ctx.radii.smBorder,
                      ),
                      child: Text(
                        'The slot will be released immediately and the organiser will receive your reason.',
                        style: ctx.text.body.withColor(c.danger),
                      ),
                    ),
                    SizedBox(height: s.md),
                    Text('Quick-pick reason', style: ctx.text.caption.semibold),
                    SizedBox(height: s.xs),
                    Wrap(
                      spacing: s.xs,
                      runSpacing: s.xs,
                      children: [
                        for (final qr in quickReasons)
                          AppChoiceChip(
                            label: qr.$1,
                            selected: reasonCtrl.text.trim() == qr.$2,
                            onSelected: () {
                              setDialogState(() {
                                reasonCtrl.text = qr.$2;
                                error = null;
                              });
                            },
                          ),
                      ],
                    ),
                    SizedBox(height: s.md),
                    AppTextArea(
                      controller: reasonCtrl,
                      label: 'Reason sent to organiser (minimum 10 characters)',
                      hintText:
                          'Explain clearly why this booking is declined...',
                      requiredField: true,
                      errorText: error,
                      onChanged: (_) {
                        if (error != null) setDialogState(() => error = null);
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              AppSecondaryButton(
                label: 'Cancel',
                onPressed: () => Navigator.of(ctx).pop(),
              ),
              AppDestructiveButton(
                label: 'Reject',
                filled: true,
                onPressed: () {
                  final text = reasonCtrl.text.trim();
                  if (text.length < 10) {
                    setDialogState(
                      () =>
                          error = 'Reason must be at least 10 characters long.',
                    );
                    return;
                  }
                  Navigator.of(ctx).pop(text);
                },
              ),
            ],
          );
        },
      ),
    );
    reasonCtrl.dispose();
    if (reason == null || !mounted) return;

    await _submitDecision(
      booking: booking,
      decision: ApprovalDecision.reject,
      reason: reason,
    );
  }

  Future<void> _handleForwardToPrincipal(StaffConsoleBooking booking) async {
    final confirmed = await ConfirmationSheet.show(
      context,
      title: 'Forward to Principal?',
      consequenceText:
          'This request will be highlighted in the Principal inbox for final review.',
      confirmLabel: 'Forward to Principal',
    );
    if (!confirmed || !mounted) return;

    await _submitDecision(
      booking: booking,
      decision: ApprovalDecision.forward,
      note: _noteController.text.trim().isEmpty
          ? 'Forwarded for Principal decision.'
          : _noteController.text.trim(),
    );
  }

  Future<void> _handlePrincipalOverride(StaffConsoleBooking booking) async {
    final reasonCtrl = TextEditingController();
    var action = 'approve';
    String? error;

    final result = await showDialog<(String, String)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AppDialog(
          title: 'Principal override',
          icon: AppIcons.shieldCheck,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Override bypasses standard workflow steps and is recorded in the audit log.',
                style: ctx.text.body,
              ),
              SizedBox(height: ctx.space.md),
              AppDropdown<String>(
                label: 'Override action',
                items: const ['approve', 'cancel'],
                value: action,
                itemLabel: (a) => a == 'approve'
                    ? 'Force approve booking'
                    : 'Force cancel booking',
                onChanged: (v) {
                  if (v != null) setDialogState(() => action = v);
                },
              ),
              SizedBox(height: ctx.space.md),
              AppTextArea(
                controller: reasonCtrl,
                label: 'Audit reason',
                hintText: 'State why Principal override is required...',
                requiredField: true,
                errorText: error,
              ),
            ],
          ),
          actions: [
            AppSecondaryButton(
              label: 'Go back',
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            AppPrimaryButton(
              label: 'Apply override',
              onPressed: () {
                if (reasonCtrl.text.trim().length < 5) {
                  setDialogState(
                    () => error = 'Enter an audit reason (min 5 chars).',
                  );
                  return;
                }
                Navigator.of(ctx).pop((action, reasonCtrl.text.trim()));
              },
            ),
          ],
        ),
      ),
    );
    reasonCtrl.dispose();
    if (result == null || !mounted) return;

    setState(() => _isSubmitting = true);
    final res = await ref.read(requestActionsProvider).overrideBooking(
          bookingId: booking.id,
          action: result.$1,
          reason: result.$2,
        );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    res.fold(
      ok: (_) => AppToast.show(
        context,
        message: 'Principal override applied to ${booking.referenceCode}.',
        tone: AppToastTone.success,
      ),
      err: (e) => AppToast.show(
        context,
        message: e.message,
        tone: AppToastTone.danger,
      ),
    );
  }

  Future<void> _submitDecision({
    required StaffConsoleBooking booking,
    required ApprovalDecision decision,
    int? paymentDeadlineHours,
    String? note,
    List<String> conditions = const <String>[],
    String? reason,
  }) async {
    setState(() => _isSubmitting = true);
    final res = await ref.read(requestActionsProvider).decide(
          bookingId: booking.id,
          decision: decision,
          expectedVersion: booking.version,
          paymentDeadlineHours: paymentDeadlineHours,
          note: note,
          conditions: conditions,
          reason: reason,
        );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    res.fold(
      ok: (outcome) {
        final msg = switch (decision) {
          ApprovalDecision.approve ||
          ApprovalDecision.approveWithConditions =>
            'Approved ${outcome.booking.referenceCode}.',
          ApprovalDecision.requestChanges =>
            'Requested changes on ${outcome.booking.referenceCode}.',
          ApprovalDecision.reject =>
            'Rejected ${outcome.booking.referenceCode}.',
          ApprovalDecision.forward =>
            'Forwarded ${outcome.booking.referenceCode} to Principal.',
        };
        AppToast.show(
          context,
          message: msg,
          tone: decision == ApprovalDecision.reject
              ? AppToastTone.warning
              : AppToastTone.success,
          actionLabel: outcome.undoToken == null ? null : 'Undo',
          duration: const Duration(seconds: 6),
          onAction: outcome.undoToken == null
              ? null
              : () async {
                  final undoRes =
                      await ref.read(requestActionsProvider).undoDecision(
                            bookingId: outcome.booking.id,
                            undoToken: outcome.undoToken!,
                          );
                  if (!mounted) return;
                  undoRes.fold(
                    ok: (_) => AppToast.show(
                      context,
                      message:
                          'Decision undone for ${outcome.booking.referenceCode}.',
                    ),
                    err: (err) => AppToast.show(
                      context,
                      message: err.message,
                      tone: AppToastTone.danger,
                    ),
                  );
                },
        );
      },
      err: (failure) {
        if (failure.code == ErrorCode.alreadyDecided ||
            failure.code == ErrorCode.versionConflict) {
          AppDialog.show<void>(
            context,
            title: 'Already decided',
            icon: AppIcons.info,
            body: Text(
              '${failure.message} The latest decision state has been loaded.',
              style: context.text.body,
            ),
            actions: [
              AppPrimaryButton(
                label: 'Refresh folio',
                onPressed: () {
                  Navigator.of(context).pop();
                  ref.invalidate(requestDetailProvider(booking.id));
                },
              ),
            ],
          );
          return;
        }
        AppToast.show(
          context,
          message: failure.message,
          tone: AppToastTone.danger,
        );
      },
    );
  }

  Future<void> _handleAddInlineNote(StaffConsoleBooking booking) async {
    final text = _inlineNoteController.text.trim();
    if (text.isEmpty) return;
    final res = await ref.read(requestActionsProvider).addNote(
          bookingId: booking.id,
          note: text,
        );
    if (!mounted) return;
    res.fold(
      ok: (_) {
        _inlineNoteController.clear();
        AppToast.show(
          context,
          message: 'Internal note added.',
          tone: AppToastTone.success,
        );
      },
      err: (e) => AppToast.show(
        context,
        message: e.message,
        tone: AppToastTone.danger,
      ),
    );
  }

  Future<void> _handleLogCallDialog(StaffConsoleBooking booking) async {
    var outcome = 'Confirmed attendance & layout';
    final notesCtrl = TextEditingController();
    final durCtrl = TextEditingController(text: '5');

    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AppDialog(
          title: 'Log a call with organiser',
          icon: AppIcons.callLog,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              AppDropdown<String>(
                label: 'Call outcome',
                items: const [
                  'Confirmed attendance & layout',
                  'Requested updated authorisation letter',
                  'Explained payment deadline',
                  'Left voicemail / no answer',
                ],
                value: outcome,
                itemLabel: (v) => v,
                onChanged: (v) {
                  if (v != null) setDialogState(() => outcome = v);
                },
              ),
              SizedBox(height: ctx.space.md),
              AppTextField(
                controller: durCtrl,
                label: 'Duration (minutes)',
                keyboardType: TextInputType.number,
              ),
              SizedBox(height: ctx.space.md),
              AppTextArea(
                controller: notesCtrl,
                label: 'Notes',
                hintText: 'Summary of conversation...',
                minLines: 2,
                maxLines: 4,
              ),
            ],
          ),
          actions: [
            AppSecondaryButton(
              label: 'Cancel',
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
            AppPrimaryButton(
              label: 'Save call log',
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
      ),
    );

    final callNotes = notesCtrl.text.trim();
    final mins = int.tryParse(durCtrl.text.trim());
    notesCtrl.dispose();
    durCtrl.dispose();

    if (submitted != true || !mounted) return;
    final res = await ref.read(requestActionsProvider).logCall(
          bookingId: booking.id,
          outcome: outcome,
          notes: callNotes.isEmpty ? null : callNotes,
          durationMinutes: mins,
          contactPhone: booking.renterPhone,
        );
    if (!mounted) return;
    res.fold(
      ok: (_) => AppToast.show(
        context,
        message: 'Call logged in booking timeline.',
        tone: AppToastTone.success,
      ),
      err: (e) => AppToast.show(
        context,
        message: e.message,
        tone: AppToastTone.danger,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    if (!auth.hasPermission(PermissionCode.bookingsView)) {
      return Scaffold(
        body: Center(
          child: ForbiddenStateView(
            message:
                'Viewing request folios requires bookings access. Ask Administration or Super Admin.',
            onBack: widget.onBack,
          ),
        ),
      );
    }

    final detailAsync = ref.watch(requestDetailProvider(widget.bookingId));

    return detailAsync.when(
      loading: () => _RequestDecisionSkeleton(isExpanded: context.isExpanded),
      error: (err, _) {
        final failure = err is AppFailure ? err : null;
        if (failure is ForbiddenFailure) {
          return Center(
            child: ForbiddenStateView(
              message: failure.message,
              onBack: widget.onBack,
            ),
          );
        }
        return Center(
          child: ErrorStateView(
            failure: failure,
            onRetry: () =>
                ref.invalidate(requestDetailProvider(widget.bookingId)),
          ),
        );
      },
      data: (booking) {
        if (!_deadlineSynced) {
          _deadlineSynced = true;
          _deadlineController.text = '${booking.paymentDeadlineHours}';
        }
        return _buildLoaded(context, auth, booking);
      },
    );
  }

  Widget _buildLoaded(
    BuildContext context,
    AuthState auth,
    StaffConsoleBooking booking,
  ) {
    final s = context.space;
    final isExpanded = context.isExpanded;
    final canFinalize = _callerCanFinalize(auth, booking);
    final canActOnPending = booking.needsDecision &&
        auth.hasPermission(PermissionCode.bookingsApprove);

    final storyColumn = _StoryColumn(
      booking: booking,
      inlineNoteController: _inlineNoteController,
      onBack: widget.onBack,
      onAddNote: () => _handleAddInlineNote(booking),
      onLogCall: () => _handleLogCallDialog(booking),
      isVerifyingInline: _isVerifyingInline,
      inlineAiResult: _inlineAiResult,
      inlineAiError: _inlineAiError,
      onVerifyInline: () => _handleVerifyInline(booking),
      onOpenVerifyAiDialog: () => PrincipalAiDialog.show(
        context,
        initialQuery:
            'How is this user and what are the verified details for ${booking.referenceCode}?',
        bookingId: booking.id,
        userId: booking.renterId,
      ),
    );

    final decisionColumn = _DecisionColumn(
      booking: booking,
      auth: auth,
      canFinalize: canFinalize,
      canActOnPending: canActOnPending,
      isSubmitting: _isSubmitting,
      deadlineController: _deadlineController,
      noteController: _noteController,
      onApprove: () => _handleApprove(booking),
      onApproveWithConditions: () => _handleApproveWithConditions(booking),
      onRequestChanges: () => _handleRequestChanges(booking),
      onReject: () => _handleReject(booking),
      onForwardToPrincipal: () => _handleForwardToPrincipal(booking),
      onPrincipalOverride: () => _handlePrincipalOverride(booking),
      onAddNoteFocus: () => _handleAddInlineNote(booking),
      onLogCall: () => _handleLogCallDialog(booking),
      onRefresh: () => ref.invalidate(requestDetailProvider(booking.id)),
    );

    if (isExpanded) {
      return Column(
        children: [
          if (widget.isOffline)
            OfflineBanner(
              onRetry: () => ref.invalidate(requestDetailProvider(booking.id)),
            ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.all(s.lg),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 62,
                    child: SingleChildScrollView(
                      padding: EdgeInsets.only(right: s.lg, bottom: s.xl),
                      child: storyColumn,
                    ),
                  ),
                  SizedBox(width: s.lg),
                  Expanded(
                    flex: 38,
                    child: SingleChildScrollView(
                      padding: EdgeInsets.only(bottom: s.xl),
                      child: decisionColumn,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        if (widget.isOffline)
          OfflineBanner(
            onRetry: () => ref.invalidate(requestDetailProvider(booking.id)),
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(s.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                storyColumn,
                SizedBox(height: s.lg),
                decisionColumn,
                SizedBox(height: s.xl),
              ],
            ),
          ),
        ),
        if (canActOnPending)
          StickyActionBar(
            child: _DecisionButtonBar(
              canFinalize: canFinalize,
              isSubmitting: _isSubmitting,
              compactSingleBar: true,
              onApprove: () => _handleApprove(booking),
              onRequestChanges: () => _handleRequestChanges(booking),
              onReject: () => _handleReject(booking),
              onForwardToPrincipal: () => _handleForwardToPrincipal(booking),
              onOverflowSelected: (action) => _handleOverflow(action, booking),
              showOverride: auth.hasPermission(PermissionCode.bookingsOverride),
            ),
          ),
      ],
    );
  }

  Future<void> _handleVerifyInline(StaffConsoleBooking booking) async {
    if (_isVerifyingInline) return;
    setState(() {
      _isVerifyingInline = true;
      _inlineAiError = null;
    });
    final res = await ref.read(staffAiRepositoryProvider).ask(
          query:
              'How is this user and what are the verified details for ${booking.referenceCode}?',
          bookingId: booking.id,
          userId: booking.renterId,
        );
    if (!mounted) return;
    res.fold(
      ok: (data) => setState(() {
        _isVerifyingInline = false;
        _inlineAiResult = data;
      }),
      err: (failure) => setState(() {
        _isVerifyingInline = false;
        _inlineAiError = failure.message;
      }),
    );
  }

  void _handleOverflow(String action, StaffConsoleBooking booking) {
    switch (action) {
      case 'reject':
        _handleReject(booking);
      case 'conditions':
        _handleApproveWithConditions(booking);
      case 'forward':
        _handleForwardToPrincipal(booking);
      case 'override':
        _handlePrincipalOverride(booking);
      case 'call':
        _handleLogCallDialog(booking);
    }
  }
}

class _StoryColumn extends StatelessWidget {
  const _StoryColumn({
    required this.booking,
    required this.inlineNoteController,
    required this.onAddNote,
    required this.onLogCall,
    required this.isVerifyingInline,
    required this.onVerifyInline,
    required this.onOpenVerifyAiDialog,
    this.inlineAiResult,
    this.inlineAiError,
    this.onBack,
  });

  final StaffConsoleBooking booking;
  final TextEditingController inlineNoteController;
  final VoidCallback onAddNote;
  final VoidCallback onLogCall;
  final bool isVerifyingInline;
  final StaffAiAskResponseDto? inlineAiResult;
  final String? inlineAiError;
  final VoidCallback onVerifyInline;
  final VoidCallback onOpenVerifyAiDialog;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: s.sm,
          runSpacing: s.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (onBack != null)
              AppTextButton(
                label: 'Back to queue',
                leadingIcon: AppIcons.back,
                onPressed: onBack,
              ),
            AppBreadcrumb(
              items: [
                BreadcrumbItem(label: 'Requests', onTap: onBack),
                BreadcrumbItem(label: booking.referenceCode),
              ],
            ),
            BookingStatusPill(status: booking.status),
            if (booking.needsPrincipal)
              const StatusPill(
                label: 'Needs Principal',
                tone: StatusTone.brass,
                icon: AppIcons.shieldCheck,
              ),
            Text(
              formatRelativeTime(
                booking.createdAtUtc,
                pastAsWaiting: booking.needsDecision,
              ),
              style: t.caption.semibold.withColor(
                booking.needsDecision ? c.warningInk : c.inkMuted,
              ),
            ),
          ],
        ),
        SizedBox(height: s.md),

        // 0. Venue Overview Header + Mini Day-Timeline Strip
        _VenueOverviewHeaderCard(booking: booking),
        SizedBox(height: s.lg),

        // 1. Plain-English summary sentence in large Fraunces
        Text(
          booking.plainEnglishSummary,
          style: t.h1,
        ),
        SizedBox(height: s.xs),
        Wrap(
          spacing: s.xs,
          runSpacing: s.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppChoiceChip(
              label: '${booking.referenceCode} · Copy ref',
              selected: false,
              onSelected: () => copyWithFeedback(
                context,
                booking.referenceCode,
                label: 'Booking reference',
              ),
            ),
            Text(
              booking.eventName,
              style: t.bodyLarge.withColor(c.inkMuted),
            ),
          ],
        ),
        SizedBox(height: s.lg),

        // 2. Renter summary & history
        LinenCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppAvatar(
                    name: booking.renterName,
                    size: 44,
                    verified: booking.renterVerified,
                  ),
                  SizedBox(width: s.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: s.xs,
                          runSpacing: s.xxs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(booking.displayOrganiser, style: t.h3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: StatusPill(
                                label: booking.renterVerified
                                    ? 'Verified organiser'
                                    : 'Pending check',
                                tone: booking.renterVerified
                                    ? StatusTone.success
                                    : StatusTone.warning,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: s.xxs),
                        Text(
                          '${booking.renterName} · ${booking.renterCategory == RenterCategory.externalOrganisation ? 'External organisation' : (booking.renterCategory == RenterCategory.internal ? 'Internal college' : 'External individual')}',
                          style: t.caption,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: s.md),
              Wrap(
                spacing: s.lg,
                runSpacing: s.xs,
                children: [
                  if (booking.renterEmail != null)
                    _InlineMeta(
                      icon: AppIcons.mail,
                      label: booking.renterEmail!,
                    ),
                  if (booking.renterPhone != null)
                    _InlineMeta(
                      icon: AppIcons.phone,
                      label: booking.renterPhone!,
                    ),
                  if (booking.renterGstin != null)
                    _InlineMeta(
                      icon: AppIcons.documentId,
                      label: 'GSTIN ${booking.renterGstin!}',
                    ),
                ],
              ),
              SizedBox(height: s.md),
              Divider(color: c.line, height: 1),
              SizedBox(height: s.sm),
              Text(
                'History with this organiser: '
                '${booking.renterHistory.totalBookings} total · '
                '${booking.renterHistory.completedBookings} completed · '
                '${booking.renterHistory.cancelledBookings} cancelled · '
                '${booking.renterHistory.rejectedBookings} rejected',
                style: t.caption.tabular.semibold,
              ),
              SizedBox(height: s.md),
              Wrap(
                spacing: s.sm,
                runSpacing: s.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppSecondaryButton(
                    label: 'Verify Event & User (AI)',
                    leadingIcon: AppIcons.customise,
                    onPressed: onOpenVerifyAiDialog,
                  ),
                  AppTextButton(
                    label: inlineAiResult == null
                        ? 'Verify inline'
                        : 'Refresh inline check',
                    leadingIcon: AppIcons.shieldCheck,
                    onPressed: isVerifyingInline ? null : onVerifyInline,
                  ),
                ],
              ),
              if (isVerifyingInline) ...[
                SizedBox(height: s.sm),
                const AppSkeletonLine(height: 16),
                SizedBox(height: s.xs),
                const SizedBox(width: 220, child: AppSkeletonLine(height: 16)),
              ] else if (inlineAiError != null) ...[
                SizedBox(height: s.sm),
                Text(
                  inlineAiError!,
                  style: t.caption.withColor(c.dangerInk),
                ),
              ] else if (inlineAiResult != null) ...[
                SizedBox(height: s.md),
                AiStructuredResponseView(
                  blocks: [
                    for (final b in inlineAiResult!.blocks)
                      AiBlockSection.fromJson(b),
                  ],
                  fallbackMarkdown: inlineAiResult!.formattedAnswer,
                ),
              ],
            ],
          ),
        ),
        SizedBox(height: s.lg),

        // 3. Event details
        OpenSection(
          title: 'Event details',
          child: Container(
            padding: EdgeInsets.all(s.md),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: r.mdBorder,
              border: Border.all(color: c.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: s.xs,
                  runSpacing: s.xs,
                  children: [
                    AppChoiceChip(
                      label: 'Ref: ${booking.referenceCode}',
                      selected: false,
                      onSelected: () => copyWithFeedback(
                        context,
                        booking.referenceCode,
                        label: 'Reference copied',
                      ),
                    ),
                    AppChoiceChip(
                      label: 'ID: ${booking.id}',
                      selected: false,
                      onSelected: () => copyWithFeedback(
                        context,
                        booking.id,
                        label: 'Booking ID copied',
                      ),
                    ),
                  ],
                ),
                SizedBox(height: s.sm),
                _DetailRow(label: 'Event name', value: booking.eventName),
                _DetailRow(label: 'Category', value: booking.eventType),
                _DetailRow(
                  label: 'Attendance',
                  value:
                      '${formatGuests(booking.attendees)} (capacity ${booking.venueCapacity})',
                ),
                _DetailRow(label: 'Layout', value: booking.layoutLabel),
                _DetailRow(
                  label: 'Schedule',
                  value: formatDateTimeRangeIst(
                    booking.startsAtUtc,
                    booking.endsAtUtc,
                  ),
                ),
                if (booking.purpose.trim().isNotEmpty) ...[
                  SizedBox(height: s.sm),
                  Text('Purpose', style: t.caption.semibold),
                  SizedBox(height: s.xxs),
                  Text(booking.purpose, style: t.body),
                ],
              ],
            ),
          ),
        ),
        SizedBox(height: s.lg),

        // 4. Documents (thumbnails opening in-page viewer)
        OpenSection(
          title: 'Documents',
          subtitle: 'Tap any document to zoom, verify, or save to phone Files.',
          child: booking.documents.isEmpty
              ? Text(
                  'No supporting documents attached.',
                  style: t.body.withColor(c.inkMuted),
                )
              : Wrap(
                  spacing: s.md,
                  runSpacing: s.md,
                  children: [
                    for (final doc in booking.documents)
                      InkWell(
                        onTap: () => DocumentPreviewDialog.show(
                          context,
                          document: doc,
                          bookingId: booking.id,
                          referenceCode: booking.referenceCode,
                          organiserName: booking.displayOrganiser,
                        ),
                        borderRadius: r.mdBorder,
                        child: Container(
                          width: 248,
                          padding: EdgeInsets.all(s.sm),
                          decoration: BoxDecoration(
                            color: c.surface,
                            borderRadius: r.mdBorder,
                            border: Border.all(color: c.line),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  color: c.ivory100,
                                  borderRadius: r.smBorder,
                                  border: Border.all(color: c.line),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: (doc.mime.startsWith('image/') ||
                                            isImageFileNameOrUrl(
                                              doc.filename,
                                              url: doc.previewUrl,
                                            )) &&
                                        doc.previewUrl.isNotEmpty
                                    ? SjbNetworkImage(
                                        url: doc.previewUrl,
                                      )
                                    : Center(
                                        child: AppIcon(
                                          doc.mime.startsWith('image/')
                                              ? AppIcons.image
                                              : AppIcons.file,
                                          size: 20,
                                          color: c.navy900,
                                        ),
                                      ),
                              ),
                              SizedBox(width: s.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      doc.filename,
                                      style: t.body.semibold,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      doc.status == DocumentStatus.verified
                                          ? 'Verified · Tap to inspect'
                                          : (doc.status ==
                                                  DocumentStatus.rejected
                                              ? 'Rejected · Tap to inspect'
                                              : 'Pending · Tap to verify'),
                                      style: t.caption.withColor(
                                        doc.status == DocumentStatus.verified
                                            ? c.successInk
                                            : (doc.status ==
                                                    DocumentStatus.rejected
                                                ? c.dangerInk
                                                : c.warningInk),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        ),
        SizedBox(height: s.lg),

        // 5. Add-ons & layout
        OpenSection(
          title: 'Add-ons & layout',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: EdgeInsets.all(s.sm),
                decoration: BoxDecoration(
                  color: c.ivory100,
                  borderRadius: r.smBorder,
                  border: Border.all(color: c.line),
                ),
                child: Row(
                  children: [
                    AppIcon(AppIcons.seatingTheatre, size: 18, color: c.ink),
                    SizedBox(width: s.sm),
                    Expanded(
                      child: Text(
                        'Requested setup: ${booking.layoutLabel}',
                        style: t.body.semibold,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: s.sm),
              if (booking.addons.isEmpty)
                Text(
                  'No optional equipment or add-ons requested.',
                  style: t.body.withColor(c.inkMuted),
                )
              else
                for (final addon in booking.addons) ...[
                  AddonRow(
                    title: addon.name,
                    description:
                        '${addon.quantity} × ${formatInrFromPaise(addon.unitPricePaise)} · Subtotal ${formatInrFromPaise(addon.totalPaise)}',
                    unitPricePaise: addon.unitPricePaise,
                    unitLabel: addon.unit.wireValue,
                    quantity: addon.quantity,
                    minQuantity: addon.quantity,
                    maxQuantity: addon.quantity,
                    onQuantityChanged: (_) {},
                    thumbnail: Image.asset(
                      staffAddonCardAsset(
                        addon.id,
                        addonName: addon.name,
                      ),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Center(
                        child: AppIcon(AppIcons.chair, color: c.brassInk),
                      ),
                    ),
                    onTap: () => _openAddonModal(context, addon),
                  ),
                  SizedBox(height: s.sm),
                ],
            ],
          ),
        ),
        SizedBox(height: s.lg),

        // 6. Price breakdown (same component as renter's review)
        OpenSection(
          title: 'Price breakdown',
          child: PriceBreakdown(
            items: [
              for (final line in booking.quote.lines)
                PriceLineItemData(
                  label: line.label,
                  amountPaise: line.amountPaise,
                  subtitle: line.subtitle,
                ),
            ],
            depositPaise: booking.quote.depositPaise,
            totalPaise: booking.quote.totalPayablePaise,
            taxNote: booking.quote.taxSummaryNote,
            animateTotal: false,
          ),
        ),
        SizedBox(height: s.lg),

        // 7. Timeline, notes & call log
        OpenSection(
          title: 'Timeline & internal notes',
          trailing: AppSecondaryButton(
            label: 'Log a call',
            leadingIcon: AppIcons.callLog,
            onPressed: onLogCall,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TimelineProgress(
                steps: [
                  for (var i = 0; i < booking.timeline.length; i++)
                    TimelineStepData(
                      title: booking.timeline[i].title,
                      subtitle: [
                        if (booking.timeline[i].actorName != null)
                          booking.timeline[i].actorName!,
                        if (booking.timeline[i].note != null &&
                            booking.timeline[i].note!.isNotEmpty)
                          booking.timeline[i].note!,
                      ].join(' — '),
                      timestamp: formatTimeIst(
                        booking.timeline[i].occurredAtUtc,
                      ),
                      status: i == booking.timeline.length - 1
                          ? TimelineStepStatus.active
                          : TimelineStepStatus.completed,
                    ),
                ],
              ),
              SizedBox(height: s.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: AppTextField(
                      controller: inlineNoteController,
                      label: 'Add an internal staff note',
                      hintText:
                          'Visible only to college staff (not shown to renter)...',
                      onSubmitted: (_) => onAddNote(),
                    ),
                  ),
                  SizedBox(width: s.sm),
                  AppSecondaryButton(
                    label: 'Save note',
                    onPressed: onAddNote,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DecisionColumn extends StatelessWidget {
  const _DecisionColumn({
    required this.booking,
    required this.auth,
    required this.canFinalize,
    required this.canActOnPending,
    required this.isSubmitting,
    required this.deadlineController,
    required this.noteController,
    required this.onApprove,
    required this.onApproveWithConditions,
    required this.onRequestChanges,
    required this.onReject,
    required this.onForwardToPrincipal,
    required this.onPrincipalOverride,
    required this.onAddNoteFocus,
    required this.onLogCall,
    required this.onRefresh,
  });

  final StaffConsoleBooking booking;
  final AuthState auth;
  final bool canFinalize;
  final bool canActOnPending;
  final bool isSubmitting;
  final TextEditingController deadlineController;
  final TextEditingController noteController;
  final VoidCallback onApprove;
  final VoidCallback onApproveWithConditions;
  final VoidCallback onRequestChanges;
  final VoidCallback onReject;
  final VoidCallback onForwardToPrincipal;
  final VoidCallback onPrincipalOverride;
  final VoidCallback onAddNoteFocus;
  final VoidCallback onLogCall;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final isDecided = booking.status == BookingStatus.approved ||
        booking.status == BookingStatus.confirmed ||
        booking.status == BookingStatus.rejected ||
        booking.status == BookingStatus.cancelled ||
        booking.status == BookingStatus.completed;
    final isChangesRequested = booking.status == BookingStatus.needsChanges;
    final stampTone = booking.status == BookingStatus.rejected ||
            booking.status == BookingStatus.cancelled
        ? StampSealTone.rejected
        : (isChangesRequested
            ? StampSealTone.needsChanges
            : StampSealTone.approved);
    final stampLabel = booking.status == BookingStatus.rejected
        ? 'Rejected'
        : (booking.status == BookingStatus.cancelled
            ? 'Cancelled'
            : (isChangesRequested ? 'Needs changes' : 'Approved'));

    return LinenCard(
      child: Stack(
        children: [
          if (isDecided || isChangesRequested)
            Positioned(
              right: 0,
              top: 0,
              child: StampSeal(
                label: stampLabel,
                tone: stampTone,
                isPositive: stampTone == StampSealTone.approved,
                subtitle: booking.referenceCode,
              ),
            ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('The decision', style: t.h2),
              SizedBox(height: s.xs),
              Text(
                booking.approvalProgress.summaryText,
                style: t.body.withColor(c.inkMuted),
              ),
              SizedBox(height: s.md),

              // Approval progress steps
              Container(
                padding: EdgeInsets.all(s.sm),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: r.smBorder,
                  border: Border.all(color: c.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      booking.approvalProgress.policyName.toUpperCase(),
                      style: t.overline,
                    ),
                    SizedBox(height: s.xs),
                    for (final step in booking.approvalProgress.steps)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: s.xxs),
                        child: Row(
                          children: [
                            AppIcon(
                              step.state == ApprovalStepState.approved
                                  ? AppIcons.checkCircle
                                  : (step.state == ApprovalStepState.rejected
                                      ? AppIcons.close
                                      : AppIcons.clock),
                              size: 16,
                              color: step.state == ApprovalStepState.approved
                                  ? c.success
                                  : (step.state == ApprovalStepState.rejected
                                      ? c.danger
                                      : c.warning),
                            ),
                            SizedBox(width: s.xs),
                            Expanded(
                              child: Text(
                                'Step ${step.stepOrder}: ${step.requiredRole}'
                                '${step.decidedByName != null ? ' · ${step.decidedByName}' : ''}',
                                style: t.caption.semibold,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),

              if (booking.needsPrincipal &&
                  booking.escalationReasons.isNotEmpty) ...[
                SizedBox(height: s.md),
                Container(
                  padding: EdgeInsets.all(s.md),
                  decoration: BoxDecoration(
                    color: c.brass100,
                    borderRadius: r.smBorder,
                    border: Border.all(color: c.brass500),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AppIcon(
                            AppIcons.shieldCheck,
                            size: 16,
                            color: c.brass500,
                          ),
                          SizedBox(width: s.xs),
                          Expanded(
                            child: Text(
                              'Why this needs the Principal',
                              style: t.body.semibold,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: s.xs),
                      for (final reason in booking.escalationReasons)
                        Text(reason, style: t.caption),
                    ],
                  ),
                ),
              ],

              SizedBox(height: s.md),
              Text('Automatic checks', style: t.h3),
              SizedBox(height: s.xs),
              for (final chk in booking.checks)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: s.xxs),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: AppIcon(
                          chk.status == AutomaticCheckStatus.pass
                              ? AppIcons.checkCircle
                              : (chk.status == AutomaticCheckStatus.warn
                                  ? AppIcons.alert
                                  : AppIcons.close),
                          size: 16,
                          color: chk.status == AutomaticCheckStatus.pass
                              ? c.success
                              : (chk.status == AutomaticCheckStatus.warn
                                  ? c.warning
                                  : c.danger),
                        ),
                      ),
                      SizedBox(width: s.xs),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(chk.title, style: t.caption.semibold),
                            Text(chk.explanation, style: t.caption),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

              SizedBox(height: s.md),
              Divider(color: c.line, height: 1),
              SizedBox(height: s.md),

              if (isDecided) ...[
                Container(
                  padding: EdgeInsets.all(s.md),
                  decoration: BoxDecoration(
                    color: booking.status == BookingStatus.rejected
                        ? c.dangerSoft
                        : c.successSoft,
                    borderRadius: r.smBorder,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Already decided by ${booking.decidedByName ?? 'Campus Staff'}'
                        '${booking.decidedByRole != null ? ' (${booking.decidedByRole})' : ''}',
                        style: t.body.semibold,
                      ),
                      if (booking.decidedAtUtc != null)
                        Text(
                          '${formatDateIst(booking.decidedAtUtc!)} · ${formatTimeIst(booking.decidedAtUtc!)}',
                          style: t.caption,
                        ),
                      if (booking.rejectionReason != null &&
                          booking.rejectionReason!.isNotEmpty) ...[
                        SizedBox(height: s.xs),
                        Text(
                          'Reason: ${booking.rejectionReason!}',
                          style: t.caption,
                        ),
                      ],
                      if (booking.conditions.isNotEmpty) ...[
                        SizedBox(height: s.xs),
                        Text(
                          'Conditions: ${booking.conditions.join(' · ')}',
                          style: t.caption,
                        ),
                      ],
                    ],
                  ),
                ),
                SizedBox(height: s.sm),
                AppSecondaryButton(
                  label: 'Refresh status',
                  leadingIcon: AppIcons.refresh,
                  onPressed: onRefresh,
                ),
              ] else if (canActOnPending) ...[
                if (!canFinalize) ...[
                  Container(
                    padding: EdgeInsets.all(s.md),
                    decoration: BoxDecoration(
                      color: c.warningSoft,
                      borderRadius: r.smBorder,
                    ),
                    child: Text(
                      'This request requires Principal approval because of campus escalation rules. You can forward it directly to the Principal or ask the organiser for changes.',
                      style: t.caption,
                    ),
                  ),
                  SizedBox(height: s.md),
                ],
                AppTextField(
                  controller: deadlineController,
                  label: 'Payment deadline (hours after approval)',
                  keyboardType: TextInputType.number,
                  helperText: 'Default from venue policy: 24 hours.',
                ),
                SizedBox(height: s.sm),
                AppTextArea(
                  controller: noteController,
                  label: 'Decision note (optional)',
                  hintText: 'Add a short note for the file...',
                  minLines: 2,
                  maxLines: 3,
                ),
                SizedBox(height: s.md),
                _DecisionButtonBar(
                  canFinalize: canFinalize,
                  isSubmitting: isSubmitting,
                  onApprove: onApprove,
                  onRequestChanges: onRequestChanges,
                  onReject: onReject,
                  onForwardToPrincipal: onForwardToPrincipal,
                  onOverflowSelected: (action) {
                    switch (action) {
                      case 'conditions':
                        onApproveWithConditions();
                      case 'forward':
                        onForwardToPrincipal();
                      case 'override':
                        onPrincipalOverride();
                      case 'call':
                        onLogCall();
                      case 'note':
                        onAddNoteFocus();
                    }
                  },
                  showOverride:
                      auth.hasPermission(PermissionCode.bookingsOverride),
                ),
              ] else
                Text(
                  'You have read-only access for this request.',
                  style: t.caption,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DecisionButtonBar extends StatelessWidget {
  const _DecisionButtonBar({
    required this.canFinalize,
    required this.isSubmitting,
    required this.onApprove,
    required this.onRequestChanges,
    required this.onReject,
    required this.onForwardToPrincipal,
    required this.onOverflowSelected,
    this.showOverride = false,
    this.compactSingleBar = false,
  });

  final bool canFinalize;
  final bool isSubmitting;
  final VoidCallback onApprove;
  final VoidCallback onRequestChanges;
  final VoidCallback onReject;
  final VoidCallback onForwardToPrincipal;
  final ValueChanged<String> onOverflowSelected;
  final bool showOverride;
  final bool compactSingleBar;

  Future<void> _openCompactMoreSheet(BuildContext context) async {
    final s = context.space;
    final choice = await AppBottomSheet.show<String>(
      context,
      title: 'More actions',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppDestructiveButton(
            label: 'Reject request',
            leadingIcon: AppIcons.close,
            expanded: true,
            onPressed: () => Navigator.of(context).pop('reject'),
          ),
          SizedBox(height: s.sm),
          if (canFinalize) ...[
            AppSecondaryButton(
              label: 'Approve with conditions',
              leadingIcon: AppIcons.checkCircle,
              expanded: true,
              onPressed: () => Navigator.of(context).pop('conditions'),
            ),
            SizedBox(height: s.sm),
          ],
          AppSecondaryButton(
            label: 'Forward to Principal',
            leadingIcon: AppIcons.forwardToPrincipal,
            expanded: true,
            onPressed: () => Navigator.of(context).pop('forward'),
          ),
          if (showOverride) ...[
            SizedBox(height: s.sm),
            AppSecondaryButton(
              label: 'Principal override',
              leadingIcon: AppIcons.shieldCheck,
              expanded: true,
              onPressed: () => Navigator.of(context).pop('override'),
            ),
          ],
          SizedBox(height: s.sm),
          AppTextButton(
            label: 'Log a call',
            leadingIcon: AppIcons.callLog,
            onPressed: () => Navigator.of(context).pop('call'),
          ),
        ],
      ),
    );
    if (choice != null) {
      onOverflowSelected(choice);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;

    if (compactSingleBar) {
      return Row(
        children: [
          Expanded(
            flex: 5,
            child: canFinalize
                ? StaffCalmApproveButton(
                    label: 'Approve',
                    expanded: true,
                    isLoading: isSubmitting,
                    onPressed: onApprove,
                  )
                : StaffCalmApproveButton(
                    label: 'Forward',
                    leadingIcon: AppIcons.forwardToPrincipal,
                    expanded: true,
                    isLoading: isSubmitting,
                    onPressed: onForwardToPrincipal,
                  ),
          ),
          SizedBox(width: s.xs),
          Expanded(
            flex: 4,
            child: AppSecondaryButton(
              label: 'Changes',
              leadingIcon: AppIcons.requestChanges,
              expanded: true,
              onPressed: isSubmitting ? null : onRequestChanges,
            ),
          ),
          SizedBox(width: s.xs),
          AppIconButton(
            icon: AppIcons.moreHorizontal,
            tooltip: 'More actions',
            onPressed:
                isSubmitting ? null : () => _openCompactMoreSheet(context),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canFinalize)
          StaffCalmApproveButton(
            label: 'Approve',
            expanded: true,
            isLoading: isSubmitting,
            onPressed: onApprove,
          )
        else
          StaffCalmApproveButton(
            label: 'Forward to Principal',
            leadingIcon: AppIcons.forwardToPrincipal,
            expanded: true,
            isLoading: isSubmitting,
            onPressed: onForwardToPrincipal,
          ),
        SizedBox(height: s.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final overflowMenu = PopupMenuButton<String>(
              tooltip: 'More actions',
              onSelected: onOverflowSelected,
              icon: AppIcon(
                AppIcons.moreHorizontal,
                size: 20,
                color: c.ink,
              ),
              itemBuilder: (ctx) => [
                if (canFinalize)
                  const PopupMenuItem(
                    value: 'conditions',
                    child: Text('Approve with conditions'),
                  ),
                const PopupMenuItem(
                  value: 'forward',
                  child: Text('Forward to Principal'),
                ),
                if (showOverride)
                  const PopupMenuItem(
                    value: 'override',
                    child: Text('Principal override'),
                  ),
                const PopupMenuItem(
                  value: 'call',
                  child: Text('Log a call'),
                ),
              ],
            );

            if (constraints.maxWidth < 380) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppSecondaryButton(
                    label: 'Request changes',
                    leadingIcon: AppIcons.requestChanges,
                    expanded: true,
                    onPressed: isSubmitting ? null : onRequestChanges,
                  ),
                  SizedBox(height: s.xs),
                  Row(
                    children: [
                      Expanded(
                        child: AppDestructiveButton(
                          label: 'Reject',
                          leadingIcon: AppIcons.close,
                          expanded: true,
                          onPressed: isSubmitting ? null : onReject,
                        ),
                      ),
                      SizedBox(width: s.xs),
                      overflowMenu,
                    ],
                  ),
                ],
              );
            }

            return Row(
              children: [
                Expanded(
                  child: AppSecondaryButton(
                    label: 'Request changes',
                    leadingIcon: AppIcons.requestChanges,
                    expanded: true,
                    onPressed: isSubmitting ? null : onRequestChanges,
                  ),
                ),
                SizedBox(width: s.sm),
                Expanded(
                  child: AppDestructiveButton(
                    label: 'Reject',
                    leadingIcon: AppIcons.close,
                    expanded: true,
                    onPressed: isSubmitting ? null : onReject,
                  ),
                ),
                SizedBox(width: s.xs),
                overflowMenu,
              ],
            );
          },
        ),
      ],
    );
  }
}

class _InlineMeta extends StatelessWidget {
  const _InlineMeta({required this.icon, required this.label});
  final AppIcons icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIcon(icon, size: 14, color: c.inkMuted),
        SizedBox(width: context.space.xxs),
        Flexible(
          child: Text(
            label,
            style: context.text.caption.tabular,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final t = context.text;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: s.xxs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: t.caption.semibold),
          ),
          Expanded(
            child: Text(value, style: t.body.tabular),
          ),
        ],
      ),
    );
  }
}

class _RequestDecisionSkeleton extends StatelessWidget {
  const _RequestDecisionSkeleton({required this.isExpanded});
  final bool isExpanded;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    return Padding(
      padding: EdgeInsets.all(s.lg),
      child: isExpanded
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 62,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const AppSkeletonLine(widthFraction: 0.35, height: 18),
                      SizedBox(height: s.md),
                      const AppSkeletonLine(widthFraction: 0.9, height: 32),
                      SizedBox(height: s.xs),
                      const AppSkeletonLine(widthFraction: 0.7, height: 32),
                      SizedBox(height: s.lg),
                      const ApprovalCardSkeleton(),
                    ],
                  ),
                ),
                SizedBox(width: s.lg),
                const Expanded(flex: 38, child: ApprovalCardSkeleton()),
              ],
            )
          : const ApprovalCardSkeleton(),
    );
  }
}

void _openAddonModal(BuildContext context, StaffBookingAddonItem addon) {
  final c = context.colors;
  final s = context.space;
  final assetPath = staffAddonCardAsset(addon.id, addonName: addon.name);

  AppDialog.show<void>(
    context,
    icon: AppIcons.chair,
    title: addon.name,
    body: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: context.radii.mdBorder,
          child: AspectRatio(
            aspectRatio: 16 / 10,
            child: Image.asset(
              assetPath,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => ColoredBox(
                color: c.ivory100,
                child: Center(
                  child: AppIcon(AppIcons.chair, size: 40, color: c.brassInk),
                ),
              ),
            ),
          ),
        ),
        SizedBox(height: s.md),
        _DetailRow(
          label: 'Quantity',
          value: '${addon.quantity} ${addon.unit.wireValue}',
        ),
        _DetailRow(
          label: 'Unit price',
          value: formatInrFromPaise(addon.unitPricePaise),
        ),
        _DetailRow(
          label: 'Line subtotal',
          value: formatInrFromPaise(addon.totalPaise),
        ),
      ],
    ),
    actions: [
      AppPrimaryButton(
        label: 'Close',
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  );
}

class _VenueOverviewHeaderCard extends ConsumerWidget {
  const _VenueOverviewHeaderCard({required this.booking});

  final StaffConsoleBooking booking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final bundledAsset = staffVenueCardAsset(
      booking.venueId,
      venueName: booking.venueName,
    );
    final coverUrl = (booking.venueThumbUrl?.trim().isNotEmpty ?? false)
        ? booking.venueThumbUrl!
        : 'asset://$bundledAsset';

    final calEvents = ref.watch(staffCalendarProvider).valueOrNull?.events ??
        const <StaffCalendarEvent>[];
    final targetIst = toIstWallClock(booking.startsAtUtc);
    final sameDayEvents = calEvents.where((ev) {
      if (ev.venueId != booking.venueId) return false;
      final evIst = toIstWallClock(ev.startsAtUtc);
      return evIst.year == targetIst.year &&
          evIst.month == targetIst.month &&
          evIst.day == targetIst.day;
    }).toList();

    return Container(
      padding: EdgeInsets.all(s.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: r.mdBorder,
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              InkWell(
                onTap: () => FullScreenGalleryViewer.open(
                  context,
                  items: [
                    VenueMediaDto(
                      id: 'venue-${booking.venueId}',
                      thumbUrl: coverUrl,
                      cardUrl: coverUrl,
                      heroUrl: coverUrl,
                      fullUrl: coverUrl,
                      blurhash: '',
                      kind: MediaKind.photo,
                      caption: booking.venueName,
                    ),
                  ],
                  captions: [booking.venueName],
                ),
                borderRadius: r.smBorder,
                child: ClipRRect(
                  borderRadius: r.smBorder,
                  child: SizedBox(
                    width: 64,
                    height: 64,
                    child: booking.venueThumbUrl != null &&
                            booking.venueThumbUrl!.isNotEmpty
                        ? SjbNetworkImage(
                            url: booking.venueThumbUrl!,
                          )
                        : Image.asset(
                            bundledAsset,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => ColoredBox(
                              color: c.ivory100,
                              child: Center(
                                child: AppIcon(
                                  AppIcons.venueAdmin,
                                  color: c.brassInk,
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
              ),
              SizedBox(width: s.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(booking.venueName, style: t.h3),
                    SizedBox(height: s.xxs),
                    Text(
                      formatDateTimeRangeIst(
                        booking.startsAtUtc,
                        booking.endsAtUtc,
                      ),
                      style: t.caption.tabular.withColor(c.inkMuted),
                    ),
                    if (booking.venueCapacity > 0) ...[
                      SizedBox(height: s.xxs),
                      Text(
                        'Capacity ${booking.venueCapacity} · ${formatGuests(booking.attendees)} expected',
                        style: t.caption.withColor(c.brassInk),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: s.sm),
          Divider(color: c.line, height: 1),
          SizedBox(height: s.sm),
          Text(
            'Day schedule strip · ${formatDateIst(booking.startsAtUtc, includeYear: true)}',
            style: t.caption.semibold.withColor(c.inkMuted),
          ),
          SizedBox(height: s.xs),
          Wrap(
            spacing: s.xs,
            runSpacing: s.xs,
            children: [
              Container(
                padding:
                    EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xxs),
                decoration: BoxDecoration(
                  color: c.brass100,
                  borderRadius: r.fullBorder,
                  border: Border.all(color: c.brass500),
                ),
                child: Text(
                  'This request · ${formatTimeIst(booking.startsAtUtc, includeIstSuffix: false)}–${formatTimeIst(booking.endsAtUtc)}',
                  style: t.caption.semibold.tabular.withColor(c.ink),
                ),
              ),
              if (sameDayEvents.isEmpty)
                Container(
                  padding:
                      EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xxs),
                  decoration: BoxDecoration(
                    color: c.successSoft,
                    borderRadius: r.fullBorder,
                  ),
                  child: Text(
                    'No adjacent events · Buffer clear',
                    style: t.caption.semibold.withColor(c.successInk),
                  ),
                )
              else
                for (final ev in sameDayEvents.where(
                  (e) => e.bookingId != booking.id,
                ))
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: s.sm,
                      vertical: s.xxs,
                    ),
                    decoration: BoxDecoration(
                      color: c.ivory100,
                      borderRadius: r.fullBorder,
                      border: Border.all(color: c.line),
                    ),
                    child: Text(
                      '${ev.title} (${formatTimeIst(ev.startsAtUtc, includeIstSuffix: false)}–${formatTimeIst(ev.endsAtUtc)})',
                      style: t.caption.tabular,
                    ),
                  ),
            ],
          ),
        ],
      ),
    );
  }
}
