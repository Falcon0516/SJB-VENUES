import 'package:core/core.dart';
import 'package:design_system/components/inputs.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/motion/hatch_painter.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';

@immutable
class BookedSlotRange {
  const BookedSlotRange({
    required this.startHour,
    required this.endHour,
    this.isPendingHold = false,
    this.label,
  });

  /// Hours in 24h decimal (e.g., 9.5 = 9:30 am, 13.0 = 1:00 pm).
  final double startHour;
  final double endHour;
  final bool isPendingHold;
  final String? label;
}

/// Interactive day-timeline slot picker (signature motif of The Quiet Atrium):
/// - Operating hours 08:00 to 20:00 (configurable)
/// - Booked & pending-hold slots rendered with architectural diagonal hatching
/// - Navy selection bar with brass edge handles snapping cleanly to 30-minute increments
/// - Keyboard & screen-reader accessible Start/End time dropdown controls
class DayTimelineSlotPicker extends StatefulWidget {
  const DayTimelineSlotPicker({
    required this.startHour,
    required this.endHour,
    required this.onRangeChanged,
    this.minHour = 8.0,
    this.maxHour = 20.0,
    this.minDurationHours = 1.0,
    this.bookedRanges = const [],
    this.currentHourIndicator,
    this.showAccessibleDropdowns = true,
    super.key,
  });

  final double startHour;
  final double endHour;
  final void Function(double startHour, double endHour) onRangeChanged;
  final double minHour;
  final double maxHour;
  final double minDurationHours;
  final List<BookedSlotRange> bookedRanges;
  final double? currentHourIndicator;
  final bool showAccessibleDropdowns;

  @override
  State<DayTimelineSlotPicker> createState() => _DayTimelineSlotPickerState();
}

class _DayTimelineSlotPickerState extends State<DayTimelineSlotPicker> {
  double _snapHalfHour(double h) => (h * 2).round() / 2.0;

  bool _overlapsBooked(double start, double end) {
    for (final b in widget.bookedRanges) {
      if (start < b.endHour && b.startHour < end) {
        return true;
      }
    }
    return false;
  }

  void _updateRange(double nextStart, double nextEnd) {
    final s = _snapHalfHour(nextStart).clamp(widget.minHour, widget.maxHour - widget.minDurationHours);
    final e = _snapHalfHour(nextEnd).clamp(s + widget.minDurationHours, widget.maxHour);
    if (_overlapsBooked(s, e)) return;
    if (s != widget.startHour || e != widget.endHour) {
      widget.onRangeChanged(s, e);
    }
  }

  String _formatHour(double h, {bool includeIst = false}) {
    final totalMins = (h * 60).round();
    final hour24 = totalMins ~/ 60;
    final mins = totalMins % 60;
    final period = hour24 >= 12 ? 'pm' : 'am';
    var hour12 = hour24 % 12;
    if (hour12 == 0) hour12 = 12;
    final minStr = mins.toString().padLeft(2, '0');
    return '$hour12:$minStr $period${includeIst ? ' IST' : ''}';
  }

  List<double> get _halfHourSteps {
    final steps = <double>[];
    for (var h = widget.minHour; h <= widget.maxHour; h += 0.5) {
      steps.add(h);
    }
    return steps;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final totalSpan = widget.maxHour - widget.minHour;
    final durationMinutes = ((widget.endHour - widget.startHour) * 60).round();
    final durationLabel = formatDuration(Duration(minutes: durationMinutes));
    final rangeLabel =
        '${_formatHour(widget.startHour)} to ${_formatHour(widget.endHour, includeIst: true)}';

    final startChoices = _halfHourSteps
        .where((h) => h <= widget.maxHour - widget.minDurationHours)
        .toList();
    final endChoices = _halfHourSteps
        .where((h) => h >= widget.startHour + widget.minDurationHours)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Live range and duration header
        Row(
          children: [
            Expanded(
              child: Text(rangeLabel, style: t.bodyLarge.semibold.tabular),
            ),
            Container(
              padding: EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xxs),
              decoration: BoxDecoration(
                color: c.brass100,
                borderRadius: r.fullBorder,
              ),
              child: Text(
                durationLabel,
                style: t.caption.semibold.tabular.withColor(c.ink),
              ),
            ),
          ],
        ),
        SizedBox(height: s.md),

        // Timeline track
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth <= 0 ? 320.0 : constraints.maxWidth;
            double xForHour(double h) =>
                ((h - widget.minHour) / totalSpan).clamp(0.0, 1.0) * width;
            double hourForDx(double dx) =>
                widget.minHour + (dx / width) * totalSpan;

            final leftPx = xForHour(widget.startHour);
            final rightPx = xForHour(widget.endHour);

