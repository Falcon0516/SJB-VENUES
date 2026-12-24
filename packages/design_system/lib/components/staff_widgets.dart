import 'package:design_system/components/buttons.dart';
import 'package:design_system/components/data_gauges.dart';
import 'package:design_system/components/inputs.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

@immutable
class StaffTableColumn<T> {
  const StaffTableColumn({
    required this.label,
    required this.cellBuilder,
    this.flex = 1,
    this.numeric = false,
  });

  final String label;
  final Widget Function(BuildContext context, T row) cellBuilder;
  final int flex;
  final bool numeric;
}

/// Calm staff data table with 56 px rows, sticky header, hover actions,
/// brass-100 selected row tint, and keyboard J/K/Enter navigation.
class StaffDataTable<T> extends StatefulWidget {
  const StaffDataTable({
    required this.columns,
    required this.rows,
    required this.onRowOpen,
    this.rowActionsBuilder,
    this.selectedIndices = const <int>{},
    this.onSelectionChanged,
    this.footer,
    super.key,
  });

  final List<StaffTableColumn<T>> columns;
  final List<T> rows;
  final ValueChanged<T> onRowOpen;
  final Widget Function(BuildContext context, T row)? rowActionsBuilder;
  final Set<int> selectedIndices;
  final void Function(int index, {required bool selected})? onSelectionChanged;
  final Widget? footer;

  @override
  State<StaffDataTable<T>> createState() => _StaffDataTableState<T>();
}

