import 'package:core/core.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';

/// 40 px category chip with leading outline icon (selected = Midnight Navy fill + saffron accent).
class CategoryChip extends StatelessWidget {
  const CategoryChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final AppIcons icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final reduce = context.motionPrefs.reduceMotion;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? c.navy900 : c.surface,
        borderRadius: r.smBorder,
        child: InkWell(
          onTap: onTap,
          borderRadius: r.smBorder,
          child: AnimatedContainer(
            duration: reduce ? Duration.zero : context.motion.fast,
            curve: context.motion.curveEmphasizedDecel,
            height: s.categoryChipHeight,
            padding: EdgeInsets.symmetric(horizontal: s.md),
            decoration: BoxDecoration(
              borderRadius: r.smBorder,
              border: Border.all(
                color: selected
                    ? (c.isDark
                        ? c.saffron400.withValues(alpha: 0.75)
                        : c.navy900)
                    : c.line,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(
                  icon,
                  size: 16,
                  color: selected ? c.saffron400 : c.inkMuted,
                ),
                SizedBox(width: s.xs),
                Text(
                  label,
                  style: context.text.body.semibold.withColor(
                    selected ? c.onNavy : c.ink,
                  ),
                ),
                if (selected) ...[
                  SizedBox(width: s.xs),
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: c.saffron400,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 36 px filter chip with Midnight Navy selected fill (or warm saffron100 wash when [secondaryBrass]).
class AppFilterChip extends StatelessWidget {
  const AppFilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
    this.leadingIcon,
    this.secondaryBrass = false,
    super.key,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool> onSelected;
  final AppIcons? leadingIcon;
  final bool secondaryBrass;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final reduce = context.motionPrefs.reduceMotion;
    final fill =
        selected ? (secondaryBrass ? c.saffron100 : c.navy900) : c.surface;
    final fg = selected ? (secondaryBrass ? c.ink : c.onNavy) : c.ink;
    final iconColor =
        selected ? (secondaryBrass ? c.saffronInk : c.saffron400) : c.inkMuted;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: () => onSelected(!selected),
        borderRadius: r.smBorder,
        child: AnimatedContainer(
          duration: reduce ? Duration.zero : context.motion.fast,
          curve: context.motion.curveEmphasizedDecel,
          height: s.chipHeight,
          padding: EdgeInsets.symmetric(horizontal: s.sm),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: r.smBorder,
            border: Border.all(
              color: selected
                  ? (secondaryBrass
                      ? c.saffron400
                      : (c.isDark
                          ? c.saffron400.withValues(alpha: 0.75)
                          : c.navy900))
                  : c.line,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leadingIcon != null) ...[
                AppIcon(leadingIcon!, size: 15, color: iconColor),
                SizedBox(width: s.xs),
              ],
              Text(
                label,
                style: context.text.body.medium.withColor(fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Choice chip for single-select forms and customiser options.
class AppChoiceChip extends StatelessWidget {
  const AppChoiceChip({
    required this.label,
    required this.selected,
    required this.onSelected,
    this.icon,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;
  final AppIcons? icon;

  @override
  Widget build(BuildContext context) {
    return AppFilterChip(
      label: label,
      selected: selected,
      leadingIcon: icon,
      onSelected: (_) => onSelected(),
    );
  }
}

/// Removable tag/preference chip (used in parsed Customise chips & active filters).
class AppInputChip extends StatelessWidget {
  const AppInputChip({
    required this.label,
    required this.onDeleted,
    this.icon,
    this.onTap,
    super.key,
  });

  final String label;
  final VoidCallback onDeleted;
  final AppIcons? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;

    return Container(
      height: s.chipHeight,
      decoration: BoxDecoration(
        color: c.brass100,
        borderRadius: r.smBorder,
        border: Border.all(color: c.brass500.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onTap,
            borderRadius: r.smBorder,
            child: Padding(
              padding: EdgeInsets.only(left: s.sm, right: s.xs),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    AppIcon(icon!, size: 14, color: c.ink),
                    SizedBox(width: s.xs),
                  ],
                  Text(label, style: context.text.body.medium),
                ],
              ),
            ),
          ),
          InkWell(
            onTap: onDeleted,
            borderRadius: r.smBorder,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: s.xs, vertical: s.xs),
              child: AppIcon(
                AppIcons.close,
                size: 14,
                color: c.inkMuted,
                semanticLabel: 'Remove $label',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum StatusTone { success, warning, danger, info, neutral, brass }

/// Status pill with tinted surface, leading icon/dot, and clear label (never colour alone).
class StatusPill extends StatelessWidget {
  const StatusPill({
    required this.label,
    required this.tone,
    this.icon,
    super.key,
  });

  final String label;
  final StatusTone tone;
  final AppIcons? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;

    final (bg, fg, iconFg, borderColor, defaultIcon) = switch (tone) {
      StatusTone.success => (
          c.successSoft,
          c.successInk,
          c.successInk,
          c.success.withValues(alpha: 0.3),
          AppIcons.checkCircle,
        ),
      StatusTone.warning => (
          c.warningSoft,
          c.warningInk,
          c.warningInk,
          c.warning.withValues(alpha: 0.45),
          AppIcons.hourglass,
        ),
      StatusTone.danger => (
          c.dangerSoft,
          c.dangerInk,
          c.dangerInk,
          c.danger.withValues(alpha: 0.3),
          AppIcons.alert,
        ),
      StatusTone.info => (
          c.infoSoft,
          c.info,
          c.info,
          c.info.withValues(alpha: 0.3),
          AppIcons.info,
        ),
      StatusTone.brass => (
          c.saffron100,
          c.ink,
          c.saffronInk,
          c.saffron400.withValues(alpha: 0.45),
          AppIcons.clock,
        ),
      StatusTone.neutral => (
          c.ivory100,
          c.inkMuted,
          c.inkMuted,
          c.line,
          AppIcons.info,
        ),
    };

    return Container(
      padding: EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xxs),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: r.fullBorder,
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon ?? defaultIcon, size: 12, color: iconFg),
          SizedBox(width: s.xxs),
          Flexible(
            child: Text(
              label,
              style: context.text.caption.semibold.withColor(fg),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Maps canonical [BookingStatus] enum directly to the required human label and status pill.
class BookingStatusPill extends StatelessWidget {
  const BookingStatusPill({
    required this.status,
    super.key,
  });

  final BookingStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, tone, icon) = switch (status) {
      BookingStatus.draft => ('Draft', StatusTone.neutral, AppIcons.edit),
      BookingStatus.requested => (
          'Pending',
          StatusTone.warning,
          AppIcons.hourglass
        ),
      BookingStatus.underReview => (
          'Under review',
          StatusTone.info,
          AppIcons.clock
        ),
      BookingStatus.needsChanges => (
          'Needs changes',
          StatusTone.warning,
          AppIcons.requestChanges
        ),
      BookingStatus.approved => (
          'Approved',
          StatusTone.brass,
          AppIcons.stampApproved
        ),
      BookingStatus.paymentPending => (
          'Awaiting payment',
          StatusTone.brass,
          AppIcons.wallet
        ),
      BookingStatus.confirmed => (
          'Confirmed',
          StatusTone.success,
          AppIcons.checkCircle
        ),
      BookingStatus.completed => (
          'Completed',
          StatusTone.neutral,
          AppIcons.checkDouble
        ),
      BookingStatus.rejected => (
          'Rejected',
          StatusTone.danger,
          AppIcons.stampRejected
        ),
      BookingStatus.expired => ('Expired', StatusTone.neutral, AppIcons.clock),
      BookingStatus.cancelled => (
          'Cancelled',
          StatusTone.danger,
          AppIcons.close
        ),
    };

    return StatusPill(label: label, tone: tone, icon: icon);
  }
}
