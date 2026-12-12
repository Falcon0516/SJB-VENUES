import 'package:design_system/motion/draw_rule.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

enum BrandMarkVariant { navy, ivory, mono, staff }

enum BrandWordmarkSize { display, header, compact }

/// Architectural arch logo mark with thin brass rule beneath.
class BrandMark extends StatelessWidget {
  const BrandMark({
    this.size = 44,
    this.variant,
    this.semanticLabel = 'SJB Venue Hub mark',
    super.key,
  });

  final double size;
  final BrandMarkVariant? variant;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final effectiveVariant = variant ??
        (context.colors.isDark
            ? BrandMarkVariant.ivory
            : BrandMarkVariant.navy);
    final path = switch (effectiveVariant) {
      BrandMarkVariant.navy => 'assets/brand/logo_mark_navy.svg',
      BrandMarkVariant.ivory => 'assets/brand/logo_mark_ivory.svg',
      BrandMarkVariant.mono => 'assets/brand/logo_mark_mono.svg',
      BrandMarkVariant.staff => 'assets/brand/logo_mark_staff.svg',
    };
    return SvgPicture.asset(
      path,
      package: 'design_system',
      width: size,
      height: size,
      semanticsLabel: semanticLabel,
    );
  }
}

/// Typeset Fraunces wordmark ("SJB Venue Hub") paired with a drawing thin brass rule.
class BrandWordmark extends StatelessWidget {
  const BrandWordmark({
    this.size = BrandWordmarkSize.header,
    this.onDark = false,
    this.showMark = false,
    this.showRule = true,
    this.animateRule = false,
    this.tagline,
    super.key,
  });

  final BrandWordmarkSize size;
  final bool onDark;
  final bool showMark;
  final bool showRule;
  final bool animateRule;
  final String? tagline;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final textColor = onDark ? c.onNavy : c.ink;
    final subColor = onDark ? c.onNavyMuted : c.inkMuted;

    final titleStyle = switch (size) {
      BrandWordmarkSize.display => t.display.withColor(textColor),
      BrandWordmarkSize.header => t.h2.withColor(textColor),
      BrandWordmarkSize.compact => t.h3
          .copyWith(
            fontFamily: AppTypography.serifFontFamily,
            package: AppTypography.fontPackage,
            fontWeight: FontWeight.w500,
            fontVariations: AppTypography.frauncesVariations(
              t.h3.fontSize ?? 18,
            ),
            letterSpacing: -(t.h3.fontSize ?? 18) * 0.02,
          )
          .withColor(textColor),
    };

    final ruleWidth = switch (size) {
      BrandWordmarkSize.display => 136.0,
      BrandWordmarkSize.header => 88.0,
      BrandWordmarkSize.compact => 56.0,
    };

    final markSize = switch (size) {
      BrandWordmarkSize.display => 48.0,
      BrandWordmarkSize.header => 32.0,
      BrandWordmarkSize.compact => 24.0,
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showMark) ...[
              BrandMark(
                size: markSize,
                variant:
                    onDark ? BrandMarkVariant.ivory : BrandMarkVariant.navy,
              ),
              SizedBox(width: s.xs),
            ],
            Flexible(
              child: Text(
                'SJB Venue Hub',
                style: titleStyle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        if (showRule) ...[
          SizedBox(height: s.xs),
          DrawRule(
            width: ruleWidth,
            color: c.brass500,
            animate: animateRule,
          ),
        ],
        if (tagline != null) ...[
          SizedBox(height: s.sm),
          Text(
            tagline!,
            style: t.body.withColor(subColor),
          ),
        ],
      ],
    );
  }
}
