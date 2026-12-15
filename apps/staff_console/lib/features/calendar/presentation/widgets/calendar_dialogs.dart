import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/calendar/presentation/calendar_controller.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';

enum CalendarCreateOption {
  internalBooking('Internal booking (no charge)'),
  maintenance('Maintenance block'),
  institute('Institute event block'),
  exam('Examination hold'),
  holiday('Campus holiday blackout');

  const CalendarCreateOption(this.label);
  final String label;
}

class CreateCalendarBlockDialog extends ConsumerStatefulWidget {
  const CreateCalendarBlockDialog({
    required this.venues,
    required this.initialVenueId,
    required this.initialDateIst,
    required this.initialStartHour,
    required this.initialEndHour,
    super.key,
  });

  final List<VenueSummaryDto> venues;
  final String initialVenueId;
  final DateTime initialDateIst;
  final double initialStartHour;
  final double initialEndHour;

  static Future<bool?> show(
    BuildContext context, {
    required List<VenueSummaryDto> venues,
    required String initialVenueId,
    required DateTime initialDateIst,
    required double initialStartHour,
    required double initialEndHour,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (_) => CreateCalendarBlockDialog(
        venues: venues,
        initialVenueId: initialVenueId,
        initialDateIst: initialDateIst,
        initialStartHour: initialStartHour,
        initialEndHour: initialEndHour,
      ),
    );
  }

  @override
  ConsumerState<CreateCalendarBlockDialog> createState() =>
      _CreateCalendarBlockDialogState();
}

