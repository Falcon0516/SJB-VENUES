import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';

/// Row 3 analytics section (deferred-loaded per `13_APP_B` §1):
/// - Weekday × hour utilisation heatmap
/// - Left-to-right animated revenue line chart with direct labels
/// - Recent activity feed
class DashboardAnalyticsSection extends StatelessWidget {
  const DashboardAnalyticsSection({
    required this.data,
    required this.onOpenBooking,
    super.key,
  });

  final StaffDashboardRichData data;
  final ValueChanged<String> onOpenBooking;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final isExpanded = context.isExpanded;

    if (!isExpanded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HeatmapSection(cells: data.heatmap),
          SizedBox(height: s.lg),
          _RevenueChartSection(series: data.revenueSeries),
          SizedBox(height: s.lg),
          _RecentActivitySection(
            items: data.recentActivity,
            onOpenBooking: onOpenBooking,
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 6,
              child: _HeatmapSection(cells: data.heatmap),
            ),
            SizedBox(width: s.lg),
            Expanded(
              flex: 5,
              child: _RevenueChartSection(series: data.revenueSeries),
            ),
          ],
        ),
        SizedBox(height: s.xl),
        _RecentActivitySection(
          items: data.recentActivity,
          onOpenBooking: onOpenBooking,
        ),
      ],
    );
  }
}

class _HeatmapSection extends StatefulWidget {
  const _HeatmapSection({required this.cells});
  final List<HeatmapCellData> cells;

  @override
  State<_HeatmapSection> createState() => _HeatmapSectionState();
}

