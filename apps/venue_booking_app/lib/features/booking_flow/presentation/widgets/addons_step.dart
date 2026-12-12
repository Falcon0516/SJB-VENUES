import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/features/booking_flow/controllers/booking_draft_controller.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/addon_detail_sheet.dart';
import 'package:venue_booking_app/features/splash/splash.dart';
import 'package:venue_booking_app/features/venues/domain/venue_media_resolver.dart';

/// Step 2 — Seating layout choice cards (with enlargeable isometric illustrations)
/// + interactive equipment/service add-ons with thumbnail photos & direct numeric input.
class AddonsStepView extends ConsumerWidget {
  const AddonsStepView({super.key});

  AppIcons _addonIcon(String key) {
    for (final icon in AppIcons.values) {
      if (icon.name == key) return icon;
    }
    return AppIcons.chair;
  }

  String _unitLabel(AddonUnit unit) => switch (unit) {
        AddonUnit.piece => 'piece',
        AddonUnit.hour => 'hour',
        AddonUnit.event => 'event',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(bookingDraftControllerProvider);
    final controller = ref.read(bookingDraftControllerProvider.notifier);
    final useFakeApi = ref.watch(appEnvProvider).useFakeApi;
    final draft = state.draft;
    final venue = state.venue;
    if (draft == null || venue == null) return const SizedBox.shrink();

    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    var addonsSubtotalPaise = 0;
    for (final addon in venue.addons) {
      final qty = draft.addonQuantities[addon.id] ?? 0;
      addonsSubtotalPaise += qty * addon.unitPricePaise;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpenSection(
          title: 'Seating layout',
          subtitle:
              'Choose how the hall is arranged. Tap any diagram icon to inspect layout scale.',
          showTopRule: false,
          child: ResponsiveGrid(
            expandedColumns: 2,
            children: [
              for (final layout in SeatingLayout.values)
                _LayoutOptionCard(
                  layout: layout,
                  effectiveCapacity:
                      layout.effectiveCapacity(venue.summary.capacity),
                  selected: draft.layout == layout,
                  onTap: () => controller.setLayout(layout),
                  onInspect: () {
                    final assetUrl =
                        'asset://${VenueMediaResolver.resolveLayoutAsset(layout.name)}';
                    FullScreenGalleryViewer.open(
                      context,
                      items: [
                        VenueMediaDto(
                          id: 'layout-${layout.name}',
                          kind: MediaKind.photo,
                          thumbUrl: assetUrl,
                          cardUrl: assetUrl,
                          heroUrl: assetUrl,
                          fullUrl: assetUrl,
                          blurhash: '',
                          caption:
                              '${layout.label} — up to ${layout.effectiveCapacity(venue.summary.capacity)} seats',
                        ),
                      ],
                      captions: [
                        '${layout.label}: ${layout.description}',
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
        SizedBox(height: s.xl),
        OpenSection(
          title: 'Add-ons & equipment',
          subtitle:
              'Tap any equipment row for enlarged photo, specs, and direct 100+ chair entry.',
          trailing: addonsSubtotalPaise > 0
              ? Container(
                  padding: EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xxs),
                  decoration: BoxDecoration(
                    color: c.brass100,
                    borderRadius: r.fullBorder,
                  ),
                  child: CountUp(
                    value: addonsSubtotalPaise,
                    formatter: (v) => '+ ${formatInrFromPaise(v)}',
                    style: t.caption.semibold.tabular.withColor(c.ink),
                  ),
                )
              : null,
          child: venue.addons.isEmpty
              ? const EmptyStateView(
                  title: 'No optional add-ons',
                  message:
                      'All standard equipment is already included with this venue.',
                  icon: AppIcons.checkCircle,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < venue.addons.length; i++) ...[
                      Builder(
                        builder: (context) {
                          final addon = venue.addons[i];
                          final qty = draft.addonQuantities[addon.id] ?? 0;
                          return AddonRow(
                            title: addon.name,
                            description: addon.description,
                            unitPricePaise: addon.unitPricePaise,
                            unitLabel: _unitLabel(addon.unit),
                            icon: _addonIcon(addon.iconKey),
                            thumbnail: SjbNetworkImage(
                              url: VenueMediaResolver.resolveAddonImageUrl(
                                addon,
                                useFakeApi: useFakeApi,
                              ),
                            ),
                            maxQuantity: addon.maxQuantity,
                            minQuantity: addon.minQty,
                            isIncluded: addon.isIncluded,
                            stockBadge: addon.availableStock != null &&
                                    addon.availableStock! <= 5
                                ? '${addon.availableStock} left'
                                : null,
                            quantity: qty,
                            onTap: () => AddonDetailSheet.show(
                              context,
                              addon: addon,
                              initialQuantity: qty,
                              onApply: (nextQty) => controller.setAddonQuantity(
                                addon.id,
                                nextQty.clamp(0, addon.maxQuantity),
                              ),
                            ),
                            onQuantityChanged: (nextQty) =>
                                controller.setAddonQuantity(
                              addon.id,
                              nextQty.clamp(0, addon.maxQuantity),
                            ),
                          );
                        },
                      ),
                      if (i < venue.addons.length - 1) SizedBox(height: s.sm),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _LayoutOptionCard extends StatelessWidget {
  const _LayoutOptionCard({
    required this.layout,
    required this.effectiveCapacity,
    required this.selected,
    required this.onTap,
    required this.onInspect,
  });

  final SeatingLayout layout;
  final int effectiveCapacity;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onInspect;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return AnimatedContainer(
      duration: context.motionPrefs.effectiveDuration(context.motion.fast),
      decoration: BoxDecoration(
        color: selected ? c.navy900 : c.surface,
        borderRadius: r.mdBorder,
        border: Border.all(
          color: selected ? c.brass500 : c.line,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: r.mdBorder,
        child: Padding(
          padding: EdgeInsets.all(s.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: onInspect,
                child: ClipRRect(
                  borderRadius: r.smBorder,
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: selected ? c.navy700 : c.ivory100,
                      borderRadius: r.smBorder,
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        AppBundledImage(
                          assetPath:
                              VenueMediaResolver.resolveLayoutAsset(layout.name),
                          fallbackAsset: AppDecorAssets.hairlineGridIvory,
                          useCardFallback: true,
                        ),
                        Positioned(
                          right: 2,
                          bottom: 2,
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: c.navy900.withValues(alpha: 0.78),
                              borderRadius: r.smBorder,
                            ),
                            child: AppIcon(
                              AppIcons.search,
                              size: 10,
                              color: c.brass500,
                            ),
                          ),
                        ),
                      ],
                    ),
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
                        Expanded(
                          child: Text(
                            layout.label,
                            style: t.bodyLarge.semibold.withColor(
                              selected ? c.onNavy : c.ink,
                            ),
                          ),
                        ),
                        if (selected)
                          AppIcon(AppIcons.check, size: 16, color: c.brass500),
                      ],
                    ),
                    SizedBox(height: s.xxs),
                    Text(
                      layout.description,
                      style: t.caption.withColor(
                        selected ? c.onNavyMuted : c.inkMuted,
                      ),
                    ),
                    SizedBox(height: s.xs),
                    Text(
                      'Up to $effectiveCapacity seats',
                      style: t.caption.semibold.tabular.withColor(
                        selected ? c.brass500 : c.brassInk,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
