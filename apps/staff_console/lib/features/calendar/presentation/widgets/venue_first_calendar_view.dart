import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:media_kit/media_kit.dart';
import 'package:staff_console/features/calendar/presentation/calendar_controller.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';

/// Venue-first 3-stage calendar flow:
/// 1. Stage 1 (`selectedVenueId == null`): Enlarged venue cards with monthly availability stats.
/// 2. Stage 2 (`selectedVenueId != null && selectedDayIst == null`): Full-month green/red grid + 2s hover preview.
/// 3. Stage 3 (`selectedVenueId != null && selectedDayIst != null`): Colored day slot cards + 2s hover preview.
class VenueFirstCalendarView extends StatelessWidget {
  const VenueFirstCalendarView({
    required this.bundle,
    required this.focusedDateIst,
    required this.selectedVenueId,
    required this.selectedDayIst,
    required this.canCreateBlock,
    required this.onSelectVenue,
    required this.onBackToVenues,
    required this.onSelectDay,
    required this.onBackToMonth,
    required this.onStepMonth,
    required this.onJumpToday,
    required this.onSelectEvent,
    required this.onCreateBlockForDay,
    required this.onSummarizeMonth,
    required this.onSummarizeDay,
    super.key,
  });

  final CalendarBundle bundle;
  final DateTime focusedDateIst;
  final String? selectedVenueId;
  final DateTime? selectedDayIst;
  final bool canCreateBlock;
  final ValueChanged<String> onSelectVenue;
  final VoidCallback onBackToVenues;
  final ValueChanged<DateTime> onSelectDay;
  final VoidCallback onBackToMonth;
  final ValueChanged<int> onStepMonth;
  final VoidCallback onJumpToday;
  final ValueChanged<StaffCalendarEvent> onSelectEvent;
  final void Function(VenueSummaryDto venue, DateTime dayIst)
      onCreateBlockForDay;
  final ValueChanged<VenueSummaryDto> onSummarizeMonth;
  final void Function(VenueSummaryDto venue, DateTime dayIst) onSummarizeDay;

  @override
  Widget build(BuildContext context) {
    if (selectedVenueId == null) {
      return _VenueCardsLandingStage(
        bundle: bundle,
        focusedDateIst: focusedDateIst,
        onSelectVenue: onSelectVenue,
      );
    }

    final venue = bundle.venues.firstWhere(
      (v) => v.id == selectedVenueId,
      orElse: () => bundle.venues.first,
    );

    if (selectedDayIst == null) {
      return _VenueMonthlyCalendarStage(
        venue: venue,
        bundle: bundle,
        focusedDateIst: focusedDateIst,
        onBackToVenues: onBackToVenues,
        onSelectDay: onSelectDay,
        onStepMonth: onStepMonth,
        onJumpToday: onJumpToday,
        onSummarizeMonth: () => onSummarizeMonth(venue),
      );
    }

    return _VenueDayBookedSlotsStage(
      venue: venue,
      bundle: bundle,
      dayIst: selectedDayIst!,
      canCreateBlock: canCreateBlock,
      onBackToMonth: onBackToMonth,
      onSelectEvent: onSelectEvent,
      onCreateBlock: () => onCreateBlockForDay(venue, selectedDayIst!),
      onSummarizeDay: () => onSummarizeDay(venue, selectedDayIst!),
    );
  }
}

class _VenueCardsLandingStage extends StatelessWidget {
  const _VenueCardsLandingStage({
    required this.bundle,
    required this.focusedDateIst,
    required this.onSelectVenue,
  });

  final CalendarBundle bundle;
  final DateTime focusedDateIst;
  final ValueChanged<String> onSelectVenue;

