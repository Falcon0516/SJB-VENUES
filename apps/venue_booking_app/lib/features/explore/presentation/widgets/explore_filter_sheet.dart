import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:venue_booking_app/features/explore/domain/explore_models.dart';

/// Opens Explore filters as a draggable bottom sheet on compact viewports or
/// as a right-hand drawer on expanded viewports.
Future<ExploreFilterState?> showExploreFilters({
  required BuildContext context,
  required ExploreFilterState initial,
}) {
  if (context.isExpanded) {
    return showGeneralDialog<ExploreFilterState>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close filters',
      barrierColor: context.colors.navy950.withValues(alpha: 0.45),
      transitionDuration: context.motion.base,
      pageBuilder: (ctx, _, __) => Align(
        alignment: AlignmentDirectional.centerEnd,
        child: _ExpandedFilterDrawer(initial: initial),
      ),
      transitionBuilder: (ctx, anim, _, child) {
        final offsetAnim = Tween<Offset>(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(
          CurvedAnimation(parent: anim, curve: ctx.motion.curveStandard),
        );
        return SlideTransition(position: offsetAnim, child: child);
      },
    );
  }

  return showModalBottomSheet<ExploreFilterState>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.colors.navy950.withValues(alpha: 0.48),
    builder: (ctx) => _CompactDraggableFilterSheet(initial: initial),
  );
}

class _CompactDraggableFilterSheet extends StatefulWidget {
  const _CompactDraggableFilterSheet({required this.initial});

  final ExploreFilterState initial;

  @override
  State<_CompactDraggableFilterSheet> createState() =>
      _CompactDraggableFilterSheetState();
}

