import 'package:core/core.dart';
import 'package:design_system/components/buttons.dart';
import 'package:design_system/components/chips.dart';
import 'package:design_system/components/steppers.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/motion/count_up.dart';
import 'package:design_system/motion/sparkline.dart';
import 'package:design_system/motion/tilt_card.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/colors.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Venue card with 3:2 or 4:5 photo, Fraunces title, capacity + hourly starting price chips,
/// optional thin brass underline when available on selected date, and subtle hover/tilt.
class VenueCard extends StatefulWidget {
  const VenueCard({
    required this.name,
    required this.image,
    required this.capacity,
    required this.hourlyRatePaise,
    this.halfDayRatePaise,
    this.campusLocation,
    this.rating,
    this.isInstantBook = false,
    this.availableOnSelectedDate = false,
    this.aspectRatio = 3 / 2,
    this.onTap,
    super.key,
  });

  final String name;
  final Widget image;
  final int capacity;
  final int hourlyRatePaise;
  final int? halfDayRatePaise;
  final String? campusLocation;
  final double? rating;
  final bool isInstantBook;
  final bool availableOnSelectedDate;
  final double aspectRatio;
  final VoidCallback? onTap;

  @override
  State<VenueCard> createState() => _VenueCardState();
}

class _VenueCardState extends State<VenueCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return TiltCard(
      borderRadius: r.mdBorder,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedContainer(
          duration: context.motion.fast,
          curve: context.motion.curveStandard,
          transform: Matrix4.translationValues(0, _hovered ? -4 : 0, 0),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: r.mdBorder,
            boxShadow: _hovered ? context.elevation.e2 : context.elevation.e1,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: widget.aspectRatio,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      widget.image,
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [c.scrimTop, c.scrimBottom],
                            stops: const [0.45, 1.0],
                          ),
                        ),
                      ),
                      if (widget.isInstantBook)
                        Positioned(
                          top: s.sm,
                          left: s.sm,
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: s.xs,
                              vertical: s.xxs,
                            ),
                            decoration: BoxDecoration(
                              color: c.navy900.withValues(alpha: 0.88),
                              borderRadius: r.smBorder,
                            ),
                            child: Text(
                              'Instant book',
                              style: t.caption.withColor(c.brass500),
                            ),
                          ),
                        ),
                      Positioned(
                        left: s.md,
                        right: s.md,
                        bottom: s.md,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.name,
                              style: t.h2.withColor(c.onNavy),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (widget.campusLocation != null)
                              Text(
                                widget.campusLocation!,
                                style: t.caption.withColor(c.onNavyMuted),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all(s.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: s.xs,
                        runSpacing: s.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          AppMetaTag(
                            icon: AppIcons.users,
                            label: '${widget.capacity} seats',
                          ),
                          AppMetaTag(
                            icon: AppIcons.rupee,
                            label: widget.halfDayRatePaise != null &&
                                    widget.halfDayRatePaise! > 0
                                ? 'from ${formatInrFromPaise(widget.halfDayRatePaise!)} / half day + GST'
                                : 'from ${formatInrFromPaise(widget.hourlyRatePaise)} + GST',
                            tabular: true,
                          ),
                          if (widget.rating != null)
                            AppMetaTag(
                              icon: AppIcons.star,
                              label: widget.rating!.toStringAsFixed(1),
                              tabular: true,
                            ),
                        ],
                      ),
                      if (widget.availableOnSelectedDate) ...[
                        SizedBox(height: s.sm),
                        Row(
                          children: [
                            Container(
                              width: 24,
                              height: 2,
                              color: c.brass500,
                            ),
                            SizedBox(width: s.xs),
                            Expanded(
                              child: Text(
                                'Available on selected date',
                                style: t.caption.semibold.withColor(c.brassInk),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact metadata pill used beneath venue cards.
class AppMetaTag extends StatelessWidget {
  const AppMetaTag({
    required this.icon,
    required this.label,
    this.tabular = false,
    super.key,
  });

  final AppIcons icon;
  final String label;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: s.xs, vertical: s.xxs),
      decoration: BoxDecoration(
        color: c.ivory100,
        borderRadius: context.radii.smBorder,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(icon, size: 14, color: c.inkMuted),
          SizedBox(width: s.xxs),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  tabular ? context.text.caption.tabular : context.text.caption,
            ),
          ),
        ],
      ),
    );
  }
}

