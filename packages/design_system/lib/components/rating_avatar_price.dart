import 'package:core/core.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/motion/count_up.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';

/// Star rating display with tabular score & optional review count.
class AppRating extends StatelessWidget {
  const AppRating({
    required this.score,
    this.reviewCount,
    super.key,
  });

  final double score;
  final int? reviewCount;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIcon(AppIcons.star, size: 15, color: c.brassInk),
        SizedBox(width: s.xxs),
        Text(
          score.toStringAsFixed(1),
          style: t.body.semibold.tabular,
        ),
        if (reviewCount != null) ...[
          SizedBox(width: s.xxs),
          Text(
            '($reviewCount)',
            style: t.caption.tabular,
          ),
        ],
      ],
    );
  }
}

/// Circular avatar with image or monogram initials and optional verification dot.
class AppAvatar extends StatelessWidget {
  const AppAvatar({
    required this.name,
    this.image,
    this.size = 40,
    this.verified = false,
    super.key,
  });

  final String name;
  final ImageProvider? image;
  final double size;
  final bool verified;

  String get _initials {
    final cleaned = name
        .replaceAll(RegExp(r'\([^)]*\)'), ' ')
        .trim()
        .split(RegExp(r'\s+'))
        .map((p) => p.replaceAll(RegExp('[^A-Za-z0-9]'), ''))
        .where((p) => p.isNotEmpty)
        .toList();
    if (cleaned.isEmpty) return 'SJ';
    // Skip honorific prefixes when selecting two-letter monogram.
    const prefixes = {'dr', 'prof', 'mr', 'mrs', 'ms', 'sri', 'smt'};
    final filtered = cleaned.length > 1 &&
            prefixes.contains(cleaned.first.toLowerCase())
        ? cleaned.sublist(1)
        : cleaned;
    if (filtered.length == 1) {
      final w = filtered.first;
      return (w.length >= 2 ? w.substring(0, 2) : w).toUpperCase();
    }
    return (filtered.first[0] + filtered.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: c.navy900,
            shape: BoxShape.circle,
            border: Border.all(color: c.line),
            image: image != null
                ? DecorationImage(image: image!, fit: BoxFit.cover)
                : null,
          ),
          child: image == null
              ? Center(
                  child: Text(
                    _initials,
                    style: (size >= 48 ? t.bodyLarge.semibold : t.caption.semibold)
                        .withColor(c.onNavy),
                  ),
                )
              : null,
        ),
        if (verified)
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: c.brass500,
                shape: BoxShape.circle,
                border: Border.all(color: c.surface, width: 1.5),
              ),
              child: Center(
                child: AppIcon(AppIcons.check, size: 9, color: c.navy950),
              ),
            ),
          ),
      ],
    );
  }
}

/// Single price row with tabular Indian-grouped INR formatting.
class PriceRow extends StatelessWidget {
  const PriceRow({
    required this.label,
    required this.amountPaise,
    this.subtitle,
    this.emphasize = false,
    this.isDeduction = false,
    this.badge,
    super.key,
  });

  final String label;
  final int amountPaise;
  final String? subtitle;
  final bool emphasize;
  final bool isDeduction;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final effectivePaise = isDeduction ? -amountPaise.abs() : amountPaise;

    return Padding(
      padding: EdgeInsets.symmetric(vertical: s.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        style: emphasize ? t.bodyLarge.semibold : t.body,
                      ),
                    ),
                    if (badge != null) ...[
                      SizedBox(width: s.xs),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: s.xs,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: c.brass100,
                          borderRadius: context.radii.smBorder,
                        ),
                        child: Text(
                          badge!,
                          style: t.caption.semibold.withColor(c.ink),
                        ),
                      ),
                    ],
                  ],
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: t.caption),
                ],
              ],
            ),
          ),
          SizedBox(width: s.md),
          Text(
            formatInrFromPaise(effectivePaise),
            style: (emphasize ? t.h3 : t.body.semibold)
                .tabular
                .withColor(isDeduction ? c.successInk : c.ink),
          ),
        ],
      ),
    );
  }
}

@immutable
class PriceLineItemData {
  const PriceLineItemData({
    required this.label,
    required this.amountPaise,
    this.subtitle,
    this.isDeduction = false,
    this.badge,
  });

  final String label;
  final int amountPaise;
  final String? subtitle;
  final bool isDeduction;
  final String? badge;
}

/// Complete price breakdown with hairline dividers, animated total, tax note, and refundable deposit line.
class PriceBreakdown extends StatelessWidget {
  const PriceBreakdown({
    required this.items,
    required this.totalPaise,
    this.totalLabel = 'Total payable',
    this.taxNote,
    this.depositPaise,
    this.animateTotal = true,
    super.key,
  });

  final List<PriceLineItemData> items;
  final int totalPaise;
  final String totalLabel;
  final String? taxNote;
  final int? depositPaise;
  final bool animateTotal;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in items)
          PriceRow(
            label: item.label,
            subtitle: item.subtitle,
            amountPaise: item.amountPaise,
            isDeduction: item.isDeduction,
            badge: item.badge,
          ),
        if (depositPaise != null && depositPaise! > 0)
          PriceRow(
            label: 'Security deposit',
            subtitle: 'Held and refunded after event inspection',
            badge: 'Refundable',
            amountPaise: depositPaise!,
          ),
        SizedBox(height: s.xs),
        Divider(color: c.line, height: 1),
        SizedBox(height: s.sm),
        Row(
          children: [
            Expanded(
              child: Text(totalLabel, style: t.h3),
            ),
            if (animateTotal)
              CountUp(
                value: totalPaise,
                formatter: formatInrFromPaise,
                style: t.h2.withColor(c.isDark ? c.brass500 : c.navy900),
              )
            else
              Text(
                formatInrFromPaise(totalPaise),
                style: t.h2.tabular.withColor(c.isDark ? c.brass500 : c.navy900),
              ),
          ],
        ),
        if (taxNote != null) ...[
          SizedBox(height: s.xs),
          Text(taxNote!, style: t.caption),
        ],
      ],
    );
  }
}