class _CompactDraggableFilterSheetState
    extends State<_CompactDraggableFilterSheet> {
  late ExploreFilterState _draft;

  @override
  void initState() {
    super.initState();
    _draft = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: c.surfaceRaised,
            borderRadius: BorderRadius.vertical(top: Radius.circular(r.lg)),
            border: Border(top: BorderSide(color: c.line)),
          ),
          child: Column(
            children: [
              SizedBox(height: s.sm),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: c.line,
                  borderRadius: r.fullBorder,
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(s.lg, s.md, s.sm, s.sm),
                child: Row(
                  children: [
                    Expanded(child: Text('Filter venues', style: t.h2)),
                    AppTextButton(
                      label: 'Reset',
                      onPressed: () => setState(
                        () => _draft = ExploreFilterState(
                          query: _draft.query,
                          category: _draft.category,
                        ),
                      ),
                    ),
                    AppIconButton(
                      icon: AppIcons.close,
                      tooltip: 'Close filters',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Divider(color: c.line, height: 1),
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollController,
                  padding: EdgeInsets.all(s.lg),
                  child: _FilterControlsBody(
                    draft: _draft,
                    onChanged: (next) => setState(() => _draft = next),
                  ),
                ),
              ),
              StickyActionBar(
                child: Row(
                  children: [
                    Expanded(
                      child: AppSecondaryButton(
                        label: 'Clear all',
                        expanded: true,
                        onPressed: () => Navigator.of(context).pop(
                          ExploreFilterState(query: _draft.query),
                        ),
                      ),
                    ),
                    SizedBox(width: s.md),
                    Expanded(
                      flex: 2,
                      child: AppPrimaryButton(
                        label: 'Show venues',
                        expanded: true,
                        onPressed: () => Navigator.of(context).pop(_draft),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ExpandedFilterDrawer extends StatefulWidget {
  const _ExpandedFilterDrawer({required this.initial});

  final ExploreFilterState initial;

  @override
  State<_ExpandedFilterDrawer> createState() => _ExpandedFilterDrawerState();
}

class _ExpandedFilterDrawerState extends State<_ExpandedFilterDrawer> {
  late ExploreFilterState _draft;

  @override
  void initState() {
    super.initState();
    _draft = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    return Material(
      color: Colors.transparent,
      child: AppSideDrawer(
        title: 'Filter venues',
        width: 420,
        footer: Row(
          children: [
            Expanded(
              child: AppSecondaryButton(
                label: 'Reset',
                expanded: true,
                onPressed: () => Navigator.of(context).pop(
                  ExploreFilterState(query: _draft.query),
                ),
              ),
            ),
            SizedBox(width: s.md),
            Expanded(
              flex: 2,
              child: AppPrimaryButton(
                label: 'Apply filters',
                expanded: true,
                onPressed: () => Navigator.of(context).pop(_draft),
              ),
            ),
          ],
        ),
        child: _FilterControlsBody(
          draft: _draft,
          onChanged: (next) => setState(() => _draft = next),
        ),
      ),
    );
  }
}

class _FilterControlsBody extends StatelessWidget {
  const _FilterControlsBody({
    required this.draft,
    required this.onChanged,
  });

  final ExploreFilterState draft;
  final ValueChanged<ExploreFilterState> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    final minPrice =
        (draft.minHourlyPaise ?? ExploreFilterState.minSliderHourlyPaise)
            .clamp(
              ExploreFilterState.minSliderHourlyPaise,
              ExploreFilterState.maxSliderHourlyPaise,
            )
            .toDouble();
    final maxPrice =
        (draft.maxHourlyPaise ?? ExploreFilterState.maxSliderHourlyPaise)
            .clamp(
              ExploreFilterState.minSliderHourlyPaise,
              ExploreFilterState.maxSliderHourlyPaise,
            )
            .toDouble();
    final safeStartPrice = minPrice <= maxPrice ? minPrice : maxPrice;
    final safeEndPrice = maxPrice >= safeStartPrice ? maxPrice : safeStartPrice;

    final capacityVal = (draft.minCapacity ?? 0).clamp(0, 1000).toDouble();

    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        activeTrackColor: c.saffron600,
        inactiveTrackColor: c.line,
        thumbColor: c.saffron400,
        overlayColor: c.saffron400.withValues(alpha: 0.16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Date picker
          AppDateField(
            label: 'Preferred date',
            hintText: 'Any available date',
            value: draft.selectedDate,
            firstDate: DateTime.now(),
            lastDate: DateTime.now().add(const Duration(days: 30)),
            onChanged: (date) => onChanged(draft.copyWith(selectedDate: date)),
          ),
          if (draft.selectedDate != null)
            Align(
              alignment: Alignment.centerRight,
              child: AppTextButton(
                label: 'Clear date',
                onPressed: () => onChanged(draft.copyWith(clearDate: true)),
              ),
            ),
          SizedBox(height: s.lg),

          // Capacity slider
          Row(
            children: [
              Expanded(
                child: Text('Minimum capacity', style: t.caption.semibold),
              ),
              Container(
                padding:
                    EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xxs),
                decoration: BoxDecoration(
                  color: c.navy900,
                  borderRadius: context.radii.fullBorder,
                ),
                child: Text(
                  draft.minCapacity == null || draft.minCapacity == 0
                      ? 'Any size'
                      : '${draft.minCapacity}+ guests',
                  style: t.caption.semibold.tabular.withColor(c.brass500),
                ),
              ),
            ],
          ),
          Slider(
            value: capacityVal,
            max: 1000,
            divisions: 20,
            label: capacityVal == 0 ? 'Any' : '${capacityVal.round()} guests',
            onChanged: (v) {
              final rounded = (v / 50).round() * 50;
              onChanged(
                rounded <= 0
                    ? draft.copyWith(clearCapacity: true)
                    : draft.copyWith(minCapacity: rounded),
              );
            },
          ),
          SizedBox(height: s.md),

          // Hourly / Daily pricing mode
          Text('Rate preference', style: t.caption.semibold),
          SizedBox(height: s.xs),
          AppSegmentedControl<ExplorePricingFilter>(
            segments: {
              for (final mode in ExplorePricingFilter.values) mode: mode.label,
            },
            selected: draft.pricingMode,
            onChanged: (m) => onChanged(draft.copyWith(pricingMode: m)),
          ),
          SizedBox(height: s.lg),

          // Instant booking toggle
          ToggleWithDescription(
            title: 'Instant booking only',
            description:
                'Show halls you can reserve and pay for immediately without office review.',
            value: draft.instantOnly,
            onChanged: (v) => onChanged(draft.copyWith(instantOnly: v)),
          ),
          SizedBox(height: s.lg),

          // Hourly rate range
          Row(
            children: [
              Expanded(
                child: Text('Half-day rate range (+ GST)', style: t.caption.semibold),
              ),
              Text(
                '${formatInrFromPaise(safeStartPrice.round())} – ${formatInrFromPaise(safeEndPrice.round())}',
                style: t.caption.semibold.tabular.withColor(c.ink),
              ),
            ],
          ),
          RangeSlider(
            values: RangeValues(safeStartPrice, safeEndPrice),
            min: ExploreFilterState.minSliderHourlyPaise.toDouble(),
            max: ExploreFilterState.maxSliderHourlyPaise.toDouble(),
            divisions: 15,
            onChanged: (values) {
              final low = values.start.round();
              final high = values.end.round();
              if (low <= ExploreFilterState.minSliderHourlyPaise &&
                  high >= ExploreFilterState.maxSliderHourlyPaise) {
                onChanged(draft.copyWith(clearPriceRange: true));
              } else {
                onChanged(
                  draft.copyWith(minHourlyPaise: low, maxHourlyPaise: high),
                );
              }
            },
          ),
          SizedBox(height: s.lg),

          // Facilities chips
          Text('Facilities', style: t.caption.semibold),
          SizedBox(height: s.xs),
          Wrap(
            spacing: s.xs,
            runSpacing: s.xs,
            children: [
              for (final fac in kExploreFacilityFilters)
                AppFilterChip(
                  label: fac.label,
                  leadingIcon: fac.icon,
                  selected: draft.facilityKeys.contains(fac.key),
                  onSelected: (selected) {
                    final next = List<String>.from(draft.facilityKeys);
                    if (selected) {
                      if (!next.contains(fac.key)) next.add(fac.key);
                    } else {
                      next.remove(fac.key);
                    }
                    onChanged(draft.copyWith(facilityKeys: next));
                  },
                ),
            ],
          ),
          SizedBox(height: s.lg),

          // Sort order
          Text('Sort by', style: t.caption.semibold),
          SizedBox(height: s.xs),
          Wrap(
            spacing: s.xs,
            runSpacing: s.xs,
            children: [
              for (final opt in ExploreSortOption.values)
                AppChoiceChip(
                  label: opt.label,
                  selected: draft.sort == opt,
                  onSelected: () => onChanged(draft.copyWith(sort: opt)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