class _StaffDataTableState<T> extends State<StaffDataTable<T>> {
  int _focusedIndex = 0;
  int? _hoveredIndex;

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || widget.rows.isEmpty) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyJ ||
        event.logicalKey == LogicalKeyboardKey.arrowDown) {
      setState(() {
        _focusedIndex = (_focusedIndex + 1).clamp(0, widget.rows.length - 1);
      });
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyK ||
        event.logicalKey == LogicalKeyboardKey.arrowUp) {
      setState(() {
        _focusedIndex = (_focusedIndex - 1).clamp(0, widget.rows.length - 1);
      });
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter) {
      widget.onRowOpen(widget.rows[_focusedIndex]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Focus(
      onKeyEvent: _handleKey,
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: r.mdBorder,
          border: Border.all(color: c.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Sticky header
            Container(
              height: 44,
              padding: EdgeInsets.symmetric(horizontal: s.md),
              decoration: BoxDecoration(
                color: c.ivory100,
                border: Border(bottom: BorderSide(color: c.line)),
              ),
              child: Row(
                children: [
                  if (widget.onSelectionChanged != null) ...[
                    const SizedBox(width: 40),
                    SizedBox(width: s.xs),
                  ],
                  for (var ci = 0; ci < widget.columns.length; ci++) ...[
                    if (ci > 0) SizedBox(width: s.md),
                    Expanded(
                      flex: widget.columns[ci].flex,
                      child: Align(
                        alignment: widget.columns[ci].numeric
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Text(
                          widget.columns[ci].label.toUpperCase(),
                          style: t.overline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  if (widget.rowActionsBuilder != null) ...[
                    SizedBox(width: s.sm),
                    const SizedBox(width: 96),
                  ],
                ],
              ),
            ),

            // Rows
            for (var i = 0; i < widget.rows.length; i++) _buildRow(context, i),

            if (widget.footer != null) widget.footer!,
          ],
        ),
      ),
    );
  }

  Widget _buildRow(BuildContext context, int index) {
    final c = context.colors;
    final s = context.space;
    final row = widget.rows[index];
    final isSelected = widget.selectedIndices.contains(index);
    final isHovered = _hoveredIndex == index;
    final isFocused = _focusedIndex == index;

    final bgColor = isSelected
        ? c.saffron100
        : (isHovered ? c.saffron100.withValues(alpha: 0.5) : c.surface);

    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredIndex = index),
      onExit: (_) => setState(() => _hoveredIndex = null),
      child: InkWell(
        onTap: () {
          setState(() => _focusedIndex = index);
          widget.onRowOpen(row);
        },
        child: Container(
          constraints: BoxConstraints(minHeight: s.staffTableRowHeight),
          padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.xs),
          decoration: BoxDecoration(
            color: bgColor,
            border: Border(
              left: BorderSide(
                color: isFocused ? c.saffron400 : Colors.transparent,
                width: 2.5,
              ),
              bottom: BorderSide(color: c.line),
            ),
          ),
          child: Row(
            children: [
              if (widget.onSelectionChanged != null) ...[
                SizedBox(
                  width: 40,
                  child: Checkbox(
                    value: isSelected,
                    onChanged: (v) =>
                        widget.onSelectionChanged!(index, selected: v ?? false),
                  ),
                ),
                SizedBox(width: s.xs),
              ],
              for (var ci = 0; ci < widget.columns.length; ci++) ...[
                if (ci > 0) SizedBox(width: s.md),
                Expanded(
                  flex: widget.columns[ci].flex,
                  child: Align(
                    alignment: widget.columns[ci].numeric
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: widget.columns[ci].cellBuilder(context, row),
                  ),
                ),
              ],
              if (widget.rowActionsBuilder != null) ...[
                SizedBox(width: s.sm),
                SizedBox(
                  width: 96,
                  child: AnimatedOpacity(
                    duration: context.motion.fast,
                    opacity: isHovered || isFocused ? 1.0 : 0.65,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: widget.rowActionsBuilder!(context, row),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

@immutable
class CommandPaletteItem {
  const CommandPaletteItem({
    required this.title,
    required this.category,
    required this.icon,
    required this.onSelected,
    this.subtitle,
  });

  final String title;
  final String category;
  final AppIcons icon;
  final VoidCallback onSelected;
  final String? subtitle;
}

/// Command palette modal (Ctrl+K / Cmd+K) scaling subtly from 0.98.
class CommandPalette extends StatefulWidget {
  const CommandPalette({
    required this.items,
    super.key,
  });

  final List<CommandPaletteItem> items;

  static Future<void> show(
    BuildContext context, {
    required List<CommandPaletteItem> items,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => CommandPalette(items: items),
    );
  }

  @override
  State<CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends State<CommandPalette> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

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
    final r = context.radii;
    final q = _query.trim().toLowerCase();
    final filtered = widget.items
        .where(
          (item) =>
              q.isEmpty ||
              item.title.toLowerCase().contains(q) ||
              item.category.toLowerCase().contains(q) ||
              (item.subtitle?.toLowerCase().contains(q) ?? false),
        )
        .toList();

    return Dialog(
      backgroundColor: c.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: r.lgBorder,
        side: BorderSide(color: c.line),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 440),
        child: Padding(
          padding: EdgeInsets.all(s.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: AppSearchField(
                      controller: _controller,
                      hintText: 'Jump to booking, venue, user, or setting...',
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                  SizedBox(width: s.xs),
                  AppIconButton(
                    icon: AppIcons.close,
                    tooltip: 'Close quick jump',
                    backgroundColor: c.ivory100,
                    borderColor: c.line,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
              SizedBox(height: s.sm),
              Divider(color: c.line, height: 1),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    return ListTile(
                      leading: AppIcon(
                        item.icon,
                        size: 18,
                        color: c.isDark ? c.brass500 : c.navy900,
                      ),
                      title: Text(item.title, style: t.body.semibold),
                      subtitle: item.subtitle == null
                          ? null
                          : Text(item.subtitle!, style: t.caption),
                      trailing: Text(item.category, style: t.overline),
                      onTap: () {
                        Navigator.of(context).pop();
                        item.onSelected();
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Plain-English rule-builder row for escalation & pricing rule editors.
class RuleBuilderRow extends StatelessWidget {
  const RuleBuilderRow({
    required this.fieldLabel,
    required this.operatorLabel,
    required this.valueLabel,
    required this.onRemove,
    this.onTapEdit,
    super.key,
  });

  final String fieldLabel;
  final String operatorLabel;
  final String valueLabel;
  final VoidCallback onRemove;
  final VoidCallback? onTapEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.sm),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: r.smBorder,
        border: Border.all(color: c.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onTapEdit,
              child: Wrap(
                spacing: s.xs,
                runSpacing: s.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _RulePill(label: fieldLabel, highlight: false),
                  Text(operatorLabel, style: t.caption.withColor(c.inkMuted)),
                  _RulePill(label: valueLabel, highlight: true),
                ],
              ),
            ),
          ),
          AppIconButton(
            icon: AppIcons.trash,
            tooltip: 'Remove rule condition',
            color: c.danger,
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

class _RulePill extends StatelessWidget {
  const _RulePill({required this.label, required this.highlight});

  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.space.sm,
        vertical: context.space.xxs,
      ),
      decoration: BoxDecoration(
        color: highlight ? c.brass100 : c.ivory100,
        borderRadius: context.radii.smBorder,
      ),
      child: Text(label, style: context.text.body.semibold),
    );
  }
}

@immutable
class DiffEntry {
  const DiffEntry({
    required this.field,
    required this.before,
    required this.after,
  });

  final String field;
  final String before;
  final String after;
}

/// Before/after diff viewer for Publish confirmation and Audit log inspection.
class DiffViewer extends StatelessWidget {
  const DiffViewer({
    required this.entries,
    super.key,
  });

  final List<DiffEntry> entries;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in entries)
          Container(
            margin: EdgeInsets.only(bottom: s.xs),
            padding: EdgeInsets.all(s.sm),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: r.smBorder,
              border: Border.all(color: c.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.field, style: t.caption.semibold),
                SizedBox(height: s.xxs),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: EdgeInsets.all(s.xs),
                        decoration: BoxDecoration(
                          color: c.dangerSoft,
                          borderRadius: r.smBorder,
                        ),
                        child: Text(
                          '− ${entry.before}',
                          style: t.caption.withColor(c.dangerInk),
                        ),
                      ),
                    ),
                    SizedBox(width: s.xs),
                    Expanded(
                      child: Container(
                        padding: EdgeInsets.all(s.xs),
                        decoration: BoxDecoration(
                          color: c.successSoft,
                          borderRadius: r.smBorder,
                        ),
                        child: Text(
                          '+ ${entry.after}',
                          style: t.caption.withColor(c.successInk),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Media thumbnail tile with optional circular upload progress ring, cover tag, drag handle, and delete/retry.
class MediaTile extends StatelessWidget {
  const MediaTile({
    required this.thumbnail,
    this.isCover = false,
    this.uploadProgress,
    this.errorMessage,
    this.onSetCover,
    this.onDelete,
    this.onRetry,
    this.showDragHandle = false,
    super.key,
  });

  final Widget thumbnail;
  final bool isCover;
  final double? uploadProgress;
  final String? errorMessage;
  final VoidCallback? onSetCover;
  final VoidCallback? onDelete;
  final VoidCallback? onRetry;
  final bool showDragHandle;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;

    return Container(
      decoration: BoxDecoration(
        color: c.ivory100,
        borderRadius: r.mdBorder,
        border: Border.all(
          color: isCover ? c.brass500 : c.line,
          width: isCover ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          thumbnail,
          if (uploadProgress != null && uploadProgress! < 1.0)
            ColoredBox(
              color: c.navy950.withValues(alpha: 0.6),
              child: Center(
                child: ProgressRing(
                  progress: uploadProgress!,
                  size: 52,
                ),
              ),
            ),
          if (errorMessage != null)
            ColoredBox(
              color: c.danger.withValues(alpha: 0.85),
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(s.sm),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIcon(AppIcons.alert, size: 22, color: c.onNavy),
                      SizedBox(height: s.xxs),
                      Text(
                        errorMessage!,
                        style: context.text.caption.withColor(c.onNavy),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                      ),
                      if (onRetry != null) ...[
                        SizedBox(height: s.xs),
                        TextButton(
                          onPressed: onRetry,
                          child: Text(
                            'Retry',
                            style: context.text.caption.semibold
                                .withColor(c.brass100),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          if (isCover)
            Positioned(
              left: s.xs,
              top: s.xs,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: s.xs, vertical: 2),
                decoration: BoxDecoration(
                  color: c.navy900,
                  borderRadius: r.smBorder,
                ),
                child: Text(
                  'Cover',
                  style: context.text.caption.semibold.withColor(c.brass500),
                ),
              ),
            ),
          if (showDragHandle)
            Positioned(
              left: s.xs,
              bottom: s.xs,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: c.navy900.withValues(alpha: 0.72),
                  borderRadius: r.smBorder,
                ),
                child: AppIcon(AppIcons.dragHandle, size: 16, color: c.onNavy),
              ),
            ),
          if (onDelete != null || onSetCover != null)
            Positioned(
              right: s.xs,
              top: s.xs,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onSetCover != null && !isCover)
                    _MiniOverlayBtn(
                      icon: AppIcons.star,
                      tooltip: 'Set as cover',
                      onTap: onSetCover!,
                    ),
                  if (onDelete != null) ...[
                    SizedBox(width: s.xxs),
                    _MiniOverlayBtn(
                      icon: AppIcons.trash,
                      tooltip: 'Remove media',
                      onTap: onDelete!,
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MiniOverlayBtn extends StatelessWidget {
  const _MiniOverlayBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final AppIcons icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: context.radii.fullBorder,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: c.navy900.withValues(alpha: 0.78),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: AppIcon(icon, size: 15, color: c.onNavy),
          ),
        ),
      ),
    );
  }
}
