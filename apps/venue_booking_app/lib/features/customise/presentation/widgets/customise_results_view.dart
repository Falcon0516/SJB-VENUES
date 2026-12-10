import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';

/// Ranked customiser venue recommendations: Best Match hero card with sweeping
/// [MatchGauge], plain-language reasons, suggested add-ons, missing-preference prompt,
/// and pre-filled "View and book" action.
class CustomiseResultsView extends StatelessWidget {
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

  BookingPrefillData _buildPrefill(CustomiserRecommendationDto rec) {
    final rawOccupancy = answers['occupancy'];
    final attendees = rawOccupancy is num ? rawOccupancy.toInt() : null;
    final rawEventType = answers['event_type']?.toString();
    final eventKind =
        rawEventType == null ? null : BookingEventKind.fromWire(rawEventType);
    final addons = <String, int>{
      for (final addonId in rec.suggestedAddonIds) addonId: 1,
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

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    if (isLoading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const VenueCardSkeleton(),
          SizedBox(height: s.md),
          const ApprovalCardSkeleton(),
        ],
      );
    }

    if (error != null && results.isEmpty) {
      return ErrorStateView(
        failure: error,
        onRetry: onRetry,
      );
    }

    if (results.isEmpty) {
      return EmptyStateView(
        title: 'No matching halls found',
        message: 'Try increasing your budget ceiling or adjusting expected attendance.',
        icon: AppIcons.search,
        actionLabel: 'Edit preferences',
        onAction: onEditPreferences,
      );
    }

    final best = results.first;
    final others = results.skip(1).toList();
    final missingPrompt = !missingPromptDismissed
        ? best.missingPreferencePrompt
        : null;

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
              onPressed: onEditPreferences,
            ),
          ],
        ),
        SizedBox(height: s.md),

        // #1 Best Match featured card
        _RecommendationCard(
          rec: best,
          isBestMatch: true,
          onBookTap: () => onViewAndBook(best, _buildPrefill(best)),
        ),

        if (others.isNotEmpty) ...[
          SizedBox(height: s.lg),
          for (var i = 0; i < others.length; i++) ...[
            _RecommendationCard(
              rec: others[i],
              isBestMatch: false,
              onBookTap: () =>
                  onViewAndBook(others[i], _buildPrefill(others[i])),
            ),
            if (i < others.length - 1) SizedBox(height: s.md),
          ],
        ],

        if (best.suggestedAddonIds.isNotEmpty) ...[
          SizedBox(height: s.xl),
          OpenSection(
            title: 'You may also need',
            subtitle: 'Pre-selected automatically when you tap View and book.',
            child: Wrap(
              spacing: s.xs,
              runSpacing: s.xs,
              children: [
                for (final id in best.suggestedAddonIds)
                  AppMetaTag(
                    icon: AppIcons.plus,
                    label: id.replaceFirst('addon-', '').replaceAll('-', ' '),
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
                      onPressed: () => onAcceptMissingPreference('power_backup'),
                    ),
                    SizedBox(width: s.sm),
                    AppSecondaryButton(
                      label: 'No, keep current',
                      onPressed: onDismissMissingPreference,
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
    required this.onBookTap,
  });

  final CustomiserRecommendationDto rec;
  final bool isBestMatch;
  final VoidCallback onBookTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final v = rec.venue;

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
              child: SjbNetworkImage.fromMedia(
                v.coverMedia,
                logicalWidth: 160,
                devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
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
                  color: c.brass500,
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
                    style: (isBestMatch ? t.h2 : t.h3)
                        .tabular
                        .withColor(isBestMatch ? c.brass500 : c.navy900),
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
      return PlasterCard(showWindowLight: true, child: inner);
    }
    return LinenCard(child: inner);
  }
}
