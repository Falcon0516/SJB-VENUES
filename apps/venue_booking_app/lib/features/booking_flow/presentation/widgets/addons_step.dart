import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/booking_flow/controllers/booking_draft_controller.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';

/// Step 2 — Seating layout choice cards + equipment/service add-ons with stock enforcement.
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
              'Choose how the hall is arranged. Layout affects maximum usable seating.',
          showTopRule: false,
          child: ResponsiveGrid(
            expandedColumns: 2,
            children: [
              for (final layout in SeatingLayout.values)
                _LayoutOptionCard(
                  layout: layout,
                  effectiveCapacity: layout.effectiveCapacity(venue.summary.capacity),
                  selected: draft.layout == layout,
                  onTap: () => controller.setLayout(layout),
                ),
            ],
          ),
        ),

        SizedBox(height: s.xl),

        OpenSection(
          title: 'Add-ons & equipment',
          subtitle:
              'Optional furniture, audio-visual gear, and campus support services.',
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
                  message: 'All standard equipment is already included with this venue.',
                  icon: AppIcons.checkCircle,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < venue.addons.length; i++) ...[
                      AddonRow(
                        title: venue.addons[i].name,
                        description:
                            '${venue.addons[i].description} (Max ${venue.addons[i].maxQuantity})',
                        unitPricePaise: venue.addons[i].unitPricePaise,
                        unitLabel: _unitLabel(venue.addons[i].unit),
                        icon: _addonIcon(venue.addons[i].iconKey),
                        maxQuantity: venue.addons[i].maxQuantity,
                        quantity: draft.addonQuantities[venue.addons[i].id] ?? 0,
                        onQuantityChanged: (qty) => controller.setAddonQuantity(
                          venue.addons[i].id,
                          qty.clamp(0, venue.addons[i].maxQuantity),
                        ),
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
  });

  final SeatingLayout layout;
  final int effectiveCapacity;
  final bool selected;
  final VoidCallback onTap;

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
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: selected ? c.navy700 : c.ivory100,
                  borderRadius: r.smBorder,
                ),
                child: Center(
                  child: AppIcon(
                    layout.icon,
                    size: 22,
                    color: selected ? c.brass500 : c.navy900,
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
                        selected ? c.brass500 : c.ink,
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
