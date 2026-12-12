import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';
import 'package:staff_console/features/admin/presentation/admin_providers.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';

/// Admin Panel — Facilities & Add-ons Catalogue (prompt 14 §2.2).
class CatalogAdminScreen extends ConsumerStatefulWidget {
  const CatalogAdminScreen({super.key});

  @override
  ConsumerState<CatalogAdminScreen> createState() => _CatalogAdminScreenState();
}

class _CatalogAdminScreenState extends ConsumerState<CatalogAdminScreen> {
  int _sectionIndex = 0; // 0 = Facilities, 1 = Add-ons

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    return AdminPermissionGate(
      viewPermission: PermissionCode.venuesView,
      editPermission: PermissionCode.catalogEdit,
      builder: (context, {required canEdit}) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(s.lg, s.lg, s.lg, 0),
            child: PageHeader(
              title: 'Facilities & Add-ons Catalogue',
              description:
                  'Manage campus amenities and rentable equipment available across venues.',
              primaryAction: SizedBox(
                width: 260,
                child: AppSegmentedControl<int>(
                  segments: const {0: 'Facilities', 1: 'Add-ons'},
                  selected: _sectionIndex,
                  onChanged: (v) => setState(() => _sectionIndex = v),
                ),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(s.lg, 0, s.lg, s.lg),
              child: _sectionIndex == 0
                  ? _FacilitiesSection(canEdit: canEdit)
                  : _AddonsSection(canEdit: canEdit),
            ),
          ),
        ],
      ),
    );
  }
}

class _FacilitiesSection extends ConsumerStatefulWidget {
  const _FacilitiesSection({required this.canEdit});

  final bool canEdit;

  @override
  ConsumerState<_FacilitiesSection> createState() => _FacilitiesSectionState();
}

class _FacilitiesSectionState extends ConsumerState<_FacilitiesSection> {
  String? _selectedId;
  AdminFacilityItem? _draft;

  static const List<AppIcons> _facilityIconChoices = [
    AppIcons.airConditioning,
    AppIcons.stage,
    AppIcons.microphone,
    AppIcons.speakers,
    AppIcons.wifi,
    AppIcons.wheelchairAccess,
    AppIcons.projector,
    AppIcons.lighting,
    AppIcons.powerBackup,
    AppIcons.parking,
    AppIcons.lift,
    AppIcons.greenRoom,
  ];

