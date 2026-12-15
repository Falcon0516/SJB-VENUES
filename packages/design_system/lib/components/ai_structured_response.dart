import 'package:design_system/components/buttons.dart';
import 'package:design_system/components/cards.dart';
import 'package:design_system/components/chips.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/colors.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';

/// Semantic tone for AI metrics, slots, and badges.
enum AiBlockTone { neutral, navy, saffron, green, amber, red }

AiBlockTone aiBlockToneFromWire(String? raw) {
  switch (raw?.trim().toLowerCase()) {
    case 'green':
    case 'success':
    case 'available':
    case 'confirmed':
      return AiBlockTone.green;
    case 'amber':
    case 'warning':
    case 'pending':
    case 'saffron':
      return AiBlockTone.amber;
    case 'red':
    case 'danger':
    case 'booked':
    case 'blocked':
      return AiBlockTone.red;
    case 'navy':
    case 'info':
    case 'internal':
      return AiBlockTone.navy;
    default:
      return AiBlockTone.neutral;
  }
}

/// Interactive follow-up option inside a clarification block.
@immutable
class AiClarificationOption {
  const AiClarificationOption({
    required this.label,
    this.queryAppend,
    this.intent,
  });

  final String label;
  final String? queryAppend;
  final String? intent;
}

/// One structured item inside a metrics, bullets, slot_list, profile_card,
/// clarification, or actions AI block.
@immutable
class AiBlockItem {
  const AiBlockItem({
    this.label = '',
    this.value = '',
    this.detail = '',
    this.badge = '',
    this.tone = AiBlockTone.neutral,
    this.route,
    this.intent,
    this.queryAppend,
    this.options = const <AiClarificationOption>[],
    this.subItems = const <String>[],
  });

  factory AiBlockItem.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'] as List? ?? const [];
    final parsedOptions = rawOptions
        .whereType<Map<dynamic, dynamic>>()
        .map(
          (o) => AiClarificationOption(
            label: (o['label'] ?? '').toString(),
            queryAppend: o['query_append']?.toString() ??
                o['queryAppend']?.toString(),
            intent: o['intent']?.toString(),
          ),
        )
        .where((o) => o.label.trim().isNotEmpty)
        .toList(growable: false);

    final rawSubs = json['sub_items'] as List? ??
        json['subItems'] as List? ??
        const [];

    return AiBlockItem(
      label: (json['label'] ?? json['title'] ?? '').toString(),
      value: (json['value'] ?? '').toString(),
      detail: (json['detail'] ?? json['description'] ?? '').toString(),
      badge: (json['badge'] ?? json['status'] ?? '').toString(),
      tone: aiBlockToneFromWire(json['tone']?.toString()),
      route: json['route']?.toString(),
      intent: json['intent']?.toString(),
      queryAppend:
          json['query_append']?.toString() ?? json['queryAppend']?.toString(),
      options: parsedOptions,
      subItems: rawSubs.map((e) => e.toString()).toList(growable: false),
    );
  }

  final String label;
  final String value;
  final String detail;
  final String badge;
  final AiBlockTone tone;
  final String? route;
  final String? intent;
  final String? queryAppend;
  final List<AiClarificationOption> options;
  final List<String> subItems;
}

/// One typed presentation block returned by Principal AI or Customiser Concierge.
@immutable
class AiBlockSection {
  const AiBlockSection({
    required this.kind,
    this.title,
    this.body,
    this.items = const <AiBlockItem>[],
    this.badges = const <String>[],
  });

  factory AiBlockSection.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List? ?? const [];
    final parsedItems = <AiBlockItem>[];
    for (final raw in rawItems) {
      if (raw is Map) {
        parsedItems.add(
          AiBlockItem.fromJson(raw.map((k, v) => MapEntry(k.toString(), v))),
        );
      } else if (raw != null) {
        parsedItems.add(AiBlockItem(label: raw.toString()));
      }
    }
    final rawBadges = json['badges'] as List? ?? const [];
    return AiBlockSection(
      kind: (json['kind'] ?? 'bullets').toString(),
      title: json['title']?.toString(),
      body: json['body']?.toString(),
      items: parsedItems,
      badges: rawBadges.map((e) => e.toString()).toList(growable: false),
    );
  }

  final String kind;
  final String? title;
  final String? body;
  final List<AiBlockItem> items;
  final List<String> badges;
}