/// Add-on selection row with 64 px rounded thumbnail, unit price in brassInk, optional
/// stock/included pills, tap ripple for detail preview, and direct-entry flip stepper.
class AddonRow extends StatelessWidget {
  const AddonRow({
    required this.title,
    required this.unitPricePaise,
    required this.quantity,
    required this.onQuantityChanged,
    this.unitLabel,
    this.description,
    this.icon = AppIcons.chair,
    this.thumbnail,
    this.maxQuantity = 500,
    this.minQuantity = 1,
    this.stockBadge,
    this.isIncluded = false,
    this.stepPresetsTrigger,
    this.onTap,
    super.key,
  });

  final String title;
  final String? description;
  final int unitPricePaise;
  final String? unitLabel;
  final int quantity;
  final ValueChanged<int> onQuantityChanged;
  final AppIcons icon;
  final Widget? thumbnail;
  final int maxQuantity;
  final int minQuantity;
  final String? stockBadge;
  final bool isIncluded;
  final int? stepPresetsTrigger;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final selected = quantity > 0;
    final effectiveMin =
        minQuantity.clamp(1, maxQuantity < 1 ? 1 : maxQuantity);
    final presetThreshold = stepPresetsTrigger ?? 20;

    final unitSuffix = unitLabel != null && unitLabel!.trim().isNotEmpty
        ? ' / $unitLabel'
        : '';
    final priceLabel = isIncluded && unitPricePaise == 0
        ? 'Included with venue'
        : isIncluded
            ? 'Included · extra ${formatInrFromPaise(unitPricePaise)}$unitSuffix'
            : '${formatInrFromPaise(unitPricePaise)}$unitSuffix';

    final thumb = Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: c.ivory100,
        borderRadius: r.smBorder,
        border: Border.all(color: c.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: thumbnail ??
          Center(
            child: AppIcon(
              icon,
              color: c.isDark ? c.brass500 : c.navy900,
            ),
          ),
    );

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: s.xs,
          runSpacing: s.xxs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(title, style: t.body.semibold),
            if (isIncluded)
              Container(
                padding: EdgeInsets.symmetric(horizontal: s.xs, vertical: 2),
                decoration: BoxDecoration(
                  color: c.successSoft,
                  borderRadius: r.fullBorder,
                ),
                child: Text(
                  'Included',
                  style: t.caption.semibold.withColor(c.successInk),
                ),
              ),
            if (stockBadge != null && stockBadge!.trim().isNotEmpty)
              Container(
                padding: EdgeInsets.symmetric(horizontal: s.xs, vertical: 2),
                decoration: BoxDecoration(
                  color: c.warningSoft,
                  borderRadius: r.fullBorder,
                ),
                child: Text(
                  stockBadge!,
                  style: t.caption.semibold.withColor(c.warningInk),
                ),
              ),
          ],
        ),
        if (description != null && description!.trim().isNotEmpty) ...[
          SizedBox(height: s.xxs),
          Text(
            description!,
            style: t.caption,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        SizedBox(height: s.xxs),
        Text(
          priceLabel,
          style: t.caption.semibold.tabular.withColor(
            isIncluded && unitPricePaise == 0 ? c.successInk : c.brassInk,
          ),
        ),
      ],
    );

    final stepper = QuantityFlipStepper(
      value: quantity,
      max: maxQuantity,
      minNonZero: effectiveMin,
      allowQuickPresets: maxQuantity >= presetThreshold,
      unitPricePaise: unitPricePaise,
      onChanged: onQuantityChanged,
    );

    return AnimatedContainer(
      duration: context.motion.fast,
      curve: context.motion.curveStandard,
      decoration: BoxDecoration(
        color: selected ? c.brass100.withValues(alpha: 0.35) : c.surface,
        borderRadius: r.mdBorder,
        border: Border.all(color: selected ? c.brass500 : c.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: r.mdBorder,
          child: Padding(
            padding: EdgeInsets.all(s.md),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final rule = AnimatedContainer(
                  duration: context.motion.fast,
                  width: 3,
                  height: 48,
                  margin: EdgeInsets.only(right: s.sm),
                  decoration: BoxDecoration(
                    color: selected ? c.brass500 : Colors.transparent,
                    borderRadius: r.fullBorder,
                  ),
                );

                if (constraints.maxWidth < 420) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          rule,
                          thumb,
                          SizedBox(width: s.md),
                          Expanded(child: details),
                        ],
                      ),
                      SizedBox(height: s.sm),
                      Align(
                        alignment: Alignment.centerRight,
                        child: stepper,
                      ),
                    ],
                  );
                }

                return Row(
                  children: [
                    rule,
                    thumb,
                    SizedBox(width: s.md),
                    Expanded(child: details),
                    SizedBox(width: s.sm),
                    stepper,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Editorial summary card with optional overline label and bottom action.
class SummaryCard extends StatelessWidget {
  const SummaryCard({
    required this.title,
    required this.child,
    this.overline,
    this.trailing,
    super.key,
  });

  final String title;
  final Widget child;
  final String? overline;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return Container(
      padding: EdgeInsets.all(s.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: context.radii.mdBorder,
        border: Border.all(color: c.line),
        boxShadow: context.elevation.e1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (overline != null) ...[
                      Text(overline!.toUpperCase(), style: t.overline),
                      SizedBox(height: s.xxs),
                    ],
                    Text(title, style: t.h3),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          SizedBox(height: s.md),
          child,
        ],
      ),
    );
  }
}

