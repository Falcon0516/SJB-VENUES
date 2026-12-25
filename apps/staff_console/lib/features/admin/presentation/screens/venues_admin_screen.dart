import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';
import 'package:staff_console/features/admin/presentation/admin_providers.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';
import 'package:staff_console/features/admin/presentation/widgets/venue_booking_mode_panel.dart';
import 'package:staff_console/features/admin/presentation/widgets/venue_media_manager_panel.dart';
import 'package:staff_console/features/calendar/presentation/calendar_controller.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';

/// Admin Panel — Venues Manager (prompt 14 §2.1).
class VenuesAdminScreen extends ConsumerWidget {
  const VenuesAdminScreen({
    this.onOpenPricing,
    super.key,
  });

  final VoidCallback? onOpenPricing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AdminPermissionGate(
      viewPermission: PermissionCode.venuesView,
      editPermission: PermissionCode.venuesEdit,
      forbiddenMessage:
          'You need venue permissions to manage campus halls and booking modes.',
      builder: (context, {required canEdit}) {
        final auth = ref.watch(authControllerProvider);
        final roles = auth.staffMe?.roles ?? const <String>[];
        final isSuperAdmin =
            roles.contains(StaffRoleName.superAdmin.wireValue) ||
                auth.hasPermission(PermissionCode.rolesManage);
        final venuesAsync = ref.watch(adminVenuesProvider);
        final policiesAsync = ref.watch(adminApprovalPoliciesProvider);
        final facilitiesAsync = ref.watch(adminFacilitiesProvider);
        final addonsAsync = ref.watch(adminAddonsProvider);

        return StaffAsyncView<List<AdminVenueItem>>(
          value: venuesAsync,
          onRetry: () => ref.invalidate(adminVenuesProvider),
          isEmpty: (_) => false,
          data: (venues) => _VenuesAdminBody(
            venues: venues,
            policies: policiesAsync.valueOrNull ?? const [],
            facilities: facilitiesAsync.valueOrNull ?? const [],
            addons: addonsAsync.valueOrNull ?? const [],
            canEdit: canEdit,
            canEditHod: isSuperAdmin,
            onOpenPricing: onOpenPricing,
          ),
        );
      },
    );
  }
}

class _VenuesAdminBody extends ConsumerStatefulWidget {
  const _VenuesAdminBody({
    required this.venues,
    required this.policies,
    required this.facilities,
    required this.addons,
    required this.canEdit,
    required this.canEditHod,
    this.onOpenPricing,
  });

  final List<AdminVenueItem> venues;
  final List<ApprovalPolicySummary> policies;
  final List<AdminFacilityItem> facilities;
  final List<AdminAddonItem> addons;
  final bool canEdit;
  final bool canEditHod;
  final VoidCallback? onOpenPricing;

  @override
  ConsumerState<_VenuesAdminBody> createState() => _VenuesAdminBodyState();
}

class _StagedVenuePhoto {
  const _StagedVenuePhoto({
    required this.id,
    required this.fileName,
    required this.mimeType,
    required this.bytes,
    required this.caption,
    required this.altText,
    required this.kind,
    required this.isCover,
  });

  final String id;
  final String fileName;
  final String mimeType;
  final Uint8List bytes;
  final String caption;
  final String altText;
  final MediaKind kind;
  final bool isCover;

  _StagedVenuePhoto copyWith({
    String? caption,
    String? altText,
    MediaKind? kind,
    bool? isCover,
  }) {
    return _StagedVenuePhoto(
      id: id,
      fileName: fileName,
      mimeType: mimeType,
      bytes: bytes,
      caption: caption ?? this.caption,
      altText: altText ?? this.altText,
      kind: kind ?? this.kind,
      isCover: isCover ?? this.isCover,
    );
  }
}

class _StagedExternalMedia {
  const _StagedExternalMedia({
    required this.url,
    required this.kind,
    required this.caption,
  });

  final String url;
  final MediaKind kind;
  final String caption;
}

class _VenuesAdminBodyState extends ConsumerState<_VenuesAdminBody> {
  static const String _newVenueDraftId = '__new_venue__';

  final TextEditingController _searchCtrl = TextEditingController();
  final Debouncer _autosaveDebouncer = Debouncer();

  String _searchQuery = '';
  String? _selectedVenueId;
  AdminVenueItem? _publishedSnapshot;
  AdminVenueItem? _draftVenue;
  AdminVenueItem? _newVenueDraft;
  List<_StagedVenuePhoto> _stagedPhotos = const [];
  List<_StagedExternalMedia> _stagedExternalMedia = const [];
  int _tabIndex = 0;
  bool _isCreatingNew = false;
  bool _isCreatingVenue = false;
  bool _isSavingDraft = false;
  bool _hasUnsavedLocalEdits = false;
  bool _showDetailOnCompact = false;
  String? _deletingVenueId;

  @override
  void initState() {
    super.initState();
    if (widget.venues.isNotEmpty) {
      _selectVenue(widget.venues.first);
    }
  }

  @override
  void didUpdateWidget(covariant _VenuesAdminBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedVenueId != null) {
      final refreshed =
          widget.venues.where((v) => v.id == _selectedVenueId).firstOrNull;
      if (refreshed == null) {
        final wasPreviouslyInList =
            oldWidget.venues.any((v) => v.id == _selectedVenueId);
        if (wasPreviouslyInList) {
          _autosaveDebouncer.cancel();
          _hasUnsavedLocalEdits = false;
          _publishedSnapshot = null;
          _draftVenue = null;
          _selectedVenueId = null;
          if (!_isCreatingNew && widget.venues.isNotEmpty) {
            _selectVenue(widget.venues.first);
          }
        }
      } else if (refreshed != _publishedSnapshot) {
        _publishedSnapshot = refreshed;
        if (!_hasUnsavedLocalEdits && !_isSavingDraft) {
          _draftVenue = refreshed;
        }
      }
    } else if (!_isCreatingNew && widget.venues.isNotEmpty) {
      _selectVenue(widget.venues.first);
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _autosaveDebouncer.dispose();
    super.dispose();
  }

  Future<void> _confirmAndDeleteVenue(AdminVenueItem venue) async {
    if (_deletingVenueId != null) return;
    final confirmed = await ConfirmationSheet.show(
      context,
      title: 'Delete ${venue.name}?',
      consequenceText:
          'If this venue has no bookings, it will be permanently deleted. '
          'If it has existing bookings, it will be safely archived and hidden '
          'from Venue Hub while preserving booking and invoice history.',
      confirmLabel: 'Delete venue',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _deletingVenueId = venue.id);
    if (_selectedVenueId == venue.id) {
      _autosaveDebouncer.cancel();
    }
    final res = await ref
        .read(adminRepositoryProvider)
        .deleteOrArchiveVenue(venue.id);
    if (!mounted) return;

    res.fold(
      ok: (message) {
        setState(() {
          _deletingVenueId = null;
          if (_selectedVenueId == venue.id) {
            _hasUnsavedLocalEdits = false;
            _showDetailOnCompact = false;
            final remaining =
                widget.venues.where((v) => v.id != venue.id).toList();
            if (remaining.isNotEmpty) {
              _selectVenue(remaining.first);
            } else {
              _selectedVenueId = null;
              _publishedSnapshot = null;
              _draftVenue = null;
            }
          }
        });
        ref
          ..invalidate(adminVenuesProvider)
          ..invalidate(adminRateCardsProvider);
        AppToast.show(
          context,
          message: message,
          tone: AppToastTone.success,
        );
      },
      err: (f) {
        setState(() => _deletingVenueId = null);
        AppToast.show(
          context,
          message: f.message,
          tone: AppToastTone.danger,
        );
      },
    );
  }

  void _selectVenue(AdminVenueItem venue) {
    _isCreatingNew = false;
    _newVenueDraft = null;
    _stagedPhotos = const [];
    _stagedExternalMedia = const [];
    _selectedVenueId = venue.id;
    _publishedSnapshot = venue;
    _draftVenue = venue;
    _hasUnsavedLocalEdits = false;
  }

