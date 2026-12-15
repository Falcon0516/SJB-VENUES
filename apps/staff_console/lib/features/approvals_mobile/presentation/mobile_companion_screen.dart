import 'dart:async';

import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/calendar/presentation/master_calendar_screen.dart';
import 'package:staff_console/features/dashboard/presentation/dashboard_controller.dart';
import 'package:staff_console/features/requests/presentation/requests_controller.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';

enum MobileCompanionTab {
  approvals('Approvals', AppIcons.inbox),
  calendar('Calendar', AppIcons.calendar),
  today('Today', AppIcons.calendarCheck),
  alerts('Alerts', AppIcons.bell);

  const MobileCompanionTab(this.label, this.icon);
  final String label;
  final AppIcons icon;
}

final staffNotificationsProvider = AsyncNotifierProvider<
    StaffNotificationsNotifier, List<StaffNotificationItem>>(
  StaffNotificationsNotifier.new,
);

class StaffNotificationsNotifier
    extends AsyncNotifier<List<StaffNotificationItem>> {
  StreamSubscription<StaffRealtimeEvent>? _realtimeSub;

  @override
  Future<List<StaffNotificationItem>> build() async {
    final repo = ref.watch(staffConsoleRepositoryProvider);
    await _realtimeSub?.cancel();
    _realtimeSub = repo.realtimeEvents.listen((event) {
      if (event.type == StaffRealtimeEventType.notificationCreated ||
          event.type == StaffRealtimeEventType.requestCreated ||
          event.type == StaffRealtimeEventType.requestDecided) {
        unawaited(refresh());
      }
    });
    ref.onDispose(() {
      unawaited(_realtimeSub?.cancel());
      _realtimeSub = null;
    });
    final res = await repo.listNotifications();
    return res.fold(ok: (v) => v, err: (e) => throw e);
  }

  Future<void> refresh() async {
    final repo = ref.read(staffConsoleRepositoryProvider);
    final res = await repo.listNotifications();
    res.fold(
      ok: (items) => state = AsyncData(items),
      err: (_) {},
    );
  }

  Future<void> markRead(String id) async {
    await ref.read(staffConsoleRepositoryProvider).markNotificationRead(id);
    await refresh();
  }

  Future<void> markAllRead() async {
    await ref.read(staffConsoleRepositoryProvider).markAllNotificationsRead();
    await refresh();
  }
}

/// Mobile Companion (F-B9):
/// Bottom navigation: Approvals, Calendar, Today (with QR pass verifier), Alerts.
class MobileCompanionScreen extends ConsumerStatefulWidget {
  const MobileCompanionScreen({
    required this.onOpenRequest,
    this.initialTab = MobileCompanionTab.approvals,
    this.isOffline = false,
    super.key,
  });

  final ValueChanged<String> onOpenRequest;
  final MobileCompanionTab initialTab;
  final bool isOffline;

  @override
  ConsumerState<MobileCompanionScreen> createState() =>
      _MobileCompanionScreenState();
}

class _MobileCompanionScreenState extends ConsumerState<MobileCompanionScreen> {
  late MobileCompanionTab _tab;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final auth = ref.watch(authControllerProvider);
    final notifications =
        ref.watch(staffNotificationsProvider).valueOrNull ?? const [];
    final unreadCount = notifications.where((n) => !n.isRead).length;