class _HeatmapSectionState extends State<_HeatmapSection>
    with SingleTickerProviderStateMixin {
  HeatmapCellData? _selectedCell;
  late final AnimationController _waveController;

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _hours = [8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19];

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    )..forward();
  }

  @override
  void dispose() {
    _waveController.dispose();
    super.dispose();
  }

  /// Luminance-stepped saffron ramp (UIUX §7.2): colour-blind-safe via
  /// monotonic luminance contrast steps rather than hue differences.
  Color _saffronRampColor(AppColors c, double intensity) {
    if (intensity <= 0.01) return c.canvasRecessed;
    final steps = c.isDark
        ? <Color>[
            c.canvasRecessed,
            c.saffron700.withValues(alpha: 0.45),
            c.saffron600.withValues(alpha: 0.72),
            c.saffron500,
            c.saffron300,
          ]
        : <Color>[
            c.canvasRecessed,
            c.saffron300.withValues(alpha: 0.55),
            c.saffron400,
            c.saffron500,
            c.saffron700,
          ];
    if (intensity <= 0.25) return steps[1];
    if (intensity <= 0.50) return steps[2];
    if (intensity <= 0.75) return steps[3];
    return steps[4];
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final reduce = context.motionPrefs.reduceMotion;

    HeatmapCellData cellFor(int d, int h) {
      for (final cell in widget.cells) {
        if (cell.weekday == d && cell.hour == h) return cell;
      }
      return HeatmapCellData(
        weekday: d,
        hour: h,
        bookingCount: 0,
        intensity: 0,
      );
    }

    return OpenSection(
      title: 'Utilisation by weekday & hour',
      subtitle: _selectedCell == null
          ? 'IST campus operating hours (tap or hover a cell for details).'
          : '${_weekdays[_selectedCell!.weekday]} at ${_selectedCell!.hour}:00 IST — '
              '${formatPlural(_selectedCell!.bookingCount, 'active booking')}',
      child: LinenCard(
        padding: EdgeInsets.all(s.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const SizedBox(width: 40),
                for (final h in _hours)
                  Expanded(
                    child: Center(
                      child: Text(
                        '$h',
                        style: t.overline.tabular,
                      ),
                    ),
                  ),
              ],
            ),
            SizedBox(height: s.xs),
            RepaintBoundary(
              child: AnimatedBuilder(
                animation: _waveController,
                builder: (context, _) {
                  return Column(
                    children: [
                      for (var d = 0; d < 7; d++)
                        Padding(
                          padding: EdgeInsets.only(bottom: s.xxs),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 40,
                                child: Text(
                                  _weekdays[d],
                                  style: t.caption.semibold,
                                ),
                              ),
                              for (var hIdx = 0; hIdx < _hours.length; hIdx++)
                                Expanded(
                                  child: Builder(
                                    builder: (context) {
                                      final h = _hours[hIdx];
                                      final cell = cellFor(d, h);
                                      final fillColor =
                                          _saffronRampColor(c, cell.intensity);
                                      final isSelected =
                                          _selectedCell?.weekday == d &&
                                              _selectedCell?.hour == h;
                                      final waveStart =
                                          ((d + hIdx) / 18.0) * 0.55;
                                      final cellT = reduce
                                          ? 1.0
                                          : ((_waveController.value -
                                                      waveStart) /
                                                  0.45)
                                              .clamp(0.0, 1.0);
                                      final eased = context
                                          .motion.curveEmphasizedDecel
                                          .transform(cellT);
                                      return Tooltip(
                                        message:
                                            '${_weekdays[d]} ${h.toString().padLeft(2, '0')}:00 IST · ${formatPlural(cell.bookingCount, 'booking')}',
                                        child: InkWell(
                                          onTap: () => setState(
                                            () => _selectedCell = cell,
                                          ),
                                          child: Transform.scale(
                                            scale: 0.85 + 0.15 * eased,
                                            child: Opacity(
                                              opacity: eased,
                                              child: Container(
                                                height: 22,
                                                margin:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 1.5,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: fillColor,
                                                  borderRadius: r.smBorder,
                                                  border: Border.all(
                                                    color: isSelected
                                                        ? c.navy900
                                                        : c.line.withValues(
                                                            alpha: 0.5,
                                                          ),
                                                    width:
                                                        isSelected ? 1.5 : 0.75,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            SizedBox(height: s.xs),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text('Quiet', style: t.caption.withColor(c.inkMuted)),
                SizedBox(width: s.xs),
                for (final step in const [0.0, 0.2, 0.45, 0.7, 1.0])
                  Container(
                    width: 14,
                    height: 10,
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    decoration: BoxDecoration(
                      color: _saffronRampColor(c, step),
                      borderRadius: BorderRadius.circular(2),
                      border: Border.all(color: c.line.withValues(alpha: 0.5)),
                    ),
                  ),
                SizedBox(width: s.xs),
                Text('Peak', style: t.caption.withColor(c.inkMuted)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RevenueChartSection extends StatefulWidget {
  const _RevenueChartSection({required this.series});
  final List<RevenuePointData> series;

  @override
  State<_RevenueChartSection> createState() => _RevenueChartSectionState();
}

class _RevenueChartSectionState extends State<_RevenueChartSection>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  int? _hoveredIdx;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.standard.hero,
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final reduce = context.motionPrefs.reduceMotion;

    final activePoint =
        _hoveredIdx != null && _hoveredIdx! < widget.series.length
            ? widget.series[_hoveredIdx!]
            : (widget.series.isNotEmpty ? widget.series.last : null);

    return OpenSection(
      title: 'Monthly revenue trend',
      subtitle: activePoint == null
          ? 'Net revenue excluding refundable security deposits.'
          : '${activePoint.label}: ${formatInrFromPaise(activePoint.netPaise)} net (${formatInrFromPaise(activePoint.grossPaise)} gross)',
      child: LinenCard(
        padding: EdgeInsets.all(s.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 170,
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final progress = reduce
                        ? 1.0
                        : context.motion.curveStandard
                            .transform(_controller.value);
                    return LayoutBuilder(
                      builder: (context, constraints) {
                        return GestureDetector(
                          onTapDown: (details) => _selectNearest(
                            details.localPosition.dx,
                            constraints.maxWidth,
                          ),
                          child: MouseRegion(
                            onHover: (event) => _selectNearest(
                              event.localPosition.dx,
                              constraints.maxWidth,
                            ),
                            onExit: (_) => setState(() => _hoveredIdx = null),
                            child: CustomPaint(
                              painter: _RevenueLinePainter(
                                series: widget.series,
                                progress: progress,
                                lineColor: c.saffron500,
                                secondaryColor: c.royal,
                                gridColor: c.line,
                                surfaceColor: c.surface,
                                selectedIndex: _hoveredIdx,
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
            SizedBox(height: s.xs),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < widget.series.length; i++)
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          widget.series[i].label,
                          style: t.caption.semibold,
                          textAlign: TextAlign.center,
                        ),
                        Text(
                          formatInrCompactFromPaise(widget.series[i].netPaise),
                          style: t.caption.tabular.withColor(c.inkMuted),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _selectNearest(double dx, double width) {
    if (widget.series.length < 2 || width <= 0) return;
    final ratio = (dx / width).clamp(0.0, 1.0);
    final idx = (ratio * (widget.series.length - 1)).round();
    if (idx != _hoveredIdx) {
      setState(() => _hoveredIdx = idx);
    }
  }
}

class _RevenueLinePainter extends CustomPainter {
  const _RevenueLinePainter({
    required this.series,
    required this.progress,
    required this.lineColor,
    required this.secondaryColor,
    required this.gridColor,
    required this.surfaceColor,
    this.selectedIndex,
  });

  final List<RevenuePointData> series;
  final double progress;
  final Color lineColor;
  final Color secondaryColor;
  final Color gridColor;
  final Color surfaceColor;
  final int? selectedIndex;

  @override
  void paint(Canvas canvas, Size size) {
    if (series.isEmpty) return;
    const padH = 16.0;
    const padV = 16.0;
    final plotW = (size.width - padH * 2).clamp(1.0, size.width);
    final plotH = (size.height - padV * 2).clamp(1.0, size.height);

    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.7)
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = padV + (plotH / 3) * i;
      canvas.drawLine(
        Offset(padH, y),
        Offset(size.width - padH, y),
        gridPaint,
      );
    }

    var maxPaise = 1;
    for (final pt in series) {
      maxPaise = math.max(maxPaise, pt.grossPaise);
    }

    Offset pointFor(int idx, int val) {
      final x = series.length == 1
          ? padH + plotW / 2
          : padH + (idx / (series.length - 1)) * plotW;
      final norm = (val / maxPaise).clamp(0.0, 1.0);
      final y = padV + plotH * (1 - norm);
      return Offset(x, y);
    }

    final netPath = Path();
    final grossPath = Path();
    for (var i = 0; i < series.length; i++) {
      final pt = pointFor(i, series[i].netPaise);
      final grossPt = pointFor(i, series[i].grossPaise);
      if (i == 0) {
        netPath.moveTo(pt.dx, pt.dy);
        grossPath.moveTo(grossPt.dx, grossPt.dy);
      } else {
        netPath.lineTo(pt.dx, pt.dy);
        grossPath.lineTo(grossPt.dx, grossPt.dy);
      }
    }

    // Dashed Midnight Navy / Royal reference line for gross receipts (UIUX §7.2)
    final refPaint = Paint()
      ..color = secondaryColor.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (final metric in grossPath.computeMetrics()) {
      final totalLen = metric.length * progress;
      const dashLen = 5.0;
      const gapLen = 4.0;
      var distance = 0.0;
      while (distance < totalLen) {
        final end = math.min(distance + dashLen, totalLen);
        canvas.drawPath(metric.extractPath(distance, end), refPaint);
        distance += dashLen + gapLen;
      }
    }

    final strokePaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final metric in netPath.computeMetrics()) {
      final seg = metric.extractPath(0, metric.length * progress);
      canvas.drawPath(seg, strokePaint);
    }

    // Draw data dots and optional crosshair
    if (progress > 0.85) {
      for (var i = 0; i < series.length; i++) {
        final pt = pointFor(i, series[i].netPaise);
        final isSelected = selectedIndex == i;
        if (isSelected) {
          canvas.drawLine(
            Offset(pt.dx, padV),
            Offset(pt.dx, padV + plotH),
            Paint()
              ..color = secondaryColor
              ..strokeWidth = 1.25,
          );
        }
        canvas
          ..drawCircle(pt, isSelected ? 6 : 4, Paint()..color = secondaryColor)
          ..drawCircle(pt, isSelected ? 3 : 2, Paint()..color = surfaceColor);
      }
    }
  }

  @override
  bool shouldRepaint(_RevenueLinePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.series != series;
}

class _RecentActivitySection extends StatelessWidget {
  const _RecentActivitySection({
    required this.items,
    required this.onOpenBooking,
  });

  final List<StaffTimelineEntry> items;
  final ValueChanged<String> onOpenBooking;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;
    final r = context.radii;

    return OpenSection(
      title: 'Recent activity',
      subtitle: 'Latest approvals, submissions, notes, and payments.',
      child: items.isEmpty
          ? const EmptyStateView(
              title: 'No recent activity',
              message: 'New booking events and decisions appear here.',
            )
          : Container(
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: r.mdBorder,
                border: Border.all(color: c.line),
              ),
              padding: EdgeInsets.all(s.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    _ClickableTimelineRow(
                      entry: items[i],
                      isLast: i == items.length - 1,
                      onTap: items[i].bookingId != null &&
                              items[i].bookingId!.isNotEmpty
                          ? () => onOpenBooking(items[i].bookingId!)
                          : null,
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _ClickableTimelineRow extends StatelessWidget {
  const _ClickableTimelineRow({
    required this.entry,
    required this.isLast,
    this.onTap,
  });

  final StaffTimelineEntry entry;
  final bool isLast;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final subtitle = [
      if (entry.actorName != null) entry.actorName!,
      if (entry.note != null && entry.note!.isNotEmpty) entry.note!,
    ].join(' · ');

    return InkWell(
      onTap: onTap,
      borderRadius: context.radii.smBorder,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: s.xs, horizontal: s.xs),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 20,
                child: Column(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      margin: const EdgeInsets.only(top: 5),
                      decoration: BoxDecoration(
                        color: c.brass500,
                        shape: BoxShape.circle,
                        border: Border.all(color: c.brassInk, width: 1.5),
                      ),
                    ),
                    if (!isLast)
                      Expanded(
                        child: Container(
                          width: 1.5,
                          color: c.line,
                          margin: const EdgeInsets.only(top: 4),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(width: s.sm),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(bottom: isLast ? 0 : s.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              entry.title,
                              style: t.body.semibold,
                            ),
                          ),
                          SizedBox(width: s.sm),
                          Text(
                            formatRelativeTime(entry.occurredAtUtc),
                            style: t.caption.withColor(c.inkMuted),
                          ),
                          if (onTap != null) ...[
                            SizedBox(width: s.xs),
                            AppIcon(
                              AppIcons.chevronRight,
                              size: 16,
                              color: c.inkMuted,
                            ),
                          ],
                        ],
                      ),
                      if (subtitle.isNotEmpty) ...[
                        SizedBox(height: s.xxs),
                        Text(
                          subtitle,
                          style: t.caption.withColor(c.inkMuted),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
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