  List<VenueOperatingDayConfig> _defaultOperatingDays() => const [
        VenueOperatingDayConfig(
          dayKey: 'mon',
          dayLabel: 'Monday',
          isOpen: true,
          openTime: '08:00',
          closeTime: '20:00',
        ),
        VenueOperatingDayConfig(
          dayKey: 'tue',
          dayLabel: 'Tuesday',
          isOpen: true,
          openTime: '08:00',
          closeTime: '20:00',
        ),
        VenueOperatingDayConfig(
          dayKey: 'wed',
          dayLabel: 'Wednesday',
          isOpen: true,
          openTime: '08:00',
          closeTime: '20:00',
        ),
        VenueOperatingDayConfig(
          dayKey: 'thu',
          dayLabel: 'Thursday',
          isOpen: true,
          openTime: '08:00',
          closeTime: '20:00',
        ),
        VenueOperatingDayConfig(
          dayKey: 'fri',
          dayLabel: 'Friday',
          isOpen: true,
          openTime: '08:00',
          closeTime: '20:00',
        ),
        VenueOperatingDayConfig(
          dayKey: 'sat',
          dayLabel: 'Saturday',
          isOpen: true,
          openTime: '08:00',
          closeTime: '20:00',
        ),
        VenueOperatingDayConfig(
          dayKey: 'sun',
          dayLabel: 'Sunday',
          isOpen: false,
          openTime: '08:00',
          closeTime: '20:00',
        ),
      ];

  void _startNewVenue() {
    _autosaveDebouncer.cancel();
    final defaultPolicy = widget.policies.isEmpty
        ? null
        : widget.policies.firstWhere(
            (p) => p.isDefault,
            orElse: () => widget.policies.first,
          );
    setState(() {
      _isCreatingNew = true;
      _tabIndex = 1;
      _showDetailOnCompact = true;
      _stagedPhotos = const [];
      _stagedExternalMedia = const [];
      _newVenueDraft = AdminVenueItem(
        id: _newVenueDraftId,
        slug: '',
        name: '',
        category: 'seminar_hall',
        capacity: 120,
        locationText: '',
        description: '',
        rulesText: '',
        bookingMode: BookingMode.request,
        approvalPolicyId: defaultPolicy?.id,
        status: VenueStatus.active,
        bufferMinutes: 30,
        minLeadHours: 24,
        maxAdvanceDays: 30,
        maxDurationHours: 24,
        cleaningFeePaise: 0,
        operatingDays: _defaultOperatingDays(),
        facilityIds: const [],
        media: const [],
        addonOffers: [
          for (final addon in widget.addons)
            VenueAddonOffer(
              addonId: addon.id,
              name: addon.name,
              unit: addon.unit,
              defaultPricePaise: addon.unitPricePaise,
              enabled: false,
            ),
        ],
        seatingLayoutsSummary: 'Theatre: 120',
        hourlyRatePaise: 200000,
        halfDayRatePaise: 800000,
        fullDayRatePaise: 1400000,
      );
    });
  }

  void _cancelNewVenue() {
    setState(() {
      _isCreatingNew = false;
      _newVenueDraft = null;
      _stagedPhotos = const [];
      _stagedExternalMedia = const [];
      _tabIndex = 0;
      if (_draftVenue == null && widget.venues.isNotEmpty) {
        _selectVenue(widget.venues.first);
      } else {
        _showDetailOnCompact = false;
      }
    });
  }

  Future<void> _submitNewVenue() async {
    final draft = _newVenueDraft;
    if (draft == null || _isCreatingVenue) return;

    final name = draft.name.trim();
    final location = draft.locationText.trim();
    if (name.length < 2) {
      setState(() => _tabIndex = 1);
      AppToast.show(
        context,
        message: 'Enter a venue name (at least 2 characters) in Basics.',
        tone: AppToastTone.warning,
      );
      return;
    }
    if (location.length < 2) {
      setState(() => _tabIndex = 1);
      AppToast.show(
        context,
        message: 'Enter a campus location in Basics.',
        tone: AppToastTone.warning,
      );
      return;
    }
    if (draft.capacity < 1) {
      setState(() => _tabIndex = 1);
      AppToast.show(
        context,
        message: 'Maximum guest capacity must be at least 1.',
        tone: AppToastTone.warning,
      );
      return;
    }

    setState(() => _isCreatingVenue = true);
    final repo = ref.read(adminRepositoryProvider);
    final createRes = await repo.createVenue(
      draft: draft,
      hourlyPaise: draft.hourlyRatePaise,
      halfDayPaise: draft.halfDayRatePaise,
      fullDayPaise: draft.fullDayRatePaise,
    );
    if (!mounted) return;

    if (createRes.isErr) {
      setState(() => _isCreatingVenue = false);
      AppToast.show(
        context,
        message: createRes.errorOrNull!.message,
        tone: AppToastTone.danger,
      );
      return;
    }

    var created = createRes.getOrNull!;
    final uploadedMedia = <AdminVenueMediaItem>[...created.media];
    var mediaUploadErrors = 0;

    final hasExplicitCover = _stagedPhotos.any((p) => p.isCover);
    for (var i = 0; i < _stagedPhotos.length; i++) {
      final photo = _stagedPhotos[i];
      final uploadRes = await repo.uploadVenueMedia(
        venueId: created.id,
        fileName: photo.fileName,
        mimeType: photo.mimeType,
        bytes: photo.bytes,
        kind: photo.kind,
        caption: photo.caption,
        altText: photo.altText,
        sortOrder: i + 1,
        isCover: photo.isCover || (!hasExplicitCover && i == 0),
      );
      if (!mounted) return;
      uploadRes.fold(
        ok: uploadedMedia.add,
        err: (_) => mediaUploadErrors++,
      );
    }

    for (var i = 0; i < _stagedExternalMedia.length; i++) {
      final link = _stagedExternalMedia[i];
      final extRes = await repo.addVenueExternalMedia(
        venueId: created.id,
        externalUrl: link.url,
        kind: link.kind,
        caption: link.caption,
        altText:
            '${created.name} ${link.kind == MediaKind.tour360 ? '360° tour' : 'video'}',
        sortOrder: _stagedPhotos.length + i + 1,
      );
      if (!mounted) return;
      extRes.fold(
        ok: uploadedMedia.add,
        err: (_) => mediaUploadErrors++,
      );
    }

    created = created.copyWith(media: uploadedMedia);
    ref
      ..invalidate(adminVenuesProvider)
      ..invalidate(adminRateCardsProvider)
      ..invalidate(staffCalendarProvider);

    setState(() {
      _isCreatingVenue = false;
      _tabIndex = 0;
      _selectVenue(created);
    });

    AppToast.show(
      context,
      message: mediaUploadErrors > 0
          ? 'Created "${created.name}", though $mediaUploadErrors media upload(s) failed — retry in the Media tab.'
          : 'Created "${created.name}". Now live in Staff Console & Venue Hub.',
      tone: mediaUploadErrors > 0 ? AppToastTone.warning : AppToastTone.success,
    );
  }

  void _updateDraft(AdminVenueItem next) {
    setState(() {
      _draftVenue = next.copyWith(hasPendingDraft: true);
      _hasUnsavedLocalEdits = true;
    });
    _autosaveDebouncer.call(_persistDraft);
  }

  Future<void> _persistDraft() async {
    final draft = _draftVenue;
    if (draft == null || !widget.canEdit) return;
    setState(() => _isSavingDraft = true);
    final res = await ref.read(adminRepositoryProvider).updateVenueDraft(draft);
    if (!mounted) return;
    setState(() => _isSavingDraft = false);
    res.fold(
      ok: (saved) {
        setState(() {
          if (_draftVenue == draft) {
            _draftVenue = saved;
            _hasUnsavedLocalEdits = false;
          }
        });
        ref.invalidate(adminVenuesProvider);
      },
      err: (f) => AppToast.show(
        context,
        message: f.message,
        tone: AppToastTone.danger,
      ),
    );
  }

