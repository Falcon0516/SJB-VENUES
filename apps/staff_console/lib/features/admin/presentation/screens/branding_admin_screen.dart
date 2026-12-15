import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';
import 'package:staff_console/features/admin/presentation/admin_providers.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';

/// Admin Panel — Branding, Logo & Limited Palette Selector (prompt 14 §2.9).
class BrandingAdminScreen extends ConsumerStatefulWidget {
  const BrandingAdminScreen({super.key});

  @override
  ConsumerState<BrandingAdminScreen> createState() =>
      _BrandingAdminScreenState();
}

class _BrandingAdminScreenState extends ConsumerState<BrandingAdminScreen> {
  AdminBrandingConfig? _draft;
  HeritageVariant _previewVariant = HeritageVariant.full;
  final TextEditingController _institutionNameCtrl = TextEditingController();
  final TextEditingController _shortNameCtrl = TextEditingController();
  final TextEditingController _addressCtrl = TextEditingController();
  final TextEditingController _gstHeaderCtrl = TextEditingController();
  final TextEditingController _gstFooterCtrl = TextEditingController();

  @override
  void dispose() {
    _institutionNameCtrl.dispose();
    _shortNameCtrl.dispose();
    _addressCtrl.dispose();
    _gstHeaderCtrl.dispose();
    _gstFooterCtrl.dispose();
    super.dispose();
  }

  void _syncControllers(AdminBrandingConfig cfg) {
    _draft = cfg;
    _institutionNameCtrl.text = cfg.institutionName;
    _shortNameCtrl.text = cfg.shortName;
    _addressCtrl.text = cfg.address;
    _gstHeaderCtrl.text = cfg.gstHeader;
    _gstFooterCtrl.text = cfg.gstFooter;
  }

  void _mutateDraft(
    AdminBrandingConfig Function(AdminBrandingConfig current) transform,
  ) {
    final current = _draft;
    if (current == null) return;
    setState(() => _draft = transform(current));
  }