    return Scaffold(
      backgroundColor: c.ivory50,
      body: SafeArea(
        child: Column(
          children: [
            if (widget.isOffline)
              OfflineBanner(
                onRetry: () => ref.invalidate(requestsQueueProvider),
              ),
            Expanded(
              child: switch (_tab) {
                MobileCompanionTab.approvals => _MobileApprovalsTab(
                    onOpenRequest: widget.onOpenRequest,
                  ),
                MobileCompanionTab.calendar => MasterCalendarScreen(
                    onOpenBooking: widget.onOpenRequest,
                    isOffline: widget.isOffline,
                  ),
                MobileCompanionTab.today => _MobileTodayTab(
                    onOpenRequest: widget.onOpenRequest,
                    canVerifyPass: auth.hasAnyPermission(
                      const [
                        PermissionCode.bookingsView,
                        PermissionCode.venuesView,
                      ],
                    ),
                  ),
                MobileCompanionTab.alerts => _MobileAlertsTab(
                    onOpenRequest: widget.onOpenRequest,
                  ),
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            color: c.surface,
            border: Border(top: BorderSide(color: c.line)),
          ),
          child: Row(
            children: [
              for (final item in MobileCompanionTab.values)
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _tab = item),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            AppIcon(
                              item.icon,
                              size: 20,
                              color: _tab == item
                                  ? (c.isDark ? c.brass500 : c.navy900)
                                  : c.inkMuted,
                            ),
                            if (item == MobileCompanionTab.alerts &&
                                unreadCount > 0)
                              Positioned(
                                right: -6,
                                top: -4,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: c.brass500,
                                    borderRadius: context.radii.fullBorder,
                                  ),
                                  child: Text(
                                    '$unreadCount',
                                    style: context.text.overline.tabular
                                        .withColor(c.navy950),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        SizedBox(height: s.xxs),
                        Text(
                          item.label,
                          style: context.text.caption.withColor(
                            _tab == item
                                ? (c.isDark ? c.brass500 : c.navy900)
                                : c.inkMuted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        AnimatedContainer(
                          duration: context.motionPrefs.reduceMotion
                              ? Duration.zero
                              : context.motion.fast,
                          width: _tab == item ? 4 : 0,
                          height: 4,
                          decoration: BoxDecoration(
                            color: c.saffron400,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MobileApprovalsTab extends ConsumerWidget {
  const _MobileApprovalsTab({required this.onOpenRequest});
  final ValueChanged<String> onOpenRequest;

  Future<bool> _approveCard(
    BuildContext context,
    WidgetRef ref,
    StaffConsoleBooking booking,
  ) async {
    final amountStr = formatInrFromPaise(booking.totalPayablePaise);
    final ok = await ConfirmationSheet.show(
      context,
      title: 'Approve ${booking.referenceCode}?',
      consequenceText:
          'The renter will be asked to pay $amountStr within ${booking.paymentDeadlineHours} hours.',
      confirmLabel: 'Confirm approval',
    );
    if (!ok || !context.mounted) return false;
    final res = await ref.read(requestActionsProvider).decide(
          bookingId: booking.id,
          decision: ApprovalDecision.approve,
          expectedVersion: booking.version,
          paymentDeadlineHours: booking.paymentDeadlineHours,
        );
    if (!context.mounted) return false;
    return res.fold(
      ok: (outcome) {
        AppToast.show(
          context,
          message: 'Approved ${booking.referenceCode}.',
          tone: AppToastTone.success,
          actionLabel: outcome.undoToken == null ? null : 'Undo',
          duration: const Duration(seconds: 6),
          onAction: outcome.undoToken == null
              ? null
              : () async {
                  await ref.read(requestActionsProvider).undoDecision(
                        bookingId: booking.id,
                        undoToken: outcome.undoToken!,
                      );
                },
        );
        return true;
      },
      err: (err) {
        AppToast.show(
          context,
          message: err.message,
          tone: AppToastTone.danger,
        );
        return false;
      },
    );
  }

  Future<bool> _rejectCard(
    BuildContext context,
    WidgetRef ref,
    StaffConsoleBooking booking,
  ) async {
    final ctrl = TextEditingController();
    String? error;
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AppDialog(
          title: 'Reject ${booking.referenceCode}?',
          icon: AppIcons.alert,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'The slot will be released immediately and the organiser will receive your reason.',
                style: ctx.text.body,
              ),
              SizedBox(height: ctx.space.md),
              AppTextArea(
                controller: ctrl,
                label: 'Reason (min 10 characters)',
                errorText: error,
                minLines: 2,
                maxLines: 3,
              ),
            ],
          ),
          actions: [
            AppSecondaryButton(
              label: 'Go back',
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            AppDestructiveButton(
              label: 'Reject',
              filled: true,
              onPressed: () {
                if (ctrl.text.trim().length < 10) {
                  setDialogState(() => error = 'Enter at least 10 characters.');
                  return;
                }
                Navigator.of(ctx).pop(ctrl.text.trim());
              },
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (reason == null || !context.mounted) return false;
    final res = await ref.read(requestActionsProvider).decide(
          bookingId: booking.id,
          decision: ApprovalDecision.reject,
          expectedVersion: booking.version,
          reason: reason,
        );
    if (!context.mounted) return false;
    return res.fold(
      ok: (_) {
        AppToast.show(
          context,
          message: 'Rejected ${booking.referenceCode}.',
          tone: AppToastTone.warning,
        );
        return true;
      },
      err: (e) {
        AppToast.show(context, message: e.message, tone: AppToastTone.danger);
        return false;
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    if (!auth.hasPermission(PermissionCode.bookingsView)) {
      return const Center(
        child: ForbiddenStateView(
          message: 'Approvals require bookings permission.',
        ),
      );
    }
    final queueAsync = ref.watch(requestsQueueProvider);
    final s = context.space;
    final c = context.colors;

    return ListView(
      padding: EdgeInsets.all(s.md),
      children: [
        const PageHeader(
          title: 'Approvals',
          description:
              'Swipe right to approve, left to reject, or tap to review.',
        ),
        queueAsync.when(
          loading: () => const ApprovalCardSkeleton(),
          error: (err, _) => ErrorStateView(
            failure: err is AppFailure ? err : null,
            onRetry: () => ref.invalidate(requestsQueueProvider),
          ),
          data: (items) {
            final pending =
                items.where((b) => b.needsDecision).toList(growable: false);
            if (pending.isEmpty) {
              return const LinenCard(
                child: EmptyStateView(
                  title: 'You are all caught up',
                  message: 'No pending approvals waiting right now.',
                  icon: AppIcons.checkCircle,
                ),
              );
            }

            final canApprove =
                auth.hasPermission(PermissionCode.bookingsApprove);

            return Column(
              children: [
                for (final b in pending) ...[
                  Dismissible(
                    key: ValueKey('mobile-${b.id}'),
                    direction: canApprove
                        ? DismissDirection.horizontal
                        : DismissDirection.none,
                    confirmDismiss: (dir) => dir == DismissDirection.startToEnd
                        ? _approveCard(context, ref, b)
                        : _rejectCard(context, ref, b),
                    background: Container(
                      padding: EdgeInsets.symmetric(horizontal: s.lg),
                      decoration: BoxDecoration(
                        color: c.successSoft,
                        borderRadius: context.radii.mdBorder,
                      ),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Approve',
                        style:
                            context.text.body.semibold.withColor(c.successInk),
                      ),
                    ),
                    secondaryBackground: Container(
                      padding: EdgeInsets.symmetric(horizontal: s.lg),
                      decoration: BoxDecoration(
                        color: c.dangerSoft,
                        borderRadius: context.radii.mdBorder,
                      ),
                      alignment: Alignment.centerRight,
                      child: Text(
                        'Reject',
                        style:
                            context.text.body.semibold.withColor(c.dangerInk),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ApprovalCard(
                          summarySentence: b.plainEnglishSummary,
                          venueName: b.venueName,
                          venueIcon: b.venueIcon,
                          eventTitle: b.eventName,
                          organiserLabel: b.organiserSubtitle,
                          aiKeyword: b.effectiveAiKeyword,
                          aiSummary: b.effectiveAiSummary,
                          dateTimeLabel: formatDateTimeRangeIst(
                            b.startsAtUtc,
                            b.endsAtUtc,
                          ),
                          guestsLabel: formatGuests(b.attendees),
                          amountLabel: formatInrFromPaise(b.totalPayablePaise),
                          waitingLabel: formatRelativeTime(
                            b.createdAtUtc,
                            pastAsWaiting: true,
                          ),
                          needsPrincipal: b.needsPrincipal,
                          escalationReason:
                              '${b.approvalProgress.summaryText} · ${b.checks.where((chk) => chk.status == AutomaticCheckStatus.pass).length}/${b.checks.length} checks passed',
                          onTapCard: () => onOpenRequest(b.id),
                          onApprove: canApprove
                              ? () => _approveCard(context, ref, b)
                              : () => onOpenRequest(b.id),
                          onRequestChanges: () => onOpenRequest(b.id),
                          onReject: canApprove
                              ? () => _rejectCard(context, ref, b)
                              : () => onOpenRequest(b.id),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: s.md),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _MobileTodayTab extends ConsumerStatefulWidget {
  const _MobileTodayTab({
    required this.onOpenRequest,
    required this.canVerifyPass,
  });

  final ValueChanged<String> onOpenRequest;
  final bool canVerifyPass;

  @override
  ConsumerState<_MobileTodayTab> createState() => _MobileTodayTabState();
}

class _MobileTodayTabState extends ConsumerState<_MobileTodayTab> {
  final TextEditingController _passController = TextEditingController();
  PassVerificationOutcome? _verifyResult;
  bool _verifying = false;

  @override
  void dispose() {
    _passController.dispose();
    super.dispose();
  }

  Future<void> _verify(String token) async {
    setState(() => _verifying = true);
    final res = await ref.read(staffConsoleRepositoryProvider).verifyPass(
          token,
          staffMe: ref.read(authControllerProvider).staffMe,
        );
    if (!mounted) return;
    setState(() {
      _verifying = false;
      _verifyResult = res.getOrNull;
    });
    if (res.isErr) {
      AppToast.show(
        context,
        message: res.errorOrNull!.message,
        tone: AppToastTone.danger,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final dashboardAsync = ref.watch(staffDashboardProvider);

    return ListView(
      padding: EdgeInsets.all(s.md),
      children: [
        const PageHeader(
          title: 'Today on campus',
          description:
              'Confirmed events by venue and gate QR entry-pass verification.',
        ),
        if (widget.canVerifyPass) ...[
          LinenCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    AppIcon(AppIcons.qrCode, size: 20, color: c.brass500),
                    SizedBox(width: s.xs),
                    Expanded(
                      child: Text('Verify entry pass', style: t.h3),
                    ),
                  ],
                ),
                SizedBox(height: s.xs),
                Text(
                  'Scan or enter a renter booking pass code (e.g. VH-2026-0413).',
                  style: t.caption,
                ),
                SizedBox(height: s.sm),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _passController,
                        hintText: 'SJB:VH-2026-0413:bk-002',
                        onSubmitted: _verify,
                      ),
                    ),
                    SizedBox(width: s.sm),
                    AppPrimaryButton(
                      label: 'Verify',
                      isLoading: _verifying,
                      onPressed: () => _verify(_passController.text),
                    ),
                  ],
                ),
                SizedBox(height: s.xs),
                Wrap(
                  spacing: s.xs,
                  children: [
                    AppChoiceChip(
                      label: 'Demo valid pass',
                      selected: false,
                      onSelected: () {
                        _passController.text = 'SJB:VH-2026-0413:bk-002';
                        _verify(_passController.text);
                      },
                    ),
                  ],
                ),
                if (_verifyResult != null) ...[
                  SizedBox(height: s.md),
                  Container(
                    padding: EdgeInsets.all(s.md),
                    decoration: BoxDecoration(
                      color:
                          _verifyResult!.valid ? c.successSoft : c.dangerSoft,
                      borderRadius: context.radii.smBorder,
                      border: Border.all(
                        color:
                            _verifyResult!.valid ? c.successInk : c.dangerInk,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            AppIcon(
                              _verifyResult!.valid
                                  ? AppIcons.checkCircle
                                  : AppIcons.alert,
                              size: 18,
                              color: _verifyResult!.valid
                                  ? c.successInk
                                  : c.dangerInk,
                            ),
                            SizedBox(width: s.xs),
                            Expanded(
                              child: Text(
                                _verifyResult!.valid
                                    ? 'Valid pass · ${_verifyResult!.referenceCode}'
                                    : 'Pass invalid',
                                style: t.body.semibold.withColor(
                                  _verifyResult!.valid
                                      ? c.successInk
                                      : c.dangerInk,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: s.xs),
                        Text(_verifyResult!.message, style: t.caption),
                        if (_verifyResult!.valid &&
                            _verifyResult!.renterName != null) ...[
                          SizedBox(height: s.xxs),
                          Text(
                            '${_verifyResult!.renterName} · ${formatGuests(_verifyResult!.attendees ?? 0)} · '
                            '${formatDateTimeRangeIst(_verifyResult!.startsAtUtc!, _verifyResult!.endsAtUtc!)}',
                            style: t.caption.tabular,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: s.lg),
        ],
        dashboardAsync.when(
          loading: () => const ApprovalCardSkeleton(),
          error: (err, _) => ErrorStateView(
            failure: err is AppFailure ? err : null,
            onRetry: () => ref.invalidate(staffDashboardProvider),
          ),
          data: (data) {
            final events = data.todaySchedule.isNotEmpty
                ? data.todaySchedule
                : data.upcoming7Days;
            if (events.isEmpty) {
              return const LinenCard(
                child: EmptyStateView(
                  title: 'No events scheduled today',
                  message: 'Campus halls have no booked events today.',
                ),
              );
            }
            return Column(
              children: [
                for (final ev in events) ...[
                  Container(
                    padding: EdgeInsets.all(s.md),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: context.radii.mdBorder,
                      border: Border.all(color: c.line),
                    ),
                    child: InkWell(
                      onTap: () {
                        if (ev.bookingId != null) {
                          widget.onOpenRequest(ev.bookingId!);
                        } else {
                          AppDialog.show<void>(
                            context,
                            icon: AppIcons.calendarCheck,
                            title: ev.title,
                            body: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(ev.venueName, style: t.body.semibold),
                                SizedBox(height: s.xs),
                                Text(
                                  formatDateTimeRangeIst(
                                    ev.startsAtUtc,
                                    ev.endsAtUtc,
                                  ),
                                  style: t.body.tabular,
                                ),
                                if (ev.notes != null &&
                                    ev.notes!.isNotEmpty) ...[
                                  SizedBox(height: s.sm),
                                  Text(ev.notes!, style: t.caption),
                                ],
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
                      },
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: context.radii.smBorder,
                            child: SizedBox(
                              width: 52,
                              height: 52,
                              child: Image.asset(
                                staffVenueCardAsset(
                                  ev.venueId,
                                  venueName: ev.venueName,
                                ),
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => ColoredBox(
                                  color: c.ivory100,
                                  child: AppIcon(
                                    AppIcons.venueAdmin,
                                    color: c.brassInk,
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
                                Wrap(
                                  spacing: s.xs,
                                  runSpacing: s.xxs,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      ev.venueName,
                                      style: t.caption.semibold,
                                    ),
                                    StatusPill(
                                      label: ev.colorKey.label,
                                      tone: ev.colorKey ==
                                              CalendarColorKey.confirmed
                                          ? StatusTone.success
                                          : StatusTone.brass,
                                    ),
                                  ],
                                ),
                                SizedBox(height: s.xxs),
                                Text(ev.title, style: t.h3),
                                if (ev.renterName != null)
                                  Text(ev.renterName!, style: t.body),
                                SizedBox(height: s.xs),
                                Text(
                                  formatDateTimeRangeIst(
                                    ev.startsAtUtc,
                                    ev.endsAtUtc,
                                  ),
                                  style: t.caption.tabular,
                                ),
                                if (ev.reference != null) ...[
                                  SizedBox(height: s.xs),
                                  InkWell(
                                    onTap: () => copyWithFeedback(
                                      context,
                                      ev.reference!,
                                      label: 'Reference copied',
                                    ),
                                    borderRadius: context.radii.smBorder,
                                    child: Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: s.sm,
                                        vertical: s.xxs,
                                      ),
                                      decoration: BoxDecoration(
                                        color: c.ivory100,
                                        borderRadius: context.radii.smBorder,
                                        border: Border.all(color: c.line),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          AppIcon(
                                            AppIcons.copy,
                                            size: 13,
                                            color: c.inkMuted,
                                          ),
                                          SizedBox(width: s.xxs),
                                          Flexible(
                                            child: Text(
                                              ev.reference!,
                                              style: t.caption.tabular.semibold,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: s.sm),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _MobileAlertsTab extends ConsumerStatefulWidget {
  const _MobileAlertsTab({required this.onOpenRequest});
  final ValueChanged<String> onOpenRequest;

  @override
  ConsumerState<_MobileAlertsTab> createState() => _MobileAlertsTabState();
}

class _MobileAlertsTabState extends ConsumerState<_MobileAlertsTab> {
  bool _pushRegistered = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final alertsAsync = ref.watch(staffNotificationsProvider);

    return ListView(
      padding: EdgeInsets.all(s.md),
      children: [
        PageHeader(
          title: 'Alerts',
          description: 'New requests, SLA reminders, and captured payments.',
          primaryAction: AppTextButton(
            label: 'Mark all read',
            onPressed: () =>
                ref.read(staffNotificationsProvider.notifier).markAllRead(),
          ),
        ),
        LinenCard(
          padding: EdgeInsets.all(s.md),
          child: ToggleWithDescription(
            title: 'Push notifications on this device',
            description: _pushRegistered
                ? 'Registered via FCM / local fallback.'
                : 'Receive alerts when Principal review is needed.',
            value: _pushRegistered,
            onChanged: (v) async {
              if (v) {
                await ref
                    .read(staffConsoleRepositoryProvider)
                    .registerPushDevice('local_staff_device_token');
              }
              if (mounted) setState(() => _pushRegistered = v);
            },
          ),
        ),
        SizedBox(height: s.md),
        alertsAsync.when(
          loading: () => const ApprovalCardSkeleton(),
          error: (err, _) => ErrorStateView(
            failure: err is AppFailure ? err : null,
            onRetry: () => ref.invalidate(staffNotificationsProvider),
          ),
          data: (items) {
            if (items.isEmpty) {
              return const LinenCard(
                child: EmptyStateView(
                  title: 'No alerts yet',
                  message: 'New requests and payment alerts appear here.',
                ),
              );
            }
            return Column(
              children: [
                for (final n in items) ...[
                  LinenCard(
                    padding: EdgeInsets.all(s.md),
                    child: InkWell(
                      onTap: () async {
                        await ref
                            .read(staffNotificationsProvider.notifier)
                            .markRead(n.id);
                        if (n.bookingId != null) {
                          widget.onOpenRequest(n.bookingId!);
                        }
                      },
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(top: 6),
                            decoration: BoxDecoration(
                              color: n.isRead ? c.line : c.brass500,
                              shape: BoxShape.circle,
                            ),
                          ),
                          SizedBox(width: s.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  n.title,
                                  style: n.isRead ? t.body : t.body.semibold,
                                ),
                                SizedBox(height: s.xxs),
                                Text(n.body, style: t.caption),
                                SizedBox(height: s.xxs),
                                Text(
                                  formatRelativeTime(n.createdAtUtc),
                                  style: t.overline,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: s.sm),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Calm message shown on compact mobile screens when attempting to open heavy desktop-only config (`13_APP_B` §7).
class MobileDesktopOnlyView extends StatelessWidget {
  const MobileDesktopOnlyView({
    required this.title,
    this.onBack,
    super.key,
  });

  final String title;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: EmptyStateView(
        icon: AppIcons.desktop,
        title: title,
        message: 'Open on a computer to edit settings.',
        actionLabel: onBack == null ? null : 'Return to Approvals',
        onAction: onBack,
      ),
    );
  }
}
