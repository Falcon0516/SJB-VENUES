import 'package:core/core.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:flutter/widgets.dart';

/// Responsive multi-column grid: 1 col compact, 2 cols medium, 3 cols expanded, 4 cols large.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({
    required this.children,
    this.compactColumns = 1,
    this.mediumColumns = 2,
    this.expandedColumns = 3,
    this.largeColumns,
    this.spacing,
    this.runSpacing,
    super.key,
  });

  final List<Widget> children;
  final int compactColumns;
  final int mediumColumns;
  final int expandedColumns;
  final int? largeColumns;
  final double? spacing;
  final double? runSpacing;

  @override
  Widget build(BuildContext context) {
    final bp = context.breakpoint;
    final cols = switch (bp) {
      AppBreakpoint.compact => compactColumns,
      AppBreakpoint.medium => mediumColumns,
      AppBreakpoint.expanded => expandedColumns,
      AppBreakpoint.large => largeColumns ?? expandedColumns,
    };
    final gap = spacing ?? context.space.md;
    final vGap = runSpacing ?? context.space.md;

    if (cols <= 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1) SizedBox(height: vGap),
          ],
        ],
      );
    }

    final rows = <List<Widget>>[];
    for (var i = 0; i < children.length; i += cols) {
      rows.add(
        children.sublist(
          i,
          (i + cols) > children.length ? children.length : i + cols,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < cols; c++) ...[
                Expanded(
                  child: c < rows[r].length
                      ? rows[r][c]
                      : const SizedBox.shrink(),
                ),
                if (c < cols - 1) SizedBox(width: gap),
              ],
            ],
          ),
          if (r < rows.length - 1) SizedBox(height: vGap),
        ],
      ],
    );
  }
}