/// Parses plain/Markdown AI output into structured [AiBlockSection]s when the
/// backend does not explicitly emit structured blocks.
abstract final class AiBlockParser {
  static List<AiBlockSection> parseOrFallback({
    required List<AiBlockSection> blocks,
    required String fallbackMarkdown,
  }) {
    if (blocks.isNotEmpty) return blocks;
    return fromMarkdown(fallbackMarkdown);
  }

  static List<AiBlockSection> fromMarkdown(String markdown) {
    final normalized = markdown.replaceAll('\r\n', '\n').trim();
    if (normalized.isEmpty) return const <AiBlockSection>[];

    final sections = <AiBlockSection>[];
    String? currentHeading;
    final bodyLines = <String>[];
    final bullets = <AiBlockItem>[];

    void flushSection() {
      if (bullets.isNotEmpty) {
        sections.add(
          AiBlockSection(
            kind: 'bullets',
            title: currentHeading,
            body: bodyLines.isNotEmpty ? bodyLines.join(' ') : null,
            items: List<AiBlockItem>.from(bullets),
          ),
        );
      } else if (bodyLines.isNotEmpty) {
        sections.add(
          AiBlockSection(
            kind: sections.isEmpty ? 'summary' : 'bullets',
            title: currentHeading,
            body: bodyLines.join('\n'),
          ),
        );
      }
      bodyLines.clear();
      bullets.clear();
    }

    for (final rawLine in normalized.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('### ') ||
          line.startsWith('## ') ||
          line.startsWith('# ')) {
        flushSection();
        currentHeading = line.replaceFirst(RegExp(r'^#{1,3}\s+'), '').trim();
        continue;
      }

      final bulletMatch =
          RegExp(r'^(?:[-*•]|(\d+)\.)\s+(.+)$').firstMatch(line);
      if (bulletMatch != null) {
        final content = bulletMatch.group(2)!.trim();
        final colonIdx = content.indexOf(':');
        if (colonIdx > 1 && colonIdx < 36) {
          final prefix = content.substring(0, colonIdx).replaceAll('**', '').trim();
          final rest = content.substring(colonIdx + 1).trim();
          bullets.add(AiBlockItem(label: prefix, detail: rest));
        } else {
          bullets.add(AiBlockItem(detail: content));
        }
        continue;
      }

      bodyLines.add(line);
    }
    flushSection();
    return sections;
  }
}

/// Renders structured AI blocks cleanly as visual summary banners, KPI tiles,
/// multi-level bullet cards, slot rows, verified profile cards, clarification
/// confirmation boxes, and deep-link action buttons.
class AiStructuredResponseView extends StatelessWidget {
  const AiStructuredResponseView({
    required this.blocks,
    this.fallbackMarkdown = '',
    this.onClarificationSelected,
    this.onActionSelected,
    super.key,
  });

  final List<AiBlockSection> blocks;
  final String fallbackMarkdown;
  final void Function(AiClarificationOption option)? onClarificationSelected;
  final void Function(AiBlockItem action)? onActionSelected;

  @override
  Widget build(BuildContext context) {
    final resolved = AiBlockParser.parseOrFallback(
      blocks: blocks,
      fallbackMarkdown: fallbackMarkdown,
    );
    if (resolved.isEmpty) {
      return const SizedBox.shrink();
    }

    final s = context.space;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < resolved.length; i++) ...[
          _AiBlockCard(
            section: resolved[i],
            onClarificationSelected: onClarificationSelected,
            onActionSelected: onActionSelected,
          ),
          if (i < resolved.length - 1) SizedBox(height: s.sm),
        ],
      ],
    );
  }
}

class _AiBlockCard extends StatelessWidget {
  const _AiBlockCard({
    required this.section,
    this.onClarificationSelected,
    this.onActionSelected,
  });

  final AiBlockSection section;
  final void Function(AiClarificationOption option)? onClarificationSelected;
  final void Function(AiBlockItem action)? onActionSelected;

  @override
  Widget build(BuildContext context) {
    switch (section.kind) {
      case 'summary':
        return _SummaryBlock(section: section);
      case 'metrics':
        return _MetricsBlock(section: section);
      case 'slot_list':
        return _SlotListBlock(
          section: section,
          onActionSelected: onActionSelected,
        );
      case 'profile_card':
        return _ProfileCardBlock(section: section);
      case 'clarification':
        return _ClarificationBlock(
          section: section,
          onClarificationSelected: onClarificationSelected,
        );
      case 'actions':
        return _ActionsBlock(
          section: section,
          onActionSelected: onActionSelected,
        );
      case 'bullets':
      default:
        return _BulletsBlock(section: section);
    }
  }
}

