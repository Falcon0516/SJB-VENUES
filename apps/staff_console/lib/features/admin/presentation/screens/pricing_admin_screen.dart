import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';
import 'package:staff_console/features/admin/presentation/admin_providers.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';

/// Admin Panel — Pricing Editor, Rules, Simulator & Booking Rules (prompt 14 §2.3).
class PricingAdminScreen extends ConsumerStatefulWidget {
  const PricingAdminScreen({super.key});

  @override
  ConsumerState<PricingAdminScreen> createState() => _PricingAdminScreenState();
}

class _PricingAdminScreenState extends ConsumerState<PricingAdminScreen> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    return AdminPermissionGate(
      viewPermission: PermissionCode.venuesView,
      editPermission: PermissionCode.pricingEdit,
      builder: (context, {required canEdit}) => ListView(
        padding: EdgeInsets.all(s.lg),
        children: [
          const PageHeader(
            title: 'Pricing & Booking Rules',
            description:
                'Edit hall rate cards, surcharges and discounts, test live price quotes, and set blackout dates.',
          ),
          AppTabs(
            tabs: const [
              'Rate cards',
              'Pricing rules',
              'Price calculator',
              'Booking rules & blackouts',
            ],
            selectedIndex: _tabIndex,
            onSelected: (i) => setState(() => _tabIndex = i),
          ),
          SizedBox(height: s.lg),
          switch (_tabIndex) {
            0 => _RateCardsTab(canEdit: canEdit),
            1 => _PricingRulesTab(canEdit: canEdit),
            2 => const _PriceSimulatorTab(),
            _ => _BookingRulesAndBlackoutsTab(canEdit: canEdit),
          },
        ],
      ),
    );
  }
}

class _RateCardsTab extends ConsumerStatefulWidget {
  const _RateCardsTab({required this.canEdit});

  final bool canEdit;

  @override
  ConsumerState<_RateCardsTab> createState() => _RateCardsTabState();
}

class _RateCardsTabState extends ConsumerState<_RateCardsTab> {
  List<AdminRateCardItem>? _editedCards;
  RenterCategory _categoryFilter = RenterCategory.externalOrganisation;
  bool _hasUnsavedChanges = false;

