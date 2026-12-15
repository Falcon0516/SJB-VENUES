import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:media_kit/media_kit.dart';
import 'package:staff_console/features/calendar/presentation/calendar_controller.dart';
import 'package:staff_console/features/calendar/presentation/widgets/calendar_dialogs.dart';
import 'package:staff_console/features/calendar/presentation/widgets/venue_first_calendar_view.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';

/// Master Calendar Screen (F-B4):
/// - Resource timeline (venues × hours) in Day, Week, and Month modes
/// - Real-time brass "now" line
/// - Drag across empty space on a venue row to snap a 30-min ghost block and create block/internal booking
/// - Principal-only Priority Reservation with impact preview + 30s Undo
/// - ICS export, Print view, and Compact venue-grouped day view
class MasterCalendarScreen extends ConsumerStatefulWidget {
  const MasterCalendarScreen({
    required this.onOpenBooking,
    this.isOffline = false,
    super.key,
  });

  final ValueChanged<String> onOpenBooking;
  final bool isOffline;

  @override
  ConsumerState<MasterCalendarScreen> createState() =>
      _MasterCalendarScreenState();
}

class _MasterCalendarScreenState extends ConsumerState<MasterCalendarScreen> {
  static const double _minHour = 6;
  static const double _maxHour = 22;
  static const double _hourWidth = 68;

  Timer? _nowLineTimer;
  DateTime _nowUtc = DateTime.now().toUtc();
  bool _showMiniMonth = false;
  StaffCalendarEvent? _selectedEvent;

  // Drag-to-create ghost state
  String? _dragVenueId;
  double? _dragAnchorHour;
  double? _dragCurrentHour;

