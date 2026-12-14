import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/venues/domain/venue_media_resolver.dart';

/// Displays the AI Concierge natural-language formatted answer card followed by
/// suggested venue match cards with direct venue-detail and booking redirections.
class CustomiseAskResultsView extends ConsumerWidget {
  const CustomiseAskResultsView({
    required this.response,
    required this.onOpenVenueDetail,
    required this.onBookVenue,
    super.key,
  });

  final CustomiserAskResponseDto response;
  final ValueChanged<String> onOpenVenueDetail;
  final void Function(String venueSlug, BookingPrefillData prefill) onBookVenue;

  BookingPrefillData _buildPrefill(CustomiserAskMatchDto match) {
    final attendees = match.prefillAttendees;
    final rawEvent = match.prefillEventType;
    final rawLayout = match.prefillLayout;
    return BookingPrefillData(
      venueId: match.venue.id,
      venueSlug: match.venue.slug,
      attendees: attendees,
      startsAtUtc: match.prefillStartsAtUtc,
      endsAtUtc: match.prefillEndsAtUtc,
      layout: rawLayout != null
          ? SeatingLayout.fromWire(rawLayout)
          : ((attendees ?? 0) <= 60
              ? SeatingLayout.classroom
              : SeatingLayout.theatre),
      eventType: rawEvent != null ? BookingEventKind.fromWire(rawEvent) : null,
      addonQuantities: {
        for (final id in match.suggestedAddonIds) id: 1,
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final useFakeApi = ref.watch(appEnvProvider).useFakeApi;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (response.answer.trim().isNotEmpty) ...[
          LinenCard(
            showSubtleGrain: true,
            padding: EdgeInsets.all(s.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: c.navy900,
                        borderRadius: r.smBorder,
                      ),
                      child: Center(
                        child: AppIcon(
                          AppIcons.customise,
                          size: 16,
                          color: c.brass500,
                        ),
                      ),
                    ),
                    SizedBox(width: s.sm),
                    Expanded(
                      child: Text(
                        'Concierge answer',
                        style: t.h3,
                      ),
                    ),
                    if (response.source != null &&
                        response.source!.trim().isNotEmpty)
                      StatusPill(
                        label: response.source == 'llm'
                            ? 'AI Concierge'
                            : 'Campus Guide',
                        tone: StatusTone.brass,
                      ),
                  ],
                ),
                SizedBox(height: s.md),
                Divider(color: c.line, height: 1),
                SizedBox(height: s.md),
                _FormattedConciergeAnswer(text: response.answer),
              ],
            ),
          ),
          SizedBox(height: s.xl),
        ],
        if (response.matches.isNotEmpty) ...[
          Text('Suggested venues', style: t.h2),
          SizedBox(height: s.xs),
          Text(
            'Jump directly to a venue page for photos and rules, or start booking with your details pre-filled.',
            style: t.caption.withColor(c.inkMuted),
          ),
          SizedBox(height: s.md),
          for (var i = 0; i < response.matches.length; i++) ...[
            _ConciergeMatchCard(
              match: response.matches[i],
              isBestMatch: i == 0,
              useFakeApi: useFakeApi,
              onOpenDetail: () =>
                  onOpenVenueDetail(response.matches[i].venue.slug),
              onBookNow: () => onBookVenue(
                response.matches[i].venue.slug,
                _buildPrefill(response.matches[i]),
              ),
            ),
            if (i < response.matches.length - 1) SizedBox(height: s.md),
          ],
        ] else if (response.redirectTargets.isNotEmpty) ...[
          Text('Related venues', style: t.h3),
          SizedBox(height: s.sm),
          Wrap(
            spacing: s.sm,
            runSpacing: s.xs,
            children: [
              for (final target in response.redirectTargets)
                AppPrimaryButton(
                  label: 'Open ${target.name} →',
                  onPressed: () => onOpenVenueDetail(target.slug),
                ),
            ],
          ),
        ] else ...[
          const EmptyStateView(
            title: 'No direct venue match',
            message:
                'Try rephrasing with your expected attendance, venue name, or event type.',
            icon: AppIcons.search,
          ),
        ],
      ],
    );
  }
}

class _ConciergeMatchCard extends StatelessWidget {
  const _ConciergeMatchCard({
    required this.match,
    required this.isBestMatch,
    required this.useFakeApi,
    required this.onOpenDetail,
    required this.onBookNow,
  });