class _CreateCalendarBlockDialogState
    extends ConsumerState<CreateCalendarBlockDialog> {
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();
  final TextEditingController _attendeesCtrl =
      TextEditingController(text: '40');

  late String _venueId;
  late DateTime _dateIst;
  late double _startHour;
  late double _endHour;
  CalendarCreateOption _kind = CalendarCreateOption.internalBooking;
  int _recurringWeeks = 1;
  bool _allowConflicts = false;
  bool _submitting = false;
  String? _titleError;
  List<CalendarConflictInfo> _conflicts = const [];

  @override
  void initState() {
    super.initState();
    _venueId = widget.initialVenueId;
    _dateIst = widget.initialDateIst;
    _startHour = widget.initialStartHour;
    _endHour = widget.initialEndHour;
    _refreshConflicts();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    _attendeesCtrl.dispose();
    super.dispose();
  }

  DateTime _utcForHour(double hour) {
    final totalMins = (hour * 60).round();
    final istWall = DateTime.utc(
      _dateIst.year,
      _dateIst.month,
      _dateIst.day,
      totalMins ~/ 60,
      totalMins % 60,
    );
    return istWall.subtract(const Duration(hours: 5, minutes: 30));
  }

  Future<void> _refreshConflicts() async {
    final res = await ref.read(staffConsoleRepositoryProvider).previewConflicts(
          venueId: _venueId,
          startsAtUtc: _utcForHour(_startHour),
          endsAtUtc: _utcForHour(_endHour),
          recurringWeeks: _kind == CalendarCreateOption.internalBooking
              ? 1
              : _recurringWeeks,
        );
    if (!mounted) return;
    setState(() {
      _conflicts = res.getOrNull ?? const [];
    });
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    if (title.length < 2) {
      setState(() => _titleError = 'Enter a short title for this slot.');
      return;
    }

    final auth = ref.read(authControllerProvider);
    final repo = ref.read(staffConsoleRepositoryProvider);
    final startsUtc = _utcForHour(_startHour);
    final endsUtc = _utcForHour(_endHour);

    setState(() => _submitting = true);
    if (_kind == CalendarCreateOption.internalBooking) {
      final attendees = int.tryParse(_attendeesCtrl.text.trim()) ?? 40;
      final res = await repo.createInternalBooking(
        venueId: _venueId,
        startsAtUtc: startsUtc,
        endsAtUtc: endsUtc,
        title: title,
        attendees: attendees,
        notes: _notesCtrl.text.trim(),
        staffMe: auth.staffMe,
      );
      if (!mounted) return;
      setState(() => _submitting = false);
      res.fold(
        ok: (_) {
          ref.invalidate(staffCalendarProvider);
          Navigator.of(context).pop(true);
        },
        err: (e) => AppToast.show(
          context,
          message: e.message,
          tone: AppToastTone.danger,
        ),
      );
      return;
    }

    final reason = switch (_kind) {
      CalendarCreateOption.maintenance => BlockReason.maintenance,
      CalendarCreateOption.institute => BlockReason.institute,
      CalendarCreateOption.exam => BlockReason.exam,
      CalendarCreateOption.holiday => BlockReason.holiday,
      CalendarCreateOption.internalBooking => BlockReason.institute,
    };

    final res = await repo.createBlocks(
      venueId: _venueId,
      startsAtUtc: startsUtc,
      endsAtUtc: endsUtc,
      reason: reason,
      title: title,
      notes: _notesCtrl.text.trim(),
      recurringWeeks: _recurringWeeks,
      allowConflicts: _allowConflicts,
      staffMe: auth.staffMe,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    res.fold(
      ok: (_) {
        ref.invalidate(staffCalendarProvider);
        Navigator.of(context).pop(true);
      },
      err: (e) => AppToast.show(
        context,
        message: e.message,
        tone: AppToastTone.danger,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return AppDialog(
      title: 'Create internal booking or block',
      icon: AppIcons.calendarAdd,
      body: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 460),
        child: SingleChildScrollView(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDropdown<CalendarCreateOption>(
              label: 'Entry type',
              items: CalendarCreateOption.values,
              value: _kind,
              itemLabel: (o) => o.label,
              onChanged: (v) {
                if (v != null) {
                  setState(() => _kind = v);
                  _refreshConflicts();
                }
              },
            ),
            SizedBox(height: s.sm),
            AppDropdown<String>(
              label: 'Venue',
              items: [for (final v in widget.venues) v.id],
              value: _venueId,
              itemLabel: (id) => widget.venues
                  .firstWhere(
                    (v) => v.id == id,
                    orElse: () => widget.venues.first,
                  )
                  .name,
              onChanged: (v) {
                if (v != null) {
                  setState(() => _venueId = v);
                  _refreshConflicts();
                }
              },
            ),
            SizedBox(height: s.sm),
            Text(
              'Window: ${formatDateTimeRangeIst(_utcForHour(_startHour), _utcForHour(_endHour))}',
              style: t.body.semibold.tabular,
            ),
            SizedBox(height: s.sm),
            AppTextField(
              controller: _titleCtrl,
              label: 'Title',
              hintText: _kind == CalendarCreateOption.internalBooking
                  ? 'e.g. CSE Department Guest Lecture'
                  : 'e.g. Projector maintenance',
              requiredField: true,
              errorText: _titleError,
              onChanged: (_) {
                if (_titleError != null) setState(() => _titleError = null);
              },
            ),
            if (_kind == CalendarCreateOption.internalBooking) ...[
              SizedBox(height: s.sm),
              AppTextField(
                controller: _attendeesCtrl,
                label: 'Expected attendees',
                keyboardType: TextInputType.number,
              ),
            ] else ...[
              SizedBox(height: s.sm),
              AppDropdown<int>(
                label: 'Repeat weekly',
                items: const [1, 2, 4, 8, 12],
                value: _recurringWeeks,
                itemLabel: (w) => w == 1 ? 'One-time block' : 'Every week × $w',
                onChanged: (w) {
                  if (w != null) {
                    setState(() => _recurringWeeks = w);
                    _refreshConflicts();
                  }
                },
              ),
            ],
            SizedBox(height: s.sm),
            AppTextArea(
              controller: _notesCtrl,
              label: 'Reason / internal notes',
              minLines: 2,
              maxLines: 3,
            ),
            if (_conflicts.isNotEmpty) ...[
              SizedBox(height: s.md),
              AnimatedContainer(
                duration: context.motion.base,
                padding: EdgeInsets.all(s.sm),
                decoration: BoxDecoration(
                  color: c.dangerSoft,
                  borderRadius: r.smBorder,
                  border: Border.all(color: c.danger, width: 1.5),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AppIcon(AppIcons.alert, size: 16, color: c.danger),
                        SizedBox(width: s.xs),
                        Expanded(
                          child: Text(
                            'Conflict with ${_conflicts.length} existing booking(s)',
                            style: t.body.semibold.withColor(c.danger),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: s.xs),
                    for (final conf in _conflicts)
                      Text(
                        '• ${conf.referenceCode}: ${conf.renterName} (${formatDateTimeRangeIst(conf.startsAtUtc, conf.endsAtUtc)})',
                        style: t.caption.withColor(c.danger),
                      ),
                    if (_kind != CalendarCreateOption.internalBooking) ...[
                      SizedBox(height: s.xs),
                      ToggleWithDescription(
                        title: 'Place block anyway',
                        description:
                            'Marks overlap for staff review without auto-cancelling.',
                        value: _allowConflicts,
                        onChanged: (v) => setState(() => _allowConflicts = v),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
        ),
      ),
      actions: [
        AppSecondaryButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(false),
        ),
        AppPrimaryButton(
          label: _kind == CalendarCreateOption.internalBooking
              ? 'Create booking'
              : 'Save block',
          isLoading: _submitting,
          onPressed: _submit,
        ),
      ],
    );
  }
}

/// Principal-only Institute Priority Reservation dialog with affected-bookings impact preview
/// and 30-second Undo support (`13_APP_B` §6).
class PriorityReservationDialog extends ConsumerStatefulWidget {
  const PriorityReservationDialog({
    required this.venues,
    required this.initialDateIst,
    super.key,
  });

  final List<VenueSummaryDto> venues;
  final DateTime initialDateIst;

  static Future<PriorityReservationOutcome?> show(
    BuildContext context, {
    required List<VenueSummaryDto> venues,
    required DateTime initialDateIst,
  }) {
    return showDialog<PriorityReservationOutcome>(
      context: context,
      builder: (_) => PriorityReservationDialog(
        venues: venues,
        initialDateIst: initialDateIst,
      ),
    );
  }

  @override
  ConsumerState<PriorityReservationDialog> createState() =>
      _PriorityReservationDialogState();
}

class _PriorityReservationDialogState
    extends ConsumerState<PriorityReservationDialog> {
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();
  late String _venueId;
  late DateTime _dateIst;
  double _startHour = 9;
  double _endHour = 17;
  bool _submitting = false;
  String? _titleError;
  List<CalendarConflictInfo> _affected = const [];

  @override
  void initState() {
    super.initState();
    _venueId = widget.venues.first.id;
    _dateIst = widget.initialDateIst;
    _loadImpact();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  DateTime _utcForHour(double hour) {
    final totalMins = (hour * 60).round();
    return DateTime.utc(
      _dateIst.year,
      _dateIst.month,
      _dateIst.day,
      totalMins ~/ 60,
      totalMins % 60,
    ).subtract(const Duration(hours: 5, minutes: 30));
  }

  Future<void> _loadImpact() async {
    final res = await ref.read(staffConsoleRepositoryProvider).previewConflicts(
          venueId: _venueId,
          startsAtUtc: _utcForHour(_startHour),
          endsAtUtc: _utcForHour(_endHour),
        );
    if (!mounted) return;
    setState(() => _affected = res.getOrNull ?? const []);
  }

  Future<void> _confirmAndCreate() async {
    final title = _titleCtrl.text.trim();
    if (title.length < 3) {
      setState(() => _titleError = 'Enter an official institute event title.');
      return;
    }

    final consequence = _affected.isEmpty
        ? 'The venue will be reserved for institute priority with no displaced bookings.'
        : '${_affected.length} existing booking(s) overlap this window. Affected renters will be notified automatically with rebooking or full-refund options.';

    final confirmed = await ConfirmationSheet.show(
      context,
      title: 'Confirm priority reservation?',
      consequenceText: consequence,
      confirmLabel: 'Reserve for institute',
      destructive: _affected.isNotEmpty,
    );
    if (!confirmed || !mounted) return;

    setState(() => _submitting = true);
    final res = await ref
        .read(staffConsoleRepositoryProvider)
        .createPriorityReservation(
          venueId: _venueId,
          startsAtUtc: _utcForHour(_startHour),
          endsAtUtc: _utcForHour(_endHour),
          title: title,
          notes: _notesCtrl.text.trim(),
          staffMe: ref.read(authControllerProvider).staffMe,
        );
    if (!mounted) return;
    setState(() => _submitting = false);

    res.fold(
      ok: (outcome) {
        ref.invalidate(staffCalendarProvider);
        Navigator.of(context).pop(outcome);
      },
      err: (err) => AppToast.show(
        context,
        message: err.message,
        tone: AppToastTone.danger,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return AppDialog(
      title: 'Institute priority reservation',
      icon: AppIcons.shieldCheck,
      body: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 460),
        child: SingleChildScrollView(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDropdown<String>(
              label: 'Venue',
              items: [for (final v in widget.venues) v.id],
              value: _venueId,
              itemLabel: (id) => widget.venues
                  .firstWhere((v) => v.id == id, orElse: () => widget.venues.first)
                  .name,
              onChanged: (v) {
                if (v != null) {
                  setState(() => _venueId = v);
                  _loadImpact();
                }
              },
            ),
            SizedBox(height: s.sm),
            AppDateField(
              label: 'Date (IST)',
              value: _dateIst,
              onChanged: (d) {
                setState(() => _dateIst = DateTime.utc(d.year, d.month, d.day));
                _loadImpact();
              },
            ),
            SizedBox(height: s.sm),
            Row(
              children: [
                Expanded(
                  child: AppDropdown<double>(
                    label: 'Start time',
                    items: const [8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18],
                    value: _startHour,
                    itemLabel: (h) => '${h.toInt().toString().padLeft(2, '0')}:00',
                    onChanged: (v) {
                      if (v != null) {
                        setState(() {
                          _startHour = v;
                          if (_endHour <= _startHour) _endHour = _startHour + 2;
                        });
                        _loadImpact();
                      }
                    },
                  ),
                ),
                SizedBox(width: s.sm),
                Expanded(
                  child: AppDropdown<double>(
                    label: 'End time',
                    items: const [10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20],
                    value: _endHour,
                    itemLabel: (h) =>
                        '${h.toInt().toString().padLeft(2, '0')}:00 IST',
                    onChanged: (v) {
                      if (v != null && v > _startHour) {
                        setState(() => _endHour = v);
                        _loadImpact();
                      }
                    },
                  ),
                ),
              ],
            ),
            SizedBox(height: s.sm),
            AppTextField(
              controller: _titleCtrl,
              label: 'Priority event title',
              hintText: 'e.g. Annual Convocation Rehearsal',
              requiredField: true,
              errorText: _titleError,
            ),
            SizedBox(height: s.sm),
            AppTextArea(
              controller: _notesCtrl,
              label: 'Message to any affected organisers',
              minLines: 2,
              maxLines: 3,
            ),
            SizedBox(height: s.md),
            Container(
              padding: EdgeInsets.all(s.sm),
              decoration: BoxDecoration(
                color: _affected.isEmpty ? c.successSoft : c.warningSoft,
                borderRadius: r.smBorder,
                border: Border.all(
                  color: _affected.isEmpty ? c.success : c.warning,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _affected.isEmpty
                        ? 'Impact preview: No overlapping bookings.'
                        : 'Impact preview: ${_affected.length} booking(s) affected',
                    style: t.body.semibold,
                  ),
                  if (_affected.isNotEmpty) ...[
                    SizedBox(height: s.xs),
                    for (final item in _affected)
                      Text(
                        '• ${item.referenceCode} (${item.renterName}) — options: ${item.options.join(' / ')}',
                        style: t.caption,
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
        ),
      ),
      actions: [
        AppSecondaryButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppPrimaryButton(
          label: 'Continue',
          isLoading: _submitting,
          onPressed: _confirmAndCreate,
        ),
      ],
    );
  }
}

class CalendarExportDialog extends ConsumerWidget {
  const CalendarExportDialog({required this.icsContent, super.key});
  final String icsContent;

  static Future<void> show(BuildContext context, String icsContent) {
    return showDialog<void>(
      context: context,
      builder: (_) => CalendarExportDialog(icsContent: icsContent),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = context.space;

    return AppDialog(
      title: 'Export calendar (.ics)',
      icon: AppIcons.download,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Save to device Files or copy this RFC 5545 iCalendar feed into Outlook, Google Calendar, or Apple Calendar.',
            style: context.text.body,
          ),
          SizedBox(height: s.md),
          Container(
            height: 200,
            padding: EdgeInsets.all(s.sm),
            decoration: BoxDecoration(
              color: c.ivory100,
              borderRadius: context.radii.smBorder,
              border: Border.all(color: c.line),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                icsContent,
                style: context.text.caption.tabular,
              ),
            ),
          ),
        ],
      ),
      actions: [
        AppSecondaryButton(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppSecondaryButton(
          label: 'Copy ICS',
          leadingIcon: AppIcons.copy,
          onPressed: () {
            Clipboard.setData(ClipboardData(text: icsContent));
            Navigator.of(context).pop();
            AppToast.show(
              context,
              message: 'ICS calendar feed copied to clipboard.',
              tone: AppToastTone.success,
            );
          },
        ),
        AppPrimaryButton(
          label: 'Save .ics file',
          leadingIcon: AppIcons.download,
          onPressed: () async {
            final saver = ref.read(deviceFileSaverProvider);
            Navigator.of(context).pop();
            await saveBytesWithFilesToast(
              context,
              saver,
              bytes: Uint8List.fromList(icsContent.codeUnits),
              fileName: 'sjb_campus_calendar.ics',
              mimeType: 'text/calendar',
              successLabel: 'Campus calendar (.ics)',
            );
          },
        ),
      ],
    );
  }
}

class CalendarPrintViewDialog extends StatelessWidget {
  const CalendarPrintViewDialog({
    required this.events,
    required this.windowLabel,
    super.key,
  });

  final List<StaffCalendarEvent> events;
  final String windowLabel;

  static Future<void> show(
    BuildContext context, {
    required List<StaffCalendarEvent> events,
    required String windowLabel,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => CalendarPrintViewDialog(
        events: events,
        windowLabel: windowLabel,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: context.radii.lgBorder,
        side: BorderSide(color: c.line),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 620),
        child: Padding(
          padding: EdgeInsets.all(s.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const BrandMark(size: 32),
                  SizedBox(width: s.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SJB Institute of Technology · Venue Schedule',
                          style: t.h2,
                        ),
                        Text(windowLabel, style: t.caption),
                      ],
                    ),
                  ),
                  AppIconButton(
                    icon: AppIcons.close,
                    tooltip: 'Close print preview',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              SizedBox(height: s.md),
              Divider(color: c.line, height: 1),
              SizedBox(height: s.md),
              Expanded(
                child: events.isEmpty
                    ? const EmptyStateView(
                        title: 'No events in this period',
                        message: 'Select a different day or week to print.',
                      )
                    : ListView.separated(
                        itemCount: events.length,
                        separatorBuilder: (_, __) =>
                            Divider(color: c.line, height: s.md),
                        itemBuilder: (context, index) {
                          final ev = events[index];
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 150,
                                child: Text(
                                  formatDateTimeRangeIst(
                                    ev.startsAtUtc,
                                    ev.endsAtUtc,
                                  ),
                                  style: t.caption.tabular.semibold,
                                ),
                              ),
                              SizedBox(width: s.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(ev.venueName, style: t.caption.semibold),
                                    Text(ev.title, style: t.body.semibold),
                                    if (ev.renterName != null)
                                      Text(ev.renterName!, style: t.caption),
                                  ],
                                ),
                              ),
                              StatusPill(
                                label: ev.colorKey.label,
                                tone: ev.colorKey == CalendarColorKey.confirmed
                                    ? StatusTone.success
                                    : StatusTone.brass,
                              ),
                            ],
                          );
                        },
                      ),
              ),
              SizedBox(height: s.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AppSecondaryButton(
                    label: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  SizedBox(width: s.sm),
                  AppPrimaryButton(
                    label: 'Print schedule',
                    leadingIcon: AppIcons.printer,
                    onPressed: () {
                      Navigator.of(context).pop();
                      AppToast.show(
                        context,
                        message:
                            'Print layout prepared. Use browser Print (⌘P) to save PDF.',
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Modal dialog rendering structured AI calendar summaries (`AiStructuredResponseView`)
/// for campus-wide, venue-month, or venue-day scopes.
class CalendarAiSummaryDialog extends StatefulWidget {
  const CalendarAiSummaryDialog({
    required this.title,
    required this.subtitle,
    required this.loadSummary,
    this.onActionSelected,
    super.key,
  });

  final String title;
  final String subtitle;
  final Future<Result<StaffAiSummarizeResponseDto, AppFailure>> Function()
      loadSummary;
  final void Function(AiBlockItem action)? onActionSelected;

  static Future<void> show(
    BuildContext context, {
    required String title,
    required String subtitle,
    required Future<Result<StaffAiSummarizeResponseDto, AppFailure>> Function()
        loadSummary,
    void Function(AiBlockItem action)? onActionSelected,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => CalendarAiSummaryDialog(
        title: title,
        subtitle: subtitle,
        loadSummary: loadSummary,
        onActionSelected: onActionSelected,
      ),
    );
  }

  @override
  State<CalendarAiSummaryDialog> createState() =>
      _CalendarAiSummaryDialogState();
}

class _CalendarAiSummaryDialogState extends State<CalendarAiSummaryDialog> {
  late Future<Result<StaffAiSummarizeResponseDto, AppFailure>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.loadSummary();
  }

  void _retry() {
    setState(() {
      _future = widget.loadSummary();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Dialog(
      backgroundColor: c.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: r.lgBorder,
        side: BorderSide(
          color: c.isDark ? c.lineOnDark : c.saffron300.withValues(alpha: 0.55),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 660, maxHeight: 620),
        child: Padding(
          padding: EdgeInsets.all(s.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: c.brass100,
                      borderRadius: r.smBorder,
                    ),
                    child: Center(
                      child: AppIcon(AppIcons.lotus, size: 20, color: c.brassInk),
                    ),
                  ),
                  SizedBox(width: s.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title, style: t.h2),
                        SizedBox(height: s.xxs),
                        Text(
                          widget.subtitle,
                          style: t.caption.withColor(c.inkMuted),
                        ),
                      ],
                    ),
                  ),
                  AppIconButton(
                    icon: AppIcons.close,
                    tooltip: 'Close AI summary',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              SizedBox(height: s.md),
              Divider(color: c.line, height: 1),
              SizedBox(height: s.md),
              Expanded(
                child: FutureBuilder<Result<StaffAiSummarizeResponseDto, AppFailure>>(
                  future: _future,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Analyzing campus schedule & open availability...',
                            style: t.body.withColor(c.inkMuted),
                          ),
                          SizedBox(height: s.md),
                          const Expanded(child: ApprovalCardSkeleton()),
                        ],
                      );
                    }
                    final result = snapshot.data;
                    if (result == null) {
                      return ErrorStateView(onRetry: _retry);
                    }
                    return result.fold(
                      err: (failure) => ErrorStateView(
                        failure: failure,
                        onRetry: _retry,
                      ),
                      ok: (summary) {
                        final sections = summary.blocks
                            .map(AiBlockSection.fromJson)
                            .toList(growable: false);
                        return SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Wrap(
                                spacing: s.xs,
                                runSpacing: s.xs,
                                children: [
                                  StatusPill(
                                    label: 'Period: ${summary.periodLabel}',
                                    tone: StatusTone.info,
                                  ),
                                  StatusPill(
                                    label: 'Source: ${summary.source}',
                                    tone: StatusTone.brass,
                                  ),
                                ],
                              ),
                              SizedBox(height: s.md),
                              AiStructuredResponseView(
                                blocks: sections,
                                fallbackMarkdown: summary.formattedAnswer,
                                onActionSelected: (action) {
                                  Navigator.of(context).pop();
                                  widget.onActionSelected?.call(action);
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              SizedBox(height: s.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AppSecondaryButton(
                    label: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
