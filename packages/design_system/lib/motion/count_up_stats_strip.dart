import 'package:design_system/motion/count_up.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/widgets.dart';

/// Data model for a single statistic in [SjbStatsStrip].
///
/// Numbers are supplied externally from administration-approved config (UIUX §9.1).
@immutable
class StatStripItem {
  const StatStripItem({
    required this.value,
    required this.label,
    this.suffix = '',
    this.formatter,
  });

  final int value;
  final String label;
  final String suffix;
  final String Function(int value)? formatter;
}

/// Institutional statistics strip that counts up once when scrolled into view (M15).
class SjbStatsStrip extends StatefulWidget {
  const SjbStatsStrip({
    required this.items,
    this.onDark = false,
    super.key,
  });

  final List<StatStripItem> items;
  final bool onDark;

  @override
  State<SjbStatsStrip> createState() => _SjbStatsStripState();
}

class _SjbStatsStripState extends State<SjbStatsStrip> {
  ScrollPosition? _pos;
  bool _triggered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.motionPrefs.reduceMotion) {
      _triggered = true;
      return;
    }
    _pos?.removeListener(_check);
    _pos = Scrollable.maybeOf(context)?.position;
    _pos?.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    if (_triggered || !mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    if (box.localToGlobal(Offset.zero).dy <
        MediaQuery.sizeOf(context).height * 0.92) {
      _pos?.removeListener(_check);
      setState(() => _triggered = true);
    }
  }

  @override
  void dispose() {
    _pos?.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final dark = widget.onDark || context.isOnDarkSurface;

    final numStyle = t.h1.tabular.withColor(
      dark ? c.saffron300 : c.saffronInk,
    );
    final labelStyle = t.caption.withColor(dark ? c.onNavyMuted : c.inkMuted);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark ? c.navy900 : c.surface,
        borderRadius: r.mdBorder,
        border: Border.all(color: dark ? c.lineOnDark : c.line),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.md),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < 520;
            if (isNarrow) {
              return Wrap(
                spacing: s.lg,
                runSpacing: s.md,
                children: [
                  for (final item in widget.items)
                    _StatCell(
                      item: item,
                      triggered: _triggered,
                      numStyle: numStyle,
                      labelStyle: labelStyle,
                    ),
                ],
              );
            }
            return Row(
              children: [
                for (var i = 0; i < widget.items.length; i++) ...[
                  if (i > 0)
                    Container(
                      width: 1,
                      height: 36,
                      margin: EdgeInsets.symmetric(horizontal: s.sm),
                      color: dark ? c.lineOnDark : c.line,
                    ),
                  Expanded(
                    child: _StatCell(
                      item: widget.items[i],
                      triggered: _triggered,
                      numStyle: numStyle,
                      labelStyle: labelStyle,
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({
    required this.item,
    required this.triggered,
    required this.numStyle,
    required this.labelStyle,
  });

  final StatStripItem item;
  final bool triggered;
  final TextStyle numStyle;
  final TextStyle labelStyle;

  @override
  Widget build(BuildContext context) {
    String fmt(int v) =>
        item.formatter != null ? item.formatter!(v) : '$v${item.suffix}';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (triggered)
          CountUp(
            value: item.value,
            formatter: fmt,
            style: numStyle,
            duration: context.motion.countUp,
          )
        else
          Text(fmt(0), style: numStyle),
        const SizedBox(height: 2),
        Text(item.label, style: labelStyle),
      ],
    );
  }
}