  List<DiffEntry> _computeDiff() {
    final base = _publishedSnapshot;
    final draft = _draftVenue;
    if (base == null || draft == null) return const [];
    final diffs = <DiffEntry>[];
    if (base.name != draft.name) {
      diffs.add(DiffEntry(field: 'Name', before: base.name, after: draft.name));
    }
    if (base.capacity != draft.capacity) {
      diffs.add(
        DiffEntry(
          field: 'Capacity',
          before: '${base.capacity} seats',
          after: '${draft.capacity} seats',
        ),
      );
    }
    if (base.status != draft.status) {
      diffs.add(
        DiffEntry(
          field: 'Status',
          before: base.status.wireValue,
          after: draft.status.wireValue,
        ),
      );
    }
    if (base.cleaningFeePaise != draft.cleaningFeePaise) {
      diffs.add(
        DiffEntry(
          field: 'Cleaning fee',
          before: formatInrFromPaise(base.cleaningFeePaise),
          after: formatInrFromPaise(draft.cleaningFeePaise),
        ),
      );
    }
    if (base.media.length != draft.media.length) {
      diffs.add(
        DiffEntry(
          field: 'Media gallery',
          before: '${base.media.length} items',
          after: '${draft.media.length} items',
        ),
      );
    }
    if (base.description != draft.description) {
      diffs.add(
        const DiffEntry(
          field: 'Description',
          before: 'Previous description',
          after: 'Updated venue description',
        ),
      );
    }
    if ((base.departmentCode ?? '') != (draft.departmentCode ?? '')) {
      diffs.add(
        DiffEntry(
          field: 'Department code',
          before:
              (base.departmentCode ?? '').isEmpty ? '—' : base.departmentCode!,
          after: (draft.departmentCode ?? '').isEmpty
              ? '—'
              : draft.departmentCode!,
        ),
      );
    }
    if ((base.hodName ?? '') != (draft.hodName ?? '')) {
      diffs.add(
        DiffEntry(
          field: 'HOD name',
          before: (base.hodName ?? '').isEmpty ? '—' : base.hodName!,
          after: (draft.hodName ?? '').isEmpty ? '—' : draft.hodName!,
        ),
      );
    }
    if ((base.hodPhone ?? '') != (draft.hodPhone ?? '')) {
      diffs.add(
        DiffEntry(
          field: 'HOD phone',
          before: (base.hodPhone ?? '').isEmpty ? '—' : base.hodPhone!,
          after: (draft.hodPhone ?? '').isEmpty ? '—' : draft.hodPhone!,
        ),
      );
    }
    if ((base.hodEmail ?? '') != (draft.hodEmail ?? '')) {
      diffs.add(
        DiffEntry(
          field: 'HOD email',
          before: (base.hodEmail ?? '').isEmpty ? '—' : base.hodEmail!,
          after: (draft.hodEmail ?? '').isEmpty ? '—' : draft.hodEmail!,
        ),
      );
    }
    return diffs;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;
    final t = context.text;
    final q = _searchQuery.trim().toLowerCase();
    final filtered = widget.venues
        .where(
          (v) =>
              q.isEmpty ||
              v.name.toLowerCase().contains(q) ||
              v.locationText.toLowerCase().contains(q),
        )
        .toList();

    final masterPane = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.all(s.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Campus venues', style: t.h2),
              SizedBox(height: s.xs),
              Text(
                'Toggle Instant Booking, add new halls, and manage photography.',
                style: t.caption.withColor(c.inkMuted),
              ),
              if (widget.canEdit) ...[
                SizedBox(height: s.sm),
                AppPrimaryButton(
                  label: 'Add new venue',
                  leadingIcon: AppIcons.plus,
                  expanded: true,
                  onPressed: _isCreatingVenue ? null : _startNewVenue,
                ),
              ],
              SizedBox(height: s.md),
              AppSearchField(
                controller: _searchCtrl,
                hintText: 'Search venues...',
                onChanged: (v) => setState(() => _searchQuery = v),
              ),
            ],
          ),
        ),
        Divider(color: c.line, height: 1),
        Expanded(
          child: filtered.isEmpty
              ? EmptyStateView(
                  title: widget.venues.isEmpty
                      ? 'No venues configured yet'
                      : 'No matching venues',
                  message: widget.venues.isEmpty
                      ? 'Add your first campus venue to publish it to Venue Hub.'
                      : 'Try clearing your search filter.',
                )
              : ListView.separated(
                  padding: EdgeInsets.all(s.md),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => SizedBox(height: s.sm),
                  itemBuilder: (context, index) {
                    final v = filtered[index];
                    final selected = !_isCreatingNew && v.id == _draftVenue?.id;
                    return _VenueListCard(
                      venue: v,
                      selected: selected,
                      canDelete: widget.canEdit,
                      isDeleting: _deletingVenueId == v.id,
                      onDelete: widget.canEdit
                          ? () => _confirmAndDeleteVenue(v)
                          : null,
                      onTap: () => setState(() {
                        _selectVenue(v);
                        _showDetailOnCompact = true;
                      }),
                    );
                  },
                ),
        ),
      ],
    );

    final detailPane = _isCreatingNew && _newVenueDraft != null
        ? _buildNewVenueEditor(context, _newVenueDraft!)
        : _draftVenue == null
            ? EmptyStateView(
                title: widget.venues.isEmpty
                    ? 'Create your first campus venue'
                    : 'Select a venue',
                message: widget.venues.isEmpty
                    ? 'Use the Add new venue button to configure halls, hours, photos, and pricing.'
                    : 'Choose a venue from the left list to edit its settings.',
              )
            : AdminKeyboardSaveScope(
                onSave: widget.canEdit ? _persistDraft : null,
                child: _buildDetailEditor(context, _draftVenue!),
              );

    return MasterDetail(
      masterFlex: 3,
      detailFlex: 7,
      showDetailOnCompact: _showDetailOnCompact,
      master: masterPane,
      detail: detailPane,
    );
  }

  void _updateNewDraft(AdminVenueItem next) {
    setState(() => _newVenueDraft = next);
  }

  Widget _buildNewVenueEditor(BuildContext context, AdminVenueItem venue) {
    final s = context.space;
    final c = context.colors;
    final t = context.text;
    final displayName =
        venue.name.trim().isEmpty ? 'Add new venue' : venue.name.trim();
    final locationLabel = venue.locationText.trim().isEmpty
        ? 'Configure details, photos, add-ons, and pricing before publishing.'
        : '${venue.locationText.trim()} · ${formatPlural(venue.capacity, 'seat')}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (context.isCompact && _showDetailOnCompact)
          Padding(
            padding: EdgeInsets.fromLTRB(s.md, s.sm, s.md, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AppTextButton(
                label: 'Back to venues',
                leadingIcon: AppIcons.back,
                onPressed: _isCreatingVenue ? null : _cancelNewVenue,
              ),
            ),
          ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.all(s.lg),
            children: [
              PageHeader(
                title: displayName,
                description: locationLabel,
                primaryAction: const StatusPill(
                  label: 'New campus venue',
                  tone: StatusTone.info,
                  icon: AppIcons.plus,
                ),
              ),
              LinenCard(
                padding: EdgeInsets.all(s.md),
                child: Wrap(
                  spacing: s.md,
                  runSpacing: s.sm,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppIcon(
                          AppIcons.venueAdmin,
                          size: 18,
                          color: c.brassInk,
                        ),
                        SizedBox(width: s.xs),
                        Flexible(
                          child: Text(
                            'All 7 configuration tabs match existing halls and sync straight to Venue Hub.',
                            style: t.caption.withColor(c.inkMuted),
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: s.sm,
                      runSpacing: s.xs,
                      children: [
                        AppSecondaryButton(
                          label: 'Cancel',
                          onPressed: _isCreatingVenue ? null : _cancelNewVenue,
                        ),
                        AppPrimaryButton(
                          label: 'Create & publish venue',
                          leadingIcon: AppIcons.check,
                          isLoading: _isCreatingVenue,
                          onPressed: _isCreatingVenue ? null : _submitNewVenue,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(height: s.md),
              AppTabs(
                tabs: const [
                  'Booking & approval',
                  'Basics',
                  'Facilities & layouts',
                  'Hours & rules',
                  'Media',
                  'Add-ons',
                  'Pricing',
                ],
                selectedIndex: _tabIndex,
                onSelected: (i) => setState(() => _tabIndex = i),
              ),
              SizedBox(height: s.lg),
              switch (_tabIndex) {
                0 => VenueBookingModePanel(
                    venue: venue,
                    policies: widget.policies,
                    canEditVenue: widget.canEdit && !_isCreatingVenue,
                    confirmModeChanges: false,
                    onModeChanged: ({required mode, approvalPolicyId}) async {
                      _updateNewDraft(
                        venue.copyWith(
                          bookingMode: mode,
                          approvalPolicyId: mode == BookingMode.instant
                              ? null
                              : approvalPolicyId,
                          clearApprovalPolicy: mode == BookingMode.instant,
                        ),
                      );
                    },
                    onCreatePolicy: (policy) async {
                      final res = await ref
                          .read(adminRepositoryProvider)
                          .createApprovalPolicy(policy);
                      if (!context.mounted) return null;
                      return res.fold(
                        ok: (created) {
                          ref.invalidate(adminApprovalPoliciesProvider);
                          AppToast.show(
                            context,
                            message: 'Created flow "${created.name}".',
                            tone: AppToastTone.success,
                          );
                          return created;
                        },
                        err: (f) {
                          AppToast.show(
                            context,
                            message: f.message,
                            tone: AppToastTone.danger,
                          );
                          return null;
                        },
                      );
                    },
                  ),
                1 => _BasicsTab(
                    venue: venue,
                    canEdit: widget.canEdit && !_isCreatingVenue,
                    canEditHod: widget.canEditHod,
                    isNewVenue: true,
                    onChanged: _updateNewDraft,
                  ),
                2 => _FacilitiesLayoutsTab(
                    venue: venue,
                    allFacilities: widget.facilities,
                    canEdit: widget.canEdit && !_isCreatingVenue,
                    onChanged: _updateNewDraft,
                  ),
                3 => _HoursRulesTab(
                    venue: venue,
                    canEdit: widget.canEdit && !_isCreatingVenue,
                    onChanged: _updateNewDraft,
                  ),
                4 => _NewVenueMediaTab(
                    photos: _stagedPhotos,
                    externalLinks: _stagedExternalMedia,
                    canEdit: widget.canEdit && !_isCreatingVenue,
                    onPhotosChanged: (next) =>
                        setState(() => _stagedPhotos = next),
                    onExternalLinksChanged: (next) =>
                        setState(() => _stagedExternalMedia = next),
                  ),
                5 => _VenueAddonsTab(
                    venue: venue,
                    allAddons: widget.addons,
                    canEdit: widget.canEdit && !_isCreatingVenue,
                    onChanged: _updateNewDraft,
                  ),
                _ => _NewVenuePricingTab(
                    venue: venue,
                    canEdit: widget.canEdit && !_isCreatingVenue,
                    onChanged: _updateNewDraft,
                  ),
              },
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDetailEditor(BuildContext context, AdminVenueItem venue) {
    final s = context.space;
    final c = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (context.isCompact && _showDetailOnCompact)
          Padding(
            padding: EdgeInsets.fromLTRB(s.md, s.sm, s.md, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AppTextButton(
                label: 'Back to venues',
                leadingIcon: AppIcons.back,
                onPressed: () => setState(() => _showDetailOnCompact = false),
              ),
            ),
          ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.all(s.lg),
            children: [
              PageHeader(
                title: venue.name,
                description:
                    '${venue.locationText} · ${formatPlural(venue.capacity, 'seat')}',
                primaryAction: Wrap(
                  spacing: s.sm,
                  runSpacing: s.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusPill(
                      label: venue.bookingMode == BookingMode.instant
                          ? 'Instant booking'
                          : 'Request approval',
                      tone: venue.bookingMode == BookingMode.instant
                          ? StatusTone.success
                          : StatusTone.brass,
                      icon: venue.bookingMode == BookingMode.instant
                          ? AppIcons.checkCircle
                          : AppIcons.shieldCheck,
                    ),
                    if (widget.canEdit)
                      AppDestructiveButton(
                        key: ValueKey('delete-venue-btn-${venue.id}'),
                        label: 'Delete venue',
                        leadingIcon: AppIcons.trash,
                        onPressed: _deletingVenueId == venue.id
                            ? null
                            : () => _confirmAndDeleteVenue(venue),
                      ),
                  ],
                ),
              ),
              DraftPublishBar(
                hasPendingDraft: venue.hasPendingDraft,
                isSavingDraft: _isSavingDraft,
                publishedVersion: venue.publishedVersion,
                lastChangedBy: venue.lastChangedBy,
                lastChangedRelative: venue.lastChangedRelative,
                canEdit: widget.canEdit,
                onSaveDraft: _persistDraft,
                onPreview: () => _openDevicePreview(venue),
                onShowVersions: () async {
                  final res = await ref
                      .read(adminRepositoryProvider)
                      .listVenueVersions(venue.id);
                  if (!context.mounted) return;
                  res.fold(
                    ok: (versions) => showVersionHistoryDialog(
                      context,
                      title: venue.name,
                      versions: versions,
                      canRestore: widget.canEdit,
                      onRestore: (ver) async {
                        final restored = await ref
                            .read(adminRepositoryProvider)
                            .restoreVenueVersion(venue.id, ver);
                        if (!context.mounted) return;
                        restored.fold(
                          ok: (v) {
                            setState(() => _selectVenue(v));
                            ref.invalidate(adminVenuesProvider);
                            AppToast.show(
                              context,
                              message: 'Restored ${v.name} to version $ver.',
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
                    err: (f) => AppToast.show(
                      context,
                      message: f.message,
                      tone: AppToastTone.danger,
                    ),
                  );
                },
                onPublish: () async {
                  final ok = await confirmPublishWithDiff(
                    context,
                    title: venue.name,
                    changes: _computeDiff(),
                  );
                  if (!ok || !context.mounted) return;
                  _autosaveDebouncer.cancel();
                  final res =
                      await ref.read(adminRepositoryProvider).publishVenue(
                            venue.id,
                            changeNote: 'Admin update',
                            draft: _draftVenue,
                          );
                  if (!context.mounted) return;
                  res.fold(
                    ok: (published) {
                      setState(() => _selectVenue(published));
                      ref.invalidate(adminVenuesProvider);
                      AppToast.show(
                        context,
                        message:
                            'Published ${published.name} (v${published.publishedVersion}).',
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
              SizedBox(height: s.md),
              AppTabs(
                tabs: const [
                  'Booking & approval',
                  'Basics',
                  'Facilities & layouts',
                  'Hours & rules',
                  'Media',
                  'Add-ons',
                  'Pricing',
                ],
                selectedIndex: _tabIndex,
                onSelected: (i) => setState(() => _tabIndex = i),
              ),
              SizedBox(height: s.lg),
              switch (_tabIndex) {
                0 => VenueBookingModePanel(
                    venue: venue,
                    policies: widget.policies,
                    canEditVenue: widget.canEdit,
                    onModeChanged: ({required mode, approvalPolicyId}) async {
                      final res = await ref
                          .read(adminRepositoryProvider)
                          .updateVenueBookingMode(
                            venueId: venue.id,
                            mode: mode,
                            approvalPolicyId: approvalPolicyId,
                          );
                      if (!context.mounted) return;
                      res.fold(
                        ok: (updated) {
                          setState(() => _selectVenue(updated));
                          ref.invalidate(adminVenuesProvider);
                          AppToast.show(
                            context,
                            message: mode == BookingMode.instant
                                ? '${updated.name} is now Instant booking.'
                                : '${updated.name} now requires approval.',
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
                    onCreatePolicy: (policy) async {
                      final res = await ref
                          .read(adminRepositoryProvider)
                          .createApprovalPolicy(policy);
                      if (!context.mounted) return null;
                      return res.fold(
                        ok: (created) {
                          ref.invalidate(adminApprovalPoliciesProvider);
                          AppToast.show(
                            context,
                            message: 'Created flow "${created.name}".',
                            tone: AppToastTone.success,
                          );
                          return created;
                        },
                        err: (f) {
                          AppToast.show(
                            context,
                            message: f.message,
                            tone: AppToastTone.danger,
                          );
                          return null;
                        },
                      );
                    },
                  ),
                1 => _BasicsTab(
                    venue: venue,
                    canEdit: widget.canEdit,
                    canEditHod: widget.canEditHod,
                    onChanged: _updateDraft,
                  ),
                2 => _FacilitiesLayoutsTab(
                    venue: venue,
                    allFacilities: widget.facilities,
                    canEdit: widget.canEdit,
                    onChanged: _updateDraft,
                  ),
                3 => _HoursRulesTab(
                    venue: venue,
                    canEdit: widget.canEdit,
                    onChanged: _updateDraft,
                  ),
                4 => VenueMediaManagerPanel(
                    venueId: venue.id,
                    venueName: venue.name,
                    media: venue.media,
                    canEdit: widget.canEdit,
                    onChanged: (nextMedia) {
                      setState(() {
                        _draftVenue =
                            (_draftVenue ?? venue).copyWith(media: nextMedia);
                        if (!_hasUnsavedLocalEdits) {
                          _publishedSnapshot =
                              _publishedSnapshot?.copyWith(media: nextMedia);
                        }
                      });
                    },
                  ),
                5 => _VenueAddonsTab(
                    venue: venue,
                    allAddons: widget.addons,
                    canEdit: widget.canEdit,
                    onChanged: _updateDraft,
                  ),
                _ => LinenCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Rate card snapshot', style: context.text.h3),
                        SizedBox(height: s.sm),
                        PriceRow(
                          label: 'Half-day block (up to 6 hours)',
                          amountPaise: venue.halfDayRatePaise,
                          badge: '+ GST',
                        ),
                        PriceRow(
                          label: 'Full-day block',
                          amountPaise: venue.fullDayRatePaise,
                          badge: '+ GST',
                        ),
                        SizedBox(height: s.md),
                        Divider(color: c.line, height: 1),
                        SizedBox(height: s.md),
                        Wrap(
                          spacing: s.sm,
                          children: [
                            AppPrimaryButton(
                              label: 'Open in Pricing editor',
                              leadingIcon: AppIcons.pricingAdmin,
                              onPressed: widget.onOpenPricing,
                            ),
                            AppSecondaryButton(
                              label: 'Preview as renter',
                              leadingIcon: AppIcons.eye,
                              onPressed: () => _openDevicePreview(venue),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              },
            ],
          ),
        ),
      ],
    );
  }

  void _openDevicePreview(AdminVenueItem venue) {
    showDevicePreviewDialog(
      context,
      title: venue.name,
      builder: (_) => SingleChildScrollView(
        padding: EdgeInsets.all(context.space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VenueCard(
              name: venue.name,
              campusLocation: venue.locationText,
              capacity: venue.capacity,
              hourlyRatePaise: venue.hourlyRatePaise,
              isInstantBook: venue.bookingMode == BookingMode.instant,
              availableOnSelectedDate: true,
              image: _venueCoverImage(venue),
            ),
            SizedBox(height: context.space.md),
            SummaryCard(
              overline: venue.bookingMode == BookingMode.instant
                  ? 'Instant booking'
                  : 'Approval required',
              title: venue.name,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(venue.description, style: context.text.body),
                  SizedBox(height: context.space.sm),
                  Text(
                    'Operating hours: Mon–Sat 8:00 am – 8:00 pm IST · Buffer ${venue.bufferMinutes} min',
                    style: context.text.caption,
                  ),
                  if (venue.rulesText.isNotEmpty) ...[
                    SizedBox(height: context.space.sm),
                    Text('Venue rules', style: context.text.caption.semibold),
                    Text(venue.rulesText, style: context.text.caption),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VenueListCard extends StatelessWidget {
  const _VenueListCard({
    required this.venue,
    required this.selected,
    required this.onTap,
    this.canDelete = false,
    this.isDeleting = false,
    this.onDelete,
  });

  final AdminVenueItem venue;
  final bool selected;
  final VoidCallback onTap;
  final bool canDelete;
  final bool isDeleting;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    return InkWell(
      onTap: onTap,
      borderRadius: context.radii.mdBorder,
      child: Container(
        padding: EdgeInsets.all(s.sm),
        decoration: BoxDecoration(
          color: selected ? c.saffron100 : c.surface,
          borderRadius: context.radii.mdBorder,
          border: Border.all(
            color: selected ? c.saffron600 : c.line,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: context.radii.smBorder,
              child: SizedBox(
                width: 56,
                height: 56,
                child: _venueCoverImage(venue),
              ),
            ),
            SizedBox(width: s.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    venue.name,
                    style: t.body.semibold,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: s.xxs),
                  Text(
                    '${formatPlural(venue.capacity, 'seat')} · ${venue.status.wireValue}',
                    style: t.caption.withColor(c.inkMuted),
                  ),
                  SizedBox(height: s.xs),
                  StatusPill(
                    label: venue.bookingMode == BookingMode.instant
                        ? 'Instant'
                        : 'Request',
                    tone: venue.bookingMode == BookingMode.instant
                        ? StatusTone.success
                        : StatusTone.brass,
                  ),
                ],
              ),
            ),
            if (canDelete && onDelete != null) ...[
              SizedBox(width: s.xxs),
              AppIconButton(
                key: ValueKey('delete-venue-row-${venue.id}'),
                icon: AppIcons.trash,
                tooltip: 'Delete ${venue.name}',
                color: c.danger,
                onPressed: isDeleting ? null : onDelete,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BasicsTab extends StatefulWidget {
  const _BasicsTab({
    required this.venue,
    required this.canEdit,
    required this.canEditHod,
    required this.onChanged,
    this.isNewVenue = false,
  });

  final AdminVenueItem venue;
  final bool canEdit;
  final bool canEditHod;
  final bool isNewVenue;
  final ValueChanged<AdminVenueItem> onChanged;

  @override
  State<_BasicsTab> createState() => _BasicsTabState();
}

class _BasicsTabState extends State<_BasicsTab> {
  static const List<String> _validCategories = [
    'auditorium',
    'seminar_hall',
    'gallery',
    'sports',
    'conference',
    'outdoor',
  ];

  late TextEditingController _nameCtrl;
  late TextEditingController _slugCtrl;
  late TextEditingController _locationCtrl;
  late TextEditingController _capacityCtrl;
  late TextEditingController _descCtrl;
  late TextEditingController _deptCodeCtrl;
  late TextEditingController _hodNameCtrl;
  late TextEditingController _hodPhoneCtrl;
  late TextEditingController _hodEmailCtrl;
  bool _slugManuallyEdited = false;

  static String _slugifyName(String raw) {
    final cleaned = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return cleaned;
  }

  static String _normalizedCategory(String raw) {
    final norm = raw
        .trim()
        .toLowerCase()
        .replaceAll('-', '_')
        .replaceAll(RegExp(r'\s+'), '_');
    if (_validCategories.contains(norm)) return norm;
    return 'seminar_hall';
  }

  @override
  void initState() {
    super.initState();
    _initControllers();
  }

  void _initControllers() {
    _slugManuallyEdited = widget.isNewVenue &&
        widget.venue.slug.isNotEmpty &&
        widget.venue.slug != _slugifyName(widget.venue.name);
    _nameCtrl = TextEditingController(text: widget.venue.name);
    _slugCtrl = TextEditingController(text: widget.venue.slug);
    _locationCtrl = TextEditingController(text: widget.venue.locationText);
    _capacityCtrl =
        TextEditingController(text: widget.venue.capacity.toString());
    _descCtrl = TextEditingController(text: widget.venue.description);
    _deptCodeCtrl =
        TextEditingController(text: widget.venue.departmentCode ?? '');
    _hodNameCtrl = TextEditingController(text: widget.venue.hodName ?? '');
    _hodPhoneCtrl = TextEditingController(text: widget.venue.hodPhone ?? '');
    _hodEmailCtrl = TextEditingController(text: widget.venue.hodEmail ?? '');
  }

  @override
  void didUpdateWidget(covariant _BasicsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.venue.id != widget.venue.id) {
      _disposeControllers();
      _slugManuallyEdited = false;
      _initControllers();
    } else if (oldWidget.venue.publishedVersion !=
        widget.venue.publishedVersion) {
      _syncControllerIfChanged(
        _deptCodeCtrl,
        widget.venue.departmentCode ?? '',
      );
      _syncControllerIfChanged(_hodNameCtrl, widget.venue.hodName ?? '');
      _syncControllerIfChanged(_hodPhoneCtrl, widget.venue.hodPhone ?? '');
      _syncControllerIfChanged(_hodEmailCtrl, widget.venue.hodEmail ?? '');
    }
  }

  void _syncControllerIfChanged(TextEditingController ctrl, String next) {
    if (ctrl.text != next) ctrl.text = next;
  }

  void _disposeControllers() {
    _nameCtrl.dispose();
    _slugCtrl.dispose();
    _locationCtrl.dispose();
    _capacityCtrl.dispose();
    _descCtrl.dispose();
    _deptCodeCtrl.dispose();
    _hodNameCtrl.dispose();
    _hodPhoneCtrl.dispose();
    _hodEmailCtrl.dispose();
  }

  @override
  void dispose() {
    _disposeControllers();
    super.dispose();
  }

  String? _hodPhoneError(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (!RegExp(r'^\+?\d{10,15}$').hasMatch(trimmed)) {
      return 'Enter E.164 format, e.g. +919876543210';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;
    final t = context.text;
    final v = widget.venue;
    final hodEditable = widget.canEdit && widget.canEditHod;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinenCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ResponsiveGrid(
                expandedColumns: 2,
                children: [
                  AppTextField(
                    controller: _nameCtrl,
                    label: 'Venue name',
                    hintText:
                        widget.isNewVenue ? 'e.g. ECE Department Venue' : null,
                    enabled: widget.canEdit,
                    requiredField: true,
                    onChanged: (val) {
                      if (widget.isNewVenue && !_slugManuallyEdited) {
                        final autoSlug = _slugifyName(val);
                        _syncControllerIfChanged(_slugCtrl, autoSlug);
                        widget.onChanged(v.copyWith(name: val, slug: autoSlug));
                      } else {
                        widget.onChanged(v.copyWith(name: val));
                      }
                    },
                  ),
                  AppTextField(
                    controller: _slugCtrl,
                    label: 'URL slug',
                    hintText: widget.isNewVenue ? 'ece-department-venue' : null,
                    enabled: widget.canEdit,
                    onChanged: (val) {
                      _slugManuallyEdited = val.trim().isNotEmpty;
                      widget.onChanged(v.copyWith(slug: val));
                    },
                  ),
                  AppDropdown<String>(
                    label: 'Category',
                    items: _validCategories,
                    value: _normalizedCategory(v.category),
                    enabled: widget.canEdit,
                    itemLabel: (cat) => cat.replaceAll('_', ' ').toUpperCase(),
                    onChanged: (val) {
                      if (val != null) {
                        widget.onChanged(v.copyWith(category: val));
                      }
                    },
                  ),
                  AppDropdown<VenueStatus>(
                    label: 'Visibility status',
                    items: VenueStatus.values,
                    value: v.status,
                    enabled: widget.canEdit,
                    itemLabel: (st) => switch (st) {
                      VenueStatus.active => 'Active (bookable by renters)',
                      VenueStatus.hidden => 'Hidden (staff only)',
                      VenueStatus.maintenance => 'Under maintenance',
                    },
                    onChanged: (val) {
                      if (val != null) {
                        widget.onChanged(v.copyWith(status: val));
                      }
                    },
                  ),
                  AppTextField(
                    controller: _capacityCtrl,
                    label: 'Maximum guest capacity',
                    keyboardType: TextInputType.number,
                    enabled: widget.canEdit,
                    errorText: (int.tryParse(_capacityCtrl.text) ?? 0) <= 0
                        ? 'Capacity must be at least 1.'
                        : null,
                    onChanged: (val) {
                      final parsed = int.tryParse(val);
                      if (parsed != null && parsed > 0) {
                        widget.onChanged(v.copyWith(capacity: parsed));
                      }
                    },
                  ),
                  AppTextField(
                    controller: _locationCtrl,
                    label: 'Campus location',
                    enabled: widget.canEdit,
                    onChanged: (val) =>
                        widget.onChanged(v.copyWith(locationText: val)),
                  ),
                ],
              ),
              SizedBox(height: s.md),
              SafeRichTextEditor(
                label: 'Venue description',
                controller: _descCtrl,
                enabled: widget.canEdit,
                onChanged: (val) =>
                    widget.onChanged(v.copyWith(description: val)),
              ),
            ],
          ),
        ),
        SizedBox(height: s.md),
        LinenCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  AppIcon(AppIcons.phone, size: 18, color: c.brassInk),
                  SizedBox(width: s.xs),
                  Expanded(
                    child: Text(
                      'Department & HOD Contact',
                      style: t.h3,
                    ),
                  ),
                ],
              ),
              SizedBox(height: s.xxs),
              Text(
                'Used by Principal SMS broadcasts and urgent venue alerts via Termux gateway.',
                style: t.caption.withColor(c.inkMuted),
              ),
              if (!widget.canEditHod) ...[
                SizedBox(height: s.sm),
                Container(
                  padding: EdgeInsets.all(s.sm),
                  decoration: BoxDecoration(
                    color: c.brass100,
                    borderRadius: context.radii.smBorder,
                    border: Border.all(color: c.brass500),
                  ),
                  child: Row(
                    children: [
                      AppIcon(AppIcons.lock, size: 16, color: c.ink),
                      SizedBox(width: s.xs),
                      Expanded(
                        child: Text(
                          'Read-only: Managed in Super Admin -> Setup -> Notification centre',
                          style: t.caption.semibold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              SizedBox(height: s.md),
              ResponsiveGrid(
                expandedColumns: 2,
                children: [
                  AppTextField(
                    controller: _deptCodeCtrl,
                    label: 'Department code',
                    hintText: 'e.g. CSE, ECE, ADMIN',
                    enabled: hodEditable,
                    onChanged: (val) =>
                        widget.onChanged(v.copyWith(departmentCode: val)),
                  ),
                  AppTextField(
                    controller: _hodNameCtrl,
                    label: 'HOD name',
                    hintText: 'e.g. Dr. Kavitha S.',
                    enabled: hodEditable,
                    onChanged: (val) =>
                        widget.onChanged(v.copyWith(hodName: val)),
                  ),
                  AppTextField(
                    controller: _hodPhoneCtrl,
                    label: 'HOD mobile (E.164)',
                    hintText: '+919845011102',
                    prefixIcon: AppIcons.phone,
                    keyboardType: TextInputType.phone,
                    enabled: hodEditable,
                    errorText: _hodPhoneError(_hodPhoneCtrl.text),
                    onChanged: (val) =>
                        widget.onChanged(v.copyWith(hodPhone: val)),
                  ),
                  AppTextField(
                    controller: _hodEmailCtrl,
                    label: 'HOD email',
                    hintText: 'hod.cse@sjbit.edu.in',
                    prefixIcon: AppIcons.mail,
                    keyboardType: TextInputType.emailAddress,
                    enabled: hodEditable,
                    onChanged: (val) =>
                        widget.onChanged(v.copyWith(hodEmail: val)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FacilitiesLayoutsTab extends StatefulWidget {
  const _FacilitiesLayoutsTab({
    required this.venue,
    required this.allFacilities,
    required this.canEdit,
    required this.onChanged,
  });

  final AdminVenueItem venue;
  final List<AdminFacilityItem> allFacilities;
  final bool canEdit;
  final ValueChanged<AdminVenueItem> onChanged;

  @override
  State<_FacilitiesLayoutsTab> createState() => _FacilitiesLayoutsTabState();
}

class _FacilitiesLayoutsTabState extends State<_FacilitiesLayoutsTab> {
  late TextEditingController _layoutsCtrl;

  @override
  void initState() {
    super.initState();
    _layoutsCtrl =
        TextEditingController(text: widget.venue.seatingLayoutsSummary);
  }

  @override
  void didUpdateWidget(covariant _FacilitiesLayoutsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.venue.id != widget.venue.id ||
        (oldWidget.venue.publishedVersion != widget.venue.publishedVersion &&
            _layoutsCtrl.text != widget.venue.seatingLayoutsSummary)) {
      _layoutsCtrl.text = widget.venue.seatingLayoutsSummary;
    }
  }

  @override
  void dispose() {
    _layoutsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final venue = widget.venue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinenCard(
          child: AppTextField(
            label: 'Seating layouts & capacities',
            hintText: 'e.g. Theatre: 1000 · VIP Front Row: 60',
            enabled: widget.canEdit,
            controller: _layoutsCtrl,
            onChanged: (val) =>
                widget.onChanged(venue.copyWith(seatingLayoutsSummary: val)),
          ),
        ),
        SizedBox(height: s.md),
        SummaryCard(
          overline: 'Amenities',
          title: 'Included venue facilities',
          child: Wrap(
            spacing: s.sm,
            runSpacing: s.sm,
            children: [
              for (final fac in widget.allFacilities)
                AppFilterChip(
                  label: fac.name,
                  selected: venue.facilityIds.contains(fac.id),
                  onSelected: !widget.canEdit
                      ? (_) {}
                      : (selected) {
                          final ids = Set<String>.from(venue.facilityIds);
                          if (selected) {
                            ids.add(fac.id);
                          } else {
                            ids.remove(fac.id);
                          }
                          widget.onChanged(
                            venue.copyWith(facilityIds: ids.toList()),
                          );
                        },
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HoursRulesTab extends StatefulWidget {
  const _HoursRulesTab({
    required this.venue,
    required this.canEdit,
    required this.onChanged,
  });

  final AdminVenueItem venue;
  final bool canEdit;
  final ValueChanged<AdminVenueItem> onChanged;

  @override
  State<_HoursRulesTab> createState() => _HoursRulesTabState();
}

class _HoursRulesTabState extends State<_HoursRulesTab> {
  late TextEditingController _rulesCtrl;

  @override
  void initState() {
    super.initState();
    _rulesCtrl = TextEditingController(text: widget.venue.rulesText);
  }

  @override
  void didUpdateWidget(covariant _HoursRulesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.venue.id != widget.venue.id ||
        (oldWidget.venue.publishedVersion != widget.venue.publishedVersion &&
            _rulesCtrl.text != widget.venue.rulesText)) {
      _rulesCtrl.text = widget.venue.rulesText;
    }
  }

  @override
  void dispose() {
    _rulesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;
    final venue = widget.venue;
    final canEdit = widget.canEdit;
    final onChanged = widget.onChanged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinenCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Buffers & booking limits', style: context.text.h3),
              SizedBox(height: s.md),
              ResponsiveGrid(
                expandedColumns: 4,
                children: [
                  AppDropdown<int>(
                    label: 'Buffer between events',
                    items: const [0, 15, 30, 45, 60, 90],
                    value: venue.bufferMinutes,
                    enabled: canEdit,
                    itemLabel: (m) => '$m minutes',
                    onChanged: (val) {
                      if (val != null) {
                        onChanged(venue.copyWith(bufferMinutes: val));
                      }
                    },
                  ),
                  AppDropdown<int>(
                    label: 'Minimum lead time',
                    items: {
                      6,
                      12,
                      24,
                      48,
                      72,
                      168,
                      360,
                      venue.minLeadHours,
                    }.toList()
                      ..sort(),
                    value: venue.minLeadHours,
                    enabled: canEdit,
                    itemLabel: (h) => h >= 24 && h % 24 == 0
                        ? '${h ~/ 24} days (${h}h)'
                        : '$h hours',
                    onChanged: (val) {
                      if (val != null) {
                        onChanged(venue.copyWith(minLeadHours: val));
                      }
                    },
                  ),
                  AppDropdown<int>(
                    label: 'Advance window',
                    items: const [14, 30, 60, 90, 180],
                    value: venue.maxAdvanceDays,
                    enabled: canEdit,
                    itemLabel: (d) => '$d days',
                    onChanged: (val) {
                      if (val != null) {
                        onChanged(venue.copyWith(maxAdvanceDays: val));
                      }
                    },
                  ),
                  AppDropdown<int>(
                    label: 'Max booking length',
                    items: const [12, 24, 48, 72, 120],
                    value: venue.maxDurationHours,
                    enabled: canEdit,
                    itemLabel: (h) => '$h hours',
                    onChanged: (val) {
                      if (val != null) {
                        onChanged(venue.copyWith(maxDurationHours: val));
                      }
                    },
                  ),
                ],
              ),
              SizedBox(height: s.lg),
              Divider(color: c.line, height: 1),
              SizedBox(height: s.md),
              Text('Weekly operating hours (IST)', style: context.text.h3),
              SizedBox(height: s.sm),
              for (var i = 0; i < venue.operatingDays.length; i++)
                Padding(
                  padding: EdgeInsets.only(bottom: s.xs),
                  child: InkWell(
                    onTap:
                        !canEdit ? null : () => _editOperatingDay(context, i),
                    borderRadius: context.radii.smBorder,
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: s.sm,
                        vertical: s.xs,
                      ),
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: context.radii.smBorder,
                        border: Border.all(color: c.line),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 110,
                            child: Text(
                              venue.operatingDays[i].dayLabel,
                              style: context.text.body.semibold,
                            ),
                          ),
                          Switch(
                            value: venue.operatingDays[i].isOpen,
                            onChanged: !canEdit
                                ? null
                                : (open) {
                                    final days = [...venue.operatingDays];
                                    days[i] = days[i].copyWith(isOpen: open);
                                    onChanged(
                                      venue.copyWith(operatingDays: days),
                                    );
                                  },
                          ),
                          SizedBox(width: s.sm),
                          Expanded(
                            child: Text(
                              venue.operatingDays[i].isOpen
                                  ? '${venue.operatingDays[i].openTime} – ${venue.operatingDays[i].closeTime} IST'
                                  : 'Closed for external events',
                              style: context.text.body.tabular.withColor(
                                venue.operatingDays[i].isOpen
                                    ? c.ink
                                    : c.inkMuted,
                              ),
                            ),
                          ),
                          if (canEdit)
                            AppIcon(
                              AppIcons.edit,
                              size: 16,
                              color: c.inkMuted,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: s.md),
        LinenCard(
          child: AppTextArea(
            label: 'Venue rules shown to renters',
            controller: _rulesCtrl,
            enabled: canEdit,
            onChanged: (val) => onChanged(venue.copyWith(rulesText: val)),
          ),
        ),
      ],
    );
  }

  Future<void> _editOperatingDay(BuildContext context, int index) async {
    final venue = widget.venue;
    final day = venue.operatingDays[index];
    final openCtrl = TextEditingController(text: day.openTime);
    final closeCtrl = TextEditingController(text: day.closeTime);
    var isOpen = day.isOpen;

    final saved = await AppDialog.show<VenueOperatingDayConfig>(
      context,
      icon: AppIcons.clock,
      title: '${day.dayLabel} operating hours',
      body: DialogControllersScope(
        controllers: [openCtrl, closeCtrl],
        builder: (_) => StatefulBuilder(
          builder: (ctx, setModal) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ToggleWithDescription(
                title: 'Open for external events',
                description: 'Disable to mark ${day.dayLabel} closed.',
                value: isOpen,
                onChanged: (v) => setModal(() => isOpen = v),
              ),
              if (isOpen) ...[
                SizedBox(height: ctx.space.sm),
                AppTextField(controller: openCtrl, label: 'Opening time (IST)'),
                SizedBox(height: ctx.space.sm),
                AppTextField(
                  controller: closeCtrl,
                  label: 'Closing time (IST)',
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        AppSecondaryButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppPrimaryButton(
          label: 'Apply hours',
          onPressed: () => Navigator.of(context).pop(
            day.copyWith(
              isOpen: isOpen,
              openTime: openCtrl.text.trim().isEmpty
                  ? day.openTime
                  : openCtrl.text.trim(),
              closeTime: closeCtrl.text.trim().isEmpty
                  ? day.closeTime
                  : closeCtrl.text.trim(),
            ),
          ),
        ),
      ],
    );
    if (saved != null) {
      final days = [...venue.operatingDays];
      days[index] = saved;
      widget.onChanged(venue.copyWith(operatingDays: days));
    }
  }
}

Widget _venueCoverImage(AdminVenueItem venue) {
  final cover = venue.media
      .where((m) => m.isCover && m.cardUrl.isNotEmpty)
      .firstOrNull
      ?.cardUrl;
  if (cover != null &&
      (cover.startsWith('http://') ||
          cover.startsWith('https://') ||
          cover.startsWith('asset://assets/'))) {
    return SjbNetworkImage(url: cover);
  }
  return Image.asset(
    staffVenueCardAsset(
      venue.slug.isNotEmpty ? venue.slug : venue.id,
      venueName: venue.name,
    ),
    fit: BoxFit.cover,
    errorBuilder: (_, __, ___) => Image(
      image: AppDecorAssets.colonnadeShadow.cardImage(),
      fit: BoxFit.cover,
    ),
  );
}

class _VenueAddonsTab extends StatelessWidget {
  const _VenueAddonsTab({
    required this.venue,
    required this.allAddons,
    required this.canEdit,
    required this.onChanged,
  });

  final AdminVenueItem venue;
  final List<AdminAddonItem> allAddons;
  final bool canEdit;
  final ValueChanged<AdminVenueItem> onChanged;

  List<VenueAddonOffer> _mergedOffers() {
    final byId = <String, VenueAddonOffer>{
      for (final o in venue.addonOffers) o.addonId: o,
    };
    for (final a in allAddons) {
      byId.putIfAbsent(
        a.id,
        () => VenueAddonOffer(
          addonId: a.id,
          name: a.name,
          unit: a.unit,
          defaultPricePaise: a.unitPricePaise,
          enabled: false,
        ),
      );
    }
    return byId.values.toList();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final offers = _mergedOffers();
    return SummaryCard(
      overline: 'Venue add-ons',
      title: 'Equipment & support offered with ${venue.name}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < offers.length; i++) ...[
            if (i > 0) SizedBox(height: s.sm),
            Row(
              children: [
                Expanded(
                  child: ToggleWithDescription(
                    title: offers[i].name,
                    description:
                        'Default ${formatInrFromPaise(offers[i].defaultPricePaise)} / ${offers[i].unit.wireValue}',
                    value: offers[i].enabled,
                    enabled: canEdit,
                    onChanged: (val) {
                      final next = [...offers];
                      next[i] = next[i].copyWith(enabled: val);
                      onChanged(venue.copyWith(addonOffers: next));
                    },
                  ),
                ),
                SizedBox(width: s.md),
                SizedBox(
                  width: 170,
                  child: AppCurrencyField(
                    key: ValueKey(
                      'addon-override-${venue.id}-${offers[i].addonId}',
                    ),
                    label: 'Venue override',
                    initialPaise: offers[i].overridePricePaise,
                    enabled: canEdit && offers[i].enabled,
                    onChangedPaise: (paise) {
                      final next = [...offers];
                      next[i] = paise > 0
                          ? next[i].copyWith(overridePricePaise: paise)
                          : next[i].copyWith(clearOverride: true);
                      onChanged(venue.copyWith(addonOffers: next));
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _NewVenueMediaTab extends StatefulWidget {
  const _NewVenueMediaTab({
    required this.photos,
    required this.externalLinks,
    required this.canEdit,
    required this.onPhotosChanged,
    required this.onExternalLinksChanged,
  });

  final List<_StagedVenuePhoto> photos;
  final List<_StagedExternalMedia> externalLinks;
  final bool canEdit;
  final ValueChanged<List<_StagedVenuePhoto>> onPhotosChanged;
  final ValueChanged<List<_StagedExternalMedia>> onExternalLinksChanged;

  @override
  State<_NewVenueMediaTab> createState() => _NewVenueMediaTabState();
}

class _NewVenueMediaTabState extends State<_NewVenueMediaTab> {
  final TextEditingController _linkUrlCtrl = TextEditingController();
  MediaKind _linkKind = MediaKind.video;
  String? _errorText;

  @override
  void dispose() {
    _linkUrlCtrl.dispose();
    super.dispose();
  }

  void _onFilesPicked(
    List<({String name, String mime, Uint8List bytes})> files,
  ) {
    if (files.isEmpty) return;
    final next = [...widget.photos];
    String? error;
    for (final f in files) {
      if (f.bytes.length > 15 * 1024 * 1024) {
        error = '${f.name} exceeds the 15 MB upload limit.';
        continue;
      }
      final caption = f.name.replaceAll('_', ' ').split('.').first;
      next.add(
        _StagedVenuePhoto(
          id: 'staged-${DateTime.now().microsecondsSinceEpoch}-${next.length}',
          fileName: f.name,
          mimeType: f.mime,
          bytes: f.bytes,
          caption: caption,
          altText: 'Campus venue photograph (${f.name})',
          kind: MediaKind.photo,
          isCover: next.isEmpty,
        ),
      );
    }
    setState(() => _errorText = error);
    widget.onPhotosChanged(next);
  }

  void _setCover(String id) {
    widget.onPhotosChanged([
      for (final p in widget.photos) p.copyWith(isCover: p.id == id),
    ]);
  }

  void _removePhoto(String id) {
    final remaining = widget.photos.where((p) => p.id != id).toList();
    if (remaining.isNotEmpty && !remaining.any((p) => p.isCover)) {
      remaining[0] = remaining[0].copyWith(isCover: true);
    }
    widget.onPhotosChanged(remaining);
  }

  void _addExternalLink() {
    final url = _linkUrlCtrl.text.trim();
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      setState(
        () => _errorText =
            'Enter a valid http/https URL for the video or 360° tour.',
      );
      return;
    }
    setState(() => _errorText = null);
    _linkUrlCtrl.clear();
    widget.onExternalLinksChanged([
      ...widget.externalLinks,
      _StagedExternalMedia(
        url: url,
        kind: _linkKind,
        caption: _linkKind == MediaKind.tour360
            ? '360° virtual walkthrough'
            : 'Venue walkthrough video',
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_errorText != null)
          Container(
            margin: EdgeInsets.only(bottom: s.sm),
            padding: EdgeInsets.all(s.sm),
            decoration: BoxDecoration(
              color: c.dangerSoft,
              borderRadius: context.radii.smBorder,
              border: Border.all(color: c.danger),
            ),
            child: Row(
              children: [
                AppIcon(AppIcons.alert, size: 18, color: c.dangerInk),
                SizedBox(width: s.sm),
                Expanded(
                  child: Text(
                    _errorText!,
                    style: t.caption.withColor(c.dangerInk),
                  ),
                ),
                AppIconButton(
                  icon: AppIcons.close,
                  tooltip: 'Dismiss',
                  onPressed: () => setState(() => _errorText = null),
                ),
              ],
            ),
          ),
        if (widget.canEdit) ...[
          MediaUploadPicker(
            label: 'Select venue photographs & floor plans',
            subtitle:
                'Files upload automatically right when you create the venue. Starred cover photo shows across Explore and category pills.',
            onPickError: (msg) => setState(() => _errorText = msg),
            onFilesPicked: _onFilesPicked,
          ),
          SizedBox(height: s.md),
          LinenCard(
            padding: EdgeInsets.all(s.md),
            child: Wrap(
              spacing: s.sm,
              runSpacing: s.sm,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                SizedBox(
                  width: 180,
                  child: AppDropdown<MediaKind>(
                    label: 'Add media link',
                    items: const [MediaKind.video, MediaKind.tour360],
                    value: _linkKind,
                    itemLabel: (k) =>
                        k == MediaKind.tour360 ? '360° Tour URL' : 'Video URL',
                    onChanged: (v) {
                      if (v != null) setState(() => _linkKind = v);
                    },
                  ),
                ),
                SizedBox(
                  width: 280,
                  child: AppTextField(
                    controller: _linkUrlCtrl,
                    label: 'Video or 360° URL',
                    hintText: 'https://...',
                  ),
                ),
                AppSecondaryButton(
                  label: 'Attach link',
                  leadingIcon: AppIcons.plus,
                  onPressed: _addExternalLink,
                ),
              ],
            ),
          ),
          SizedBox(height: s.md),
        ],
        if (widget.photos.isEmpty && widget.externalLinks.isEmpty)
          const EmptyStateView(
            title: 'No media staged yet',
            message:
                'Add venue photos or a floor plan above. You can also upload more photos anytime after creating the venue.',
          )
        else
          SummaryCard(
            overline:
                'Staged media (${widget.photos.length + widget.externalLinks.length})',
            title: 'Ready to upload on create',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < widget.photos.length; i++) ...[
                  if (i > 0) SizedBox(height: s.sm),
                  Container(
                    padding: EdgeInsets.all(s.sm),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: context.radii.smBorder,
                      border: Border.all(
                        color: widget.photos[i].isCover ? c.brass500 : c.line,
                      ),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: context.radii.smBorder,
                          child: SizedBox(
                            width: 72,
                            height: 54,
                            child: Image.memory(
                              widget.photos[i].bytes,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Center(
                                child: AppIcon(
                                  AppIcons.image,
                                  size: 22,
                                  color: c.inkMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: s.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.photos[i].fileName,
                                style: t.body.semibold,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              SizedBox(height: s.xxs),
                              Wrap(
                                spacing: s.xs,
                                children: [
                                  if (widget.photos[i].isCover)
                                    const StatusPill(
                                      label: 'Cover photo',
                                      tone: StatusTone.brass,
                                    ),
                                  StatusPill(
                                    label: widget.photos[i].kind ==
                                            MediaKind.floorplan
                                        ? 'Floor plan'
                                        : 'Photo',
                                    tone: StatusTone.info,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (widget.canEdit) ...[
                          AppTextButton(
                            label: widget.photos[i].isCover
                                ? 'Cover'
                                : 'Set cover',
                            onPressed: () => _setCover(widget.photos[i].id),
                          ),
                          AppIconButton(
                            icon: AppIcons.trash,
                            tooltip: 'Remove',
                            onPressed: () => _removePhoto(widget.photos[i].id),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                for (var j = 0; j < widget.externalLinks.length; j++) ...[
                  SizedBox(height: s.sm),
                  Row(
                    children: [
                      const AppIcon(AppIcons.externalLink, size: 18),
                      SizedBox(width: s.sm),
                      Expanded(
                        child: Text(
                          '${widget.externalLinks[j].caption}: ${widget.externalLinks[j].url}',
                          style: t.caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (widget.canEdit)
                        AppIconButton(
                          icon: AppIcons.trash,
                          tooltip: 'Remove link',
                          onPressed: () => widget.onExternalLinksChanged([
                            for (var k = 0;
                                k < widget.externalLinks.length;
                                k++)
                              if (k != j) widget.externalLinks[k],
                          ]),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _NewVenuePricingTab extends StatelessWidget {
  const _NewVenuePricingTab({
    required this.venue,
    required this.canEdit,
    required this.onChanged,
  });

  final AdminVenueItem venue;
  final bool canEdit;
  final ValueChanged<AdminVenueItem> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;
    final t = context.text;

    return LinenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Initial venue rate card', style: t.h3),
          SizedBox(height: s.xxs),
          Text(
            'Sets External Organisation & External Individual rate cards automatically on creation.',
            style: t.caption.withColor(c.inkMuted),
          ),
          SizedBox(height: s.md),
          ResponsiveGrid(
            expandedColumns: 2,
            children: [
              AppCurrencyField(
                key: ValueKey('new-half-${venue.id}'),
                label: 'Half-day block (up to 6h)',
                suffixText: '+ GST',
                initialPaise: venue.halfDayRatePaise,
                enabled: canEdit,
                onChangedPaise: (p) =>
                    onChanged(venue.copyWith(halfDayRatePaise: p)),
              ),
              AppCurrencyField(
                key: ValueKey('new-full-${venue.id}'),
                label: 'Full-day block',
                suffixText: '+ GST',
                initialPaise: venue.fullDayRatePaise,
                enabled: canEdit,
                onChangedPaise: (p) =>
                    onChanged(venue.copyWith(fullDayRatePaise: p)),
              ),
            ],
          ),
          SizedBox(height: s.md),
          Divider(color: c.line, height: 1),
          SizedBox(height: s.sm),
          Text(
            'Same Half-day and Full-day rates apply to both Organisations and Individuals (+ GST).',
            style: t.caption.withColor(c.inkMuted),
          ),
        ],
      ),
    );
  }
}