            return Column(
              children: [
                SizedBox(
                  height: 76,
                  child: Stack(
                    children: [
                      // Hairline grid base
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            color: c.surface,
                            borderRadius: r.smBorder,
                            border: Border.all(color: c.line),
                          ),
                          child: Row(
                            children: [
                              for (var h = widget.minHour.toInt();
                                  h < widget.maxHour.toInt();
                                  h++)
                                Expanded(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      border: Border(
                                        right: BorderSide(
                                          color: c.line.withValues(alpha: 0.65),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),

                      // Booked & pending-hold hatched blocks
                      for (final b in widget.bookedRanges)
                        Positioned(
                          left: xForHour(b.startHour),
                          width: (xForHour(b.endHour) - xForHour(b.startHour))
                              .clamp(4.0, width),
                          top: 4,
                          bottom: 4,
                          child: Tooltip(
                            message: b.label ??
                                (b.isPendingHold ? 'Pending hold' : 'Booked'),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: HatchedPattern(
                                color: b.isPendingHold
                                    ? c.warning.withValues(alpha: 0.55)
                                    : c.inkMuted.withValues(alpha: 0.45),
                                backgroundColor: b.isPendingHold
                                    ? c.warningSoft
                                    : c.ivory100,
                              ),
                            ),
                          ),
                        ),

                      // Optional "now" line in brass
                      if (widget.currentHourIndicator != null &&
                          widget.currentHourIndicator! >= widget.minHour &&
                          widget.currentHourIndicator! <= widget.maxHour)
                        Positioned(
                          left: xForHour(widget.currentHourIndicator!) - 1,
                          top: 0,
                          bottom: 0,
                          child: Container(
                            width: 2,
                            color: c.brass500,
                          ),
                        ),

                      // Active navy selection bar with brass edge handles
                      Positioned(
                        left: leftPx,
                        width: (rightPx - leftPx).clamp(24.0, width),
                        top: 6,
                        bottom: 6,
                        child: GestureDetector(
                          onHorizontalDragUpdate: (details) {
                            final deltaHours = (details.delta.dx / width) * totalSpan;
                            final span = widget.endHour - widget.startHour;
                            final nextStart = _snapHalfHour(
                              widget.startHour + deltaHours,
                            ).clamp(widget.minHour, widget.maxHour - span);
                            _updateRange(nextStart, nextStart + span);
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: c.navy900,
                              borderRadius: r.smBorder,
                              border: Border.all(
                                color: c.isDark ? c.brass500 : c.navy900,
                              ),
                              boxShadow: context.elevation.e1,
                            ),
                            child: Stack(
                              children: [
                                Center(
                                  child: Text(
                                    durationLabel,
                                    style: t.caption.semibold.tabular
                                        .withColor(c.onNavy),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                // Left brass resize handle
                                Positioned(
                                  left: 0,
                                  top: 0,
                                  bottom: 0,
                                  width: 18,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onHorizontalDragUpdate: (details) {
                                      final pointerHour = hourForDx(
                                        leftPx + details.localPosition.dx,
                                      );
                                      _updateRange(pointerHour, widget.endHour);
                                    },
                                    child: Center(
                                      child: Container(
                                        width: 3,
                                        height: 28,
                                        decoration: BoxDecoration(
                                          color: c.brass500,
                                          borderRadius: r.fullBorder,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                // Right brass resize handle
                                Positioned(
                                  right: 0,
                                  top: 0,
                                  bottom: 0,
                                  width: 18,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onHorizontalDragUpdate: (details) {
                                      final pointerHour = hourForDx(
                                        rightPx + details.delta.dx,
                                      );
                                      _updateRange(
                                        widget.startHour,
                                        pointerHour,
                                      );
                                    },
                                    child: Center(
                                      child: Container(
                                        width: 3,
                                        height: 28,
                                        decoration: BoxDecoration(
                                          color: c.brass500,
                                          borderRadius: r.fullBorder,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: s.xs),
                // Hour ruler ticks
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var h = widget.minHour.toInt();
                        h <= widget.maxHour.toInt();
                        h += width < 380 ? 3 : 2)
                      Flexible(
                        child: Text(
                          '${h.toString().padLeft(2, '0')}:00',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.caption.tabular.copyWith(fontSize: 11),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),

        // Legend
        SizedBox(height: s.sm),
        Wrap(
          spacing: s.md,
          runSpacing: s.xs,
          children: [
            _TimelineLegendItem(color: c.navy900, label: 'Selected slot'),
            _TimelineLegendItem(
              color: c.ivory100,
              label: 'Unavailable',
              hatched: true,
            ),
            _TimelineLegendItem(
              color: c.brassInk,
              label: '30 min snap',
              icon: AppIcons.sliders,
            ),
          ],
        ),

        if (widget.showAccessibleDropdowns) ...[
          SizedBox(height: s.md),
          Row(
            children: [
              Expanded(
                child: AppDropdown<double>(
                  label: 'Start time',
                  items: startChoices,
                  value: startChoices.contains(widget.startHour)
                      ? widget.startHour
                      : null,
                  itemLabel: _formatHour,
                  onChanged: (next) {
                    if (next == null) return;
                    final nextEnd = widget.endHour <= next + widget.minDurationHours
                        ? next + widget.minDurationHours
                        : widget.endHour;
                    _updateRange(next, nextEnd);
                  },
                ),
              ),
              SizedBox(width: s.md),
              Expanded(
                child: AppDropdown<double>(
                  label: 'End time',
                  items: endChoices,
                  value: endChoices.contains(widget.endHour)
                      ? widget.endHour
                      : null,
                  itemLabel: (h) => _formatHour(h, includeIst: true),
                  onChanged: (next) {
                    if (next == null) return;
                    _updateRange(widget.startHour, next);
                  },
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _TimelineLegendItem extends StatelessWidget {
  const _TimelineLegendItem({
    required this.color,
    required this.label,
    this.hatched = false,
    this.icon,
  });

  final Color color;
  final String label;
  final bool hatched;
  final AppIcons? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null)
          AppIcon(icon!, size: 13, color: color)
        else
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: c.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: hatched
                ? HatchedPattern(
                    color: c.inkMuted.withValues(alpha: 0.5),
                    backgroundColor: c.ivory100,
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