/// Staff dashboard KPI tile (hairline style with clipped brass top thread, tabular count-up, optional delta & sparkline).
class KpiTile extends StatelessWidget {
  const KpiTile({
    required this.label,
    required this.value,
    this.numericValue,
    this.deltaLabel,
    this.deltaPositive = true,
    this.sparklineValues,
    this.formatter,
    this.icon,
    super.key,
  });

  final String label;
  final String value;
  final int? numericValue;
  final String? deltaLabel;
  final bool deltaPositive;
  final List<double>? sparklineValues;
  final String Function(int)? formatter;
  final AppIcons? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.line),
        borderRadius: context.radii.mdBorder,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 2,
            decoration: const BoxDecoration(gradient: AppColors.gradKesari),
          ),
          Padding(
            padding: EdgeInsets.all(s.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(label, style: t.caption.semibold),
                    ),
                    if (icon != null)
                      AppIcon(icon!, size: 18, color: c.inkMuted),
                  ],
                ),
                SizedBox(height: s.sm),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: numericValue != null
                          ? CountUp(
                              value: numericValue!,
                              formatter: formatter,
                              style: t.h1,
                            )
                          : Text(
                              value,
                              style: t.h1.tabular,
                            ),
                    ),
                    if (sparklineValues != null && sparklineValues!.length >= 2)
                      Sparkline(
                        values: sparklineValues!,
                        color: deltaPositive ? c.brass500 : c.danger,
                      ),
                  ],
                ),
                if (deltaLabel != null) ...[
                  SizedBox(height: s.xs),
                  Text(
                    deltaLabel!,
                    style: t.caption.semibold.withColor(
                      deltaPositive ? c.successInk : c.dangerInk,
                    ),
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

/// Stat tile pairing a large metric with a wider sparkline and subtitle.
class StatSparklineTile extends StatelessWidget {
  const StatSparklineTile({
    required this.title,
    required this.metric,
    required this.values,
    this.subtitle,
    super.key,
  });

  final String title;
  final String metric;
  final List<double> values;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return KpiTile(
      label: title,
      value: metric,
      deltaLabel: subtitle,
      sparklineValues: values,
    );
  }
}

/// Calm staff approval card (file 02 §4.1 & §5):
/// plain-English summary sentence, 3 facts row, "Needs Principal" tag, urgency text, and 3 decision buttons.
class ApprovalCard extends StatelessWidget {
  const ApprovalCard({
    required this.summarySentence,
    required this.dateTimeLabel,
    required this.guestsLabel,
    required this.amountLabel,
    required this.waitingLabel,
    required this.onApprove,
    required this.onRequestChanges,
    required this.onReject,
    this.needsPrincipal = false,
    this.escalationReason,
    this.venueName,
    this.venueIcon,
    this.eventTitle,
    this.organiserLabel,
    this.aiKeyword,
    this.aiSummary,
    this.onTapCard,
    this.onMoreActions,
    super.key,
  });

  final String summarySentence;
  final String dateTimeLabel;
  final String guestsLabel;
  final String amountLabel;
  final String waitingLabel;
  final VoidCallback onApprove;
  final VoidCallback onRequestChanges;
  final VoidCallback onReject;
  final bool needsPrincipal;
  final String? escalationReason;
  final String? venueName;
  final AppIcons? venueIcon;
  final String? eventTitle;
  final String? organiserLabel;
  final String? aiKeyword;
  final String? aiSummary;
  final VoidCallback? onTapCard;
  final VoidCallback? onMoreActions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: r.mdBorder,
        border: Border.all(color: needsPrincipal ? c.brass500 : c.line),
        boxShadow: context.elevation.e1,
      ),
      child: InkWell(
        onTap: onTapCard,
        borderRadius: r.mdBorder,
        child: Padding(
          padding: EdgeInsets.all(s.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: s.sm,
                runSpacing: s.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  if (venueName != null && venueName!.trim().isNotEmpty)
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: s.sm,
                        vertical: s.xxs,
                      ),
                      decoration: BoxDecoration(
                        color: c.ivory100,
                        borderRadius: r.smBorder,
                        border: Border.all(color: c.line),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppIcon(
                            venueIcon ?? AppIcons.venueAdmin,
                            size: 14,
                            color: c.saffronInk,
                          ),
                          SizedBox(width: s.xxs),
                          Flexible(
                            child: Text(
                              venueName!,
                              style: t.caption.semibold.withColor(c.ink),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (aiKeyword != null && aiKeyword!.trim().isNotEmpty)
                    StatusPill(
                      label: aiKeyword!,
                      tone: StatusTone.brass,
                      icon: AppIcons.customise,
                    ),
                  if (needsPrincipal)
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: s.sm,
                        vertical: s.xxs,
                      ),
                      decoration: BoxDecoration(
                        color: c.brass100,
                        borderRadius: r.smBorder,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppIcon(
                            AppIcons.shieldCheck,
                            size: 14,
                            color: c.brassInk,
                          ),
                          SizedBox(width: s.xxs),
                          Flexible(
                            child: Text(
                              'Needs Principal',
                              style: t.caption.semibold.withColor(c.ink),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIcon(AppIcons.clock, size: 14, color: c.warningInk),
                      SizedBox(width: s.xxs),
                      Flexible(
                        child: Text(
                          waitingLabel,
                          style: t.caption.semibold.withColor(c.warningInk),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (onMoreActions != null) ...[
                        SizedBox(width: s.xs),
                        AppIconButton(
                          icon: AppIcons.moreHorizontal,
                          tooltip: 'More options',
                          onPressed: onMoreActions,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              SizedBox(height: s.sm),
              if (eventTitle != null && eventTitle!.trim().isNotEmpty) ...[
                Text(
                  eventTitle!,
                  style: t.h3.withColor(c.ink),
                ),
                if (organiserLabel != null &&
                    organiserLabel!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    organiserLabel!,
                    style: t.caption.semibold.withColor(c.saffronInk),
                  ),
                ],
                SizedBox(height: s.xs),
                Text(
                  (aiSummary != null && aiSummary!.trim().isNotEmpty)
                      ? aiSummary!
                      : summarySentence,
                  style: t.body.withColor(c.inkMuted),
                ),
              ] else
                Text(
                  summarySentence,
                  style: t.h3.copyWith(fontWeight: FontWeight.w500),
                ),
              if (escalationReason != null && escalationReason!.isNotEmpty) ...[
                SizedBox(height: s.xs),
                Text(
                  escalationReason!,
                  style: t.caption.withColor(c.inkMuted),
                ),
              ],
              SizedBox(height: s.md),
              Wrap(
                spacing: s.lg,
                runSpacing: s.xs,
                children: [
                  _FactItem(icon: AppIcons.calendar, label: dateTimeLabel),
                  _FactItem(icon: AppIcons.users, label: guestsLabel),
                  _FactItem(
                    icon: AppIcons.rupee,
                    label: amountLabel,
                    tabular: true,
                  ),
                ],
              ),
              SizedBox(height: s.md),
              Divider(color: c.line, height: 1),
              SizedBox(height: s.md),
              Wrap(
                spacing: s.sm,
                runSpacing: s.sm,
                children: [
                  AppPrimaryButton(
                    label: 'Approve',
                    leadingIcon: AppIcons.check,
                    onPressed: onApprove,
                  ),
                  AppSecondaryButton(
                    label: 'Request changes',
                    leadingIcon: AppIcons.requestChanges,
                    onPressed: onRequestChanges,
                  ),
                  AppDestructiveButton(
                    label: 'Reject',
                    leadingIcon: AppIcons.close,
                    onPressed: onReject,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FactItem extends StatelessWidget {
  const _FactItem({
    required this.icon,
    required this.label,
    this.tabular = false,
  });

  final AppIcons icon;
  final String label;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIcon(icon, size: 15, color: c.inkMuted),
        SizedBox(width: context.space.xs),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: tabular
                ? context.text.body.semibold.tabular
                : context.text.body,
          ),
        ),
      ],
    );
  }
}

/// Upcoming event card for Profile & Bookings headers (ivory-100 card, thumbnail, venue, IST date, countdown pill).
class UpcomingEventCard extends StatelessWidget {
  const UpcomingEventCard({
    required this.venueName,
    required this.eventTitle,
    required this.dateRangeLabel,
    required this.countdownLabel,
    required this.status,
    this.thumbnail,
    this.onTap,
    super.key,
  });

  final String venueName;
  final String eventTitle;
  final String dateRangeLabel;
  final String countdownLabel;
  final BookingStatus status;
  final Widget? thumbnail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Material(
      color: c.ivory100,
      borderRadius: r.mdBorder,
      child: InkWell(
        onTap: onTap,
        borderRadius: r.mdBorder,
        child: Container(
          padding: EdgeInsets.all(s.md),
          decoration: BoxDecoration(
            borderRadius: r.mdBorder,
            border: Border.all(color: c.line),
          ),
          child: Row(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: c.navy900,
                  borderRadius: r.smBorder,
                ),
                clipBehavior: Clip.antiAlias,
                child: thumbnail ??
                    Center(
                      child: AppIcon(
                        AppIcons.auditorium,
                        size: 28,
                        color: c.onNavy,
                      ),
                    ),
              ),
              SizedBox(width: s.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: s.xs,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: c.brass100,
                            borderRadius: r.fullBorder,
                          ),
                          child: Text(
                            countdownLabel,
                            style: t.caption.semibold.tabular.withColor(c.ink),
                          ),
                        ),
                        SizedBox(width: s.xs),
                        BookingStatusPill(status: status),
                      ],
                    ),
                    SizedBox(height: s.xs),
                    Text(
                      eventTitle,
                      style: t.bodyLarge.semibold,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '$venueName · $dateRangeLabel',
                      style: t.caption.withColor(c.inkMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              AppIcon(AppIcons.chevronRight, size: 18, color: c.inkMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Entry pass card rendering a high-contrast QR code drawn in code (`qr_flutter`)
/// paired with booking reference, venue, IST date/time, and guest count.
class BookingPassQrCard extends StatelessWidget {
  const BookingPassQrCard({
    required this.referenceCode,
    required this.qrPayload,
    required this.venueName,
    required this.eventName,
    required this.dateRangeLabel,
    required this.guestsLabel,
    this.status = BookingStatus.confirmed,
    this.onShare,
    super.key,
  });

  final String referenceCode;
  final String qrPayload;
  final String venueName;
  final String eventName;
  final String dateRangeLabel;
  final String guestsLabel;
  final BookingStatus status;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: r.lgBorder,
        border: Border.all(color: c.line),
        boxShadow: context.elevation.e2,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            color: c.navy900,
            padding: EdgeInsets.all(s.lg),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CAMPUS ENTRY PASS',
                        style: t.overline.withColor(c.brass500),
                      ),
                      SizedBox(height: s.xxs),
                      Text(
                        referenceCode,
                        style: t.h2.tabular.withColor(c.onNavy),
                      ),
                    ],
                  ),
                ),
                BookingStatusPill(status: status),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.all(s.lg),
            child: Row(
              children: [
                Container(
                  padding: EdgeInsets.all(s.sm),
                  decoration: BoxDecoration(
                    color: c.onNavy,
                    borderRadius: r.mdBorder,
                    border: Border.all(color: c.brass500),
                  ),
                  child: QrImageView(
                    data: qrPayload,
                    size: 112,
                    padding: EdgeInsets.zero,
                    eyeStyle: QrEyeStyle(
                      color: c.navy950,
                    ),
                    dataModuleStyle: QrDataModuleStyle(
                      color: c.navy950,
                    ),
                  ),
                ),
                SizedBox(width: s.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        eventName,
                        style: t.h3,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: s.xxs),
                      Text(
                        venueName,
                        style: t.body.semibold.withColor(c.brassInk),
                      ),
                      SizedBox(height: s.xs),
                      Text(dateRangeLabel, style: t.caption.tabular),
                      SizedBox(height: s.xxs),
                      Text(guestsLabel, style: t.caption.tabular),
                      if (onShare != null) ...[
                        SizedBox(height: s.sm),
                        AppSecondaryButton(
                          label: 'Share pass',
                          leadingIcon: AppIcons.share,
                          onPressed: onShare,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
