import 'dart:math' as math;

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/features/venues/domain/venue_media_resolver.dart';

/// Shared interactive detail modal for any equipment / add-on item across
/// Venue Detail, Booking Step 2, and Customiser Results.
///
/// Features top-right `×` close button, enlarged clickable photo lightbox,
/// specification & live availability badges, unit + subtotal breakdown, quick
/// presets (`+10 / +50 / +100`), direct numeric entry for `100+` units, and an
/// `'Apply quantity'` primary action.
class AddonDetailSheet extends ConsumerStatefulWidget {
  const AddonDetailSheet({
    required this.addon,
    required this.initialQuantity,
    required this.onApply,
    super.key,
  });

  final AddonDto addon;
  final int initialQuantity;
  final ValueChanged<int> onApply;

  static Future<int?> show(
    BuildContext context, {
    required AddonDto addon,
    required int initialQuantity,
    required ValueChanged<int> onApply,
  }) {
    return AppBottomSheet.show<int>(
      context,
      title: addon.name,
      subtitle:
          '${formatInrFromPaise(addon.unitPricePaise)} / ${VenueMediaResolver.formatAddonUnit(addon.unit)}',
      child: AddonDetailSheet(
        addon: addon,
        initialQuantity: initialQuantity,
        onApply: onApply,
      ),
    );
  }

  @override
  ConsumerState<AddonDetailSheet> createState() => _AddonDetailSheetState();
}

class _AddonDetailSheetState extends ConsumerState<AddonDetailSheet> {
  late final TextEditingController _qtyController;
  late int _qty;

  int get _effectiveMax {
    final stock = widget.addon.availableStock ?? widget.addon.stock;
    final rawMax = stock != null && stock > 0
        ? math.min(widget.addon.maxQuantity, stock)
        : widget.addon.maxQuantity;
    return math.max(widget.addon.minQty, rawMax);
  }

  int get _effectiveMinNonZero =>
      widget.addon.minQty.clamp(1, _effectiveMax);

  @override
  void initState() {
    super.initState();
    _qty = widget.initialQuantity.clamp(0, _effectiveMax);
    _qtyController = TextEditingController(text: _qty.toString());
  }

  @override
  void dispose() {
    _qtyController.dispose();
    super.dispose();
  }

  int _normalizeQuantity(int candidate) {
    final clamped = candidate.clamp(0, _effectiveMax);
    if (clamped > 0 && clamped < _effectiveMinNonZero) {
      return _effectiveMinNonZero;
    }
    return clamped;
  }

  void _updateQuantity(int candidate, {bool syncText = true}) {
    final normalized = _normalizeQuantity(candidate);
    HapticFeedback.selectionClick();
    setState(() => _qty = normalized);
    if (syncText) {
      final nextText = normalized.toString();
      if (_qtyController.text != nextText) {
        _qtyController.value = TextEditingValue(
          text: nextText,
          selection: TextSelection.collapsed(offset: nextText.length),
        );
      }
    }
  }

