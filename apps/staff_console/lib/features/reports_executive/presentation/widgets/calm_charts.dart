import 'dart:math' as math;

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:staff_console/features/reports_executive/domain/reports_models.dart';

/// Calm bar chart with direct value labels, subtle horizontal gridlines,
/// and restricted navy + brass palette (prompt 14 §5 & blueprint §17).
class CalmBarChart extends StatelessWidget {
  const CalmBarChart({
    required this.bars,
    this.height = 220,
    this.primaryLegend,
    this.secondaryLegend,
    super.key,
  });

  final List<ReportChartBar> bars;
  final double height;
  final String? primaryLegend;
  final String? secondaryLegend;

  @override
  Widget build(BuildContext context) {
    if (bars.isEmpty) {
      return const EmptyStateView(
        title: 'No chart data',
        message: 'Adjust date filters to inspect metrics.',
      );
    }

    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final maxVal = bars.fold<double>(
      1,
      (prev, b) => math.max(prev, math.max(b.value, b.secondaryValue ?? 0)),
    );
    final hasSecondary = bars.any((b) => b.secondaryValue != null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (primaryLegend != null || secondaryLegend != null) ...[
          Wrap(
            spacing: s.md,
            children: [
              if (primaryLegend != null)
                _LegendDot(
                  color: c.isDark ? c.brass500 : c.navy900,
                  label: primaryLegend!,
                ),
              if (hasSecondary && secondaryLegend != null)
                _LegendDot(color: c.brass500, label: secondaryLegend!),
            ],
          ),
          SizedBox(height: s.sm),
        ],
        SizedBox(
          height: height,
          child: Stack(
            children: [
              // Subtle horizontal hairlines
              Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < 4; i++)
                    Divider(
                      color: c.line.withValues(alpha: 0.55),
                      height: 1,
                    ),
                ],
              ),
              Padding(
                padding: EdgeInsets.only(top: s.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final b in bars)
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: s.xs),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                b.valueLabel,
                                style: t.caption.semibold.tabular,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              SizedBox(height: s.xxs),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Flexible(
                                        child: FractionallySizedBox(
                                          heightFactor:
                                              (b.value / maxVal).clamp(0.06, 1.0),
                                          child: Container(
                                            constraints: const BoxConstraints(
                                              maxWidth: 28,
                                              minWidth: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              color: c.isDark
                                                  ? c.brass500
                                                  : c.navy900,
                                              borderRadius: BorderRadius.vertical(
                                                top: Radius.circular(
                                                  context.radii.sm,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      if (b.secondaryValue != null) ...[
                                        SizedBox(width: s.xxs),
                                        Flexible(
                                          child: FractionallySizedBox(
                                            heightFactor:
                                                (b.secondaryValue! / maxVal)
                                                    .clamp(0.06, 1.0),
                                            child: Container(
                                              constraints: const BoxConstraints(
                                                maxWidth: 22,
                                                minWidth: 8,
                                              ),
                                              decoration: BoxDecoration(
                                                color: c.brass500,
                                                borderRadius:
                                                    BorderRadius.vertical(
                                                  top: Radius.circular(
                                                    context.radii.sm,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                              SizedBox(height: s.xs),
                              Text(
                                b.label,
                                style: t.caption,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: context.radii.smBorder,
          ),
        ),
        SizedBox(width: context.space.xs),
        Text(label, style: context.text.caption),
      ],
    );
  }
}
