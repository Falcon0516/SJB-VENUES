import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/addon_detail_sheet.dart';
import 'package:venue_booking_app/features/venues/domain/venue_media_resolver.dart';
import 'package:venue_booking_app/features/venues/presentation/venue_detail_providers.dart';

/// Ranked customiser venue recommendations: Best Match hero card with crisp
/// high-contrast [MatchGauge] (`c.onNavy` on dark `PlasterCard`), interactive
/// `"You may also need"` add-on inspection (`AddonDetailSheet`), and pre-filled
/// "View and book" action.
class CustomiseResultsView extends ConsumerStatefulWidget {
  const CustomiseResultsView({
    required this.results,
    required this.isLoading,
    required this.answers,
    required this.missingPromptDismissed,
    required this.onEditPreferences,
    required this.onViewAndBook,
    required this.onAcceptMissingPreference,
    required this.onDismissMissingPreference,
    this.error,
    this.onRetry,
    super.key,
  });

  final List<CustomiserRecommendationDto> results;
  final bool isLoading;
  final Map<String, dynamic> answers;
  final bool missingPromptDismissed;
  final VoidCallback onEditPreferences;
  final void Function(
    CustomiserRecommendationDto rec,
    BookingPrefillData prefill,
  ) onViewAndBook;
  final ValueChanged<String> onAcceptMissingPreference;
  final VoidCallback onDismissMissingPreference;
  final AppFailure? error;
  final VoidCallback? onRetry;

  @override
  ConsumerState<CustomiseResultsView> createState() =>
      _CustomiseResultsViewState();
}

class _CustomiseResultsViewState extends ConsumerState<CustomiseResultsView> {
  final Map<String, int> _customAddonQuantities = <String, int>{};

  BookingPrefillData _buildPrefill(CustomiserRecommendationDto rec) {
    final rawOccupancy = widget.answers['occupancy'];
    final attendees = rawOccupancy is num ? rawOccupancy.toInt() : null;
    final rawEventType = widget.answers['event_type']?.toString();
    final eventKind =
        rawEventType == null ? null : BookingEventKind.fromWire(rawEventType);
    final addons = <String, int>{
      for (final addonId in rec.suggestedAddonIds)
        addonId: _customAddonQuantities[addonId] ?? 1,
    };
    return BookingPrefillData(
      venueId: rec.venue.id,
      venueSlug: rec.venue.slug,
      attendees: attendees,
      layout: (attendees ?? 0) <= 60
          ? SeatingLayout.classroom
          : SeatingLayout.theatre,
      eventType: eventKind,
      addonQuantities: addons,
    );
  }

  AddonDto _resolveSuggestedAddon(String id, VenueDetailDto? detail) {
    if (detail != null) {
      for (final a in detail.addons) {
        if (a.id == id || a.slug == id) return a;
      }
    }
    final label = id.replaceFirst('addon-', '').replaceAll('-', ' ');
    final capLabel = label.isEmpty
        ? 'Equipment add-on'
        : '${label[0].toUpperCase()}${label.substring(1)}';
    final isChair = id.toLowerCase().contains('chair');
    return AddonDto(
      id: id,
      slug: id,
      name: capLabel,
      description:
          'Pre-selected equipment recommendation matched to your event brief.',
      unit: AddonUnit.piece,
      unitPricePaise: isChair ? 2500 : 15000,
      maxQuantity: isChair ? 300 : 25,
      iconKey: isChair ? 'chair' : 'mic',
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final useFakeApi = ref.watch(appEnvProvider).useFakeApi;

    if (widget.isLoading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const VenueCardSkeleton(),
          SizedBox(height: s.md),
          const ApprovalCardSkeleton(),
        ],
      );
    }

    if (widget.error != null && widget.results.isEmpty) {
      return ErrorStateView(
        failure: widget.error,
        onRetry: widget.onRetry,
      );
    }

