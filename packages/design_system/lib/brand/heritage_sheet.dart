import 'package:design_system/brand/heritage_banner.dart';
import 'package:design_system/brand/heritage_banner_artwork.dart';
import 'package:design_system/brand/heritage_models.dart';
import 'package:design_system/brand/saffron_header_theme.dart';
import 'package:design_system/components/buttons.dart';
import 'package:design_system/components/feedback_overlays.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/motion/draw_rule.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';

/// Shared modal sheet displaying the static Full Heritage Banner, leadership
/// lineage from `heritage.json`, institutional values, and official website link.
abstract final class HeritageSheet {
  static const String institutionalValues =
      'Humanity · Honesty · Integrity · Teamwork · Continuous Learning · Innovation';
  static const String institutionalWebsite = 'https://www.sjbit.edu.in';

  static Future<void> show(
    BuildContext context, {
    bool showKannada = false,
    VoidCallback? onVisitWebsite,
  }) {
    final content = HeritageContent.of(context);
    return AppBottomSheet.show<void>(
      context,
      title: showKannada
          ? 'ಎಸ್.ಜೆ.ಬಿ. ತಾಂತ್ರಿಕ ಮಹಾವಿದ್ಯಾಲಯ'
          : 'SJB Institute of Technology',
      subtitle: showKannada
          ? 'ಶ್ರೀ ಆದಿಚುಂಚನಗಿರಿ ಶಿಕ್ಷಣ ಟ್ರಸ್ಟ್ ®'
          : 'Sri Adichunchanagiri Shikshana Trust ®',
      child: _HeritageSheetBody(
        content: content,
        showKannada: showKannada,
        onVisitWebsite: onVisitWebsite,
      ),
    );
  }
}

class _HeritageSheetBody extends StatelessWidget {
  const _HeritageSheetBody({
    required this.content,
    required this.showKannada,
    this.onVisitWebsite,
  });

  final HeritageContent content;
  final bool showKannada;
  final VoidCallback? onVisitWebsite;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final marks = HeritageMark.fromContent(content);
    final orderedSlots = content.orderedMarks;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: r.mdBorder,
            child: const HeritageBannerArtwork(maxWidth: 960),
          ),
          SizedBox(height: s.md),
          for (var i = 0; i < orderedSlots.length; i++) ...[
            _HeritageSlotTile(
              slot: orderedSlots[i],
              mark: marks[i],
              showKannada: showKannada,
            ),
            if (i < orderedSlots.length - 1) SizedBox(height: s.xs),
          ],
          SizedBox(height: s.md),
          const Center(child: DrawRule(width: 140, showOrnaments: true)),
          SizedBox(height: s.md),
          Container(
            padding: EdgeInsets.all(s.md),
            decoration: BoxDecoration(
              color: c.ivory100,
              borderRadius: r.mdBorder,
              border: Border.all(color: c.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Institutional Values',
                  style: t.overline.withColor(c.saffronInk),
                ),
                SizedBox(height: s.xxs),
                Text(
                  HeritageSheet.institutionalValues,
                  style: t.body.medium,
                ),
                SizedBox(height: s.xs),
                Text(
                  'BGS Health & Education City, Kengeri, Bengaluru – 560 060 · Autonomous · NAAC A+',
                  style: t.caption,
                ),
              ],
            ),
          ),
          if (onVisitWebsite != null) ...[
            SizedBox(height: s.md),
            AppSecondaryButton(
              label: 'Visit sjbit.edu.in',
              leadingIcon: AppIcons.externalLink,
              expanded: true,
              onPressed: onVisitWebsite,
            ),
          ],
        ],
      ),
    );
  }
}

class _HeritageSlotTile extends StatelessWidget {
  const _HeritageSlotTile({
    required this.slot,
    required this.mark,
    required this.showKannada,
  });

  final HeritageSlot slot;
  final HeritageMark mark;
  final bool showKannada;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final title = showKannada && slot.displayKannadaName != null
        ? slot.displayKannadaName!
        : slot.displayName;
    final designation = slot.displayDesignation;

    return Material(
      color: c.surface,
      borderRadius: r.smBorder,
      child: InkWell(
        borderRadius: r.smBorder,
        onTap: () => showSjbHeritageViewerDialog(
          context: context,
          item: SjbHeritageHeaderItem(
            id: slot.id == 'heritage_1'
                ? 'balagangadharanatha'
                : slot.id == 'heritage_2'
                    ? 'nirmalanandanatha'
                    : slot.id == 'heritage_3'
                        ? 'prakashnath'
                        : slot.id == 'silver_jubilee_25'
                            ? 'silver_jubilee_25'
                            : 'sjbit_emblem',
            assetPath: slot.resolvedFile,
            name: title,
            designation:
                designation ?? 'Sri Adichunchanagiri Shikshana Trust®',
            isEmblem: slot.isEmblem,
          ),
        ),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xs),
          decoration: BoxDecoration(
            borderRadius: r.smBorder,
            border: Border.all(color: c.line),
          ),
          child: Row(
            children: [
              HeritageMedallion(
                image: mark.image,
                semanticLabel: mark.label,
                size: 48,
                isEmblem: mark.isEmblem,
                svgAssetPath: mark.svgAssetPath,
                package: mark.package,
                idleRotate: false,
              ),
              SizedBox(width: s.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: (showKannada && slot.displayKannadaName != null
                              ? t.body.semibold.kannada
                              : t.body.semibold)
                          .withColor(c.ink),
                    ),
                    if (designation != null) ...[
                      const SizedBox(height: 2),
                      Text(designation, style: t.caption),
                    ],
                  ],
                ),
              ),
              SizedBox(width: s.xs),
              AppIcon(
                AppIcons.chevronRight,
                size: 16,
                color: c.inkMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