class _SummaryBlock extends StatelessWidget {
  const _SummaryBlock({required this.section});
  final AiBlockSection section;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Container(
      padding: EdgeInsets.all(s.md),
      decoration: BoxDecoration(
        color: c.ivory100,
        borderRadius: r.mdBorder,
        border: Border.all(color: c.brass500.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((section.title ?? '').trim().isNotEmpty ||
              section.badges.isNotEmpty)
            Row(
              children: [
                AppIcon(AppIcons.customise, size: 16, color: c.saffronInk),
                SizedBox(width: s.xs),
                if ((section.title ?? '').trim().isNotEmpty)
                  Expanded(
                    child: Text(
                      section.title!,
                      style: t.bodyLarge.semibold.withColor(c.ink),
                    ),
                  )
                else
                  const Spacer(),
                for (final badge in section.badges.take(3)) ...[
                  SizedBox(width: s.xxs),
                  StatusPill(label: badge, tone: StatusTone.brass),
                ],
              ],
            ),
          if ((section.body ?? '').trim().isNotEmpty) ...[
            if ((section.title ?? '').trim().isNotEmpty ||
                section.badges.isNotEmpty)
              SizedBox(height: s.xs),
            AiRichInlineText(
              section.body!,
              baseStyle: t.body.withColor(c.ink),
              boldStyle: t.body.semibold.withColor(c.ink),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricsBlock extends StatelessWidget {
  const _MetricsBlock({required this.section});
  final AiBlockSection section;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if ((section.title ?? '').trim().isNotEmpty) ...[
          Text(section.title!, style: t.overline.withColor(c.inkMuted)),
          SizedBox(height: s.xs),
        ],
        Wrap(
          spacing: s.sm,
          runSpacing: s.sm,
          children: [
            for (final item in section.items)
              Container(
                constraints: const BoxConstraints(minWidth: 120),
                padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.sm),
                decoration: BoxDecoration(
                  color: _toneBackground(c, item.tone),
                  borderRadius: r.mdBorder,
                  border: Border.all(color: _toneBorder(c, item.tone)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.label,
                      style: t.caption.withColor(c.inkMuted),
                    ),
                    SizedBox(height: s.xxs),
                    Text(
                      item.value,
                      style: t.h3.tabular.withColor(_toneForeground(c, item.tone)),
                    ),
                    if (item.detail.isNotEmpty)
                      Text(item.detail, style: t.caption.withColor(c.inkMuted)),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _BulletsBlock extends StatelessWidget {
  const _BulletsBlock({required this.section});
  final AiBlockSection section;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return LinenCard(
      padding: EdgeInsets.all(s.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((section.title ?? '').trim().isNotEmpty) ...[
            Text(section.title!, style: t.bodyLarge.semibold.withColor(c.ink)),
            SizedBox(height: s.xs),
          ],
          if ((section.body ?? '').trim().isNotEmpty) ...[
            AiRichInlineText(
              section.body!,
              baseStyle: t.body.withColor(c.ink),
              boldStyle: t.body.semibold.withColor(c.ink),
            ),
            if (section.items.isNotEmpty) SizedBox(height: s.xs),
          ],
          for (final item in section.items) ...[
            Padding(
              padding: EdgeInsets.only(bottom: s.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    margin: EdgeInsets.only(top: 8, right: s.sm),
                    decoration: BoxDecoration(
                      color: _toneForeground(
                        c,
                        item.tone == AiBlockTone.neutral
                            ? AiBlockTone.amber
                            : item.tone,
                      ),
                      shape: BoxShape.circle,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (item.label.isNotEmpty && item.detail.isNotEmpty)
                          AiRichInlineText(
                            '**${item.label}:** ${item.detail}',
                            baseStyle: t.body.withColor(c.ink),
                            boldStyle: t.body.semibold.withColor(c.ink),
                          )
                        else
                          AiRichInlineText(
                            item.detail.isNotEmpty ? item.detail : item.label,
                            baseStyle: t.body.withColor(c.ink),
                            boldStyle: t.body.semibold.withColor(c.ink),
                          ),
                        for (final sub in item.subItems)
                          Padding(
                            padding: EdgeInsets.only(top: 2, left: s.sm),
                            child: AiRichInlineText(
                              '• $sub',
                              baseStyle: t.caption.withColor(c.inkMuted),
                              boldStyle: t.caption.semibold.withColor(c.ink),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (item.badge.isNotEmpty) ...[
                    SizedBox(width: s.xs),
                    StatusPill(
                      label: item.badge,
                      tone: _toStatusTone(item.tone),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SlotListBlock extends StatelessWidget {
  const _SlotListBlock({
    required this.section,
    this.onActionSelected,
  });

  final AiBlockSection section;
  final void Function(AiBlockItem action)? onActionSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return LinenCard(
      padding: EdgeInsets.all(s.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((section.title ?? '').trim().isNotEmpty) ...[
            Row(
              children: [
                AppIcon(AppIcons.clock, size: 16, color: c.saffronInk),
                SizedBox(width: s.xs),
                Expanded(
                  child: Text(
                    section.title!,
                    style: t.bodyLarge.semibold.withColor(c.ink),
                  ),
                ),
              ],
            ),
            SizedBox(height: s.sm),
          ],
          for (var i = 0; i < section.items.length; i++) ...[
            InkWell(
              onTap: section.items[i].route != null && onActionSelected != null
                  ? () => onActionSelected!(section.items[i])
                  : null,
              borderRadius: r.smBorder,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xs),
                decoration: BoxDecoration(
                  color: _toneBackground(c, section.items[i].tone),
                  borderRadius: r.smBorder,
                  border: Border.all(
                    color: _toneBorder(c, section.items[i].tone),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: _toneForeground(c, section.items[i].tone),
                        shape: BoxShape.circle,
                      ),
                    ),
                    SizedBox(width: s.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            section.items[i].label,
                            style: t.body.semibold.withColor(c.ink),
                          ),
                          if (section.items[i].detail.isNotEmpty)
                            Text(
                              section.items[i].detail,
                              style: t.caption.withColor(c.inkMuted),
                            ),
                        ],
                      ),
                    ),
                    if (section.items[i].value.isNotEmpty) ...[
                      SizedBox(width: s.xs),
                      Text(
                        section.items[i].value,
                        style: t.caption.semibold.tabular.withColor(c.ink),
                      ),
                    ],
                    if (section.items[i].badge.isNotEmpty) ...[
                      SizedBox(width: s.xs),
                      StatusPill(
                        label: section.items[i].badge,
                        tone: _toStatusTone(section.items[i].tone),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (i < section.items.length - 1) SizedBox(height: s.xs),
          ],
        ],
      ),
    );
  }
}

class _ProfileCardBlock extends StatelessWidget {
  const _ProfileCardBlock({required this.section});
  final AiBlockSection section;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Container(
      padding: EdgeInsets.all(s.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: r.mdBorder,
        border: Border.all(color: c.lineStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(AppIcons.shieldCheck, size: 18, color: c.successInk),
              SizedBox(width: s.xs),
              Expanded(
                child: Text(
                  section.title ?? 'Verified requester record',
                  style: t.bodyLarge.semibold.withColor(c.ink),
                ),
              ),
              for (final b in section.badges.take(2)) ...[
                SizedBox(width: s.xxs),
                StatusPill(label: b, tone: StatusTone.success),
              ],
            ],
          ),
          if ((section.body ?? '').isNotEmpty) ...[
            SizedBox(height: s.xs),
            Text(section.body!, style: t.body.withColor(c.inkMuted)),
          ],
          if (section.items.isNotEmpty) ...[
            SizedBox(height: s.sm),
            Wrap(
              spacing: s.md,
              runSpacing: s.xs,
              children: [
                for (final item in section.items)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(item.label, style: t.overline.withColor(c.inkMuted)),
                      Text(
                        item.value.isNotEmpty ? item.value : item.detail,
                        style: t.body.semibold.withColor(c.ink),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ClarificationBlock extends StatelessWidget {
  const _ClarificationBlock({
    required this.section,
    this.onClarificationSelected,
  });

  final AiBlockSection section;
  final void Function(AiClarificationOption option)? onClarificationSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Container(
      padding: EdgeInsets.all(s.md),
      decoration: BoxDecoration(
        color: c.warningSoft,
        borderRadius: r.mdBorder,
        border: Border.all(color: c.saffron500, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(AppIcons.help, size: 18, color: c.saffronInk),
              SizedBox(width: s.xs),
              Expanded(
                child: Text(
                  section.title ?? 'Quick confirmation needed',
                  style: t.bodyLarge.semibold.withColor(c.ink),
                ),
              ),
              const StatusPill(
                label: 'Confirm intent',
                tone: StatusTone.warning,
              ),
            ],
          ),
          if ((section.body ?? '').isNotEmpty) ...[
            SizedBox(height: s.xs),
            AiRichInlineText(
              section.body!,
              baseStyle: t.body.withColor(c.ink),
              boldStyle: t.body.semibold.withColor(c.ink),
            ),
          ],
          for (final item in section.items) ...[
            SizedBox(height: s.sm),
            if (item.label.isNotEmpty)
              Text(item.label, style: t.body.semibold.withColor(c.ink)),
            if (item.options.isNotEmpty) ...[
              SizedBox(height: s.xs),
              Wrap(
                spacing: s.xs,
                runSpacing: s.xs,
                children: [
                  for (final opt in item.options)
                    AppSecondaryButton(
                      label: opt.label,
                      leadingIcon: AppIcons.check,
                      onPressed: onClarificationSelected == null
                          ? null
                          : () => onClarificationSelected!(opt),
                    ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ActionsBlock extends StatelessWidget {
  const _ActionsBlock({
    required this.section,
    this.onActionSelected,
  });

  final AiBlockSection section;
  final void Function(AiBlockItem action)? onActionSelected;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    if (section.items.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: s.sm,
      runSpacing: s.xs,
      children: [
        for (var i = 0; i < section.items.length; i++)
          if (i == 0)
            AppPrimaryButton(
              label: section.items[i].label,
              leadingIcon: AppIcons.arrowUpRight,
              onPressed: onActionSelected == null
                  ? null
                  : () => onActionSelected!(section.items[i]),
            )
          else
            AppSecondaryButton(
              label: section.items[i].label,
              leadingIcon: AppIcons.arrowUpRight,
              onPressed: onActionSelected == null
                  ? null
                  : () => onActionSelected!(section.items[i]),
            ),
      ],
    );
  }
}

/// Renders inline `**bold**` and `__bold__` spans cleanly without raw asterisks.
class AiRichInlineText extends StatelessWidget {
  const AiRichInlineText(
    this.raw, {
    required this.baseStyle,
    required this.boldStyle,
    super.key,
  });

  final String raw;
  final TextStyle baseStyle;
  final TextStyle boldStyle;

  @override
  Widget build(BuildContext context) {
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

Color _toneBackground(AppColors c, AiBlockTone tone) {
  switch (tone) {
    case AiBlockTone.green:
      return c.successSoft;
    case AiBlockTone.amber:
      return c.warningSoft;
    case AiBlockTone.red:
      return c.dangerSoft;
    case AiBlockTone.navy:
      return c.infoSoft;
    case AiBlockTone.saffron:
      return c.brass100;
    case AiBlockTone.neutral:
      return c.ivory50;
  }
}

Color _toneBorder(AppColors c, AiBlockTone tone) {
  switch (tone) {
    case AiBlockTone.green:
      return c.success.withValues(alpha: 0.35);
    case AiBlockTone.amber:
      return c.warning.withValues(alpha: 0.40);
    case AiBlockTone.red:
      return c.danger.withValues(alpha: 0.40);
    case AiBlockTone.navy:
      return c.royal.withValues(alpha: 0.30);
    case AiBlockTone.saffron:
      return c.saffron500.withValues(alpha: 0.40);
    case AiBlockTone.neutral:
      return c.line;
  }
}

Color _toneForeground(AppColors c, AiBlockTone tone) {
  switch (tone) {
    case AiBlockTone.green:
      return c.successInk;
    case AiBlockTone.amber:
      return c.warningInk;
    case AiBlockTone.red:
      return c.danger;
    case AiBlockTone.navy:
      return c.navy900;
    case AiBlockTone.saffron:
      return c.saffronInk;
    case AiBlockTone.neutral:
      return c.ink;
  }
}

StatusTone _toStatusTone(AiBlockTone tone) {
  switch (tone) {
    case AiBlockTone.green:
      return StatusTone.success;
    case AiBlockTone.amber:
      return StatusTone.warning;
    case AiBlockTone.red:
      return StatusTone.danger;
    case AiBlockTone.saffron:
      return StatusTone.brass;
    case AiBlockTone.navy:
      return StatusTone.info;
    case AiBlockTone.neutral:
      return StatusTone.neutral;
  }
}