  @override
  void initState() {
    super.initState();
    _nowLineTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() => _nowUtc = DateTime.now().toUtc());
    });
  }

  @override
  void dispose() {
    _nowLineTimer?.cancel();
    super.dispose();
  }

  double _snapHalfHour(double h) =>
      ((h * 2).round() / 2.0).clamp(_minHour, _maxHour);

  void _stepDate(int delta) {
    final q = ref.read(calendarQueryProvider);
    final d = q.focusedDateIst;
    switch (q.mode) {
      case CalendarViewMode.day:
        ref.read(calendarQueryProvider.notifier).state =
            q.copyWith(focusedDateIst: d.add(Duration(days: delta)));
      case CalendarViewMode.week:
        ref.read(calendarQueryProvider.notifier).state =
            q.copyWith(focusedDateIst: d.add(Duration(days: delta * 7)));
      case CalendarViewMode.month:
        if (q.selectedDayIst != null) {
          final nextDay = q.selectedDayIst!.add(Duration(days: delta));
          ref.read(calendarQueryProvider.notifier).state = q.copyWith(
            focusedDateIst: nextDay,
            selectedDayIst: nextDay,
          );
        } else {
          ref.read(calendarQueryProvider.notifier).state = q.copyWith(
            focusedDateIst: DateTime.utc(d.year, d.month + delta),
            clearSelectedDayIst: true,
          );
        }
    }
  }

  void _jumpToday() {
    final nowIst = toIstWallClock(DateTime.now().toUtc());
    final todayIst = DateTime.utc(nowIst.year, nowIst.month, nowIst.day);
    final q = ref.read(calendarQueryProvider);
    ref.read(calendarQueryProvider.notifier).state = q.copyWith(
      focusedDateIst: todayIst,
      selectedDayIst: q.selectedDayIst != null ? todayIst : null,
    );
  }

  String _monthParam(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

  Future<void> _openAiSummary({
    required String title,
    required String subtitle,
    required String scope,
    DateTime? date,
    String? month,
    String? venueId,
  }) async {
    await CalendarAiSummaryDialog.show(
      context,
      title: title,
      subtitle: subtitle,
      loadSummary: () => ref.read(staffAiRepositoryProvider).summarize(
            scope: scope,
            date: date,
            month: month,
            venueId: venueId,
          ),
      onActionSelected: (action) {
        final route = action.route ?? '';
        if (route.startsWith('/calendar?date=')) {
          final raw = route.substring('/calendar?date='.length);
          final parsed = DateTime.tryParse(raw);
          if (parsed != null) {
            final target = DateTime.utc(parsed.year, parsed.month, parsed.day);
            final q = ref.read(calendarQueryProvider);
            ref.read(calendarQueryProvider.notifier).state = q.copyWith(
              focusedDateIst: target,
              selectedDayIst: q.selectedVenueId != null ? target : null,
            );
          }
        }
      },
    );
  }

  Future<void> _openPriorityReservation(
    List<VenueSummaryDto> venues,
    DateTime focusedDateIst,
  ) async {
    final outcome = await PriorityReservationDialog.show(
      context,
      venues: venues,
      initialDateIst: focusedDateIst,
    );
    if (outcome == null || !mounted) return;
    AppToast.show(
      context,
      message: 'Institute priority reserved on ${outcome.event.venueName}.',
      tone: AppToastTone.success,
      actionLabel: 'Undo',
      duration: const Duration(seconds: 30),
      onAction: () async {
        await ref.read(staffConsoleRepositoryProvider).undoPriorityReservation(
              blockId: outcome.blockId,
              undoToken: outcome.undoToken,
              staffMe: ref.read(authControllerProvider).staffMe,
            );
        ref.invalidate(staffCalendarProvider);
      },
    );
  }

  Future<void> _deleteSelectedBlock(StaffCalendarEvent event) async {
    final confirmed = await ConfirmationSheet.show(
      context,
      title: 'Remove calendar block?',
      consequenceText:
          'This slot on ${event.venueName} will reopen immediately for bookings.',
      confirmLabel: 'Remove block',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final res = await ref.read(staffConsoleRepositoryProvider).deleteBlock(
          blockId: event.id,
          staffMe: ref.read(authControllerProvider).staffMe,
        );
    if (!mounted) return;
    res.fold(
      ok: (_) {
        setState(() => _selectedEvent = null);
        ref.invalidate(staffCalendarProvider);
        AppToast.show(
          context,
          message: 'Block removed.',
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

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    if (!auth.hasPermission(PermissionCode.bookingsView)) {
      return const Center(
        child: ForbiddenStateView(
          message: 'Viewing the master calendar requires bookings permission.',
        ),
      );
    }

    final query = ref.watch(calendarQueryProvider);
    final calendarAsync = ref.watch(staffCalendarProvider);
    final s = context.space;
    final c = context.colors;

    final canCreateBlock =
        auth.hasPermission(PermissionCode.bookingsInternalCreate);
    final canPriority = auth.hasPermission(PermissionCode.priorityReserve);

    return Column(
      children: [
        if (widget.isOffline)
          OfflineBanner(
            onRetry: () => ref.invalidate(staffCalendarProvider),
          ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.all(context.isCompact ? s.md : s.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Builder(
                  builder: (context) {
                    final actionButtons = <Widget>[
                      if (query.selectedVenueId == null ||
                          query.mode != CalendarViewMode.month)
                        AppSecondaryButton(
                          label: 'Summarize All Campus (AI)',
                          leadingIcon: AppIcons.lotus,
                          onPressed: () => _openAiSummary(
                            title: 'Campus Month Summary (AI)',
                            subtitle: DateFormat('MMMM yyyy').format(
                              DateTime(
                                query.focusedDateIst.year,
                                query.focusedDateIst.month,
                              ),
                            ),
                            scope: 'month',
                            month: _monthParam(query.focusedDateIst),
                          ),
                        ),
                      AppSecondaryButton(
                        label: 'Export ICS',
                        leadingIcon: AppIcons.download,
                        onPressed: () {
                          final events =
                              calendarAsync.valueOrNull?.events ?? const [];
                          CalendarExportDialog.show(
                            context,
                            buildCalendarIcs(events),
                          );
                        },
                      ),
                      AppSecondaryButton(
                        label: 'Print view',
                        leadingIcon: AppIcons.printer,
                        onPressed: () {
                          final events =
                              calendarAsync.valueOrNull?.events ?? const [];
                          CalendarPrintViewDialog.show(
                            context,
                            events: events,
                            windowLabel: formatDateIst(
                              query.focusedDateIst,
                              includeYear: true,
                            ),
                          );
                        },
                      ),
                      if (canPriority &&
                          calendarAsync.valueOrNull != null &&
                          calendarAsync.valueOrNull!.venues.isNotEmpty)
                        AppSecondaryButton(
                          label: 'Priority reservation',
                          leadingIcon: AppIcons.shieldCheck,
                          onPressed: () => _openPriorityReservation(
                            calendarAsync.valueOrNull!.venues,
                            query.focusedDateIst,
                          ),
                        ),
                      if (canCreateBlock &&
                          calendarAsync.valueOrNull != null &&
                          calendarAsync.valueOrNull!.venues.isNotEmpty)
                        AppPrimaryButton(
                          label: 'Create block',
                          leadingIcon: AppIcons.plus,
                          onPressed: () => CreateCalendarBlockDialog.show(
                            context,
                            venues: calendarAsync.valueOrNull!.venues,
                            initialVenueId:
                                calendarAsync.valueOrNull!.venues.first.id,
                            initialDateIst: query.focusedDateIst,
                            initialStartHour: 10,
                            initialEndHour: 12,
                          ),
                        ),
                    ];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        PageHeader(
                          title: 'Master calendar',
                          description:
                              'Drag across any open row to create an internal booking or block (IST).',
                          primaryAction: context.isExpanded
                              ? ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 660),
                                  child: Wrap(
                                    alignment: WrapAlignment.end,
                                    spacing: s.xs,
                                    runSpacing: s.xs,
                                    children: actionButtons,
                                  ),
                                )
                              : null,
                        ),
                        if (!context.isExpanded) ...[
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (var i = 0;
                                    i < actionButtons.length;
                                    i++) ...[
                                  if (i > 0) SizedBox(width: s.xs),
                                  actionButtons[i],
                                ],
                              ],
                            ),
                          ),
                          SizedBox(height: s.sm),
                        ],
                      ],
                    );
                  },
                ),

                // Toolbar: Day / Week / Month + Date nav + Mini month + Venue filter
                Wrap(
                  spacing: s.md,
                  runSpacing: s.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 260,
                      child: AppSegmentedControl<CalendarViewMode>(
                        segments: {
                          for (final m in CalendarViewMode.values) m: m.label,
                        },
                        selected: query.mode,
                        onChanged: (m) {
                          ref.read(calendarQueryProvider.notifier).state =
                              query.copyWith(mode: m);
                        },
                      ),
                    ),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: s.xxs,
                      runSpacing: s.xs,
                      children: [
                        AppIconButton(
                          icon: AppIcons.chevronLeft,
                          tooltip: 'Previous',
                          onPressed: () => _stepDate(-1),
                        ),
                        AppTextButton(
                          label: 'Today',
                          onPressed: _jumpToday,
                        ),
                        AppIconButton(
                          icon: AppIcons.chevronRight,
                          tooltip: 'Next',
                          onPressed: () => _stepDate(1),
                        ),
                        SizedBox(width: s.xs),
                        Text(
                          query.mode == CalendarViewMode.month &&
                                  query.selectedDayIst == null
                              ? DateFormat('MMMM yyyy').format(
                                  DateTime(
                                    query.focusedDateIst.year,
                                    query.focusedDateIst.month,
                                  ),
                                )
                              : formatDateIst(
                                  query.mode == CalendarViewMode.month &&
                                          query.selectedDayIst != null
                                      ? query.selectedDayIst!
                                      : query.focusedDateIst,
                                  includeYear: true,
                                ),
                          style: context.text.h3.tabular,
                        ),
                        SizedBox(width: s.xs),
                        AppIconButton(
                          icon: AppIcons.calendar,
                          tooltip: 'Toggle mini month',
                          onPressed: () =>
                              setState(() => _showMiniMonth = !_showMiniMonth),
                        ),
                      ],
                    ),
                  ],
                ),

                if (_showMiniMonth) ...[
                  SizedBox(height: s.sm),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 340),
                      child: MonthCalendar(
                        selectedDate: query.focusedDateIst,
                        onDateSelected: (d) {
                          ref.read(calendarQueryProvider.notifier).state =
                              query.copyWith(
                            focusedDateIst:
                                DateTime.utc(d.year, d.month, d.day),
                          );
                        },
                      ),
                    ),
                  ),
                ],

                SizedBox(height: s.sm),

                // Legend (Day / Week timeline views only; Month stages render dedicated legends)
                if (query.mode != CalendarViewMode.month) ...[
                  if (context.isCompact)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _CalendarLegendDot(
                            color: c.success,
                            label: 'Confirmed',
                          ),
                          SizedBox(width: s.md),
                          _CalendarLegendDot(
                            color: c.warning,
                            label: 'Pending hold',
                            hatched: true,
                          ),
                          SizedBox(width: s.md),
                          _CalendarLegendDot(
                            color: c.info,
                            label: 'Internal',
                          ),
                          SizedBox(width: s.md),
                          _CalendarLegendDot(
                            color: c.saffron600,
                            label: 'Priority',
                          ),
                          SizedBox(width: s.md),
                          _CalendarLegendDot(
                            color: c.inkMuted,
                            label: 'Block',
                            hatched: true,
                          ),
                        ],
                      ),
                    )
                  else
                    Wrap(
                      spacing: s.md,
                      runSpacing: s.xs,
                      children: [
                        _CalendarLegendDot(
                          color: c.success,
                          label: 'Confirmed',
                        ),
                        _CalendarLegendDot(
                          color: c.warning,
                          label: 'Pending hold (hatched)',
                          hatched: true,
                        ),
                        _CalendarLegendDot(
                          color: c.info,
                          label: 'Internal event',
                        ),
                        _CalendarLegendDot(
                          color: c.saffron600,
                          label: 'Institute priority',
                        ),
                        _CalendarLegendDot(
                          color: c.inkMuted,
                          label: 'Maintenance / blackout',
                          hatched: true,
                        ),
                      ],
                    ),
                  SizedBox(height: context.isCompact ? s.sm : s.md),
                ],

                // Main calendar content + optional inspector side panel
                Expanded(
                  child: calendarAsync.when(
                    loading: () => const ApprovalCardSkeleton(),
                    error: (err, _) {
                      final failure = err is AppFailure ? err : null;
                      if (failure is ForbiddenFailure) {
                        return ForbiddenStateView(message: failure.message);
                      }
                      return ErrorStateView(
                        failure: failure,
                        onRetry: () => ref.invalidate(staffCalendarProvider),
                      );
                    },
                    data: (bundle) {
                      if (bundle.venues.isEmpty) {
                        return const EmptyStateView(
                          title: 'No assigned venues',
                          message:
                              'Ask Administration to assign campus venues to your profile.',
                        );
                      }

                      final mainWidget = query.mode == CalendarViewMode.month
                          ? VenueFirstCalendarView(
                              bundle: bundle,
                              focusedDateIst: query.focusedDateIst,
                              selectedVenueId: query.selectedVenueId,
                              selectedDayIst: query.selectedDayIst,
                              canCreateBlock: canCreateBlock,
                              onSelectVenue: (venueId) {
                                setState(() => _selectedEvent = null);
                                ref.read(calendarQueryProvider.notifier).state =
                                    query.copyWith(
                                  selectedVenueId: venueId,
                                  clearSelectedDayIst: true,
                                );
                              },
                              onBackToVenues: () {
                                setState(() => _selectedEvent = null);
                                ref.read(calendarQueryProvider.notifier).state =
                                    query.copyWith(
                                  clearSelectedVenueId: true,
                                  clearSelectedDayIst: true,
                                );
                              },
                              onSelectDay: (dayIst) {
                                setState(() => _selectedEvent = null);
                                ref.read(calendarQueryProvider.notifier).state =
                                    query.copyWith(
                                  focusedDateIst: dayIst,
                                  selectedDayIst: dayIst,
                                );
                              },
                              onBackToMonth: () {
                                setState(() => _selectedEvent = null);
                                ref.read(calendarQueryProvider.notifier).state =
                                    query.copyWith(clearSelectedDayIst: true);
                              },
                              onStepMonth: (delta) {
                                final d = query.focusedDateIst;
                                ref.read(calendarQueryProvider.notifier).state =
                                    query.copyWith(
                                  focusedDateIst:
                                      DateTime.utc(d.year, d.month + delta),
                                  clearSelectedDayIst: true,
                                );
                              },
                              onJumpToday: _jumpToday,
                              onSelectEvent: (ev) => _handleEventSelected(
                                context,
                                ev,
                                canCreateBlock: canCreateBlock,
                              ),
                              onCreateBlockForDay: (venue, dayIst) =>
                                  CreateCalendarBlockDialog.show(
                                context,
                                venues: bundle.venues,
                                initialVenueId: venue.id,
                                initialDateIst: dayIst,
                                initialStartHour: 10,
                                initialEndHour: 12,
                              ),
                              onSummarizeMonth: (venue) => _openAiSummary(
                                title: '${venue.name} · Month Summary (AI)',
                                subtitle: DateFormat('MMMM yyyy').format(
                                  DateTime(
                                    query.focusedDateIst.year,
                                    query.focusedDateIst.month,
                                  ),
                                ),
                                scope: 'month',
                                month: _monthParam(query.focusedDateIst),
                                venueId: venue.id,
                              ),
                              onSummarizeDay: (venue, dayIst) => _openAiSummary(
                                title: '${venue.name} · Day Summary (AI)',
                                subtitle:
                                    formatDateIst(dayIst, includeYear: true),
                                scope: 'day',
                                date: dayIst,
                                venueId: venue.id,
                              ),
                            )
                          : context.isCompact
                              ? _CompactCalendarList(
                                  bundle: bundle,
                                  focusedDateIst: query.focusedDateIst,
                                  onDatePick: (d) {
                                    ref
                                        .read(calendarQueryProvider.notifier)
                                        .state = query.copyWith(
                                      focusedDateIst: d,
                                    );
                                  },
                                  onSelectEvent: (ev) => _handleEventSelected(
                                    context,
                                    ev,
                                    canCreateBlock: canCreateBlock,
                                  ),
                                )
                              : switch (query.mode) {
                                  CalendarViewMode.day => _DayResourceTimeline(
                                      bundle: bundle,
                                      focusedDateIst: query.focusedDateIst,
                                      nowUtc: _nowUtc,
                                      minHour: _minHour,
                                      maxHour: _maxHour,
                                      hourWidth: _hourWidth,
                                      canCreateBlock: canCreateBlock,
                                      dragVenueId: _dragVenueId,
                                      dragAnchorHour: _dragAnchorHour,
                                      dragCurrentHour: _dragCurrentHour,
                                      onDragStart: (venueId, h) {
                                        setState(() {
                                          _dragVenueId = venueId;
                                          _dragAnchorHour = _snapHalfHour(h);
                                          _dragCurrentHour =
                                              _snapHalfHour(h + 1.0);
                                        });
                                      },
                                      onDragUpdate: (h) {
                                        setState(() {
                                          _dragCurrentHour = _snapHalfHour(h);
                                        });
                                      },
                                      onDragEnd: () async {
                                        final vId = _dragVenueId;
                                        final a = _dragAnchorHour;
                                        final b = _dragCurrentHour;
                                        setState(() {
                                          _dragVenueId = null;
                                          _dragAnchorHour = null;
                                          _dragCurrentHour = null;
                                        });
                                        if (vId != null &&
                                            a != null &&
                                            b != null) {
                                          final startH = a < b ? a : b;
                                          final endH =
                                              (a < b ? b : a) <= startH + 0.5
                                                  ? startH + 1.0
                                                  : (a < b ? b : a);
                                          await CreateCalendarBlockDialog.show(
                                            context,
                                            venues: bundle.venues,
                                            initialVenueId: vId,
                                            initialDateIst:
                                                query.focusedDateIst,
                                            initialStartHour: startH,
                                            initialEndHour: endH.clamp(
                                              _minHour + 0.5,
                                              _maxHour,
                                            ),
                                          );
                                        }
                                      },
                                      onSelectEvent: (ev) =>
                                          _handleEventSelected(
                                        context,
                                        ev,
                                        canCreateBlock: canCreateBlock,
                                      ),
                                    ),
                                  CalendarViewMode.week => _WeekResourceGrid(
                                      bundle: bundle,
                                      focusedDateIst: query.focusedDateIst,
                                      onSelectEvent: (ev) =>
                                          _handleEventSelected(
                                        context,
                                        ev,
                                        canCreateBlock: canCreateBlock,
                                      ),
                                    ),
                                  CalendarViewMode.month =>
                                    const SizedBox.shrink(),
                                };

                      if (_selectedEvent == null || !context.isExpanded) {
                        return mainWidget;
                      }

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: mainWidget),
                          SizedBox(width: s.md),
                          SizedBox(
                            width: 340,
                            child: _CalendarEventInspectorPanel(
                              event: _selectedEvent!,
                              canDeleteBlock: canCreateBlock &&
                                  _selectedEvent!.kind ==
                                      CalendarEventKind.block,
                              onClose: () =>
                                  setState(() => _selectedEvent = null),
                              onOpenBooking: _selectedEvent!.bookingId == null
                                  ? null
                                  : () => widget.onOpenBooking(
                                        _selectedEvent!.bookingId!,
                                      ),
                              onDeleteBlock: () =>
                                  _deleteSelectedBlock(_selectedEvent!),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _handleEventSelected(
    BuildContext context,
    StaffCalendarEvent ev, {
    required bool canCreateBlock,
  }) async {
    if (context.isExpanded) {
      setState(() => _selectedEvent = ev);
      return;
    }
    setState(() => _selectedEvent = null);
    await AppBottomSheet.show<void>(
      context,
      title: 'Event detail',
      child: _CalendarEventInspectorPanel(
        event: ev,
        canDeleteBlock: canCreateBlock && ev.kind == CalendarEventKind.block,
        inModalSheet: true,
        onClose: () => Navigator.of(context).pop(),
        onOpenBooking: ev.bookingId == null
            ? null
            : () {
                Navigator.of(context).pop();
                widget.onOpenBooking(ev.bookingId!);
              },
        onDeleteBlock: () async {
          Navigator.of(context).pop();
          await _deleteSelectedBlock(ev);
        },
      ),
    );
  }
}

class _DayResourceTimeline extends StatelessWidget {
  const _DayResourceTimeline({
    required this.bundle,
    required this.focusedDateIst,
    required this.nowUtc,
    required this.minHour,
    required this.maxHour,
    required this.hourWidth,
    required this.canCreateBlock,
    required this.dragVenueId,
    required this.dragAnchorHour,
    required this.dragCurrentHour,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onSelectEvent,
  });

  final CalendarBundle bundle;
  final DateTime focusedDateIst;
  final DateTime nowUtc;
  final double minHour;
  final double maxHour;
  final double hourWidth;
  final bool canCreateBlock;
  final String? dragVenueId;
  final double? dragAnchorHour;
  final double? dragCurrentHour;
  final void Function(String venueId, double hour) onDragStart;
  final void Function(double hour) onDragUpdate;
  final VoidCallback onDragEnd;
  final ValueChanged<StaffCalendarEvent> onSelectEvent;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final totalHours = (maxHour - minHour).toInt();
    final trackWidth = totalHours * hourWidth;
    final nowIst = toIstWallClock(nowUtc);
    final isToday = nowIst.year == focusedDateIst.year &&
        nowIst.month == focusedDateIst.month &&
        nowIst.day == focusedDateIst.day;
    final nowHour = nowIst.hour + nowIst.minute / 60.0;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: r.mdBorder,
        border: Border.all(color: c.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Sticky left venue column
          SizedBox(
            width: 196,
            child: Column(
              children: [
                Container(
                  height: 44,
                  padding: EdgeInsets.symmetric(horizontal: s.md),
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: c.ivory100,
                    border: Border(
                      bottom: BorderSide(color: c.line),
                      right: BorderSide(color: c.line),
                    ),
                  ),
                  child: Text('VENUE', style: t.overline),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: bundle.venues.length,
                    itemBuilder: (context, i) {
                      final v = bundle.venues[i];
                      return Container(
                        height: 76,
                        padding: EdgeInsets.symmetric(horizontal: s.sm),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: c.line),
                            right: BorderSide(color: c.line),
                          ),
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: r.smBorder,
                              child: SizedBox(
                                width: 38,
                                height: 38,
                                child: SjbNetworkImage(
                                  url: v.coverMedia.thumbUrl,
                                  blurhash: v.coverMedia.blurhash,
                                ),
                              ),
                            ),
                            SizedBox(width: s.xs),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    v.name,
                                    style: t.caption.semibold,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '${v.capacity} seats',
                                    style: t.overline.tabular,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          // Scrollable hour timeline
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: trackWidth,
                child: Column(
                  children: [
                    // Hour headers
                    Container(
                      height: 44,
                      decoration: BoxDecoration(
                        color: c.ivory100,
                        border: Border(bottom: BorderSide(color: c.line)),
                      ),
                      child: Row(
                        children: [
                          for (var h = minHour.toInt();
                              h < maxHour.toInt();
                              h++)
                            Container(
                              width: hourWidth,
                              alignment: Alignment.centerLeft,
                              padding: EdgeInsets.only(left: s.xs),
                              decoration: BoxDecoration(
                                border: Border(
                                  right: BorderSide(
                                    color: c.line.withValues(alpha: 0.5),
                                  ),
                                ),
                              ),
                              child: Text(
                                '${h.toString().padLeft(2, '0')}:00',
                                style: t.overline.tabular,
                              ),
                            ),
                        ],
                      ),
                    ),

                    // Virtualised venue timeline rows
                    Expanded(
                      child: Stack(
                        children: [
                          ListView.builder(
                            itemCount: bundle.venues.length,
                            itemBuilder: (context, i) {
                              final venue = bundle.venues[i];
                              final venueEvents = bundle.events
                                  .where((e) => e.venueId == venue.id)
                                  .toList(growable: false);

                              final isDraggingThisRow =
                                  dragVenueId == venue.id &&
                                      dragAnchorHour != null &&
                                      dragCurrentHour != null;

                              return GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onPanStart: !canCreateBlock
                                    ? null
                                    : (details) => onDragStart(
                                          venue.id,
                                          minHour +
                                              (details.localPosition.dx /
                                                  hourWidth),
                                        ),
                                onPanUpdate: !canCreateBlock
                                    ? null
                                    : (details) => onDragUpdate(
                                          minHour +
                                              (details.localPosition.dx /
                                                  hourWidth),
                                        ),
                                onPanEnd:
                                    !canCreateBlock ? null : (_) => onDragEnd(),
                                child: Container(
                                  height: 76,
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(color: c.line),
                                    ),
                                  ),
                                  child: Stack(
                                    children: [
                                      // Hour gridlines
                                      Row(
                                        children: [
                                          for (var h = minHour.toInt();
                                              h < maxHour.toInt();
                                              h++)
                                            Container(
                                              width: hourWidth,
                                              decoration: BoxDecoration(
                                                border: Border(
                                                  right: BorderSide(
                                                    color: c.line.withValues(
                                                      alpha: 0.45,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),

                                      // Drag ghost block
                                      if (isDraggingThisRow)
                                        _buildGhostBlock(
                                          context,
                                          dragAnchorHour!,
                                          dragCurrentHour!,
                                        ),

                                      // Event blocks
                                      for (final ev in venueEvents)
                                        _buildEventBlock(context, ev),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),

                          // Brass "now" line
                          if (isToday &&
                              nowHour >= minHour &&
                              nowHour <= maxHour)
                            Positioned(
                              left: (nowHour - minHour) * hourWidth,
                              top: 0,
                              bottom: 0,
                              child: IgnorePointer(
                                child: Container(
                                  width: 2,
                                  color: c.brass500,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGhostBlock(
    BuildContext context,
    double a,
    double b,
  ) {
    final c = context.colors;
    final startH = a < b ? a : b;
    final endH =
        (a < b ? b : a) <= startH + 0.5 ? startH + 0.5 : (a < b ? b : a);
    final left = (startH - minHour) * hourWidth;
    final width = ((endH - startH) * hourWidth).clamp(24.0, 800.0);

    return Positioned(
      left: left,
      top: 10,
      bottom: 10,
      width: width,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: context.space.xs),
        decoration: BoxDecoration(
          color: c.brass100.withValues(alpha: 0.8),
          borderRadius: context.radii.smBorder,
          border: Border.all(color: c.brass500, width: 1.5),
        ),
        alignment: Alignment.centerLeft,
        child: Text(
          '${startH.toStringAsFixed(1)} – ${endH.toStringAsFixed(1)}h',
          style: context.text.caption.semibold.tabular,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Widget _buildEventBlock(BuildContext context, StaffCalendarEvent ev) {
    final c = context.colors;
    final sIst = toIstWallClock(ev.startsAtUtc);
    final eIst = toIstWallClock(ev.endsAtUtc);
    final startHour = (sIst.hour + sIst.minute / 60.0).clamp(minHour, maxHour);
    final endHour = (eIst.hour + eIst.minute / 60.0).clamp(minHour, maxHour);
    final left = (startHour - minHour) * hourWidth;
    final width = ((endHour - startHour) * hourWidth).clamp(48.0, 900.0);

    final (bg, border, fg) = switch (ev.colorKey) {
      CalendarColorKey.confirmed => (c.successSoft, c.success, c.ink),
      CalendarColorKey.pendingHold => (c.warningSoft, c.warning, c.ink),
      CalendarColorKey.internal => (c.infoSoft, c.info, c.ink),
      CalendarColorKey.institutePriority => (c.saffron100, c.saffron600, c.ink),
      CalendarColorKey.maintenance => (c.ivory100, c.line, c.inkMuted),
    };

    final isHatched = ev.colorKey == CalendarColorKey.pendingHold ||
        ev.colorKey == CalendarColorKey.maintenance;

    return Positioned(
      left: left,
      top: 8,
      bottom: 8,
      width: width,
      child: Tooltip(
        message:
            '${ev.title}\n${ev.renterName ?? ev.colorKey.label}\n${formatDateTimeRangeIst(ev.startsAtUtc, ev.endsAtUtc)}',
        child: Material(
          color: bg,
          borderRadius: context.radii.smBorder,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onSelectEvent(ev),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (isHatched)
                  HatchedPattern(
                    color: border.withValues(alpha: 0.35),
                    backgroundColor: bg,
                  ),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: context.space.xs,
                    vertical: context.space.xxs,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: context.radii.smBorder,
                    border: Border.all(color: border, width: 1.25),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ev.title,
                        style: context.text.caption.semibold.withColor(fg),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (ev.renterName != null)
                        Text(
                          ev.renterName!,
                          style: context.text.overline.withColor(c.inkMuted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WeekResourceGrid extends StatelessWidget {
  const _WeekResourceGrid({
    required this.bundle,
    required this.focusedDateIst,
    required this.onSelectEvent,
  });

  final CalendarBundle bundle;
  final DateTime focusedDateIst;
  final ValueChanged<StaffCalendarEvent> onSelectEvent;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final monday =
        focusedDateIst.subtract(Duration(days: focusedDateIst.weekday - 1));
    final days = [for (var i = 0; i < 7; i++) monday.add(Duration(days: i))];

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: context.radii.mdBorder,
        border: Border.all(color: c.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            height: 44,
            color: c.ivory100,
            child: Row(
              children: [
                SizedBox(
                  width: 170,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: s.sm),
                    child: Text('VENUE', style: t.overline),
                  ),
                ),
                for (final d in days)
                  Expanded(
                    child: Center(
                      child: Text(
                        formatDateIst(d),
                        style: t.overline.tabular,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: bundle.venues.length,
              itemBuilder: (context, i) {
                final v = bundle.venues[i];
                return Container(
                  constraints: const BoxConstraints(minHeight: 72),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: c.line)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 170,
                        child: Padding(
                          padding: EdgeInsets.all(s.sm),
                          child: Text(v.name, style: t.caption.semibold),
                        ),
                      ),
                      for (final d in days)
                        Expanded(
                          child: Container(
                            padding: EdgeInsets.all(s.xxs),
                            decoration: BoxDecoration(
                              border: Border(left: BorderSide(color: c.line)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (final ev in bundle.events.where((e) {
                                  if (e.venueId != v.id) return false;
                                  final ist = toIstWallClock(e.startsAtUtc);
                                  return ist.year == d.year &&
                                      ist.month == d.month &&
                                      ist.day == d.day;
                                }))
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: InkWell(
                                      onTap: () => onSelectEvent(ev),
                                      child: Container(
                                        padding: EdgeInsets.all(s.xxs),
                                        decoration: BoxDecoration(
                                          color: c.brass100,
                                          borderRadius: context.radii.smBorder,
                                        ),
                                        child: Text(
                                          ev.title,
                                          style: t.caption.semibold,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactCalendarList extends StatelessWidget {
  const _CompactCalendarList({
    required this.bundle,
    required this.focusedDateIst,
    required this.onDatePick,
    required this.onSelectEvent,
  });

  final CalendarBundle bundle;
  final DateTime focusedDateIst;
  final ValueChanged<DateTime> onDatePick;
  final ValueChanged<StaffCalendarEvent> onSelectEvent;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final stripDays = [
      for (var i = -2; i <= 5; i++) focusedDateIst.add(Duration(days: i)),
    ];

    return Column(
      children: [
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: stripDays.length,
            separatorBuilder: (_, __) => SizedBox(width: s.xs),
            itemBuilder: (context, idx) {
              final d = stripDays[idx];
              final selected = d.year == focusedDateIst.year &&
                  d.month == focusedDateIst.month &&
                  d.day == focusedDateIst.day;
              return AppChoiceChip(
                label: formatDateIst(d),
                selected: selected,
                onSelected: () => onDatePick(d),
              );
            },
          ),
        ),
        SizedBox(height: s.md),
        Expanded(
          child: bundle.events.isEmpty
              ? const EmptyStateView(
                  title: 'No events scheduled',
                  message: 'Tap Create block to reserve a campus hall slot.',
                )
              : ListView.separated(
                  itemCount: bundle.events.length,
                  separatorBuilder: (_, __) => SizedBox(height: s.sm),
                  itemBuilder: (context, idx) {
                    final ev = bundle.events[idx];
                    return LinenCard(
                      padding: EdgeInsets.all(s.md),
                      child: InkWell(
                        onTap: () => onSelectEvent(ev),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    ev.venueName,
                                    style: context.text.caption.semibold,
                                  ),
                                ),
                                StatusPill(
                                  label: ev.colorKey.label,
                                  tone:
                                      ev.colorKey == CalendarColorKey.confirmed
                                          ? StatusTone.success
                                          : StatusTone.brass,
                                ),
                              ],
                            ),
                            SizedBox(height: s.xxs),
                            Text(ev.title, style: context.text.h3),
                            SizedBox(height: s.xxs),
                            Text(
                              formatDateTimeRangeIst(
                                ev.startsAtUtc,
                                ev.endsAtUtc,
                              ),
                              style: context.text.caption.tabular,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _CalendarEventInspectorPanel extends ConsumerWidget {
  const _CalendarEventInspectorPanel({
    required this.event,
    required this.canDeleteBlock,
    required this.onClose,
    required this.onDeleteBlock,
    this.onOpenBooking,
    this.inModalSheet = false,
  });

  final StaffCalendarEvent event;
  final bool canDeleteBlock;
  final VoidCallback onClose;
  final VoidCallback? onOpenBooking;
  final VoidCallback onDeleteBlock;
  final bool inModalSheet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.space;
    final t = context.text;
    final c = context.colors;
    final r = context.radii;
    final asset =
        staffVenueCardAsset(event.venueId, venueName: event.venueName);

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!inModalSheet) ...[
          Row(
            children: [
              Expanded(child: Text('Event detail', style: t.h3)),
              AppIconButton(
                icon: AppIcons.close,
                tooltip: 'Close detail panel',
                onPressed: onClose,
              ),
            ],
          ),
          SizedBox(height: s.sm),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: r.smBorder,
              child: SizedBox(
                width: 56,
                height: 56,
                child: Image.asset(
                  asset,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => ColoredBox(
                    color: c.ivory100,
                    child: AppIcon(AppIcons.venueAdmin, color: c.brassInk),
                  ),
                ),
              ),
            ),
            SizedBox(width: s.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StatusPill(
                    label: event.colorKey.label,
                    tone: event.colorKey == CalendarColorKey.confirmed
                        ? StatusTone.success
                        : StatusTone.brass,
                  ),
                  SizedBox(height: s.xs),
                  Text(event.venueName, style: t.body.semibold),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: s.md),
        Text(event.title, style: t.h2),
        if (event.renterName != null) ...[
          SizedBox(height: s.xxs),
          Text(event.renterName!, style: t.body.withColor(c.inkMuted)),
        ],
        if (event.reference != null) ...[
          SizedBox(height: s.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: AppChoiceChip(
              label: '${event.reference!} · Copy ref',
              selected: false,
              onSelected: () => copyWithFeedback(
                context,
                event.reference!,
                label: 'Reference copied',
              ),
            ),
          ),
        ],
        SizedBox(height: s.md),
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
              Text('Schedule (IST)', style: t.caption.semibold),
              SizedBox(height: s.xxs),
              Text(
                formatDateTimeRangeIst(event.startsAtUtc, event.endsAtUtc),
                style: t.body.tabular,
              ),
              SizedBox(height: s.sm),
              Wrap(
                spacing: s.xs,
                runSpacing: s.xs,
                children: [
                  const StatusPill(
                    label: 'Submitted',
                    tone: StatusTone.neutral,
                  ),
                  const StatusPill(label: 'Reviewed', tone: StatusTone.info),
                  StatusPill(
                    label: event.colorKey.label,
                    tone: event.colorKey == CalendarColorKey.confirmed
                        ? StatusTone.success
                        : StatusTone.brass,
                  ),
                ],
              ),
            ],
          ),
        ),
        if (event.notes != null && event.notes!.isNotEmpty) ...[
          SizedBox(height: s.md),
          Text(event.notes!, style: t.caption),
        ],
        SizedBox(height: s.md),
        if (onOpenBooking != null)
          AppPrimaryButton(
            label: 'Open full request ->',
            leadingIcon: AppIcons.chevronRight,
            expanded: true,
            onPressed: onOpenBooking,
          ),
        SizedBox(height: s.xs),
        AppSecondaryButton(
          label: 'Save .ics to Files',
          leadingIcon: AppIcons.download,
          expanded: true,
          onPressed: () {
            final ics = buildCalendarIcs([event]);
            final saver = ref.read(deviceFileSaverProvider);
            saveBytesWithFilesToast(
              context,
              saver,
              bytes: Uint8List.fromList(ics.codeUnits),
              fileName: '${event.reference ?? event.id}.ics',
              mimeType: 'text/calendar',
              successLabel: 'Calendar event (.ics)',
            );
          },
        ),
        if (canDeleteBlock) ...[
          SizedBox(height: s.sm),
          AppDestructiveButton(
            label: 'Remove block',
            expanded: true,
            onPressed: onDeleteBlock,
          ),
        ],
      ],
    );

    if (inModalSheet) return content;

    return LinenCard(child: SingleChildScrollView(child: content));
  }
}

class _CalendarLegendDot extends StatelessWidget {
  const _CalendarLegendDot({
    required this.color,
    required this.label,
    this.hatched = false,
  });

  final Color color;
  final String label;
  final bool hatched;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: hatched
                ? context.colors.ivory100
                : color.withValues(alpha: 0.2),
            borderRadius: context.radii.smBorder,
            border: Border.all(color: color),
          ),
          clipBehavior: Clip.antiAlias,
          child: hatched ? HatchedPattern(color: color, spacing: 4) : null,
        ),
        SizedBox(width: context.space.xs),
        Text(label, style: context.text.caption),
      ],
    );
  }
}
