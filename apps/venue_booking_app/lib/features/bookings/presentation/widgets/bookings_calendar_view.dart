import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/booking_flow_assets.dart';
import 'package:venue_booking_app/features/splash/presentation/widgets/atrium_asset_video.dart';

/// Month calendar view for Bookings with status-coloured dots per day
/// and tap-to-filter event cards below.
class BookingsCalendarView extends StatefulWidget {
  const BookingsCalendarView({
    required this.bookings,
    required this.selectedDay,
    required this.onDaySelected,
    required this.onOpenBooking,
    super.key,
  });

  final List<BookingSummaryDto> bookings;
  final DateTime? selectedDay;
  final ValueChanged<DateTime> onDaySelected;
  final ValueChanged<String> onOpenBooking;

  @override
  State<BookingsCalendarView> createState() => _BookingsCalendarViewState();
}

class _BookingsCalendarViewState extends State<BookingsCalendarView> {
  late DateTime _displayedMonth;
  static final DateFormat _monthFmt = DateFormat('MMMM yyyy');
  static const List<String> _weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  void initState() {
    super.initState();
    final base = widget.selectedDay ?? DateTime.now();
    _displayedMonth = DateTime(base.year, base.month);
  }

  DateTime _dayKey(DateTime dt) {
    final ist = toIstWallClock(dt);
    return DateTime(ist.year, ist.month, ist.day);
  }

  Color _dotColorForStatus(AppColors c, BookingStatus status) => switch (status) {
        BookingStatus.confirmed || BookingStatus.completed => c.success,
        BookingStatus.approved || BookingStatus.paymentPending => c.brass500,
        BookingStatus.requested ||
        BookingStatus.underReview ||
        BookingStatus.needsChanges =>
          c.warning,
        BookingStatus.cancelled || BookingStatus.rejected => c.danger,
        BookingStatus.draft || BookingStatus.expired => c.inkMuted,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final byDay = <DateTime, List<BookingSummaryDto>>{};
    for (final b in widget.bookings) {
      final k = _dayKey(b.startsAtUtc);
      byDay.putIfAbsent(k, () => <BookingSummaryDto>[]).add(b);
    }

    final activeDay = widget.selectedDay ??
        (widget.bookings.isNotEmpty
            ? _dayKey(widget.bookings.first.startsAtUtc)
            : DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day));

    final dayEvents = byDay[activeDay] ?? const <BookingSummaryDto>[];

    final firstOfMonth = DateTime(_displayedMonth.year, _displayedMonth.month);
    final daysInMonth =
        DateUtils.getDaysInMonth(_displayedMonth.year, _displayedMonth.month);
    final leadingBlanks = firstOfMonth.weekday - 1;
    final totalCells = ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: EdgeInsets.all(s.md),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: r.mdBorder,
            border: Border.all(color: c.line),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(_monthFmt.format(_displayedMonth), style: t.h3),
                  ),
                  AppIconButton(
                    icon: AppIcons.chevronLeft,
                    tooltip: 'Previous month',
                    onPressed: () {
                      setState(() {
                        _displayedMonth = DateTime(
                          _displayedMonth.year,
                          _displayedMonth.month - 1,
                        );
                      });
                    },
                  ),
                  AppIconButton(
                    icon: AppIcons.chevronRight,
                    tooltip: 'Next month',
                    onPressed: () {
                      setState(() {
                        _displayedMonth = DateTime(
                          _displayedMonth.year,
                          _displayedMonth.month + 1,
                        );
                      });
                    },
                  ),
                ],
              ),
              SizedBox(height: s.sm),
              Row(
                children: [
                  for (final w in _weekdays)
                    Expanded(
                      child: Center(child: Text(w, style: t.caption.semibold)),
                    ),
                ],
              ),
              SizedBox(height: s.xs),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: totalCells,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: s.xxs,
                  crossAxisSpacing: s.xxs,
                ),
                itemBuilder: (context, index) {
                  final dayNum = index - leadingBlanks + 1;
                  if (dayNum < 1 || dayNum > daysInMonth) {
                    return const SizedBox.shrink();
                  }
                  final day = DateTime(
                    _displayedMonth.year,
                    _displayedMonth.month,
                    dayNum,
                  );
                  final isSelected = day.year == activeDay.year &&
                      day.month == activeDay.month &&
                      day.day == activeDay.day;
                  final events = byDay[day] ?? const <BookingSummaryDto>[];

                  return InkWell(
                    onTap: () => widget.onDaySelected(day),
                    borderRadius: r.fullBorder,
                    child: Center(
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: isSelected ? c.navy900 : Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '$dayNum',
                              style: t.body.tabular.withColor(
                                isSelected ? c.onNavy : c.ink,
                              ),
                            ),
                            if (events.isNotEmpty)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (final ev in events.take(3))
                                    Container(
                                      width: 5,
                                      height: 5,
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? c.brass500
                                            : _dotColorForStatus(c, ev.status),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        SizedBox(height: s.lg),
        OpenSection(
          title: DateFormat('EEE, d MMM yyyy').format(activeDay),
          showTopRule: false,
          child: dayEvents.isEmpty
              ? EmptyStateView(
                  title: 'No bookings on this date',
                  message: 'Tap another highlighted date on the calendar above.',
                  icon: AppIcons.calendar,
                  illustration: AtriumEmptyIllustration(
                    objectAssetPath: A08Assets.objectCard('calendar_block'),
                    height: 112,
                  ),
                )
              : Column(
                  children: [
                    for (final b in dayEvents) ...[
                      LinenCard(
                        child: InkWell(
                          onTap: () => widget.onOpenBooking(b.id),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          b.referenceCode,
                                          style: t.caption.semibold.tabular,
                                        ),
                                        SizedBox(width: s.xs),
                                        BookingStatusPill(status: b.status),
                                      ],
                                    ),
                                    SizedBox(height: s.xxs),
                                    Text(b.eventName, style: t.bodyLarge.semibold),
                                    Text(
                                      '${b.venueName} · ${formatDateTimeRangeIst(b.startsAtUtc, b.endsAtUtc)}',
                                      style: t.caption.tabular,
                                    ),
                                  ],
                                ),
                              ),
                              AppIcon(
                                AppIcons.chevronRight,
                                size: 18,
                                color: c.inkMuted,
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(height: s.sm),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}