  @override
  Widget build(BuildContext context) {
    final asyncFac = ref.watch(adminFacilitiesProvider);
    final venues = ref.watch(adminVenuesProvider).valueOrNull ?? const [];

    return StaffAsyncView<List<AdminFacilityItem>>(
      value: asyncFac,
      loading: const KpiTileSkeleton(),
      onRetry: () => ref.invalidate(adminFacilitiesProvider),
      data: (items) {
        if (_draft == null && items.isNotEmpty) {
          _selectedId = items.first.id;
          _draft = items.first;
        }
        final s = context.space;
        final c = context.colors;

        return MasterDetail(
          master: SingleChildScrollView(
            padding: EdgeInsets.only(right: s.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.canEdit)
                  Padding(
                    padding: EdgeInsets.only(bottom: s.md),
                    child: AppPrimaryButton(
                      label: 'Add facility',
                      leadingIcon: AppIcons.plus,
                      onPressed: () => setState(() {
                        _draft = AdminFacilityItem(
                          id: 'new-${DateTime.now().microsecondsSinceEpoch}',
                          name: 'New campus facility',
                          iconKey: 'check_circle',
                          description: '',
                          sortOrder: items.length + 1,
                        );
                        _selectedId = _draft!.id;
                      }),
                    ),
                  ),
                for (final f in items)
                  Padding(
                    padding: EdgeInsets.only(bottom: s.xs),
                    child: InkWell(
                      onTap: () => setState(() {
                        _selectedId = f.id;
                        _draft = f;
                      }),
                      borderRadius: context.radii.mdBorder,
                      child: Container(
                        padding: EdgeInsets.all(s.md),
                        decoration: BoxDecoration(
                          color: _selectedId == f.id
                              ? c.brass100.withValues(alpha: 0.5)
                              : c.surface,
                          borderRadius: context.radii.mdBorder,
                          border: Border.all(
                            color: _selectedId == f.id ? c.brass500 : c.line,
                          ),
                        ),
                        child: Row(
                          children: [
                            AppIcon(
                              _iconFromKey(f.iconKey),
                              size: 20,
                              color: c.navy900,
                            ),
                            SizedBox(width: s.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(f.name, style: context.text.body.semibold),
                                  Text(
                                    'Used on ${f.assignedVenueIds.length} venues',
                                    style: context.text.caption,
                                  ),
                                ],
                              ),
                            ),
                            if (f.isArchived)
                              const StatusPill(
                                label: 'Archived',
                                tone: StatusTone.neutral,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          detail: _draft == null
              ? const EmptyStateView(
                  title: 'Select a facility',
                  message: 'Choose a facility to edit its icon and venues.',
                )
              : SingleChildScrollView(
                  padding: EdgeInsets.only(left: s.md),
                  child: LinenCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _draft!.id.startsWith('new-')
                              ? 'New facility'
                              : _draft!.name,
                          style: context.text.h2,
                        ),
                        SizedBox(height: s.md),
                        AppTextField(
                          label: 'Facility name',
                          enabled: widget.canEdit,
                          controller: TextEditingController(text: _draft!.name),
                          onChanged: (v) => _draft = _draft!.copyWith(name: v),
                        ),
                        SizedBox(height: s.md),
                        AppTextArea(
                          label: 'Description',
                          enabled: widget.canEdit,
                          controller:
                              TextEditingController(text: _draft!.description),
                          onChanged: (v) =>
                              _draft = _draft!.copyWith(description: v),
                        ),
                        SizedBox(height: s.md),
                        Text('Icon', style: context.text.caption.semibold),
                        SizedBox(height: s.xs),
                        Wrap(
                          spacing: s.xs,
                          runSpacing: s.xs,
                          children: [
                            for (final ic in _facilityIconChoices)
                              AppChoiceChip(
                                label: ic.name.replaceAll('_', ' '),
                                icon: ic,
                                selected: _draft!.iconKey == ic.name,
                                onSelected: () {
                                  if (!widget.canEdit) return;
                                  setState(
                                    () => _draft =
                                        _draft!.copyWith(iconKey: ic.name),
                                  );
                                },
                              ),
                          ],
                        ),
                        SizedBox(height: s.md),
                        Text(
                          'Assign to venues',
                          style: context.text.caption.semibold,
                        ),
                        SizedBox(height: s.xs),
                        Wrap(
                          spacing: s.xs,
                          runSpacing: s.xs,
                          children: [
                            for (final v in venues)
                              AppFilterChip(
                                label: v.name,
                                selected:
                                    _draft!.assignedVenueIds.contains(v.id),
                                onSelected: (sel) {
                                  if (!widget.canEdit) return;
                                  final ids =
                                      Set<String>.from(_draft!.assignedVenueIds);
                                  if (sel) {
                                    ids.add(v.id);
                                  } else {
                                    ids.remove(v.id);
                                  }
                                  setState(
                                    () => _draft = _draft!.copyWith(
                                      assignedVenueIds: ids.toList(),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                        SizedBox(height: s.lg),
                        if (widget.canEdit)
                          Wrap(
                            spacing: s.sm,
                            children: [
                              AppPrimaryButton(
                                label: 'Save facility',
                                leadingIcon: AppIcons.check,
                                onPressed: () async {
                                  final res = await ref
                                      .read(adminRepositoryProvider)
                                      .saveFacility(_draft!);
                                  if (!context.mounted) return;
                                  res.fold(
                                    ok: (saved) {
                                      setState(() {
                                        _draft = saved;
                                        _selectedId = saved.id;
                                      });
                                      ref.invalidate(adminFacilitiesProvider);
                                      AppToast.show(
                                        context,
                                        message: 'Saved "${saved.name}".',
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
                              if (!_draft!.id.startsWith('new-'))
                                AppDestructiveButton(
                                  label: 'Delete or archive',
                                  leadingIcon: AppIcons.archive,
                                  onPressed: () async {
                                    final res = await ref
                                        .read(adminRepositoryProvider)
                                        .deleteOrArchiveFacility(_draft!.id);
                                    if (!context.mounted) return;
                                    res.fold(
                                      ok: (msg) {
                                        ref.invalidate(adminFacilitiesProvider);
                                        AppToast.show(
                                          context,
                                          message: msg,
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
                          ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }

  AppIcons _iconFromKey(String key) {
    return AppIcons.values.firstWhere(
      (e) => e.name == key,
      orElse: () => AppIcons.checkCircle,
    );
  }
}

class _AddonsSection extends ConsumerStatefulWidget {
  const _AddonsSection({required this.canEdit});

  final bool canEdit;

  @override
  ConsumerState<_AddonsSection> createState() => _AddonsSectionState();
}

class _AddonsSectionState extends ConsumerState<_AddonsSection> {
  AdminAddonItem? _draft;

  @override
  Widget build(BuildContext context) {
    final asyncAddons = ref.watch(adminAddonsProvider);
    final venues = ref.watch(adminVenuesProvider).valueOrNull ?? const [];

    return StaffAsyncView<List<AdminAddonItem>>(
      value: asyncAddons,
      loading: const KpiTileSkeleton(),
      onRetry: () => ref.invalidate(adminAddonsProvider),
      data: (items) {
        _draft ??= items.isNotEmpty ? items.first : null;
        final s = context.space;
        final c = context.colors;

        return MasterDetail(
          master: SingleChildScrollView(
            padding: EdgeInsets.only(right: s.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.canEdit)
                  Padding(
                    padding: EdgeInsets.only(bottom: s.md),
                    child: AppPrimaryButton(
                      label: 'Add equipment or service',
                      leadingIcon: AppIcons.plus,
                      onPressed: () => setState(() {
                        _draft = AdminAddonItem(
                          id: 'new-${DateTime.now().microsecondsSinceEpoch}',
                          name: 'New add-on',
                          description: '',
                          unit: AddonUnit.piece,
                          unitPricePaise: 50000,
                          minQuantity: 1,
                          maxQuantity: 20,
                          stock: 20,
                          active: true,
                          iconKey: 'chair',
                        );
                      }),
                    ),
                  ),
                for (final a in items)
                  Padding(
                    padding: EdgeInsets.only(bottom: s.xs),
                    child: InkWell(
                      onTap: () => setState(() => _draft = a),
                      borderRadius: context.radii.mdBorder,
                      child: Container(
                        padding: EdgeInsets.all(s.md),
                        decoration: BoxDecoration(
                          color: _draft?.id == a.id
                              ? c.brass100.withValues(alpha: 0.5)
                              : c.surface,
                          borderRadius: context.radii.mdBorder,
                          border: Border.all(
                            color: _draft?.id == a.id ? c.brass500 : c.line,
                          ),
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: context.radii.smBorder,
                              child: SizedBox(
                                width: 48,
                                height: 48,
                                child: _addonThumb(a),
                              ),
                            ),
                            SizedBox(width: s.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(a.name, style: context.text.body.semibold),
                                  Text(
                                    '${formatInrFromPaise(a.unitPricePaise)} / ${a.unit.wireValue} · Stock ${a.stock}',
                                    style: context.text.caption.tabular,
                                  ),
                                ],
                              ),
                            ),
                            StatusPill(
                              label: a.active ? 'Active' : 'Archived',
                              tone: a.active
                                  ? StatusTone.success
                                  : StatusTone.neutral,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          detail: _draft == null
              ? const EmptyStateView(
                  title: 'Select an add-on',
                  message: 'Choose an add-on to edit stock, pricing, and venues.',
                )
              : SingleChildScrollView(
                  padding: EdgeInsets.only(left: s.md),
                  child: LinenCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            InkWell(
                              onTap: () {
                                final url = (_draft!.imageUrl?.isNotEmpty ??
                                        false)
                                    ? _draft!.imageUrl!
                                    : 'asset://${staffAddonCardAsset(_draft!.id, addonName: _draft!.name, iconKey: _draft!.iconKey)}';
                                FullScreenGalleryViewer.open(
                                  context,
                                  items: [
                                    VenueMediaDto(
                                      id: _draft!.id,
                                      thumbUrl: url,
                                      cardUrl: url,
                                      heroUrl: url,
                                      fullUrl: url,
                                      blurhash: '',
                                      kind: MediaKind.photo,
                                      caption: _draft!.name,
                                    ),
                                  ],
                                  captions: [_draft!.name],
                                );
                              },
                              borderRadius: context.radii.smBorder,
                              child: ClipRRect(
                                borderRadius: context.radii.smBorder,
                                child: SizedBox(
                                  width: 64,
                                  height: 64,
                                  child: _addonThumb(_draft!),
                                ),
                              ),
                            ),
                            SizedBox(width: s.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_draft!.name, style: context.text.h2),
                                  Text(
                                    'Tap photograph to zoom',
                                    style: context.text.caption.withColor(c.inkMuted),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (widget.canEdit && !_draft!.id.startsWith('new-')) ...[
                          SizedBox(height: s.md),
                          MediaUploadPicker(
                            label: 'Upload add-on photograph',
                            subtitle: 'WebP, PNG, or JPEG shown in booking customiser',
                            onFilesPicked: (files) async {
                              if (files.isEmpty) return;
                              final f = files.first;
                              final res = await ref
                                  .read(adminRepositoryProvider)
                                  .uploadAddonPhoto(
                                    addonId: _draft!.id,
                                    fileName: f.name,
                                    mimeType: f.mime,
                                    bytes: f.bytes,
                                    altText: _draft!.name,
                                  );
                              if (!context.mounted) return;
                              res.fold(
                                ok: (url) {
                                  setState(
                                    () => _draft =
                                        _draft!.copyWith(imageUrl: url),
                                  );
                                  ref.invalidate(adminAddonsProvider);
                                  AppToast.show(
                                    context,
                                    message: 'Add-on photograph uploaded.',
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
                        ],
                        SizedBox(height: s.md),
                        ResponsiveGrid(
                          expandedColumns: 2,
                          children: [
                            AppTextField(
                              label: 'Add-on name',
                              enabled: widget.canEdit,
                              controller:
                                  TextEditingController(text: _draft!.name),
                              onChanged: (v) =>
                                  _draft = _draft!.copyWith(name: v),
                            ),
                            AppDropdown<AddonUnit>(
                              label: 'Billing unit',
                              items: AddonUnit.values,
                              value: _draft!.unit,
                              enabled: widget.canEdit,
                              itemLabel: (u) => switch (u) {
                                AddonUnit.piece => 'Per piece / item',
                                AddonUnit.hour => 'Per hour',
                                AddonUnit.event => 'Per event',
                              },
                              onChanged: (u) {
                                if (u != null) {
                                  setState(() => _draft = _draft!.copyWith(unit: u));
                                }
                              },
                            ),
                            AppCurrencyField(
                              label: 'Unit price',
                              initialPaise: _draft!.unitPricePaise,
                              enabled: widget.canEdit,
                              onChangedPaise: (p) =>
                                  _draft = _draft!.copyWith(unitPricePaise: p),
                            ),
                            AppTextField(
                              label: 'Available stock',
                              keyboardType: TextInputType.number,
                              enabled: widget.canEdit,
                              controller: TextEditingController(
                                text: _draft!.stock.toString(),
                              ),
                              onChanged: (v) {
                                final parsed = int.tryParse(v);
                                if (parsed != null && parsed >= 0) {
                                  _draft = _draft!.copyWith(stock: parsed);
                                }
                              },
                            ),
                          ],
                        ),
                        SizedBox(height: s.md),
                        AppTextArea(
                          label: 'Description shown to renters',
                          enabled: widget.canEdit,
                          controller:
                              TextEditingController(text: _draft!.description),
                          onChanged: (v) =>
                              _draft = _draft!.copyWith(description: v),
                        ),
                        SizedBox(height: s.md),
                        ToggleWithDescription(
                          title: 'Active in catalogue',
                          description:
                              'Disabled add-ons remain on past bookings without appearing to new renters.',
                          value: _draft!.active,
                          enabled: widget.canEdit,
                          onChanged: (v) =>
                              setState(() => _draft = _draft!.copyWith(active: v)),
                        ),
                        SizedBox(height: s.sm),
                        Text(
                          'Offered at venues',
                          style: context.text.caption.semibold,
                        ),
                        SizedBox(height: s.xs),
                        Wrap(
                          spacing: s.xs,
                          runSpacing: s.xs,
                          children: [
                            for (final v in venues)
                              AppFilterChip(
                                label: v.name,
                                selected:
                                    _draft!.assignedVenueIds.contains(v.id),
                                onSelected: (sel) {
                                  if (!widget.canEdit) return;
                                  final ids =
                                      Set<String>.from(_draft!.assignedVenueIds);
                                  if (sel) {
                                    ids.add(v.id);
                                  } else {
                                    ids.remove(v.id);
                                  }
                                  setState(
                                    () => _draft = _draft!.copyWith(
                                      assignedVenueIds: ids.toList(),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                        SizedBox(height: s.lg),
                        if (widget.canEdit)
                          Wrap(
                            spacing: s.sm,
                            children: [
                              AppPrimaryButton(
                                label: 'Save add-on',
                                leadingIcon: AppIcons.check,
                                onPressed: () async {
                                  final res = await ref
                                      .read(adminRepositoryProvider)
                                      .saveAddon(_draft!);
                                  if (!context.mounted) return;
                                  res.fold(
                                    ok: (saved) {
                                      setState(() => _draft = saved);
                                      ref.invalidate(adminAddonsProvider);
                                      AppToast.show(
                                        context,
                                        message: 'Saved "${saved.name}".',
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
                              if (!_draft!.id.startsWith('new-'))
                                AppDestructiveButton(
                                  label: 'Delete or archive',
                                  leadingIcon: AppIcons.archive,
                                  onPressed: () async {
                                    final res = await ref
                                        .read(adminRepositoryProvider)
                                        .deleteOrArchiveAddon(_draft!.id);
                                    if (!context.mounted) return;
                                    res.fold(
                                      ok: (msg) {
                                        ref.invalidate(adminAddonsProvider);
                                        AppToast.show(
                                          context,
                                          message: msg,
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
                          ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }

  Widget _addonThumb(AdminAddonItem a) {
    final url = a.imageUrl;
    if (url != null &&
        (url.startsWith('http://') ||
            url.startsWith('https://') ||
            url.startsWith('asset://assets/'))) {
      return SjbNetworkImage(url: url);
    }
    return Image.asset(
      staffAddonCardAsset(a.id, addonName: a.name, iconKey: a.iconKey),
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Center(
        child: AppIcon(AppIcons.chair, color: context.colors.brassInk),
      ),
    );
  }
}