  void _onNumericInputChanged(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      setState(() => _qty = 0);
      return;
    }
    final parsed = int.tryParse(trimmed);
    if (parsed == null) return;
    _updateQuantity(parsed, syncText: false);
  }

  void _applyAndClose() {
    final parsed = int.tryParse(_qtyController.text.trim());
    final finalQty = parsed != null ? _normalizeQuantity(parsed) : _qty;
    widget.onApply(finalQty);
    Navigator.of(context).pop(finalQty);
  }

  @override
  Widget build(BuildContext context) {
    final env = ref.watch(appEnvProvider);
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final addon = widget.addon;

    final imageUrl = VenueMediaResolver.resolveAddonImageUrl(
      addon,
      useFakeApi: env.useFakeApi,
    );
    final unitLabel = VenueMediaResolver.formatAddonUnit(addon.unit);
    final availableCount = addon.availableStock ?? addon.stock;
    final subtotalPaise = _qty * addon.unitPricePaise;
    final presets = _effectiveMax >= 100
        ? const [10, 50, 100]
        : _effectiveMax >= 20
            ? const [5, 10]
            : const <int>[];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onTap: () {
            FullScreenGalleryViewer.open(
              context,
              items: [
                VenueMediaDto(
                  id: addon.id,
                  kind: MediaKind.photo,
                  thumbUrl: imageUrl,
                  cardUrl: imageUrl,
                  heroUrl: imageUrl,
                  fullUrl: imageUrl,
                  blurhash: '',
                  caption: addon.name,
                ),
              ],
              captions: ['${addon.name} — ${addon.description}'],
            );
          },
          child: Semantics(
            button: true,
            label: 'Enlarge ${addon.name} photo',
            child: ClipRRect(
              borderRadius: r.mdBorder,
              child: Container(
                height: 152,
                decoration: BoxDecoration(
                  color: c.ivory100,
                  border: Border.all(color: c.line),
                  borderRadius: r.mdBorder,
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    SjbNetworkImage(
                      url: imageUrl,
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [c.scrimTop, c.scrimBottom],
                          stops: const [0.55, 1.0],
                        ),
                      ),
                    ),
                    Positioned(
                      right: s.sm,
                      bottom: s.sm,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: s.sm,
                          vertical: s.xxs,
                        ),
                        decoration: BoxDecoration(
                          color: c.navy900.withValues(alpha: 0.88),
                          borderRadius: r.fullBorder,
                          border: Border.all(color: c.brass500),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppIcon(AppIcons.search, size: 13, color: c.brass500),
                            SizedBox(width: s.xxs),
                            Text(
                              'Tap photo to enlarge',
                              style: t.caption.semibold.withColor(c.onNavy),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        SizedBox(height: s.md),
        Wrap(
          spacing: s.xs,
          runSpacing: s.xs,
          children: [
            if (addon.isIncluded)
              const StatusPill(
                label: 'Included',
                tone: StatusTone.success,
              ),
            if (availableCount != null && availableCount > 0)
              StatusPill(
                label: '$availableCount available',
                tone: availableCount <= 5
                    ? StatusTone.warning
                    : StatusTone.info,
              ),
            AppMetaTag(
              icon: AppIcons.rupee,
              label: '${formatInrFromPaise(addon.unitPricePaise)} / $unitLabel',
              tabular: true,
            ),
            if (addon.minQty > 1)
              AppMetaTag(
                icon: AppIcons.check,
                label: 'Min ${addon.minQty} · Max $_effectiveMax',
                tabular: true,
              )
            else
              AppMetaTag(
                icon: AppIcons.check,
                label: 'Max $_effectiveMax',
                tabular: true,
              ),
            for (final tag in addon.defaultTags.take(3))
              AppMetaTag(
                icon: AppIcons.check,
                label: tag,
              ),
          ],
        ),
        if (addon.description.trim().isNotEmpty) ...[
          SizedBox(height: s.sm),
          Text(
            addon.description,
            style: t.body.withColor(c.inkMuted),
          ),
        ],
        SizedBox(height: s.sm),
        Container(
          padding: EdgeInsets.all(s.sm),
          decoration: BoxDecoration(
            color: c.ivory100,
            borderRadius: r.mdBorder,
            border: Border.all(color: c.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Quantity', style: t.bodyLarge.semibold),
                        Text(
                          '${formatInrFromPaise(addon.unitPricePaise)} × $_qty',
                          style: t.caption.tabular.withColor(c.inkMuted),
                        ),
                      ],
                    ),
                  ),
                  QuantityFlipStepper(
                    value: _qty,
                    max: _effectiveMax,
                    minNonZero: _effectiveMinNonZero,
                    allowQuickPresets: _effectiveMax >= 20,
                    quickPresets: presets,
                    unitPricePaise: addon.unitPricePaise,
                    onChanged: _updateQuantity,
                  ),
                ],
              ),
              SizedBox(height: s.sm),
              AppTextField(
                controller: _qtyController,
                label: 'Enter quantity directly (0–$_effectiveMax)',
                hintText: 'e.g. 120',
                keyboardType: TextInputType.number,
                onChanged: _onNumericInputChanged,
              ),
              if (presets.isNotEmpty) ...[
                SizedBox(height: s.sm),
                Wrap(
                  spacing: s.xs,
                  runSpacing: s.xs,
                  children: [
                    for (final step in presets)
                      ActionChip(
                        label: Text('+$step'),
                        backgroundColor: c.surface,
                        side: BorderSide(color: c.line),
                        labelStyle: t.caption.semibold.withColor(c.ink),
                        onPressed: _qty < _effectiveMax
                            ? () => _updateQuantity(_qty + step)
                            : null,
                      ),
                    if (_qty > 0)
                      ActionChip(
                        label: const Text('Clear'),
                        backgroundColor: c.surface,
                        side: BorderSide(color: c.line),
                        labelStyle: t.caption.semibold.withColor(c.inkMuted),
                        onPressed: () => _updateQuantity(0),
                      ),
                  ],
                ),
              ],
              SizedBox(height: s.sm),
              Divider(color: c.line, height: 1),
              SizedBox(height: s.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Add-on subtotal', style: t.body.semibold),
                  Text(
                    formatInrFromPaise(subtotalPaise),
                    style: t.h3.tabular.withColor(c.brassInk),
                  ),
                ],
              ),
            ],
          ),
        ),
        SizedBox(height: s.md),
        AppPrimaryButton(
          label: 'Apply quantity',
          leadingIcon: AppIcons.check,
          expanded: true,
          onPressed: _applyAndClose,
        ),
      ],
    );
  }
}
