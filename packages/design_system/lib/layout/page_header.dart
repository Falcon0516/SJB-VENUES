import 'package:design_system/components/data_gauges.dart';
import 'package:design_system/motion/draw_rule.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';

/// Standard editorial page header: Fraunces title, one-line description, primary action right.
class PageHeader extends StatelessWidget {
  const PageHeader({
    required this.title,
    this.description,
    this.primaryAction,
    this.breadcrumbs,
    super.key,
  });

  final String title;
  final String? description;
  final Widget? primaryAction;
  final List<BreadcrumbItem>? breadcrumbs;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return Padding(
      padding: EdgeInsets.only(bottom: s.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (breadcrumbs != null && breadcrumbs!.isNotEmpty) ...[
            AppBreadcrumb(items: breadcrumbs!),
            SizedBox(height: s.sm),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: t.h1),
                    if (description != null) ...[
                      SizedBox(height: s.xs),
                      Text(
                        description!,
                        style: t.bodyLarge.withColor(c.inkMuted),
                      ),
                    ],
                  ],
                ),
              ),
              if (primaryAction != null) ...[
                SizedBox(width: s.md),
                primaryAction!,
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Section header with royal Fraunces serif heading, optional `DrawRule` accent, and right-hand link/action.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    required this.title,
    this.subtitle,
    this.trailing,
    this.showRule = true,
    this.showOrnaments = false,
    this.animateRule = true,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool showRule;
  final bool showOrnaments;
  final bool animateRule;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: t.h2.withColor(c.royal)),
                  if (subtitle != null) ...[
                    SizedBox(height: s.xxs),
                    Text(subtitle!, style: t.body.withColor(c.inkMuted)),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
        if (showRule) ...[
          SizedBox(height: s.xs),
          DrawRule(
            width: showOrnaments ? 96 : 72,
            showOrnaments: showOrnaments,
            animate: animateRule,
          ),
        ],
      ],
    );
  }
}

/// Sticky bottom action bar with hairline border and safe area padding.
class StickyActionBar extends StatelessWidget {
  const StickyActionBar({
    required this.child,
    super.key,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(s.md, s.sm, s.md, s.md),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.line)),
        boxShadow: context.elevation.e2,
      ),
      child: SafeArea(top: false, child: child),
    );
  }
}
