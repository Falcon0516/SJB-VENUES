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
            _draft ??= cfg;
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
                            controller:
                                TextEditingController(text: d.institutionName),
                            onChanged: (v) =>
                                _draft = d.copyWith(institutionName: v),
                          ),
                          SizedBox(height: s.sm),
                          AppTextField(
                            label: 'Short label',
                            enabled: canEdit,
                            controller: TextEditingController(text: d.shortName),
                            onChanged: (v) => _draft = d.copyWith(shortName: v),
                          ),
                          SizedBox(height: s.sm),
                          AppTextArea(
                            label: 'Campus address',
                            enabled: canEdit,
                            controller: TextEditingController(text: d.address),
                            onChanged: (v) => _draft = d.copyWith(address: v),
                          ),
                          SizedBox(height: s.sm),
                          AppTextField(
                            label: 'GST invoice header',
                            enabled: canEdit,
                            controller: TextEditingController(text: d.gstHeader),
                            onChanged: (v) => _draft = d.copyWith(gstHeader: v),
                          ),
                          SizedBox(height: s.sm),
                          AppTextField(
                            label: 'Invoice footer note',
                            enabled: canEdit,
                            controller: TextEditingController(text: d.gstFooter),
                            onChanged: (v) => _draft = d.copyWith(gstFooter: v),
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
                                  setState(
                                    () => _draft =
                                        d.copyWith(accentPaletteKey: 'brass'),
                                  );
                                },
                              ),
                              AppChoiceChip(
                                label: 'Atrium Navy (#0F2238)',
                                selected: d.accentPaletteKey == 'navy',
                                onSelected: () {
                                  if (!canEdit) return;
                                  setState(
                                    () => _draft =
                                        d.copyWith(accentPaletteKey: 'navy'),
                                  );
                                },
                              ),
                              AppChoiceChip(
                                label: 'Deep Navy (#0A1827)',
                                selected: d.accentPaletteKey == 'deep_navy',
                                onSelected: () {
                                  if (!canEdit) return;
                                  setState(
                                    () => _draft = d.copyWith(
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
                                  ClipRRect(
                                    borderRadius: context.radii.smBorder,
                                    child: SizedBox(
                                      width: 48,
                                      height: 48,
                                      child: (d.logoUrl!.startsWith('http://') ||
                                              d.logoUrl!.startsWith('https://'))
                                          ? SjbNetworkImage(
                                              url: d.logoUrl!,
                                              fit: BoxFit.contain,
                                            )
                                          : const Center(
                                              child: BrandMark(size: 36),
                                            ),
                                    ),
                                  ),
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
                                final res = await ref
                                    .read(adminRepositoryProvider)
                                    .uploadGenericMedia(
                                      purpose: 'logo',
                                      fileName: f.name,
                                      mimeType: f.mime,
                                      bytes: f.bytes,
                                      altText: '${d.institutionName} crest',
                                    );
                                if (!context.mounted) return;
                                res.fold(
                                  ok: (url) {
                                    setState(
                                      () => _draft = d.copyWith(logoUrl: url),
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
                                    setState(() => _draft = saved);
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
                                style: context.text.overline
                                    .withColor(c.brass500),
                              ),
                              SizedBox(height: s.sm),
                              const BrandWordmark(
                                size: BrandWordmarkSize.compact,
                                onDark: true,
                                showMark: true,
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
                              const BrandMark(size: 32),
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
                                  ],
                                ),
                              ),
                            ],
                          ),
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
