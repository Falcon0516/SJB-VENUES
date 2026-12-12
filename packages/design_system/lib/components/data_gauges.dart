import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/motion/draw_ring.dart';
import 'package:design_system/motion/match_gauge.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

/// Thin brass progress ring with optional numeric label inside.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    required this.progress,
    this.size = 44,
    this.strokeWidth = 2.5,
    this.showPercentage = true,
    super.key,
  });

  final double progress;
  final double size;
  final double strokeWidth;
  final bool showPercentage;

  @override
  Widget build(BuildContext context) {
    final pct = (progress.clamp(0.0, 1.0) * 100).round();
    return DrawRing(
      size: size,
      strokeWidth: strokeWidth,
      progress: progress.clamp(0.0, 1.0),
      child: showPercentage
          ? Text(
              '$pct%',
              style: context.text.caption.tabular.copyWith(fontSize: 10),
            )
          : null,
    );
  }
}

/// Circular match/utilisation gauge wrapping [MatchGauge].
class CircularGauge extends StatelessWidget {
  const CircularGauge({
    required this.percentage,
    this.size = 56,
    this.label,
    this.textColor,
    this.trackColor,
    this.activeColor,
    super.key,
  });

  final int percentage;
  final double size;
  final String? label;
  final Color? textColor;
  final Color? trackColor;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final onDark = context.isOnDarkSurface;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MatchGauge(
          percentage: percentage,
          size: size,
          textColor: textColor,
          trackColor: trackColor,
          activeColor: activeColor,
        ),
        if (label != null) ...[
          SizedBox(height: context.space.xxs),
          Text(
            label!,
            style: context.text.caption.withColor(
              textColor ?? (onDark ? c.onNavyMuted : c.inkMuted),
            ),
          ),
        ],
      ],
    );
  }
}

/// Accessible setting toggle paired with a calm one-line plain-English description.
class ToggleWithDescription extends StatelessWidget {
  const ToggleWithDescription({
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    super.key,
  });

  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return InkWell(
      onTap: enabled ? () => onChanged(!value) : null,
      borderRadius: context.radii.smBorder,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: s.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: t.body.semibold),
                  SizedBox(height: s.xxs),
                  Text(
                    description,
                    style: t.caption.withColor(c.inkMuted),
                  ),
                ],
              ),
            ),
            SizedBox(width: s.md),
            Switch(
              value: value,
              onChanged: enabled ? onChanged : null,
            ),
          ],
        ),
      ),
    );
  }
}

@immutable
class BreadcrumbItem {
  const BreadcrumbItem({
    required this.label,
    this.onTap,
  });

  final String label;
  final VoidCallback? onTap;
}

class AppBreadcrumb extends StatelessWidget {
  const AppBreadcrumb({
    required this.items,
    super.key,
  });

  final List<BreadcrumbItem> items;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: s.xs,
      runSpacing: s.xxs,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) AppIcon(AppIcons.chevronRight, size: 14, color: c.inkMuted),
          if (items[i].onTap != null && i < items.length - 1)
            InkWell(
              onTap: items[i].onTap,
              borderRadius: context.radii.smBorder,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: s.xxs, vertical: 2),
                child: Text(
                  items[i].label,
                  style: t.caption.withColor(c.inkMuted),
                ),
              ),
            )
          else
            Text(
              items[i].label,
              style: i == items.length - 1
                  ? t.caption.semibold.withColor(c.ink)
                  : t.caption.withColor(c.inkMuted),
            ),
        ],
      ],
    );
  }
}

class PaginationFooter extends StatelessWidget {
  const PaginationFooter({
    required this.showingLabel,
    this.hasPrevious = false,
    this.hasNext = false,
    this.onPrevious,
    this.onNext,
    super.key,
  });

  final String showingLabel;
  final bool hasPrevious;
  final bool hasNext;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.sm),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(showingLabel, style: t.caption.tabular),
          ),
          OutlinedButton.icon(
            onPressed: hasPrevious ? onPrevious : null,
            icon: const AppIcon(AppIcons.chevronLeft, size: 16),
            label: const Text('Previous'),
          ),
          SizedBox(width: s.sm),
          OutlinedButton.icon(
            onPressed: hasNext ? onNext : null,
            icon: const AppIcon(AppIcons.chevronRight, size: 16),
            label: const Text('Next'),
          ),
        ],
      ),
    );
  }
}

/// Restricted chart styling for `fl_chart` reports (navy, brass, muted slate-info, neutrals — never rainbow).
abstract final class AppChartTheme {
  static List<Color> seriesColors(BuildContext context) {
    final c = context.colors;
    return [
      if (c.isDark) c.brass500 else c.navy900,
      if (c.isDark) c.info else c.brass500,
      c.info,
      c.inkMuted,
    ];
  }

  static FlGridData gridData(BuildContext context) {
    final c = context.colors;
    return FlGridData(
      drawVerticalLine: false,
      getDrawingHorizontalLine: (_) => FlLine(
        color: c.line.withValues(alpha: 0.7),
        strokeWidth: 1,
      ),
    );
  }

  static FlBorderData borderData(BuildContext context) {
    final c = context.colors;
    return FlBorderData(
      border: Border(
        bottom: BorderSide(color: c.line),
        left: BorderSide(color: c.line),
      ),
    );
  }

  static TextStyle axisLabelStyle(BuildContext context) =>
      context.text.caption.tabular.withColor(context.colors.inkMuted);

  static Color tooltipBackground(BuildContext context) =>
      context.colors.navy900;

  static TextStyle tooltipTextStyle(BuildContext context) =>
      context.text.caption.semibold.tabular.withColor(context.colors.onNavy);
}