    if (widget.results.isEmpty) {
      return EmptyStateView(
        title: 'No matching halls found',
        message:
            'Try increasing your budget ceiling or adjusting expected attendance.',
        icon: AppIcons.search,
        actionLabel: 'Edit preferences',
        onAction: widget.onEditPreferences,
      );
    }

    final best = widget.results.first;
    final others = widget.results.skip(1).toList();
    final missingPrompt =
        !widget.missingPromptDismissed ? best.missingPreferencePrompt : null;
    final bestDetail =
        ref.watch(venueDetailProvider(best.venue.slug)).valueOrNull?.detail;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Recommended venues',
                style: t.h2,
              ),
            ),
            AppTextButton(
              label: 'Adjust criteria',
              leadingIcon: AppIcons.sliders,
              onPressed: widget.onEditPreferences,
            ),
          ],
        ),
        SizedBox(height: s.md),

        // #1 Best Match featured dark PlasterCard
        _RecommendationCard(
          rec: best,
          isBestMatch: true,
          useFakeApi: useFakeApi,
          onBookTap: () => widget.onViewAndBook(best, _buildPrefill(best)),
        ),

        if (others.isNotEmpty) ...[
          SizedBox(height: s.lg),
          for (var i = 0; i < others.length; i++) ...[
            _RecommendationCard(
              rec: others[i],
              isBestMatch: false,
              useFakeApi: useFakeApi,
              onBookTap: () =>
                  widget.onViewAndBook(others[i], _buildPrefill(others[i])),
            ),
            if (i < others.length - 1) SizedBox(height: s.md),
          ],
        ],

        if (best.suggestedAddonIds.isNotEmpty) ...[
          SizedBox(height: s.xl),
          OpenSection(
            title: 'You may also need',
            subtitle:
                'Tap any recommended item to inspect specs or customise quantity.',
            child: Wrap(
              spacing: s.xs,
              runSpacing: s.xs,
              children: [
                for (final id in best.suggestedAddonIds)
                  Builder(
                    builder: (context) {
                      final addon = _resolveSuggestedAddon(id, bestDetail);
                      final qty = _customAddonQuantities[id] ?? 1;
                      return ActionChip(
                        avatar: AppIcon(
                          AppIcons.plus,
                          size: 14,
                          color: qty > 0 ? c.onNavy : c.brassInk,
                        ),
                        label: Text(
                          qty > 1 ? '${addon.name} ($qty)' : addon.name,
                        ),
                        backgroundColor: qty > 0 ? c.navy900 : c.surface,
                        side: BorderSide(
                          color: qty > 0 ? c.brass500 : c.line,
                        ),
                        labelStyle: t.caption.semibold.withColor(
                          qty > 0 ? c.onNavy : c.ink,
                        ),
                        onPressed: () {
                          AddonDetailSheet.show(
                            context,
                            addon: addon,
                            initialQuantity: qty,
                            onApply: (nextQty) {
                              setState(() {
                                _customAddonQuantities[id] = nextQty;
                              });
                            },
                          );
                        },
                      );
                    },
                  ),
              ],
            ),
          ),
        ],

        if (missingPrompt != null && missingPrompt.isNotEmpty) ...[
          SizedBox(height: s.xl),
          Container(
            padding: EdgeInsets.all(s.md),
            decoration: BoxDecoration(
              color: c.brass100,
              borderRadius: r.mdBorder,
              border: Border.all(color: c.brass500),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(missingPrompt, style: t.bodyLarge.semibold),
                SizedBox(height: s.sm),
                Row(
                  children: [
                    AppPrimaryButton(
                      label: 'Yes, include it',
                      onPressed: () =>
                          widget.onAcceptMissingPreference('power_backup'),
                    ),
                    SizedBox(width: s.sm),
                    AppSecondaryButton(
                      label: 'No, keep current',
                      onPressed: widget.onDismissMissingPreference,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],

        SizedBox(height: s.lg),
        Text(
          'Estimated using our planner · Final quote confirms at checkout.',
          style: t.caption.withColor(c.inkMuted),
        ),
      ],
    );
  }
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({
    required this.rec,
    required this.isBestMatch,
    required this.useFakeApi,
    required this.onBookTap,
  });

  final CustomiserRecommendationDto rec;
  final bool isBestMatch;
  final bool useFakeApi;
  final VoidCallback onBookTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final v = rec.venue;
    final resolvedCover = VenueMediaResolver.resolveMediaUrl(
      v.coverMedia.cardUrl,
      venueSlug: v.slug,
      category: v.category,
      useFakeApi: useFakeApi,
    );

    final inner = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: isBestMatch ? 88 : 68,
              height: isBestMatch ? 88 : 68,
              decoration: BoxDecoration(
                color: c.navy900,
                borderRadius: r.smBorder,
              ),
              clipBehavior: Clip.antiAlias,
              child: SjbNetworkImage(
                url: resolvedCover,
                blurhash: v.coverMedia.blurhash,
              ),
            ),
            SizedBox(width: s.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isBestMatch)
                    Padding(
                      padding: EdgeInsets.only(bottom: s.xxs),
                      child: const StatusPill(
                        label: 'Best match',
                        tone: StatusTone.brass,
                        icon: AppIcons.checkCircle,
                      ),
                    ),
                  Text(
                    v.name,
                    style: (isBestMatch ? t.h2 : t.h3)
                        .withColor(isBestMatch ? c.onNavy : c.ink),
                  ),
                  SizedBox(height: s.xxs),
                  Text(
                    '${v.campusLocation} · ${v.capacity} seats',
                    style: t.caption.withColor(
                      isBestMatch ? c.onNavyMuted : c.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: s.sm),
            CircularGauge(
              percentage: rec.matchPercentage,
              size: isBestMatch ? 64 : 52,
              textColor: isBestMatch ? c.onNavy : c.ink,
              trackColor: isBestMatch ? c.lineOnDark : c.line,
            ),
          ],
        ),
        SizedBox(height: s.md),
        for (final reason in rec.reasons) ...[
          Padding(
            padding: EdgeInsets.only(bottom: s.xxs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIcon(
                  AppIcons.check,
                  size: 15,
                  color: isBestMatch ? c.brass500 : c.brassInk,
                ),
                SizedBox(width: s.xs),
                Expanded(
                  child: Text(
                    reason,
                    style: t.body.withColor(
                      isBestMatch ? c.onNavy : c.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        SizedBox(height: s.md),
        Divider(
          color: isBestMatch ? c.lineOnDark : c.line,
          height: 1,
        ),
        SizedBox(height: s.md),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ESTIMATED COST',
                    style: t.overline.withColor(
                      isBestMatch ? c.onNavyMuted : c.inkMuted,
                    ),
                  ),
                  Text(
                    formatInrFromPaise(rec.estimatedTotalPaise),
                    style: (isBestMatch ? t.h2 : t.h3).tabular.withColor(
                          isBestMatch ? c.saffron300 : c.saffronInk,
                        ),
                  ),
                ],
              ),
            ),
            AppPrimaryButton(
              label: 'View and book',
              trailingIcon: AppIcons.forward,
              inverted: isBestMatch,
              onPressed: onBookTap,
            ),
          ],
        ),
      ],
    );

    if (isBestMatch) {
      return ClipRRect(
        borderRadius: r.mdBorder,
        child: Stack(
          children: [
            PlasterCard(showWindowLight: true, child: inner),
            const Positioned.fill(
              child: IgnorePointer(
                child: Opacity(
                  opacity: 0.22,
                  child: DecoratedBox(
                    decoration: BoxDecoration(gradient: AppColors.gradSunrise),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: EdgeInsets.all(s.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: r.mdBorder,
        border: Border.all(color: c.line),
      ),
      child: inner,
    );
  }
}