  Widget _logoPreviewWidget(
    String? logoUrl, {
    required double size,
    bool onDark = false,
  }) {
    if (logoUrl != null &&
        (logoUrl.startsWith('http://') || logoUrl.startsWith('https://'))) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          width: size,
          height: size,
          child: SjbNetworkImage(url: logoUrl, fit: BoxFit.contain),
        ),
      );
    }
    return BrandMark(
      size: size,
      variant: onDark ? BrandMarkVariant.ivory : BrandMarkVariant.navy,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;
    return AdminPermissionGate(
      viewPermission: PermissionCode.brandingEdit,
      editPermission: PermissionCode.brandingEdit,
      builder: (context, {required canEdit}) {
        final asyncBranding = ref.watch(adminBrandingProvider);
        return StaffAsyncView<AdminBrandingConfig>(
          value: asyncBranding,
          onRetry: () => ref.invalidate(adminBrandingProvider),
          data: (cfg) {
            if (_draft == null) {
              _syncControllers(cfg);
            }
            final d = _draft!;
            return ListView(
              padding: EdgeInsets.all(s.lg),
              children: [
                const PageHeader(
                  title: 'Institution Branding',
                  description:
                      'Manage institution identity, logo, GST headers, and accent colour from the curated palette.',
                ),
                ResponsiveGrid(
                  expandedColumns: 2,
                  children: [
                    LinenCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppTextField(
                            label: 'Institution legal name',
                            enabled: canEdit,
                            controller: _institutionNameCtrl,
                            onChanged: (v) => _mutateDraft(
                              (cur) => cur.copyWith(institutionName: v),
                            ),
                          ),
                          SizedBox(height: s.sm),
                          AppTextField(
                            label: 'Short label',
                            enabled: canEdit,
                            controller: _shortNameCtrl,
                            onChanged: (v) => _mutateDraft(
                              (cur) => cur.copyWith(shortName: v),
                            ),
                          ),
                          SizedBox(height: s.sm),
                          AppTextArea(
                            label: 'Campus address',
                            enabled: canEdit,
                            controller: _addressCtrl,
                            onChanged: (v) => _mutateDraft(
                              (cur) => cur.copyWith(address: v),
                            ),
                          ),
                          SizedBox(height: s.sm),
                          AppTextField(
                            label: 'GST invoice header',
                            enabled: canEdit,
                            controller: _gstHeaderCtrl,
                            onChanged: (v) => _mutateDraft(
                              (cur) => cur.copyWith(gstHeader: v),
                            ),
                          ),
                          SizedBox(height: s.sm),
                          AppTextField(
                            label: 'Invoice footer note',
                            enabled: canEdit,
                            controller: _gstFooterCtrl,
                            onChanged: (v) => _mutateDraft(
                              (cur) => cur.copyWith(gstFooter: v),
                            ),
                          ),
                          SizedBox(height: s.md),
                          Text(
                            'Accent colour (restricted to Quiet Atrium palette)',
                            style: context.text.caption.semibold,
                          ),
                          SizedBox(height: s.xs),
                          Wrap(
                            spacing: s.xs,
                            children: [
                              AppChoiceChip(
                                label: 'Brass (#B08D57)',
                                selected: d.accentPaletteKey == 'brass',
                                onSelected: () {
                                  if (!canEdit) return;
                                  _mutateDraft(
                                    (cur) =>
                                        cur.copyWith(accentPaletteKey: 'brass'),
                                  );
                                },
                              ),
                              AppChoiceChip(
                                label: 'Atrium Navy (#0F2238)',
                                selected: d.accentPaletteKey == 'navy',
                                onSelected: () {
                                  if (!canEdit) return;
                                  _mutateDraft(
                                    (cur) =>
                                        cur.copyWith(accentPaletteKey: 'navy'),
                                  );
                                },
                              ),
                              AppChoiceChip(
                                label: 'Deep Navy (#0A1827)',
                                selected: d.accentPaletteKey == 'deep_navy',
                                onSelected: () {
                                  if (!canEdit) return;
                                  _mutateDraft(
                                    (cur) => cur.copyWith(
                                      accentPaletteKey: 'deep_navy',
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                          if (canEdit) ...[
                            SizedBox(height: s.md),
                            if (d.logoUrl != null && d.logoUrl!.isNotEmpty) ...[
                              Row(
                                children: [
                                  _logoPreviewWidget(d.logoUrl, size: 48),
                                  SizedBox(width: s.sm),
                                  Expanded(
                                    child: Text(
                                      d.logoUrl!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.text.caption
                                          .withColor(c.inkMuted),
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: s.sm),
                            ],
                            MediaUploadPicker(
                              label: 'Upload institution crest / logo',
                              subtitle: 'PNG or WebP with transparent backdrop',
                              onFilesPicked: (files) async {
                                if (files.isEmpty) return;
                                final f = files.first;
                                final currentName = _draft?.institutionName ??
                                    d.institutionName;
                                final res = await ref
                                    .read(adminRepositoryProvider)
                                    .uploadGenericMedia(
                                      purpose: 'logo',
                                      fileName: f.name,
                                      mimeType: f.mime,
                                      bytes: f.bytes,
                                      altText: '$currentName crest',
                                    );
                                if (!context.mounted) return;
                                res.fold(
                                  ok: (url) {
                                    _mutateDraft(
                                      (cur) => cur.copyWith(logoUrl: url),
                                    );
                                    AppToast.show(
                                      context,
                                      message:
                                          'Uploaded "${f.name}". Save branding to publish.',
                                      tone: AppToastTone.success,
                                    );
                                  },
                                  err: (err) => AppToast.show(
                                    context,
                                    message: err.message,
                                    tone: AppToastTone.danger,
                                  ),
                                );
                              },
                            ),
                            SizedBox(height: s.md),
                            AppPrimaryButton(
                              label: 'Save branding',
                              leadingIcon: AppIcons.check,
                              onPressed: () async {
                                final res = await ref
                                    .read(adminRepositoryProvider)
                                    .saveBranding(_draft!);
                                if (!context.mounted) return;
                                res.fold(
                                  ok: (saved) {
                                    setState(() => _syncControllers(saved));
                                    ref.invalidate(adminBrandingProvider);
                                    AppToast.show(
                                      context,
                                      message: 'Branding updated.',
                                      tone: AppToastTone.success,
                                    );
                                  },
                                  err: (f) => AppToast.show(
                                    context,
                                    message: f.message,
                                    tone: AppToastTone.danger,
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        PlasterCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'APP A (RENTER) HEADER PREVIEW',
                                style:
                                    context.text.overline.withColor(c.brass500),
                              ),
                              SizedBox(height: s.sm),
                              Row(
                                children: [
                                  _logoPreviewWidget(
                                    d.logoUrl,
                                    size: 36,
                                    onDark: true,
                                  ),
                                  SizedBox(width: s.sm),
                                  Expanded(
                                    child: Text(
                                      d.shortName,
                                      style:
                                          context.text.h3.withColor(c.onNavy),
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: s.sm),
                              Text(
                                d.institutionName,
                                style: context.text.h2.withColor(c.onNavy),
                              ),
                              Text(
                                d.address,
                                style: context.text.caption
                                    .withColor(c.onNavyMuted),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: s.md),
                        SummaryCard(
                          overline: 'App B (Staff Console) header preview',
                          title: '${d.shortName} · Staff Console',
                          child: Row(
                            children: [
                              _logoPreviewWidget(d.logoUrl, size: 32),
                              SizedBox(width: s.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      d.invoiceHeaderText,
                                      style: context.text.body.semibold,
                                    ),
                                    Text(
                                      d.gstHeader,
                                      style: context.text.caption,
                                    ),
                                    if (d.gstFooter.isNotEmpty)
                                      Text(
                                        d.gstFooter,
                                        style: context.text.caption
                                            .withColor(c.inkMuted),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: s.md),
                        _HeritageBrandingPreviewCard(
                          accentPaletteKey: d.accentPaletteKey,
                          variant: _previewVariant,
                          onVariantChanged: (v) =>
                              setState(() => _previewVariant = v),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// P11 Heritage Banner & Contrast Checker Preview Card.
///
/// Uses existing `AdminBrandingConfig` (`accentPaletteKey` & `logoUrl`) plus
/// bundled `HeritageContent` (4 fixed-order LTR slots: ①②③ portraits + ④
/// emblem) without inventing unsupported backend schema fields.
class _HeritageBrandingPreviewCard extends StatelessWidget {
  const _HeritageBrandingPreviewCard({
    required this.accentPaletteKey,
    required this.variant,
    required this.onVariantChanged,
  });

  final String accentPaletteKey;
  final HeritageVariant variant;
  final ValueChanged<HeritageVariant> onVariantChanged;

  double _contrastRatio(Color a, Color b) {
    final l1 = a.computeLuminance();
    final l2 = b.computeLuminance();
    final hi = l1 > l2 ? l1 : l2;
    final lo = l1 > l2 ? l2 : l1;
    return (hi + 0.05) / (lo + 0.05);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final content = HeritageContent.of(context);
    final slots = content.orderedMarks;

    final selectedColor = switch (accentPaletteKey) {
      'navy' => c.navy900,
      'deep_navy' => c.navy950,
      _ => c.saffron600,
    };
    final ratioOnCream = _contrastRatio(selectedColor, c.ivory50);
    final ratioOnWhite = _contrastRatio(selectedColor, c.surface);
    final ratioWhiteOnAccent = _contrastRatio(c.onAnchor, selectedColor);
    final passesAaButton = ratioWhiteOnAccent >= 4.5;

    return LinenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'HERITAGE BANNER & AA CONTRAST CHECK',
                      style: t.overline.withColor(c.saffronInk),
                    ),
                    SizedBox(height: s.xxs),
                    Text(
                      'Fixed LTR institutional lineage preview',
                      style: t.h3,
                    ),
                  ],
                ),
              ),
              StatusPill(
                label: passesAaButton ? 'AA Pass' : 'AA Warning',
                tone: passesAaButton ? StatusTone.success : StatusTone.warning,
                icon: passesAaButton ? AppIcons.checkCircle : AppIcons.alert,
              ),
            ],
          ),
          SizedBox(height: s.sm),
          AppSegmentedControl<HeritageVariant>(
            segments: const {
              HeritageVariant.full: 'Full',
              HeritageVariant.compact: 'Compact',
              HeritageVariant.mini: 'Mini',
            },
            selected: variant,
            onChanged: onVariantChanged,
          ),
          SizedBox(height: s.md),
          Container(
            padding: EdgeInsets.all(s.sm),
            decoration: BoxDecoration(
              color: c.ivory100,
              borderRadius: r.mdBorder,
              border: Border.all(color: c.line),
            ),
            child: Center(
              child: switch (variant) {
                HeritageVariant.full => ClipRRect(
                    borderRadius: r.smBorder,
                    child: const HeritageBannerArtwork(maxWidth: 520),
                  ),
                HeritageVariant.compact => HeritageBanner(
                    variant: HeritageVariant.compact,
                    onTap: () => HeritageSheet.show(context),
                  ),
                HeritageVariant.mini || HeritageVariant.print => HeritageBanner(
                    variant: HeritageVariant.mini,
                    onTap: () => HeritageSheet.show(context),
                  ),
              },
            ),
          ),
          SizedBox(height: s.md),
          Text(
            '4-SLOT MEDALLION ORDER (FIXED LTR · READ-ONLY)',
            style: t.overline.withColor(c.inkMuted),
          ),
          SizedBox(height: s.xs),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Wrap(
              spacing: s.xs,
              runSpacing: s.xs,
              children: [
                for (var i = 0; i < slots.length; i++)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: s.sm,
                        vertical: s.xs,
                      ),
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: r.smBorder,
                        border: Border.all(color: c.line),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          HeritageMedallion(
                            image: slots[i].toImageProvider(),
                            semanticLabel: slots[i].displayName,
                            size: 30,
                            isEmblem: slots[i].isEmblem,
                            svgAssetPath:
                                slots[i].isSvg ? slots[i].resolvedFile : null,
                            package: slots[i].package,
                            idleRotate: false,
                          ),
                          SizedBox(width: s.xs),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${i + 1}. ${slots[i].displayName}',
                                  style: t.caption.semibold,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  slots[i].isProvisional
                                      ? 'Provisional'
                                      : 'Final',
                                  style: t.overline.withColor(c.inkMuted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(height: s.md),
          Container(
            padding: EdgeInsets.all(s.sm),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: r.smBorder,
              border: Border.all(color: c.line),
            ),
            child: Wrap(
              spacing: s.md,
              runSpacing: s.xs,
              children: [
                Text(
                  'On Cream: ${ratioOnCream.toStringAsFixed(1)}:1',
                  style: t.caption.semibold.tabular,
                ),
                Text(
                  'On White: ${ratioOnWhite.toStringAsFixed(1)}:1',
                  style: t.caption.semibold.tabular,
                ),
                Text(
                  'White on CTA: ${ratioWhiteOnAccent.toStringAsFixed(1)}:1 (${passesAaButton ? "AA >= 4.5" : "Low contrast"})',
                  style: t.caption.semibold.tabular.withColor(
                    passesAaButton ? c.successInk : c.warningInk,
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