  final CustomiserAskMatchDto match;
  final bool isBestMatch;
  final bool useFakeApi;
  final VoidCallback onOpenDetail;
  final VoidCallback onBookNow;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final v = match.venue;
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
              width: isBestMatch ? 84 : 68,
              height: isBestMatch ? 84 : 68,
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
              percentage: match.matchPercent,
              size: isBestMatch ? 64 : 52,
              textColor: isBestMatch ? c.onNavy : c.ink,
              trackColor: isBestMatch ? c.lineOnDark : c.line,
            ),
          ],
        ),
        if (match.reasons.isNotEmpty) ...[
          SizedBox(height: s.md),
          for (final reason in match.reasons)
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
                      style: t.body.withColor(isBestMatch ? c.onNavy : c.ink),
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (match.rulesNote != null && match.rulesNote!.trim().isNotEmpty) ...[
          SizedBox(height: s.sm),
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(s.sm),
            decoration: BoxDecoration(
              color:
                  isBestMatch ? c.navy700.withValues(alpha: 0.85) : c.ivory100,
              borderRadius: r.smBorder,
              border: Border.all(
                color: isBestMatch ? c.lineOnDark : c.line,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIcon(
                  AppIcons.rules,
                  size: 15,
                  color: isBestMatch ? c.brass500 : c.brassInk,
                ),
                SizedBox(width: s.xs),
                Expanded(
                  child: Text(
                    match.rulesNote!.trim(),
                    style: t.caption.withColor(
                      isBestMatch ? c.onNavyMuted : c.inkMuted,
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
        if (match.estimatedCostPaise > 0) ...[
          Text(
            'ESTIMATED COST',
            style: t.overline.withColor(
              isBestMatch ? c.onNavyMuted : c.inkMuted,
            ),
          ),
          SizedBox(height: s.xxs),
          Text(
            formatInrFromPaise(match.estimatedCostPaise),
            style: (isBestMatch ? t.h2 : t.h3).tabular.withColor(
                  isBestMatch ? c.saffron300 : c.saffronInk,
                ),
          ),
          SizedBox(height: s.md),
        ],
        Wrap(
          spacing: s.sm,
          runSpacing: s.xs,
          children: [
            AppPrimaryButton(
              label: 'Open ${v.name} →',
              inverted: isBestMatch,
              onPressed: onOpenDetail,
            ),
            if (isBestMatch)
              OutlinedButton(
                onPressed: onBookNow,
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.onNavy,
                  side: BorderSide(color: c.lineOnDark),
                  minimumSize: Size(s.minTouchTarget, s.buttonHeight),
                  shape: RoundedRectangleBorder(borderRadius: r.mdBorder),
                  textStyle: t.body.semibold,
                ),
                child: const Text('Book Now →'),
              )
            else
              AppSecondaryButton(
                label: 'Book Now →',
                onPressed: onBookNow,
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

/// Renders natural-language responses with clean headings, bullets, and bold
/// inline highlights without showing raw markdown symbols.
class _FormattedConciergeAnswer extends StatelessWidget {
  const _FormattedConciergeAnswer({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final lines = text.replaceAll('\r\n', '\n').split('\n');

    final widgets = <Widget>[];
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        if (widgets.isNotEmpty) {
          widgets.add(SizedBox(height: s.xs));
        }
        continue;
      }

      if (line.startsWith('### ') ||
          line.startsWith('## ') ||
          line.startsWith('# ')) {
        final heading = line.replaceFirst(RegExp(r'^#{1,3}\s+'), '').trim();
        widgets.add(
          Padding(
            padding: EdgeInsets.only(top: s.xs, bottom: s.xxs),
            child: _richLine(
              heading,
              baseStyle: t.bodyLarge.semibold.withColor(c.ink),
              boldStyle: t.bodyLarge.semibold.withColor(c.ink),
            ),
          ),
        );
        continue;
      }

      final bulletMatch =
          RegExp(r'^(?:[-*•]|(\d+)\.)\s+(.+)$').firstMatch(line);
      if (bulletMatch != null) {
        final number = bulletMatch.group(1);
        final content = bulletMatch.group(2)!.trim();
        widgets.add(
          Padding(
            padding: EdgeInsets.only(bottom: s.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (number != null)
                  Padding(
                    padding: EdgeInsets.only(right: s.xs, top: 1),
                    child: Text(
                      '$number.',
                      style: t.body.semibold.withColor(c.brassInk),
                    ),
                  )
                else
                  Container(
                    width: 6,
                    height: 6,
                    margin: EdgeInsets.only(top: 8, right: s.sm),
                    decoration: BoxDecoration(
                      color: c.brass500,
                      shape: BoxShape.circle,
                    ),
                  ),
                Expanded(
                  child: _richLine(
                    content,
                    baseStyle: t.body.withColor(c.ink),
                    boldStyle: t.body.semibold.withColor(c.ink),
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      widgets.add(
        Padding(
          padding: EdgeInsets.only(bottom: s.xs),
          child: _richLine(
            line,
            baseStyle: t.body.withColor(c.ink),
            boldStyle: t.body.semibold.withColor(c.ink),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  Widget _richLine(
    String raw, {
    required TextStyle baseStyle,
    required TextStyle boldStyle,
  }) {
    final cleaned = raw.replaceAll('`', '');
    final spans = <InlineSpan>[];
    final pattern = RegExp(r'\*\*(.+?)\*\*|__(.+?)__');
    var cursor = 0;

    for (final match in pattern.allMatches(cleaned)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(
            text: cleaned.substring(cursor, match.start).replaceAll('*', ''),
            style: baseStyle,
          ),
        );
      }
      final boldText = (match.group(1) ?? match.group(2) ?? '').trim();
      if (boldText.isNotEmpty) {
        spans.add(TextSpan(text: boldText, style: boldStyle));
      }
      cursor = match.end;
    }

    if (cursor < cleaned.length) {
      spans.add(
        TextSpan(
          text: cleaned.substring(cursor).replaceAll('*', ''),
          style: baseStyle,
        ),
      );
    }

    return Text.rich(TextSpan(children: spans));
  }
}