  @override
  Widget build(BuildContext context) {
    final asyncCards = ref.watch(adminRateCardsProvider);
    final s = context.space;
    final c = context.colors;

    return StaffAsyncView<List<AdminRateCardItem>>(
      value: asyncCards,
      onRetry: () => ref.invalidate(adminRateCardsProvider),
      data: (cards) {
        final edited = _editedCards;
        if (edited == null || !_hasUnsavedChanges) {
          _editedCards = List<AdminRateCardItem>.from(cards);
        } else {
          final existingById = {for (final item in edited) item.id: item};
          final incomingIds = {for (final item in cards) item.id};
          final hasDiff =
              cards.any((item) => !existingById.containsKey(item.id)) ||
              edited.any((item) => !incomingIds.contains(item.id));
          if (hasDiff) {
            _editedCards = [
              for (final item in cards) existingById[item.id] ?? item,
            ];
          }
        }
        final visible = _editedCards!
            .where((item) => item.renterCategory == _categoryFilter)
            .toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: s.md,
              runSpacing: s.sm,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 360,
                  child: AppSegmentedControl<RenterCategory>(
                    segments: const {
                      RenterCategory.externalOrganisation: 'Organisations',
                      RenterCategory.externalIndividual: 'Individuals',
                    },
                    selected: _categoryFilter,
                    onChanged: (cat) => setState(() => _categoryFilter = cat),
                  ),
                ),
                if (widget.canEdit)
                  AppPrimaryButton(
                    label: 'Save rate cards',
                    leadingIcon: AppIcons.check,
                    onPressed: () async {
                      final res = await ref
                          .read(adminRepositoryProvider)
                          .saveRateCards(_editedCards!);
                      if (!context.mounted) return;
                      res.fold(
                        ok: (saved) {
                          setState(() {
                            _editedCards = List<AdminRateCardItem>.from(saved);
                            _hasUnsavedChanges = false;
                          });
                          ref
                            ..invalidate(adminRateCardsProvider)
                            ..invalidate(adminVenuesProvider);
                          AppToast.show(
                            context,
                            message:
                                'Rate cards saved for both Organisations & Individuals (+ GST).',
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
            ),
            SizedBox(height: s.xs),
            Text(
              'Changing a Half-day or Full-day rate automatically mirrors to both Organisations and Individuals. All amounts are exclusive of GST (+ GST).',
              style: context.text.caption.withColor(c.inkMuted),
            ),
            SizedBox(height: s.md),
            for (final card in visible)
              Padding(
                padding: EdgeInsets.only(bottom: s.md),
                child: LinenCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(card.venueName, style: context.text.h3),
                      SizedBox(height: s.sm),
                      ResponsiveGrid(
                        expandedColumns: 2,
                        children: [
                          AppCurrencyField(
                            key: ValueKey('${card.id}-half'),
                            label: 'Half-day (up to 6h)',
                            suffixText: '+ GST',
                            initialPaise: card.halfDayPaise,
                            enabled: widget.canEdit,
                            onChangedPaise: (p) => _updateVenueDayRates(
                              card.venueId,
                              halfDayPaise: p,
                            ),
                          ),
                          AppCurrencyField(
                            key: ValueKey('${card.id}-full'),
                            label: 'Full-day',
                            suffixText: '+ GST',
                            initialPaise: card.fullDayPaise,
                            enabled: widget.canEdit,
                            onChangedPaise: (p) => _updateVenueDayRates(
                              card.venueId,
                              fullDayPaise: p,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  void _updateVenueDayRates(
    String venueId, {
    int? halfDayPaise,
    int? fullDayPaise,
  }) {
    final list = _editedCards;
    if (list == null) return;
    _hasUnsavedChanges = true;
    // Keep Organisations and Individuals strictly synced for the same venue.
    setState(() {
      _editedCards = [
        for (final item in list)
          if (item.venueId == venueId &&
              (item.renterCategory == RenterCategory.externalOrganisation ||
                  item.renterCategory == RenterCategory.externalIndividual))
            item.copyWith(
              halfDayPaise: halfDayPaise ?? item.halfDayPaise,
              fullDayPaise: fullDayPaise ?? item.fullDayPaise,
            )
          else
            item,
      ];
    });
  }
}

class _PricingRulesTab extends ConsumerWidget {
  const _PricingRulesTab({required this.canEdit});

  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncRules = ref.watch(adminPricingRulesProvider);
    final s = context.space;

    return StaffAsyncView<List<AdminPricingRuleItem>>(
      value: asyncRules,
      onRetry: () => ref.invalidate(adminPricingRulesProvider),
      data: (rules) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (canEdit)
            Align(
              alignment: Alignment.centerRight,
              child: AppPrimaryButton(
                label: 'Add pricing rule',
                leadingIcon: AppIcons.plus,
                onPressed: () => _showRuleEditor(context, ref),
              ),
            ),
          SizedBox(height: s.md),
          for (final rule in rules)
            Padding(
              padding: EdgeInsets.only(bottom: s.md),
              child: InkWell(
                onTap: () => AppDialog.show<void>(
                  context,
                  icon: AppIcons.discount,
                  title: rule.name,
                  body: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StatusPill(
                        label: '${rule.scope} · ${rule.type}',
                        tone: rule.isActive
                            ? StatusTone.success
                            : StatusTone.neutral,
                      ),
                      SizedBox(height: s.sm),
                      Text(rule.plainSummary, style: context.text.body),
                      SizedBox(height: s.xs),
                      Text(
                        'Priority ${rule.priority} · Adjustment ${rule.type == 'discount' ? '-' : '+'}${rule.percentage}%',
                        style: context.text.caption.tabular,
                      ),
                    ],
                  ),
                  actions: [
                    AppPrimaryButton(
                      label: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                borderRadius: context.radii.mdBorder,
                child: SummaryCard(
                  overline:
                      '${rule.scope.toUpperCase()} · ${rule.type.toUpperCase()}',
                  title: rule.name,
                  trailing: Switch(
                    value: rule.isActive,
                    onChanged: !canEdit
                        ? null
                        : (active) async {
                            await ref
                                .read(adminRepositoryProvider)
                                .savePricingRule(
                                  rule.copyWith(isActive: active),
                                );
                            ref.invalidate(adminPricingRulesProvider);
                          },
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(rule.plainSummary, style: context.text.bodyLarge),
                      SizedBox(height: s.xs),
                      Text(
                        'Priority ${rule.priority} · ${rule.type == 'discount' ? '-' : '+'}${rule.percentage}%',
                        style: context.text.caption.tabular,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showRuleEditor(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController(text: 'Early-bird discount');
    final pctCtrl = TextEditingController(text: '10');
    var type = 'discount';

    final created = await AppDialog.show<AdminPricingRuleItem>(
      context,
      title: 'Create pricing rule',
      icon: AppIcons.discount,
      body: StatefulBuilder(
        builder: (ctx, setState) {
          final s = ctx.space;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppTextField(controller: nameCtrl, label: 'Rule name'),
              SizedBox(height: s.sm),
              AppDropdown<String>(
                label: 'Rule kind',
                items: const ['surcharge', 'discount'],
                value: type,
                itemLabel: (v) =>
                    v == 'discount' ? 'Discount (%)' : 'Surcharge (%)',
                onChanged: (v) {
                  if (v != null) setState(() => type = v);
                },
              ),
              SizedBox(height: s.sm),
              AppTextField(
                controller: pctCtrl,
                label: 'Percentage',
                keyboardType: TextInputType.number,
              ),
            ],
          );
        },
      ),
      actions: [
        AppSecondaryButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppPrimaryButton(
          label: 'Save rule',
          onPressed: () {
            final pct = int.tryParse(pctCtrl.text) ?? 10;
            final summary = type == 'discount'
                ? '${nameCtrl.text.trim()}: $pct% off venue rental'
                : '${nameCtrl.text.trim()}: +$pct% on venue rental';
            Navigator.of(context).pop(
              AdminPricingRuleItem(
                id: 'new-${DateTime.now().microsecondsSinceEpoch}',
                name: nameCtrl.text.trim(),
                scope: 'global',
                type: type,
                percentage: pct,
                plainSummary: summary,
                isActive: true,
                priority: 30,
              ),
            );
          },
        ),
      ],
    );

    if (created != null) {
      await ref.read(adminRepositoryProvider).savePricingRule(created);
      ref.invalidate(adminPricingRulesProvider);
    }
  }
}

class _PriceSimulatorTab extends ConsumerStatefulWidget {
  const _PriceSimulatorTab();

  @override
  ConsumerState<_PriceSimulatorTab> createState() => _PriceSimulatorTabState();
}

class _PriceSimulatorTabState extends ConsumerState<_PriceSimulatorTab> {
  String _venueId = 'ven-main-auditorium';
  RenterCategory _category = RenterCategory.externalOrganisation;
  bool _isSaturday = true;
  int _hours = 6;
  int _extraChairs = 25;
  SimulatedPriceQuote? _quote;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _recalculate();
  }

  Future<void> _recalculate() async {
    setState(() => _loading = true);
    // Saturday 14 Feb 2026 09:00 IST -> 03:30 UTC; or Wednesday 18 Feb 2026
    final startUtc = _isSaturday
        ? DateTime.utc(2026, 2, 14, 3, 30)
        : DateTime.utc(2026, 2, 18, 3, 30);
    final endUtc = startUtc.add(Duration(hours: _hours));
    final res = await ref.read(adminRepositoryProvider).simulateQuote(
      venueId: _venueId,
      renterCategory: _category,
      startsAtUtc: startUtc,
      endsAtUtc: endUtc,
      addonQuantities: {'addon-chairs': _extraChairs},
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _quote = res.getOrNull;
    });
  }

  @override
  Widget build(BuildContext context) {
    final venues = ref.watch(adminVenuesProvider).valueOrNull ?? const [];
    final s = context.space;

    return ResponsiveGrid(
      expandedColumns: 2,
      children: [
        LinenCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Try a booking scenario', style: context.text.h2),
              SizedBox(height: s.xs),
              Text(
                'Calculates the exact server breakdown including surcharges, 18% GST, and refundable security deposit.',
                style: context.text.caption,
              ),
              SizedBox(height: s.md),
              if (venues.isNotEmpty)
                AppDropdown<String>(
                  label: 'Venue',
                  items: [for (final v in venues) v.id],
                  value: venues.any((v) => v.id == _venueId)
                      ? _venueId
                      : venues.first.id,
                  itemLabel: (id) =>
                      venues.firstWhere((v) => v.id == id).name,
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _venueId = v);
                      _recalculate();
                    }
                  },
                ),
              SizedBox(height: s.sm),
              AppDropdown<RenterCategory>(
                label: 'Renter category',
                items: RenterCategory.values,
                value: _category,
                itemLabel: (c) => switch (c) {
                  RenterCategory.externalOrganisation => 'External organisation',
                  RenterCategory.externalIndividual => 'External individual',
                  RenterCategory.internal => 'Internal campus event',
                },
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _category = v);
                    _recalculate();
                  }
                },
              ),
              SizedBox(height: s.sm),
              Row(
                children: [
                  Expanded(
                    child: AppDropdown<int>(
                      label: 'Slot tier',
                      items: const [6, 10],
                      value: _hours == 10 ? 10 : 6,
                      itemLabel: (h) =>
                          h == 6 ? 'Half-day (up to 6h) + GST' : 'Full-day + GST',
                      onChanged: (v) {
                        if (v != null) {
                          setState(() => _hours = v);
                          _recalculate();
                        }
                      },
                    ),
                  ),
                  SizedBox(width: s.sm),
                  Expanded(
                    child: AppDropdown<int>(
                      label: 'Extra chairs (₹25 each)',
                      items: const [0, 25, 50, 100],
                      value: _extraChairs,
                      itemLabel: (q) => '$q chairs',
                      onChanged: (v) {
                        if (v != null) {
                          setState(() => _extraChairs = v);
                          _recalculate();
                        }
                      },
                    ),
                  ),
                ],
              ),
              SizedBox(height: s.sm),
              ToggleWithDescription(
                title: 'Weekend event (Saturday)',
                description: 'Applies configured weekend surcharge (+15%).',
                value: _isSaturday,
                onChanged: (v) {
                  setState(() => _isSaturday = v);
                  _recalculate();
                },
              ),
              SizedBox(height: s.md),
              AppPrimaryButton(
                label: 'Recalculate quote',
                isLoading: _loading,
                leadingIcon: AppIcons.refresh,
                onPressed: _recalculate,
              ),
            ],
          ),
        ),
        SummaryCard(
          overline: 'Renter price breakdown',
          title: 'Estimated quote',
          child: _quote == null
              ? const KpiTileSkeleton()
              : PriceBreakdown(
                  items: [
                    for (final line in _quote!.lines)
                      PriceLineItemData(
                        label: line.label,
                        amountPaise: line.amountPaise,
                        subtitle: line.subtitle,
                        isDeduction: line.isDeduction,
                      ),
                  ],
                  depositPaise: _quote!.depositPaise,
                  totalPaise: _quote!.totalPayablePaise,
                  taxNote: _quote!.taxNote,
                  animateTotal: false,
                ),
        ),
      ],
    );
  }
}

class _BookingRulesAndBlackoutsTab extends ConsumerStatefulWidget {
  const _BookingRulesAndBlackoutsTab({required this.canEdit});

  final bool canEdit;

  @override
  ConsumerState<_BookingRulesAndBlackoutsTab> createState() =>
      _BookingRulesAndBlackoutsTabState();
}

class _BookingRulesAndBlackoutsTabState
    extends ConsumerState<_BookingRulesAndBlackoutsTab> {
  BookingRulesConfig? _draft;
  DateTime _selectedBlackoutDate = DateTime.now().add(const Duration(days: 7));
  final TextEditingController _blackoutTitleCtrl = TextEditingController();
  BlockReason _reason = BlockReason.holiday;

  @override
  void dispose() {
    _blackoutTitleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asyncRules = ref.watch(adminBookingRulesProvider);
    final asyncBlackouts = ref.watch(adminBlackoutsProvider);
    final s = context.space;

    return StaffAsyncView<BookingRulesConfig>(
      value: asyncRules,
      onRetry: () => ref.invalidate(adminBookingRulesProvider),
      data: (rules) {
        _draft ??= rules;
        final d = _draft!;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LinenCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Global booking window & holds', style: context.text.h3),
                  SizedBox(height: s.md),
                  ResponsiveGrid(
                    children: [
                      AppDropdown<int>(
                        label: 'Advance booking window',
                        items: const [14, 30, 60, 90, 180],
                        value: d.advanceWindowDays,
                        enabled: widget.canEdit,
                        itemLabel: (v) => '$v days ahead',
                        onChanged: (v) {
                          if (v != null) {
                            setState(
                              () => _draft = d.copyWith(advanceWindowDays: v),
                            );
                          }
                        },
                      ),
                      AppDropdown<int>(
                        label: 'Minimum lead time',
                        items: const [12, 24, 48, 72],
                        value: d.minLeadHours,
                        enabled: widget.canEdit,
                        itemLabel: (v) => '$v hours notice',
                        onChanged: (v) {
                          if (v != null) {
                            setState(() => _draft = d.copyWith(minLeadHours: v));
                          }
                        },
                      ),
                      AppDropdown<int>(
                        label: 'Maximum duration',
                        items: const [24, 48, 72, 120],
                        value: d.maxDurationHours,
                        enabled: widget.canEdit,
                        itemLabel: (v) => '$v hours',
                        onChanged: (v) {
                          if (v != null) {
                            setState(
                              () => _draft = d.copyWith(maxDurationHours: v),
                            );
                          }
                        },
                      ),
                      AppDropdown<int>(
                        label: 'Instant-book slot hold',
                        items: const [10, 15, 20, 30],
                        value: d.holdMinutes,
                        enabled: widget.canEdit,
                        itemLabel: (v) => '$v minutes',
                        onChanged: (v) {
                          if (v != null) {
                            setState(() => _draft = d.copyWith(holdMinutes: v));
                          }
                        },
                      ),
                      AppDropdown<int>(
                        label: 'Default payment deadline',
                        items: const [12, 24, 48, 72],
                        value: d.paymentDeadlineHours,
                        enabled: widget.canEdit,
                        itemLabel: (v) => '$v hours',
                        onChanged: (v) {
                          if (v != null) {
                            setState(
                              () => _draft = d.copyWith(paymentDeadlineHours: v),
                            );
                          }
                        },
                      ),
                      AppDropdown<int>(
                        label: 'Default buffer between bookings',
                        items: const [0, 15, 30, 45, 60],
                        value: d.defaultBufferMinutes,
                        enabled: widget.canEdit,
                        itemLabel: (v) => '$v minutes',
                        onChanged: (v) {
                          if (v != null) {
                            setState(
                              () => _draft = d.copyWith(defaultBufferMinutes: v),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                  SizedBox(height: s.md),
                  if (widget.canEdit)
                    AppPrimaryButton(
                      label: 'Save booking rules',
                      leadingIcon: AppIcons.check,
                      onPressed: () async {
                        final res = await ref
                            .read(adminRepositoryProvider)
                            .saveBookingRules(d);
                        if (!context.mounted) return;
                        res.fold(
                          ok: (_) {
                            ref.invalidate(adminBookingRulesProvider);
                            AppToast.show(
                              context,
                              message: 'Booking rules updated.',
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
              ),
            ),
            SizedBox(height: s.lg),
            SummaryCard(
              overline: 'Blackouts & campus holidays',
              title: 'Blocked dates',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.canEdit) ...[
                    ResponsiveGrid(
                      mediumColumns: 3,
                      children: [
                        AppDateField(
                          label: 'Blackout date',
                          value: _selectedBlackoutDate,
                          onChanged: (dt) =>
                              setState(() => _selectedBlackoutDate = dt),
                        ),
                        AppDropdown<BlockReason>(
                          label: 'Reason',
                          items: const [
                            BlockReason.holiday,
                            BlockReason.exam,
                            BlockReason.maintenance,
                            BlockReason.institute,
                          ],
                          value: _reason,
                          itemLabel: (r) => r.wireValue.toUpperCase(),
                          onChanged: (v) {
                            if (v != null) setState(() => _reason = v);
                          },
                        ),
                        AppTextField(
                          controller: _blackoutTitleCtrl,
                          label: 'Notice title',
                          hintText: 'e.g. Founders Day',
                        ),
                      ],
                    ),
                    SizedBox(height: s.sm),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: AppSecondaryButton(
                        label: 'Add blackout date',
                        leadingIcon: AppIcons.calendarX,
                        onPressed: () async {
                          final iso =
                              _selectedBlackoutDate.toIso8601String().split('T').first;
                          final title = _blackoutTitleCtrl.text.trim().isEmpty
                              ? 'Campus blackout'
                              : _blackoutTitleCtrl.text.trim();
                          await ref.read(adminRepositoryProvider).createBlackout(
                                BlackoutItem(
                                  id: 'new',
                                  dateIso: iso,
                                  reason: _reason,
                                  title: title,
                                ),
                              );
                          _blackoutTitleCtrl.clear();
                          ref.invalidate(adminBlackoutsProvider);
                        },
                      ),
                    ),
                    SizedBox(height: s.md),
                  ],
                  ...(asyncBlackouts.valueOrNull ?? const <BlackoutItem>[]).map(
                    (b) => Padding(
                      padding: EdgeInsets.only(bottom: s.xs),
                      child: InkWell(
                        onTap: () => AppDialog.show<void>(
                          context,
                          icon: AppIcons.calendarX,
                          title: b.title,
                          body: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              StatusPill(
                                label: '${b.dateIso} · ${b.reason.wireValue}',
                                tone: StatusTone.warning,
                              ),
                              SizedBox(height: s.sm),
                              Text(
                                b.venueName ?? 'Applies across all campus venues.',
                                style: context.text.body,
                              ),
                            ],
                          ),
                          actions: [
                            if (widget.canEdit)
                              AppDestructiveButton(
                                label: 'Remove blackout',
                                onPressed: () async {
                                  Navigator.of(context).pop();
                                  await ref
                                      .read(adminRepositoryProvider)
                                      .deleteBlackout(b.id);
                                  ref.invalidate(adminBlackoutsProvider);
                                },
                              ),
                            AppPrimaryButton(
                              label: 'Close',
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                        borderRadius: context.radii.smBorder,
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: s.sm,
                            vertical: s.xs,
                          ),
                          decoration: BoxDecoration(
                            color: context.colors.surface,
                            borderRadius: context.radii.smBorder,
                            border: Border.all(color: context.colors.line),
                          ),
                          child: Row(
                            children: [
                              StatusPill(
                                label: b.dateIso,
                                tone: StatusTone.neutral,
                              ),
                              SizedBox(width: s.sm),
                              Expanded(
                                child: Text(
                                  '${b.title} (${b.reason.wireValue})',
                                  style: context.text.body,
                                ),
                              ),
                              if (widget.canEdit)
                                AppIconButton(
                                  icon: AppIcons.trash,
                                  tooltip: 'Remove blackout',
                                  color: context.colors.dangerInk,
                                  onPressed: () async {
                                    await ref
                                        .read(adminRepositoryProvider)
                                        .deleteBlackout(b.id);
                                    ref.invalidate(adminBlackoutsProvider);
                                  },
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
