import 'dart:math' as math;

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Quiet Atrium month calendar extending [MonthCalendar]'s visual language
/// with range highlights and disabled-date tap explanations ("Beyond the 30-day booking window").
class SlotCalendarPicker extends StatefulWidget {
  const SlotCalendarPicker({
    required this.selectedDate,
    required this.onDateSelected,
    required this.disabledReasonResolver,
    this.rangeEndDate,
    this.availabilityByDay = const <DateTime, DayAvailabilityKind>{},
    this.onDisabledDateTap,
    super.key,
  });

  final DateTime? selectedDate;
  final DateTime? rangeEndDate;
  final ValueChanged<DateTime> onDateSelected;
  final String? Function(DateTime day) disabledReasonResolver;
  final Map<DateTime, DayAvailabilityKind> availabilityByDay;
  final void Function(DateTime day, String reason)? onDisabledDateTap;

  @override
  State<SlotCalendarPicker> createState() => _SlotCalendarPickerState();
}

class _SlotCalendarPickerState extends State<SlotCalendarPicker> {
  late DateTime _displayedMonth;

  static final DateFormat _monthFormat = DateFormat('MMMM yyyy');
  static const List<String> _weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  void initState() {
    super.initState();
    final base = widget.selectedDate ?? DateTime.now();
    _displayedMonth = DateTime(base.year, base.month);
  }

  DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  bool _isSameDay(DateTime? a, DateTime b) =>
      a != null && a.year == b.year && a.month == b.month && a.day == b.day;

  bool _inRange(DateTime day) {
    if (widget.selectedDate == null || widget.rangeEndDate == null) {
      return false;
    }
    final d = _dayOnly(day);
    final s = _dayOnly(widget.selectedDate!);
    final e = _dayOnly(widget.rangeEndDate!);
    return !d.isBefore(s) && !d.isAfter(e);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final firstOfMonth = DateTime(_displayedMonth.year, _displayedMonth.month);
    final daysInMonth =
        DateUtils.getDaysInMonth(_displayedMonth.year, _displayedMonth.month);
    final leadingBlanks = firstOfMonth.weekday - 1;
    final totalCells = ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;
    final textScale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5);
    final circleScale = textScale.clamp(1.0, 1.35);

    return Container(
      padding: EdgeInsets.all(s.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: r.mdBorder,
        border: Border.all(color: c.line),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _monthFormat.format(_displayedMonth),
                  style: t.h3,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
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
                  child: Center(
                    child: Text(w, style: t.caption.semibold),
                  ),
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
              childAspectRatio: textScale > 1.1 ? (1 / circleScale) : 1.0,
            ),
            itemBuilder: (context, index) {
              final dayNumber = index - leadingBlanks + 1;
              if (dayNumber < 1 || dayNumber > daysInMonth) {
                return const SizedBox.shrink();
              }
              final day = DateTime(
                _displayedMonth.year,
                _displayedMonth.month,
                dayNumber,
              );
              final disabledReason = widget.disabledReasonResolver(day);
              final disabled = disabledReason != null;
              final isStart = _isSameDay(widget.selectedDate, day);
              final isEnd = _isSameDay(widget.rangeEndDate, day);
              final isToday = _isSameDay(DateTime.now(), day);
              final selected = isStart || isEnd;
              final inRange = _inRange(day);
              final availability = widget.availabilityByDay[_dayOnly(day)];

              Color? dotColor;
              if (availability == DayAvailabilityKind.available) {
                dotColor = selected ? c.saffron400 : c.success;
              } else if (availability == DayAvailabilityKind.limited) {
                dotColor = c.warning;
              } else if (isToday) {
                dotColor = c.saffron400;
              }

              return Semantics(
                button: true,
                selected: selected,
                label: '${DateFormat('d MMMM yyyy').format(day)}'
                    '${disabled ? ', $disabledReason' : ''}',
                child: InkWell(
                  onTap: () {
                    if (disabled) {
                      widget.onDisabledDateTap?.call(day, disabledReason);
                    } else {
                      widget.onDateSelected(day);
                    }
                  },
                  borderRadius: r.fullBorder,
                  child: Container(
                    decoration: BoxDecoration(
                      color: inRange && !selected
                          ? c.saffron100
                          : Colors.transparent,
                      shape: inRange && !selected
                          ? BoxShape.rectangle
                          : BoxShape.circle,
                      borderRadius: inRange && !selected ? r.smBorder : null,
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final diameter = math.min(
                          40 * circleScale,
                          constraints.biggest.shortestSide,
                        );
                        return Center(
                          child: Container(
                            width: diameter,
                            height: diameter,
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: selected ? c.navy900 : Colors.transparent,
                              shape: BoxShape.circle,
                              border: selected
                                  ? Border.all(color: c.saffron400, width: 1.5)
                                  : (isToday && !disabled
                                      ? Border.all(
                                          color: c.saffron400
                                              .withValues(alpha: 0.6),
                                        )
                                      : null),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '$dayNumber',
                                    style: t.body.tabular.withColor(
                                      selected
                                          ? c.onNavy
                                          : (disabled
                                              ? c.inkMuted.withValues(
                                                  alpha:
                                                      AppColors.disabledOpacity,
                                                )
                                              : c.ink),
                                    ),
                                  ),
                                  if (dotColor != null && !disabled)
                                    Container(
                                      width: 4,
                                      height: 4,
                                      margin: const EdgeInsets.only(top: 2),
                                      decoration: BoxDecoration(
                                        color: dotColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