  static final DateFormat _monthFmt = DateFormat('MMMM yyyy');

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final daysInMonth =
        DateUtils.getDaysInMonth(focusedDateIst.year, focusedDateIst.month);
    final monthLabel = _monthFmt.format(
      DateTime(focusedDateIst.year, focusedDateIst.month),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // High-contrast instruction banner + campus AI summary cue
        Container(
          padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.sm),
          decoration: BoxDecoration(
            color: c.navy900,
            borderRadius: r.mdBorder,
            border: Border.all(color: c.saffron500.withValues(alpha: 0.45)),
          ),
          child: Wrap(
            spacing: s.md,
            runSpacing: s.sm,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: c.navy700,
                      borderRadius: r.smBorder,
                    ),
                    child: Center(
                      child: AppIcon(
                        AppIcons.calendar,
                        size: 18,
                        color: c.saffron300,
                      ),
                    ),
                  ),
                  SizedBox(width: s.sm),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Venues & Month · $monthLabel',
                          style: t.caption.semibold.withColor(c.saffron300),
                        ),
                        Text(
                          'Click any venue card below to open its full monthly availability calendar.',
                          style: t.body.semibold.withColor(c.onNavy),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              StatusPill(
                label: '${bundle.venues.length} campus venues',
                tone: StatusTone.brass,
              ),
            ],
          ),
        ),
        SizedBox(height: s.md),

        // Responsive enlarged venue cards grid
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 1080
                  ? 3
                  : constraints.maxWidth >= 640
                      ? 2
                      : 1;
              final rows = <List<VenueSummaryDto>>[];
              for (var i = 0; i < bundle.venues.length; i += cols) {
                final end = (i + cols).clamp(0, bundle.venues.length);
                rows.add(bundle.venues.sublist(i, end));
              }

              return ListView.separated(
                itemCount: rows.length,
                separatorBuilder: (_, __) => SizedBox(height: s.md),
                itemBuilder: (context, rowIdx) {
                  final rowVenues = rows[rowIdx];
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var colIdx = 0; colIdx < cols; colIdx++) ...[
                        if (colIdx > 0) SizedBox(width: s.md),
                        Expanded(
                          child: colIdx < rowVenues.length
                              ? _EnlargedVenueCard(
                                  venue: rowVenues[colIdx],
                                  daysInMonth: daysInMonth,
                                  focusedDateIst: focusedDateIst,
                                  events: bundle.events,
                                  onTap: () =>
                                      onSelectVenue(rowVenues[colIdx].id),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _EnlargedVenueCard extends StatelessWidget {
  const _EnlargedVenueCard({
    required this.venue,
    required this.daysInMonth,
    required this.focusedDateIst,
    required this.events,
    required this.onTap,
  });

  final VenueSummaryDto venue;
  final int daysInMonth;
  final DateTime focusedDateIst;
  final List<StaffCalendarEvent> events;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    var bookedDays = 0;
    for (var d = 1; d <= daysInMonth; d++) {
      final dayIst =
          DateTime.utc(focusedDateIst.year, focusedDateIst.month, d);
      if (eventsOnIstDay(events, dayIst, venueId: venue.id).isNotEmpty) {
        bookedDays++;
      }
    }
    final availableDays = (daysInMonth - bookedDays).clamp(0, daysInMonth);
    final isLowAvailability = availableDays <= bookedDays;
    final badgeBg = isLowAvailability ? c.warningSoft : c.successSoft;
    final badgeBorder = isLowAvailability ? c.warning : c.success;
    final badgeInk = isLowAvailability ? c.warningInk : c.successInk;

    return Semantics(
      button: true,
      label:
          '${venue.name}, ${venue.capacity} seats, $bookedDays booked days, $availableDays available days',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: r.lgBorder,
          border: Border.all(color: c.line),
          boxShadow: context.elevation.e1,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: r.lgBorder,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Thumbnail + capacity pill
                SizedBox(
                  height: 152,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _VenueCoverThumbnail(venue: venue),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              c.navy950.withValues(alpha: 0.12),
                              c.navy950.withValues(alpha: 0.55),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        top: s.sm,
                        right: s.sm,
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: s.sm,
                            vertical: s.xxs + 2,
                          ),
                          decoration: BoxDecoration(
                            color: c.navy900.withValues(alpha: 0.9),
                            borderRadius: r.fullBorder,
                            border: Border.all(
                              color: c.saffron300.withValues(alpha: 0.55),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppIcon(
                                AppIcons.users,
                                size: 13,
                                color: c.saffron300,
                              ),
                              SizedBox(width: s.xxs),
                              Text(
                                '${venue.capacity} seats',
                                style: t.caption.semibold
                                    .tabular
                                    .withColor(c.onNavy),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: EdgeInsets.all(s.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        venue.name,
                        style: t.h3,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: s.xxs),
                      Row(
                        children: [
                          AppIcon(
                            AppIcons.locationPin,
                            size: 14,
                            color: c.inkMuted,
                          ),
                          SizedBox(width: s.xxs),
                          Expanded(
                            child: Text(
                              venue.campusLocation,
                              style: t.caption.withColor(c.inkMuted),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: s.sm),

                      // Month availability & booking count badge
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.symmetric(
                          horizontal: s.sm,
                          vertical: s.xs,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: r.smBorder,
                          border: Border.all(color: badgeBorder),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: badgeBorder,
                                shape: BoxShape.circle,
                              ),
                            ),
                            SizedBox(width: s.xs),
                            Expanded(
                              child: Text(
                                '$bookedDays booked days · $availableDays available days',
                                style:
                                    t.caption.semibold.tabular.withColor(badgeInk),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: s.sm),

                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Open monthly calendar ->',
                              style: t.body.semibold.withColor(c.brassInk),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          SizedBox(width: s.xs),
                          AppIcon(
                            AppIcons.chevronRight,
                            size: 16,
                            color: c.brassInk,
                          ),
                        ],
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

class _VenueMonthlyCalendarStage extends StatelessWidget {
  const _VenueMonthlyCalendarStage({
    required this.venue,
    required this.bundle,
    required this.focusedDateIst,
    required this.onBackToVenues,
    required this.onSelectDay,
    required this.onStepMonth,
    required this.onJumpToday,
    required this.onSummarizeMonth,
  });

  final VenueSummaryDto venue;
  final CalendarBundle bundle;
  final DateTime focusedDateIst;
  final VoidCallback onBackToVenues;
  final ValueChanged<DateTime> onSelectDay;
  final ValueChanged<int> onStepMonth;
  final VoidCallback onJumpToday;
  final VoidCallback onSummarizeMonth;

  static final DateFormat _monthFmt = DateFormat('MMMM yyyy');
  static const List<String> _weekdays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final first = DateTime(focusedDateIst.year, focusedDateIst.month);
    final daysInMonth =
        DateUtils.getDaysInMonth(focusedDateIst.year, focusedDateIst.month);
    final leading = first.weekday - 1;
    final totalCells = ((leading + daysInMonth + 6) ~/ 7) * 7;
    final weekCount = totalCells ~/ 7;
    final monthLabel = _monthFmt.format(first);
    final nowIst = toIstWallClock(DateTime.now().toUtc());

    final venueEvents = bundle.events
        .where((e) => e.venueId == venue.id)
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Stage 2 Breadcrumb & Controls Header
        LinenCard(
          padding: EdgeInsets.all(s.md),
          child: Wrap(
            spacing: s.md,
            runSpacing: s.sm,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: s.sm,
                runSpacing: s.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppSecondaryButton(
                    label: '<- All venues',
                    onPressed: onBackToVenues,
                  ),
                  ClipRRect(
                    borderRadius: r.smBorder,
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: _VenueCoverThumbnail(venue: venue),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: s.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(venue.name, style: t.h3),
                          StatusPill(
                            label: '${venue.capacity} seats',
                            tone: StatusTone.brass,
                          ),
                        ],
                      ),
                      Text(
                        venue.campusLocation,
                        style: t.caption.withColor(c.inkMuted),
                      ),
                    ],
                  ),
                ],
              ),
              Wrap(
                spacing: s.xs,
                runSpacing: s.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppSecondaryButton(
                    label: '< Prev Month',
                    onPressed: () => onStepMonth(-1),
                  ),
                  AppTextButton(
                    label: 'Today',
                    onPressed: onJumpToday,
                  ),
                  AppSecondaryButton(
                    label: 'Next Month >',
                    onPressed: () => onStepMonth(1),
                  ),
                  SizedBox(width: s.xs),
                  Text(monthLabel, style: t.h3.tabular),
                  SizedBox(width: s.xs),
                  AppPrimaryButton(
                    label: 'Summarize Month (AI)',
                    leadingIcon: AppIcons.lotus,
                    onPressed: onSummarizeMonth,
                  ),
                ],
              ),
            ],
          ),
        ),
        SizedBox(height: s.sm),

        // Instruction strip + Legend
        Container(
          padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.sm),
          decoration: BoxDecoration(
            color: c.infoSoft,
            borderRadius: r.smBorder,
            border: Border.all(color: c.info.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              AppIcon(AppIcons.info, size: 16, color: c.info),
              SizedBox(width: s.xs),
              Expanded(
                child: Text(
                  'Green boxes show available days; red boxes show booked days. Hover over any day for 2 seconds to preview events, or click a day to view all booked slots.',
                  style: t.caption.semibold.withColor(c.ink),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: s.sm),

        Wrap(
          spacing: s.md,
          runSpacing: s.xs,
          children: [
            _LegendChipBox(
              background: c.successSoft,
              border: c.success,
              label: 'Available',
            ),
            _LegendChipBox(
              background: c.dangerSoft,
              border: c.danger,
              label: 'Booked',
            ),
            _LegendChipBox(
              background: c.ivory100,
              border: c.inkMuted,
              hatched: true,
              label: 'Blackout / Maintenance',
            ),
          ],
        ),
        SizedBox(height: s.sm),

        // Weekday headers
        Row(
          children: [
            for (final wd in _weekdays)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(bottom: s.xxs),
                  child: Center(
                    child: Text(
                      wd,
                      style: t.overline.semibold.withColor(c.inkMuted),
                    ),
                  ),
                ),
              ),
          ],
        ),

        // Month calendar grid
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              children: [
                for (var week = 0; week < weekCount; week++) ...[
                  if (week > 0) SizedBox(height: s.xs),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var wdIdx = 0; wdIdx < 7; wdIdx++) ...[
                        if (wdIdx > 0) SizedBox(width: s.xs),
                        Expanded(
                          child: _buildMonthCell(
                            context,
                            cellIndex: week * 7 + wdIdx,
                            leading: leading,
                            daysInMonth: daysInMonth,
                            focusedDateIst: focusedDateIst,
                            nowIst: nowIst,
                            venueEvents: venueEvents,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMonthCell(
    BuildContext context, {
    required int cellIndex,
    required int leading,
    required int daysInMonth,
    required DateTime focusedDateIst,
    required DateTime nowIst,
    required List<StaffCalendarEvent> venueEvents,
  }) {
    final dayNum = cellIndex - leading + 1;
    if (dayNum < 1 || dayNum > daysInMonth) {
      return const SizedBox(height: 98);
    }

    final dayIst =
        DateTime.utc(focusedDateIst.year, focusedDateIst.month, dayNum);
    final dayEvents = eventsOnIstDay(venueEvents, dayIst);
    final isToday = isSameIstCalendarDay(dayIst, nowIst);

    return _MonthDayCell(
      venue: venue,
      dayNum: dayNum,
      dayIst: dayIst,
      isToday: isToday,
      dayEvents: dayEvents,
      onTap: () => onSelectDay(dayIst),
    );
  }
}

class _MonthDayCell extends StatelessWidget {
  const _MonthDayCell({
    required this.venue,
    required this.dayNum,
    required this.dayIst,
    required this.isToday,
    required this.dayEvents,
    required this.onTap,
  });

  final VenueSummaryDto venue;
  final int dayNum;
  final DateTime dayIst;
  final bool isToday;
  final List<StaffCalendarEvent> dayEvents;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final isAvailable = dayEvents.isEmpty;
    final hasBlackout = dayEvents.any(
      (e) =>
          e.colorKey == CalendarColorKey.maintenance ||
          e.blockReason == BlockReason.maintenance ||
          e.blockReason == BlockReason.holiday,
    );

    final bg = isAvailable ? c.successSoft : c.dangerSoft;
    final border = isAvailable ? c.success : c.danger;

    return _TwoSecondHoverPreview(
      previewBuilder: (ctx) => _DayHoverPreviewCard(
        venueName: venue.name,
        dayIst: dayIst,
        dayEvents: dayEvents,
      ),
      child: Material(
        color: bg,
        borderRadius: r.smBorder,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: r.smBorder,
          child: Stack(
            children: [
              if (hasBlackout)
                Positioned.fill(
                  child: IgnorePointer(
                    child: HatchedPattern(
                      color: c.inkMuted.withValues(alpha: 0.28),
                      backgroundColor: bg,
                    ),
                  ),
                ),
              Container(
                constraints: const BoxConstraints(minHeight: 98),
                padding: EdgeInsets.all(s.xs),
                decoration: BoxDecoration(
                  borderRadius: r.smBorder,
                  border: Border.all(
                    color: border,
                    width: isToday ? 2 : 1.5,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isToday ? c.navy900 : Colors.transparent,
                            borderRadius: r.fullBorder,
                          ),
                          child: Text(
                            '$dayNum',
                            style: t.caption.semibold.tabular.withColor(
                              isToday ? c.onNavy : c.ink,
                            ),
                          ),
                        ),
                        SizedBox(width: s.xxs),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isAvailable
                                  ? c.success.withValues(alpha: 0.16)
                                  : c.danger.withValues(alpha: 0.16),
                              borderRadius: r.fullBorder,
                            ),
                            child: Text(
                              isAvailable
                                  ? 'Available'
                                  : '${dayEvents.length} booked',
                              style: t.overline.semibold.withColor(
                                isAvailable ? c.successInk : c.danger,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: s.xxs),
                    if (isAvailable)
                      Text(
                        'Open all day',
                        style: t.overline.withColor(c.successInk),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    else ...[
                      for (final ev in dayEvents.take(2))
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 3),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: c.surface.withValues(alpha: 0.92),
                            borderRadius: r.smBorder,
                            border: Border.all(
                              color: _slotVisualStyle(c, ev.colorKey)
                                  .border
                                  .withValues(alpha: 0.65),
                            ),
                          ),
                          child: Text(
                            ev.title,
                            style: t.overline.semibold.withColor(c.ink),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      if (dayEvents.length > 2)
                        Text(
                          '+${dayEvents.length - 2} more',
                          style: t.overline.semibold.withColor(c.danger),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VenueDayBookedSlotsStage extends StatelessWidget {
  const _VenueDayBookedSlotsStage({
    required this.venue,
    required this.bundle,
    required this.dayIst,
    required this.canCreateBlock,
    required this.onBackToMonth,
    required this.onSelectEvent,
    required this.onCreateBlock,
    required this.onSummarizeDay,
  });

  final VenueSummaryDto venue;
  final CalendarBundle bundle;
  final DateTime dayIst;
  final bool canCreateBlock;
  final VoidCallback onBackToMonth;
  final ValueChanged<StaffCalendarEvent> onSelectEvent;
  final VoidCallback onCreateBlock;
  final VoidCallback onSummarizeDay;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final dayEvents =
        eventsOnIstDay(bundle.events, dayIst, venueId: venue.id);
    final formattedDate = formatDateIst(dayIst, includeYear: true);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Stage 3 header
        LinenCard(
          padding: EdgeInsets.all(s.md),
          child: Wrap(
            spacing: s.md,
            runSpacing: s.sm,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: s.sm,
                runSpacing: s.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppSecondaryButton(
                    label: '<- Back to month',
                    onPressed: onBackToMonth,
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(formattedDate, style: t.h2),
                      Text(
                        '${venue.name} · ${venue.capacity} seats · ${dayEvents.length} slot(s)',
                        style: t.caption.withColor(c.inkMuted),
                      ),
                    ],
                  ),
                ],
              ),
              Wrap(
                spacing: s.xs,
                runSpacing: s.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (canCreateBlock)
                    AppSecondaryButton(
                      label: 'Create block',
                      leadingIcon: AppIcons.plus,
                      onPressed: onCreateBlock,
                    ),
                  AppPrimaryButton(
                    label: 'Summarize Day (AI)',
                    leadingIcon: AppIcons.lotus,
                    onPressed: onSummarizeDay,
                  ),
                ],
              ),
            ],
          ),
        ),
        SizedBox(height: s.sm),

        // Instruction strip
        Container(
          padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.sm),
          decoration: BoxDecoration(
            color: c.infoSoft,
            borderRadius: r.smBorder,
            border: Border.all(color: c.info.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              AppIcon(AppIcons.info, size: 16, color: c.info),
              SizedBox(width: s.xs),
              Expanded(
                child: Text(
                  'Click any slot card below for full booking details, or hover 2 seconds for a quick event preview.',
                  style: t.caption.semibold.withColor(c.ink),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: s.sm),

        // 5-class slot legend
        Wrap(
          spacing: s.md,
          runSpacing: s.xs,
          children: [
            _LegendChipBox(
              background: c.successSoft,
              border: c.success,
              label: 'Confirmed',
            ),
            _LegendChipBox(
              background: c.warningSoft,
              border: c.warning,
              hatched: true,
              label: 'Pending hold',
            ),
            _LegendChipBox(
              background: c.infoSoft,
              border: c.royal,
              label: 'Internal college event',
            ),
            _LegendChipBox(
              background: c.saffron100,
              border: c.saffron600,
              label: 'Institute priority',
            ),
            _LegendChipBox(
              background: c.ivory100,
              border: c.inkMuted,
              hatched: true,
              label: 'Maintenance / blackout',
            ),
          ],
        ),
        SizedBox(height: s.md),

        // Booked slots list
        Expanded(
          child: dayEvents.isEmpty
              ? Center(
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 480),
                    padding: EdgeInsets.all(s.xl),
                    decoration: BoxDecoration(
                      color: c.successSoft,
                      borderRadius: r.lgBorder,
                      border: Border.all(color: c.success, width: 1.5),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppIcon(
                          AppIcons.checkCircle,
                          size: 36,
                          color: c.success,
                        ),
                        SizedBox(height: s.sm),
                        Text(
                          'Available all day',
                          style: t.h3.withColor(c.successInk),
                        ),
                        SizedBox(height: s.xs),
                        Text(
                          '${venue.name} has no bookings or blackout blocks on $formattedDate.',
                          textAlign: TextAlign.center,
                          style: t.body.withColor(c.ink),
                        ),
                        if (canCreateBlock) ...[
                          SizedBox(height: s.md),
                          AppPrimaryButton(
                            label: 'Create block',
                            leadingIcon: AppIcons.plus,
                            onPressed: onCreateBlock,
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  itemCount: dayEvents.length,
                  separatorBuilder: (_, __) => SizedBox(height: s.sm),
                  itemBuilder: (context, idx) {
                    final ev = dayEvents[idx];
                    final booking = ev.bookingId == null
                        ? null
                        : bundle.bookingsById[ev.bookingId!];
                    return _DayBookedSlotCard(
                      event: ev,
                      venue: venue,
                      booking: booking,
                      onTap: () => onSelectEvent(ev),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _DayBookedSlotCard extends StatelessWidget {
  const _DayBookedSlotCard({
    required this.event,
    required this.venue,
    required this.booking,
    required this.onTap,
  });

  final StaffCalendarEvent event;
  final VenueSummaryDto venue;
  final StaffConsoleBooking? booking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final style = _slotVisualStyle(c, event.colorKey);

    final hostOrOrg =
        booking?.organisationName ?? event.renterName ?? event.colorKey.label;
    final attendeesLabel = booking != null
        ? '${booking!.attendees} attendees'
        : '${venue.capacity} seats capacity';
    final timeRange = formatDateTimeRangeIst(
      event.startsAtUtc,
      event.endsAtUtc,
    );

    return _TwoSecondHoverPreview(
      previewBuilder: (ctx) => _SlotHoverPreviewCard(
        event: event,
        venue: venue,
        booking: booking,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: r.mdBorder,
          border: Border.all(color: style.border, width: 1.5),
          boxShadow: context.elevation.e1,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: r.mdBorder,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 8,
                    child: style.hatched
                        ? HatchedPattern(
                            color: style.border,
                            backgroundColor: style.background,
                            spacing: 4,
                          )
                        : ColoredBox(color: style.border),
                  ),
                  Expanded(
                    child: Container(
                      color: style.background.withValues(alpha: 0.42),
                      padding: EdgeInsets.all(s.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: s.sm,
                            runSpacing: s.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: s.xs,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: c.surface,
                                  borderRadius: r.smBorder,
                                  border: Border.all(
                                    color: style.border.withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    AppIcon(
                                      AppIcons.clock,
                                      size: 13,
                                      color: style.ink,
                                    ),
                                    SizedBox(width: s.xxs),
                                    Text(
                                      timeRange,
                                      style: t.caption.semibold.tabular
                                          .withColor(c.ink),
                                    ),
                                  ],
                                ),
                              ),
                              StatusPill(
                                label: event.colorKey.label,
                                tone: style.tone,
                              ),
                              if (event.reference != null)
                                StatusPill(
                                  label: event.reference!,
                                  tone: StatusTone.neutral,
                                ),
                            ],
                          ),
                          SizedBox(height: s.xs),
                          Text(event.title, style: t.h3),
                          SizedBox(height: s.xs),
                          Wrap(
                            spacing: s.md,
                            runSpacing: s.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AppIcon(
                                    AppIcons.building,
                                    size: 14,
                                    color: c.inkMuted,
                                  ),
                                  SizedBox(width: s.xxs),
                                  Text(
                                    hostOrOrg,
                                    style: t.caption.semibold
                                        .withColor(c.inkMuted),
                                  ),
                                ],
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AppIcon(
                                    AppIcons.users,
                                    size: 14,
                                    color: c.inkMuted,
                                  ),
                                  SizedBox(width: s.xxs),
                                  Text(
                                    attendeesLabel,
                                    style:
                                        t.caption.tabular.withColor(c.inkMuted),
                                  ),
                                ],
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'View details ->',
                                    style: t.caption.semibold
                                        .withColor(c.brassInk),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Anchored floating preview overlay triggered strictly after hovering 2 seconds.
class _TwoSecondHoverPreview extends StatefulWidget {
  const _TwoSecondHoverPreview({
    required this.previewBuilder,
    required this.child,
  });

  final WidgetBuilder previewBuilder;
  final Widget child;

  @override
  State<_TwoSecondHoverPreview> createState() => _TwoSecondHoverPreviewState();
}

class _TwoSecondHoverPreviewState extends State<_TwoSecondHoverPreview> {
  Timer? _hoverTimer;
  OverlayEntry? _overlayEntry;

  @override
  void deactivate() {
    _cancelAndDismiss();
    super.deactivate();
  }

  @override
  void dispose() {
    _cancelAndDismiss();
    super.dispose();
  }

  void _cancelAndDismiss() {
    _hoverTimer?.cancel();
    _hoverTimer = null;
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _onEnter() {
    _cancelAndDismiss();
    _hoverTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      _showOverlay();
    });
  }

  void _showOverlay() {
    final overlay = Overlay.maybeOf(context);
    final box = context.findRenderObject() as RenderBox?;
    if (overlay == null || box == null || !box.hasSize) return;

    final screenSize = MediaQuery.sizeOf(context);
    final anchorTopLeft = box.localToGlobal(Offset.zero);
    const cardWidth = 320.0;
    const estimatedCardHeight = 220.0;

    var left = anchorTopLeft.dx;
    if (left + cardWidth > screenSize.width - 12) {
      left = (screenSize.width - cardWidth - 12).clamp(12.0, screenSize.width);
    }
    var top = anchorTopLeft.dy + box.size.height + 6;
    if (top + estimatedCardHeight > screenSize.height - 12) {
      top = (anchorTopLeft.dy - estimatedCardHeight - 6)
          .clamp(12.0, screenSize.height - 12);
    }

    _overlayEntry = OverlayEntry(
      builder: (overlayCtx) => Positioned(
        left: left,
        top: top,
        width: cardWidth,
        child: IgnorePointer(
          child: Material(
            color: Colors.transparent,
            child: widget.previewBuilder(overlayCtx),
          ),
        ),
      ),
    );
    overlay.insert(_overlayEntry!);
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => _onEnter(),
      onExit: (_) => _cancelAndDismiss(),
      child: Listener(
        onPointerDown: (_) => _cancelAndDismiss(),
        child: widget.child,
      ),
    );
  }
}

class _DayHoverPreviewCard extends StatelessWidget {
  const _DayHoverPreviewCard({
    required this.venueName,
    required this.dayIst,
    required this.dayEvents,
  });

  final String venueName;
  final DateTime dayIst;
  final List<StaffCalendarEvent> dayEvents;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Container(
      key: const Key('calendar_hover_preview_card'),
      padding: EdgeInsets.all(s.md),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: r.mdBorder,
        border: Border.all(
          color: dayEvents.isEmpty ? c.success : c.danger,
          width: 1.5,
        ),
        boxShadow: context.elevation.e3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  formatDateIst(dayIst, includeYear: true),
                  style: t.body.semibold,
                ),
              ),
              StatusPill(
                label: dayEvents.isEmpty
                    ? 'Available'
                    : '${dayEvents.length} slot(s)',
                tone:
                    dayEvents.isEmpty ? StatusTone.success : StatusTone.danger,
              ),
            ],
          ),
          SizedBox(height: s.xxs),
          Text(venueName, style: t.caption.withColor(c.inkMuted)),
          SizedBox(height: s.xs),
          Divider(color: c.line, height: 1),
          SizedBox(height: s.xs),
          if (dayEvents.isEmpty)
            Text(
              'No bookings or blocks scheduled. Available all day.',
              style: t.caption.withColor(c.successInk),
            )
          else ...[
            for (final ev in dayEvents.take(4)) ...[
              Padding(
                padding: EdgeInsets.only(bottom: s.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            ev.title,
                            style: t.caption.semibold,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        SizedBox(width: s.xs),
                        Text(
                          ev.colorKey.label,
                          style: t.overline.semibold.withColor(
                            _slotVisualStyle(c, ev.colorKey).ink,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      formatDateTimeRangeIst(ev.startsAtUtc, ev.endsAtUtc),
                      style: t.overline.tabular.withColor(c.inkMuted),
                    ),
                  ],
                ),
              ),
            ],
            if (dayEvents.length > 4)
              Text(
                '+${dayEvents.length - 4} additional slot(s)',
                style: t.overline.semibold.withColor(c.brassInk),
              ),
          ],
        ],
      ),
    );
  }
}

class _SlotHoverPreviewCard extends StatelessWidget {
  const _SlotHoverPreviewCard({
    required this.event,
    required this.venue,
    required this.booking,
  });

  final StaffCalendarEvent event;
  final VenueSummaryDto venue;
  final StaffConsoleBooking? booking;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final style = _slotVisualStyle(c, event.colorKey);
    final purpose = booking?.purpose.trim() ?? '';
    final notes = event.notes?.trim() ?? '';
    final description = purpose.isNotEmpty
        ? purpose
        : (notes.isNotEmpty
            ? notes
            : 'Scheduled campus reservation at ${venue.name}.');
    final requester =
        booking?.renterName ?? event.renterName ?? 'Institute / Staff';

    return Container(
      key: const Key('calendar_hover_preview_card'),
      padding: EdgeInsets.all(s.md),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: r.mdBorder,
        border: Border.all(color: style.border, width: 1.5),
        boxShadow: context.elevation.e3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  event.title,
                  style: t.body.semibold,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(width: s.xs),
              StatusPill(
                label: event.colorKey.label,
                tone: style.tone,
              ),
            ],
          ),
          SizedBox(height: s.xxs),
          Text(
            formatDateTimeRangeIst(event.startsAtUtc, event.endsAtUtc),
            style: t.caption.tabular.withColor(c.inkMuted),
          ),
          SizedBox(height: s.xs),
          Divider(color: c.line, height: 1),
          SizedBox(height: s.xs),
          Text(
            description,
            style: t.caption,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          SizedBox(height: s.xs),
          Text(
            'Requester: $requester',
            style: t.overline.semibold.withColor(c.inkMuted),
          ),
          if (booking != null)
            Text(
              'Org: ${booking!.organisationName} · ${booking!.attendees} attendees',
              style: t.overline.withColor(c.inkMuted),
            ),
          if (event.reference != null)
            Text(
              'Ref: ${event.reference}',
              style: t.overline.tabular.withColor(c.brassInk),
            ),
        ],
      ),
    );
  }
}

class _VenueCoverThumbnail extends StatelessWidget {
  const _VenueCoverThumbnail({required this.venue});

  final VenueSummaryDto venue;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final rawUrl = venue.coverMedia.cardUrl.trim().isNotEmpty
        ? venue.coverMedia.cardUrl.trim()
        : venue.coverMedia.thumbUrl.trim();
    if (rawUrl.startsWith('http://') ||
        rawUrl.startsWith('https://') ||
        rawUrl.startsWith('asset://')) {
      return SjbNetworkImage(
        url: rawUrl,
        blurhash: venue.coverMedia.blurhash,
      );
    }
    return Image.asset(
      staffVenueCardAsset(
        venue.slug.isNotEmpty ? venue.slug : venue.id,
        venueName: venue.name,
      ),
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => ColoredBox(
        color: c.ivory100,
        child: Center(
          child: AppIcon(
            _categoryIconFor(venue.category),
            size: 28,
            color: c.brassInk,
          ),
        ),
      ),
    );
  }
}

AppIcons _categoryIconFor(String category) {
  final norm = category.trim().toLowerCase();
  if (norm.contains('seminar')) return AppIcons.seminarHall;
  if (norm.contains('gallery')) return AppIcons.gallery;
  if (norm.contains('sport') || norm.contains('stadium')) {
    return AppIcons.sports;
  }
  if (norm.contains('conference') || norm.contains('board')) {
    return AppIcons.conference;
  }
  if (norm.contains('outdoor')) return AppIcons.outdoor;
  return AppIcons.auditorium;
}

class _LegendChipBox extends StatelessWidget {
  const _LegendChipBox({
    required this.background,
    required this.border,
    required this.label,
    this.hatched = false,
  });

  final Color background;
  final Color border;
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
            color: background,
            borderRadius: context.radii.smBorder,
            border: Border.all(color: border),
          ),
          clipBehavior: Clip.antiAlias,
          child: hatched
              ? HatchedPattern(
                  color: border,
                  backgroundColor: background,
                  spacing: 4,
                )
              : null,
        ),
        SizedBox(width: context.space.xs),
        Text(label, style: context.text.caption),
      ],
    );
  }
}

class _SlotVisualStyle {
  const _SlotVisualStyle({
    required this.background,
    required this.border,
    required this.ink,
    required this.tone,
    this.hatched = false,
  });

  final Color background;
  final Color border;
  final Color ink;
  final StatusTone tone;
  final bool hatched;
}

_SlotVisualStyle _slotVisualStyle(AppColors c, CalendarColorKey key) {
  return switch (key) {
    CalendarColorKey.confirmed => _SlotVisualStyle(
        background: c.successSoft,
        border: c.success,
        ink: c.successInk,
        tone: StatusTone.success,
      ),
    CalendarColorKey.pendingHold => _SlotVisualStyle(
        background: c.warningSoft,
        border: c.warning,
        ink: c.warningInk,
        tone: StatusTone.warning,
        hatched: true,
      ),
    CalendarColorKey.internal => _SlotVisualStyle(
        background: c.infoSoft,
        border: c.royal,
        ink: c.royal,
        tone: StatusTone.info,
      ),
    CalendarColorKey.institutePriority => _SlotVisualStyle(
        background: c.saffron100,
        border: c.saffron600,
        ink: c.saffron700,
        tone: StatusTone.brass,
      ),
    CalendarColorKey.maintenance => _SlotVisualStyle(
        background: c.ivory100,
        border: c.inkMuted,
        ink: c.inkMuted,
        tone: StatusTone.neutral,
        hatched: true,
      ),
  };
}
