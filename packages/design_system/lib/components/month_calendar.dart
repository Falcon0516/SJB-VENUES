import 'dart:math' as math;

import 'package:design_system/components/buttons.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/colors.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

enum DayAvailabilityKind { available, limited, unavailable }

/// Calm month calendar with filled-circle navy date selection and availability dots (ref 2).
class MonthCalendar extends StatefulWidget {
  const MonthCalendar({
    required this.selectedDate,
    required this.onDateSelected,
    this.rangeEndDate,
    this.availabilityByDay = const {},
    this.firstDate,
    this.lastDate,
    super.key,
  });

  final DateTime? selectedDate;
  final DateTime? rangeEndDate;
  final ValueChanged<DateTime> onDateSelected;
  final Map<DateTime, DayAvailabilityKind> availabilityByDay;
  final DateTime? firstDate;
  final DateTime? lastDate;

  @override
  State<MonthCalendar> createState() => _MonthCalendarState();
}

class _MonthCalendarState extends State<MonthCalendar> {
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

  bool _isDisabled(DateTime day) {
    final d = _dayOnly(day);
    if (widget.firstDate != null && d.isBefore(_dayOnly(widget.firstDate!))) {
      return true;
    }
    if (widget.lastDate != null && d.isAfter(_dayOnly(widget.lastDate!))) {
      return true;
    }
    return widget.availabilityByDay[d] == DayAvailabilityKind.unavailable;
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
    final leadingBlanks = firstOfMonth.weekday - 1; // Monday = 0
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
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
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
              final disabled = _isDisabled(day);
              final isStart = _isSameDay(widget.selectedDate, day);
              final isEnd = _isSameDay(widget.rangeEndDate, day);
              final selected = isStart || isEnd;
              final inRange = _inRange(day);
              final availability = widget.availabilityByDay[_dayOnly(day)];

              Color? dotColor;
              if (availability == DayAvailabilityKind.available) {
                dotColor = selected ? c.brass500 : c.success;
              } else if (availability == DayAvailabilityKind.limited) {
                dotColor = c.warning;
              }

              return Semantics(
                button: !disabled,
                selected: selected,
                label: '${DateFormat('d MMMM yyyy').format(day)}'
                    '${disabled ? ', unavailable' : ''}',
                child: InkWell(
                  onTap: disabled ? null : () => widget.onDateSelected(day),
                  borderRadius: r.fullBorder,
                  child: Container(
                    decoration: BoxDecoration(
                      color: inRange && !selected
                          ? c.brass100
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
                          child: AnimatedContainer(
                            duration: context.motionPrefs.reduceMotion
                                ? Duration.zero
                                : context.motion.fast,
                            curve: context.motion.curveEmphasizedDecel,
                            width: diameter,
                            height: diameter,
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: selected ? c.navy900 : Colors.transparent,
                              shape: BoxShape.circle,
                              border: selected
                                  ? Border.all(
                                      color: c.saffron400,
                                      width: 1.5,
                                    )
                                  : null,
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
