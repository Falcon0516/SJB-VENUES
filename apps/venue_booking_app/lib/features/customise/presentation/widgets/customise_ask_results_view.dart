import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/venues/domain/venue_media_resolver.dart';

/// Displays the AI Concierge structured block answer card (including prominent
/// interactive clarification confirmations when needed) followed by suggested
/// venue match cards with direct venue-detail and booking redirections.
class CustomiseAskResultsView extends ConsumerStatefulWidget {
  const CustomiseAskResultsView({
    required this.response,
    required this.onOpenVenueDetail,
    required this.onBookVenue,
    this.onClarificationSelected,
    this.onFollowUpSubmitted,
    this.activeQueryContext,
    this.isAsking = false,
    super.key,
  });

  final CustomiserAskResponseDto response;
  final ValueChanged<String> onOpenVenueDetail;
  final void Function(String venueSlug, BookingPrefillData prefill) onBookVenue;
  final ValueChanged<ClarifyingOptionDto>? onClarificationSelected;
  final ValueChanged<String>? onFollowUpSubmitted;
  final String? activeQueryContext;
  final bool isAsking;

  @override
  ConsumerState<CustomiseAskResultsView> createState() =>
      _CustomiseAskResultsViewState();
}

class _CustomiseAskResultsViewState
    extends ConsumerState<CustomiseAskResultsView> {
  final TextEditingController _followUpCtrl = TextEditingController();

  @override
  void dispose() {
    _followUpCtrl.dispose();
    super.dispose();
  }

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

  List<AiBlockSection> _buildStructuredSections() {
    final parsed = <AiBlockSection>[
      for (final raw in widget.response.blocks) AiBlockSection.fromJson(raw),
    ];

    if (widget.response.needsClarification &&
        widget.response.clarifyingQuestions.isNotEmpty) {
      final withoutRawClarification =
          parsed.where((b) => b.kind != 'clarification').toList();
      final existingClarification =
          parsed.where((b) => b.kind == 'clarification').firstOrNull;

      final clarificationBlock = AiBlockSection(
        kind: 'clarification',
        title: existingClarification?.title ?? 'Confirmation needed',
        body: existingClarification?.body ??
            'Confirm your participant count, activity setup, and schedule before locking in a venue:',
        badges: existingClarification?.badges ??
            const <String>['Needs confirmation'],
        items: [
          for (final q in widget.response.clarifyingQuestions)
            AiBlockItem(
              label: q.question,
              options: [
                for (final opt in q.options)
                  AiClarificationOption(
                    label: opt.label,
                    queryAppend: opt.queryAppend,
                    intent: opt.intent,
                  ),
              ],
            ),
        ],
      );

      final rest = withoutRawClarification.isNotEmpty
          ? withoutRawClarification
          : AiBlockParser.fromMarkdown(widget.response.answer);

      return <AiBlockSection>[
        clarificationBlock,
        ...rest,
      ];
    }

    final normalized = <AiBlockSection>[];
    for (final sec in parsed) {
      if (sec.kind == 'clarification') {
        final normalizedItems = <AiBlockItem>[
          for (final item in sec.items)
            if (item.options.isNotEmpty)
              item
            else if (item.label.isNotEmpty &&
                ((item.intent ?? '').isNotEmpty ||
                    (item.queryAppend ?? '').isNotEmpty))
              AiBlockItem(
                label: item.detail,
                options: [
                  AiClarificationOption(
                    label: item.label,
                    queryAppend: item.queryAppend,
                    intent: item.intent,
                  ),
                ],
              )
            else
              item,
        ];
        normalized.add(
          AiBlockSection(
            kind: sec.kind,
            title: sec.title,
            body: sec.body,
            items: normalizedItems,
            badges: sec.badges,
          ),
        );
      } else {
        normalized.add(sec);
      }
    }
    return normalized;
  }

  void _handleClarificationTap(AiClarificationOption opt) {
    final cb = widget.onClarificationSelected;
    if (cb == null) return;
    ClarifyingOptionDto? matched;
    for (final q in widget.response.clarifyingQuestions) {
      for (final candidate in q.options) {
        if (candidate.label == opt.label ||
            (opt.intent != null && candidate.intent == opt.intent)) {
          matched = candidate;
          break;
        }
      }
      if (matched != null) break;
    }
    cb(
      matched ??
          ClarifyingOptionDto(
            label: opt.label,
            queryAppend: opt.queryAppend ?? opt.label,
            intent: opt.intent ?? '',
          ),
    );
  }

  void _handleBlockActionTap(AiBlockItem action) {
    final route = action.route?.trim() ?? '';
    if (route.isEmpty) return;
    if (route.startsWith('/venues/')) {
      final remainder = route.substring('/venues/'.length);
      final parts = remainder.split('/');
      final slug = parts.first.trim();
      if (slug.isEmpty) return;
      if (parts.length > 1 && parts[1] == 'book') {
        final match = widget.response.matches
            .where((m) => m.venue.slug == slug)
            .firstOrNull;
        if (match != null) {
          widget.onBookVenue(slug, _buildPrefill(match));
        } else {
          final target = widget.response.redirectTargets
              .where((t) => t.slug == slug)
              .firstOrNull;
          widget.onBookVenue(
            slug,
            BookingPrefillData(
              venueId: target?.venueId ?? slug,
              venueSlug: slug,
            ),
          );
        }
        return;
      }
      widget.onOpenVenueDetail(slug);
    }
  }

  void _submitFollowUp() {
    final text = _followUpCtrl.text.trim();
    if (text.isEmpty) return;
    widget.onFollowUpSubmitted?.call(text);
    _followUpCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final useFakeApi = ref.watch(appEnvProvider).useFakeApi;
    final sections = _buildStructuredSections();
    final hasStructuredContent =
        sections.isNotEmpty || widget.response.answer.trim().isNotEmpty;
    final showClarificationReply = widget.response.needsClarification &&
        widget.onFollowUpSubmitted != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasStructuredContent) ...[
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
                        widget.response.needsClarification
                            ? 'Confirmation needed'
                            : 'Concierge answer',
                        style: t.h3,
                      ),
                    ),
                    if (widget.response.needsClarification)
                      const StatusPill(
                        label: 'Needs confirmation',
                        tone: StatusTone.warning,
                      )
                    else if (widget.response.source != null &&
                        widget.response.source!.trim().isNotEmpty)
                      StatusPill(
                        label: widget.response.source == 'llm'
                            ? 'AI Concierge'
                            : 'Campus Guide',
                        tone: StatusTone.brass,
                      ),
                  ],
                ),
                if (widget.activeQueryContext != null &&
                    widget.activeQueryContext!.trim().isNotEmpty) ...[
                  SizedBox(height: s.sm),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: s.sm,
                      vertical: s.xs,
                    ),
                    decoration: BoxDecoration(
                      color: c.ivory100,
                      borderRadius: r.smBorder,
                      border: Border.all(color: c.line),
                    ),
                    child: Row(
                      children: [
                        AppIcon(
                          AppIcons.checkCircle,
                          size: 14,
                          color: c.brassInk,
                        ),
                        SizedBox(width: s.xs),
                        Expanded(
                          child: Text(
                            widget.activeQueryContext!,
                            style: t.caption.withColor(c.inkMuted),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                SizedBox(height: s.md),
                Divider(color: c.line, height: 1),
                SizedBox(height: s.md),
                AiStructuredResponseView(
                  blocks: sections,
                  fallbackMarkdown: widget.response.answer,
                  onClarificationSelected:
                      widget.onClarificationSelected == null
                          ? null
                          : _handleClarificationTap,
                  onActionSelected: _handleBlockActionTap,
                ),
                if (showClarificationReply) ...[
                  SizedBox(height: s.md),
                  Divider(color: c.line, height: 1),
                  SizedBox(height: s.md),
                  Text(
                    'Or reply directly with your confirmation',
                    style: t.caption.semibold.withColor(c.inkMuted),
                  ),
                  SizedBox(height: s.xs),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: AppTextField(
                          controller: _followUpCtrl,
                          hintText: 'Reply with your confirmation...',
                          prefixIcon: AppIcons.chat,
                          onSubmitted: (_) => _submitFollowUp(),
                        ),
                      ),
                      SizedBox(width: s.sm),
                      AppPrimaryButton(
                        label: 'Confirm',
                        isLoading: widget.isAsking,
                        onPressed: widget.isAsking ? null : _submitFollowUp,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: s.xl),
        ],
        if (widget.response.matches.isNotEmpty) ...[
          Text('Suggested venues', style: t.h2),
          SizedBox(height: s.xs),
          Text(
            'Jump directly to a venue page for photos and rules, or start booking with your details pre-filled.',
            style: t.caption.withColor(c.inkMuted),
          ),
          SizedBox(height: s.md),
          for (var i = 0; i < widget.response.matches.length; i++) ...[
            _ConciergeMatchCard(
              match: widget.response.matches[i],
              isBestMatch: i == 0,
              useFakeApi: useFakeApi,
              onOpenDetail: () =>
                  widget.onOpenVenueDetail(widget.response.matches[i].venue.slug),
              onBookNow: () => widget.onBookVenue(
                widget.response.matches[i].venue.slug,
                _buildPrefill(widget.response.matches[i]),
              ),
            ),
            if (i < widget.response.matches.length - 1) SizedBox(height: s.md),
          ],
        ] else if (widget.response.redirectTargets.isNotEmpty) ...[
          Text('Related venues', style: t.h3),
          SizedBox(height: s.sm),
          Wrap(
            spacing: s.sm,
            runSpacing: s.xs,
            children: [
              for (final target in widget.response.redirectTargets)
                AppPrimaryButton(
                  label: 'Open ${target.name} →',
                  onPressed: () => widget.onOpenVenueDetail(target.slug),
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
