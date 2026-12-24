import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/core/cms_text_utils.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/addon_detail_sheet.dart';
import 'package:venue_booking_app/features/explore/presentation/explore_providers.dart';
import 'package:venue_booking_app/features/splash/splash.dart';
import 'package:venue_booking_app/features/venues/data/venue_detail_repository.dart';
import 'package:venue_booking_app/features/venues/domain/icon_mapper.dart';
import 'package:venue_booking_app/features/venues/domain/venue_detail_models.dart';
import 'package:venue_booking_app/features/venues/domain/venue_media_resolver.dart';
import 'package:venue_booking_app/features/venues/presentation/venue_detail_providers.dart';
import 'package:venue_booking_app/features/venues/presentation/widgets/venue_360_viewer.dart';
import 'package:venue_booking_app/l10n/app_localizations.dart';

class VenueDetailPage extends ConsumerStatefulWidget {
  const VenueDetailPage({
    required this.slug,
    this.initialDateParam,
    this.initialAddonsParam,
    super.key,
  });

  final String slug;
  final String? initialDateParam;
  final String? initialAddonsParam;

  @override
  ConsumerState<VenueDetailPage> createState() => _VenueDetailPageState();
}

class _VenueDetailPageState extends ConsumerState<VenueDetailPage> {
  final ScrollController _scrollController = ScrollController();
  final PageController _compactHeroController = PageController();

  int _selectedTab = 0;
  int _compactHeroIndex = 0;
  double _archOpenness = 0;
  bool _showCollapsedAppBarTitle = false;
  bool _appliedInitialParams = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onCompactScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_appliedInitialParams) {
      _appliedInitialParams = true;
      if (widget.initialDateParam != null ||
          widget.initialAddonsParam != null) {
        Future<void>.microtask(() {
          if (!mounted) return;
          ref
              .read(venueSelectionProvider(widget.slug).notifier)
              .applyInitialParams(
                dateParam: widget.initialDateParam,
                addonsParam: widget.initialAddonsParam,
              );
        });
      }
    }
  }

  void _onCompactScroll() {
    if (!_scrollController.hasClients) return;
    final offset = _scrollController.offset;
    final nextOpen = (offset / 180.0).clamp(0.0, 1.0);
    final nextShowTitle = offset > 210;
    if ((nextOpen - _archOpenness).abs() > 0.015 ||
        nextShowTitle != _showCollapsedAppBarTitle) {
      setState(() {
        _archOpenness = nextOpen;
        _showCollapsedAppBarTitle = nextShowTitle;
      });
    }
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onCompactScroll)
      ..dispose();
    _compactHeroController.dispose();
    super.dispose();
  }

  Future<void> _onRefresh() async {
    ref
      ..invalidate(venueDetailProvider(widget.slug))
      ..invalidate(venueReviewsProvider(widget.slug));
    final current = ref.read(venueDetailProvider(widget.slug)).valueOrNull;
    if (current != null) {
      ref.invalidate(venueAvailabilityProvider(current.detail.summary.id));
    }
    try {
      await ref.read(venueDetailProvider(widget.slug).future);
    } catch (_) {
      // Errors are surfaced cleanly by provider state.
    }
  }

  Future<void> _shareVenue(VenueDetailDto detail) async {
    final url = 'https://venues.sjbit.edu.in/venues/${detail.summary.slug}';
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    AppToast.show(
      context,
      message: 'Venue link copied to clipboard.',
    );
  }

  void _openBookingFlow(VenueDetailDto detail, VenueSelectionState selection) {
    final d = selection.selectedDate;
    final dateStr =
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final addonsParam = selection.addonQuantities.entries
        .where((e) => e.value > 0)
        .map((e) => '${e.key}:${e.value}')
        .join(',');
    final uri = Uri(
      path: '/venues/${detail.summary.slug}/book',
      queryParameters: <String, String>{
        'date': dateStr,
        'start': selection.startHour.toString(),
        'end': selection.endHour.toString(),
        if (addonsParam.isNotEmpty) 'addons': addonsParam,
      },
    );
    context.push(uri.toString());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final detailAsync = ref.watch(venueDetailProvider(widget.slug));

    return detailAsync.when(
      loading: () => Scaffold(
        backgroundColor: c.ivory50,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(s.lg),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppSkeletonBox(height: 240),
                SizedBox(height: 24),
                AppSkeletonLine(widthFraction: 0.55, height: 28),
                SizedBox(height: 12),
                AppSkeletonLine(widthFraction: 0.4, height: 16),
                SizedBox(height: 24),
                VenueCardSkeleton(),
              ],
            ),
          ),
        ),
      ),
      error: (err, _) => Scaffold(
        backgroundColor: c.ivory50,
        body: SafeArea(
          child: Center(
            child: ErrorStateView(
              failure: err is AppFailure ? err : null,
              onRetry: () => ref.invalidate(venueDetailProvider(widget.slug)),
              retryLabel: 'Retry',
            ),
          ),
        ),
      ),
      data: (bundle) {
        final detail = bundle.detail;
        final isExpanded = context.isExpanded;
        if (isExpanded) {
          return _buildExpanded(context, bundle);
        }
        return _buildCompact(context, bundle, detail);
      },
    );
  }

  List<HeroGalleryItem> _buildShowcaseItems(
    BuildContext context, {
    required List<VenueMediaDto> mediaList,
    required double logicalWidth,
    Venue360Spec? spec360,
  }) {
    final c = context.colors;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final items = <HeroGalleryItem>[];

    if (mediaList.isNotEmpty) {
      final first = mediaList.first;
      items.add(
        HeroGalleryItem(
          id: first.id,
          caption: first.caption,
          child: SjbNetworkImage.fromMedia(
            first,
            logicalWidth: logicalWidth,
            devicePixelRatio: dpr,
          ),
          thumbnail: SjbNetworkImage.fromMedia(
            first,
            logicalWidth: 160,
            devicePixelRatio: dpr,
          ),
        ),
      );
    }

    if (spec360 != null) {
      items.add(
        HeroGalleryItem(
          id: spec360.id,
          caption: 'Drag horizontally to explore in 360°',
          interactiveSwipeLock: true,
          disableContainerTap: true,
          child: Venue360Viewer(
            spec: spec360,
            onOpenFullscreen: () => Venue360Viewer.openFullscreen(
              context,
              spec: spec360,
            ),
          ),
          thumbnail: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                spec360.assetForFrame(1),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => ColoredBox(color: c.navy950),
              ),
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: c.navy900.withValues(alpha: 0.85),
                    borderRadius: context.radii.smBorder,
                  ),
                  child: Text(
                    '360°',
                    style: context.text.caption.withColor(c.onNavy),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    for (final m in mediaList.skip(mediaList.isNotEmpty ? 1 : 0)) {
      items.add(
        HeroGalleryItem(
          id: m.id,
          caption: m.caption,
          child: SjbNetworkImage.fromMedia(
            m,
            logicalWidth: logicalWidth,
            devicePixelRatio: dpr,
          ),
          thumbnail: SjbNetworkImage.fromMedia(
            m,
            logicalWidth: 160,
            devicePixelRatio: dpr,
          ),
        ),
      );
    }

    return items;
  }

  void _openShowcasePhotoLightbox(
    BuildContext context, {
    required VenueDetailDto detail,
    required List<VenueMediaDto> mediaList,
    required int showcaseIndex,
    required Venue360Spec? spec360,
  }) {
    if (mediaList.isEmpty) return;
    final mappedIndex = spec360 != null && showcaseIndex >= 2
        ? showcaseIndex - 1
        : showcaseIndex;
    FullScreenGalleryViewer.open(
      context,
      items: mediaList,
      initialIndex: mappedIndex.clamp(0, mediaList.length - 1),
      onShare: (_) => _shareVenue(detail),
    );
  }

  Widget _buildExpanded(BuildContext context, VenueDetailBundle bundle) {
    final c = context.colors;
    final s = context.space;
    final detail = bundle.detail;
    final selection = ref.watch(venueSelectionProvider(widget.slug));
    final availAsync = ref.watch(venueAvailabilityProvider(detail.summary.id));
    final quoteAsync = ref.watch(
      venueLiveQuoteProvider((slug: widget.slug, venueId: detail.summary.id)),
    );
    final favourites = ref.watch(exploreFavouritesProvider);
    final isSaved = favourites.contains(detail.summary.id);
    final l10n = AppLocalizations.of(context);

    final env = ref.watch(appEnvProvider);
    final mediaList = VenueMediaResolver.buildVenueGallery(
      slug: detail.summary.slug,
      name: detail.summary.name,
      category: detail.summary.category,
      coverMedia: detail.summary.coverMedia,
      media: detail.media,
      useFakeApi: env.useFakeApi,
    );

    final reduce = context.motionPrefs.reduceMotion;

    return ColoredBox(
      color: c.ivory50,
      child: Stack(
        children: [
          AppPullToRefreshIndicator(
            onRefresh: _onRefresh,
            child: SingleChildScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(s.lg, s.lg, s.lg, s.huge),
              child: Center(
                child: ConstrainedBox(
                  constraints:
                      BoxConstraints(maxWidth: s.renterContentMaxWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (bundle.fromOfflineCache) ...[
                        OfflineBanner(
                          message: l10n.offlineNotice,
                          onRetry: () =>
                              ref.invalidate(venueDetailProvider(widget.slug)),
                        ),
                        SizedBox(height: s.md),
                      ],
                      Row(
                        children: [
                          AppSecondaryButton(
                            label: 'All venues',
                            leadingIcon: AppIcons.back,
                            onPressed: () => context.canPop()
                                ? context.pop()
                                : context.go('/explore'),
                          ),
                          const Spacer(),
                          AppIconButton(
                            icon: AppIcons.bookmark,
                            tooltip:
                                isSaved ? 'Remove saved venue' : 'Save venue',
                            color: isSaved ? c.saffron400 : c.ink,
                            borderColor: isSaved ? c.saffron400 : c.line,
                            onPressed: () => ref
                                .read(exploreFavouritesProvider.notifier)
                                .toggle(detail.summary.id),
                          ),
                          SizedBox(width: s.xs),
                          AppIconButton(
                            icon: AppIcons.share,
                            tooltip: 'Share venue',
                            borderColor: c.line,
                            onPressed: () => _shareVenue(detail),
                          ),
                        ],
                      ),
                      SizedBox(height: s.lg),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 62% Left Column: Gallery, Metadata, Amenity circles, Tabs & Section
                          Expanded(
                            flex: 62,
                            child: Builder(
                              builder: (context) {
                                final spec360 = resolveVenue360Spec(
                                  slug: detail.summary.slug,
                                  name: detail.summary.name,
                                  category: detail.summary.category,
                                );
                                final showcaseItems = _buildShowcaseItems(
                                  context,
                                  mediaList: mediaList,
                                  logicalWidth: 820,
                                  spec360: spec360,
                                );
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ParallaxHero(
                                      controller: _scrollController,
                                      factor: 0.14,
                                      enableScale: false,
                                      child: HeroGallery(
                                        aspectRatio: 16 / 9,
                                        onTapItem: (index) =>
                                            _openShowcasePhotoLightbox(
                                          context,
                                          detail: detail,
                                          mediaList: mediaList,
                                          showcaseIndex: index,
                                          spec360: spec360,
                                        ),
                                        items: showcaseItems,
                                      ),
                                    ),
                                    SizedBox(height: s.lg),
                                    _VenueHeadingBlock(
                                      detail: detail,
                                      onSeeAllFacilities: () =>
                                          setState(() => _selectedTab = 1),
                                    ),
                                    SizedBox(height: s.lg),
                                    _SaffronSlidingTabs(
                                      tabs: const [
                                        'Overview',
                                        'Facilities',
                                        'Add-ons',
                                        'Rules',
                                        'Reviews',
                                      ],
                                      selectedIndex: _selectedTab,
                                      onSelected: (i) =>
                                          setState(() => _selectedTab = i),
                                    ),
                                    SizedBox(height: s.lg),
                                    AnimatedSwitcher(
                                      duration: reduce
                                          ? Duration.zero
                                          : const Duration(milliseconds: 160),
                                      child: KeyedSubtree(
                                        key: ValueKey(_selectedTab),
                                        child: _VenueTabBody(
                                          tabIndex: _selectedTab,
                                          bundle: bundle,
                                          selection: selection,
                                          availability:
                                              availAsync.valueOrNull ??
                                                  const [],
                                          onDateChanged: (d) => ref
                                              .read(
                                                venueSelectionProvider(
                                                  widget.slug,
                                                ).notifier,
                                              )
                                              .setDate(d),
                                          onRangeChanged: (start, end) => ref
                                              .read(
                                                venueSelectionProvider(
                                                  widget.slug,
                                                ).notifier,
                                              )
                                              .setTimeRange(start, end),
                                          onAddonChanged: (id, qty) => ref
                                              .read(
                                                venueSelectionProvider(
                                                  widget.slug,
                                                ).notifier,
                                              )
                                              .setAddonQuantity(id, qty),
                                          showCompactCalendarInOverview: false,
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                          SizedBox(width: s.xl),

                          // 38% Right Column: Sticky Booking Card
                          Expanded(
                            flex: 38,
                            child: _ExpandedBookingCard(
                              detail: detail,
                              selection: selection,
                              availability: availAsync.valueOrNull ?? const [],
                              quoteAsync: quoteAsync,
                              onDateSelected: (d) => ref
                                  .read(
                                    venueSelectionProvider(widget.slug)
                                        .notifier,
                                  )
                                  .setDate(d),
                              onRangeChanged: (start, end) => ref
                                  .read(
                                    venueSelectionProvider(widget.slug)
                                        .notifier,
                                  )
                                  .setTimeRange(start, end),
                              onJumpToAddons: () =>
                                  setState(() => _selectedTab = 2),
                              onBookPressed: () =>
                                  _openBookingFlow(detail, selection),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: ScrollProgressBar(controller: _scrollController),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompact(
    BuildContext context,
    VenueDetailBundle bundle,
    VenueDetailDto detail,
  ) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;
    final l10n = AppLocalizations.of(context);
    final reduce = context.motionPrefs.reduceMotion;

    final selection = ref.watch(venueSelectionProvider(widget.slug));
    final availAsync = ref.watch(venueAvailabilityProvider(detail.summary.id));
    final quoteAsync = ref.watch(
      venueLiveQuoteProvider((slug: widget.slug, venueId: detail.summary.id)),
    );
    final env = ref.watch(appEnvProvider);
    final favourites = ref.watch(exploreFavouritesProvider);
    final isSaved = favourites.contains(detail.summary.id);
    final mediaList = VenueMediaResolver.buildVenueGallery(
      slug: detail.summary.slug,
      name: detail.summary.name,
      category: detail.summary.category,
      coverMedia: detail.summary.coverMedia,
      media: detail.media,
      useFakeApi: env.useFakeApi,
    );

    final effectiveOpenness = reduce ? 1.0 : _archOpenness;
    final quote = quoteAsync.valueOrNull;
    final estTotal =
        quote?.totalPayablePaise ?? detail.summary.halfDayRatePaise;
    final isInstant = detail.summary.bookingMode == BookingMode.instant;
    final ctaLabel = isInstant ? l10n.bookNow : l10n.checkAvailability;
    final slotLabel =
        '${formatDateIst(selection.selectedDate)} · ${formatTimeIst(selection.startsAtUtc, includeIstSuffix: false)}–${formatTimeIst(selection.endsAtUtc)}';

    return Scaffold(
      backgroundColor: c.ivory50,
      body: Stack(
        children: [
          AppPullToRefreshIndicator(
            onRefresh: _onRefresh,
            child: CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (bundle.fromOfflineCache)
                  SliverToBoxAdapter(
                    child: SafeArea(
                      bottom: false,
                      child: OfflineBanner(
                        message: l10n.offlineNotice,
                        onRetry: _onRefresh,
                      ),
                    ),
                  ),

                // Midnight Navy framed Arch-reveal Hero Gallery
                SliverToBoxAdapter(
                  child: Builder(
                    builder: (context) {
                      final spec360 = resolveVenue360Spec(
                        slug: detail.summary.slug,
                        name: detail.summary.name,
                        category: detail.summary.category,
                      );
                      final showcaseItems = _buildShowcaseItems(
                        context,
                        mediaList: mediaList,
                        logicalWidth: 640,
                        spec360: spec360,
                      );
                      final safeCompactIndex = showcaseItems.isEmpty
                          ? 0
                          : _compactHeroIndex.clamp(
                              0,
                              showcaseItems.length - 1,
                            );
                      final lockCompactSwipe = showcaseItems.isNotEmpty &&
                          showcaseItems[safeCompactIndex].interactiveSwipeLock;

                      return Container(
                        color: c.navy900,
                        padding: EdgeInsets.fromLTRB(
                          s.md,
                          MediaQuery.paddingOf(context).top + s.sm,
                          s.md,
                          s.lg,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ParallaxHero(
                              controller: _scrollController,
                              factor: 0.14,
                              enableScale: false,
                              child: ArchFrame(
                                openness: effectiveOpenness,
                                aspectRatio: 4 / 3,
                                showBrassBorder: effectiveOpenness < 0.85,
                                child: ColoredBox(
                                  color: c.navy950,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      PageView.builder(
                                        controller: _compactHeroController,
                                        physics: lockCompactSwipe
                                            ? const NeverScrollableScrollPhysics()
                                            : const PageScrollPhysics(),
                                        itemCount: showcaseItems.length,
                                        onPageChanged: (i) => setState(
                                          () => _compactHeroIndex = i,
                                        ),
                                        itemBuilder: (context, index) {
                                          final item = showcaseItems[index];
                                          if (item.disableContainerTap) {
                                            return item.child;
                                          }
                                          return GestureDetector(
                                            onTap: () =>
                                                _openShowcasePhotoLightbox(
                                              context,
                                              detail: detail,
                                              mediaList: mediaList,
                                              showcaseIndex: index,
                                              spec360: spec360,
                                            ),
                                            child: item.child,
                                          );
                                        },
                                      ),
                                      if (lockCompactSwipe &&
                                          showcaseItems.length > 1) ...[
                                        if (safeCompactIndex > 0)
                                          Positioned(
                                            left: s.xs,
                                            top: 0,
                                            bottom: 0,
                                            child: Center(
                                              child: _CompactHeroNavButton(
                                                icon: AppIcons.chevronLeft,
                                                tooltip: 'Previous photo',
                                                onTap: () =>
                                                    _compactHeroController
                                                        .animateToPage(
                                                  safeCompactIndex - 1,
                                                  duration: context.motion.base,
                                                  curve: context
                                                      .motion.curveStandard,
                                                ),
                                              ),
                                            ),
                                          ),
                                        if (safeCompactIndex <
                                            showcaseItems.length - 1)
                                          Positioned(
                                            right: s.xs,
                                            top: 0,
                                            bottom: 0,
                                            child: Center(
                                              child: _CompactHeroNavButton(
                                                icon: AppIcons.chevronRight,
                                                tooltip: 'Next photo',
                                                onTap: () =>
                                                    _compactHeroController
                                                        .animateToPage(
                                                  safeCompactIndex + 1,
                                                  duration: context.motion.base,
                                                  curve: context
                                                      .motion.curveStandard,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                      Positioned(
                                        right: s.md,
                                        bottom: s.xl,
                                        child: Container(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: s.sm,
                                            vertical: s.xxs,
                                          ),
                                          decoration: BoxDecoration(
                                            color: c.navy900
                                                .withValues(alpha: 0.84),
                                            borderRadius: r.fullBorder,
                                            border:
                                                Border.all(color: c.lineOnDark),
                                          ),
                                          child: Text(
                                            '${safeCompactIndex + 1} / ${showcaseItems.length}',
                                            style: t.caption.tabular
                                                .withColor(c.onNavy),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (spec360 != null &&
                                showcaseItems.length > 1) ...[
                              SizedBox(height: s.sm),
                              SizedBox(
                                height: 48,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: showcaseItems.length,
                                  separatorBuilder: (_, __) =>
                                      SizedBox(width: s.xs),
                                  itemBuilder: (context, i) {
                                    final selected = i == safeCompactIndex;
                                    final item = showcaseItems[i];
                                    return GestureDetector(
                                      onTap: () =>
                                          _compactHeroController.animateToPage(
                                        i,
                                        duration: context.motion.base,
                                        curve: context.motion.curveStandard,
                                      ),
                                      child: AnimatedContainer(
                                        duration: context.motion.fast,
                                        width: 68,
                                        decoration: BoxDecoration(
                                          borderRadius: r.smBorder,
                                          border: Border.all(
                                            color: selected
                                                ? c.saffron400
                                                : c.lineOnDark,
                                            width: selected ? 2 : 1,
                                          ),
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: item.thumbnail ?? item.child,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),

                // Overlapping rounded sheet
                SliverToBoxAdapter(
                  child: Transform.translate(
                    offset: Offset(0, -s.md),
                    child: Container(
                      decoration: BoxDecoration(
                        color: c.ivory50,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(r.lg),
                        ),
                      ),
                      padding: EdgeInsets.fromLTRB(s.lg, s.lg, s.lg, s.md),
                      child: _VenueHeadingBlock(
                        detail: detail,
                        onSeeAllFacilities: () =>
                            setState(() => _selectedTab = 1),
                      ),
                    ),
                  ),
                ),

                // Sticky Sub-navigation Tabs
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _StickyTabsDelegate(
                    backgroundColor: c.ivory50,
                    topInset: _showCollapsedAppBarTitle
                        ? (MediaQuery.paddingOf(context).top + 64.0)
                        : 0.0,
                    extent: 52.0 +
                        (MediaQuery.textScalerOf(context)
                                    .scale(1)
                                    .clamp(1.0, 2.0) -
                                1.0) *
                            24.0,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: s.lg),
                      child: _SaffronSlidingTabs(
                        tabs: const [
                          'Overview',
                          'Facilities',
                          'Add-ons',
                          'Rules',
                          'Reviews',
                        ],
                        selectedIndex: _selectedTab,
                        onSelected: (i) => setState(() => _selectedTab = i),
                      ),
                    ),
                  ),
                ),

                // Active Tab Content
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(s.lg, s.lg, s.lg, s.huge + s.xl),
                  sliver: SliverToBoxAdapter(
                    child: AnimatedSwitcher(
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 160),
                      child: KeyedSubtree(
                        key: ValueKey(_selectedTab),
                        child: _VenueTabBody(
                          tabIndex: _selectedTab,
                          bundle: bundle,
                          selection: selection,
                          availability: availAsync.valueOrNull ?? const [],
                          onDateChanged: (d) => ref
                              .read(
                                venueSelectionProvider(widget.slug).notifier,
                              )
                              .setDate(d),
                          onRangeChanged: (start, end) => ref
                              .read(
                                venueSelectionProvider(widget.slug).notifier,
                              )
                              .setTimeRange(start, end),
                          onAddonChanged: (id, qty) => ref
                              .read(
                                venueSelectionProvider(widget.slug).notifier,
                              )
                              .setAddonQuantity(id, qty),
                          showCompactCalendarInOverview: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Collapsing top app bar with floating action buttons
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: reduce ? Duration.zero : context.motion.fast,
                  color: _showCollapsedAppBarTitle
                      ? c.surface.withValues(alpha: 0.96)
                      : Colors.transparent,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: s.sm,
                        vertical: s.xs,
                      ),
                      child: Row(
                        children: [
                          AppIconButton(
                            icon: AppIcons.back,
                            tooltip: 'Back to venues',
                            color: _showCollapsedAppBarTitle ? c.ink : c.onNavy,
                            backgroundColor: _showCollapsedAppBarTitle
                                ? null
                                : c.navy900.withValues(alpha: 0.72),
                            onPressed: () => context.canPop()
                                ? context.pop()
                                : context.go('/explore'),
                          ),
                          SizedBox(width: s.xs),
                          Expanded(
                            child: AnimatedOpacity(
                              duration:
                                  reduce ? Duration.zero : context.motion.fast,
                              opacity: _showCollapsedAppBarTitle ? 1 : 0,
                              child: Text(
                                detail.summary.name,
                                style: t.h3,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          AppIconButton(
                            icon: AppIcons.bookmark,
                            tooltip:
                                isSaved ? 'Remove saved venue' : 'Save venue',
                            color: isSaved
                                ? c.navy950
                                : (_showCollapsedAppBarTitle
                                    ? c.ink
                                    : c.onNavy),
                            backgroundColor: isSaved
                                ? c.saffron400
                                : (_showCollapsedAppBarTitle
                                    ? null
                                    : c.navy900.withValues(alpha: 0.72)),
                            onPressed: () => ref
                                .read(exploreFavouritesProvider.notifier)
                                .toggle(detail.summary.id),
                          ),
                          SizedBox(width: s.xs),
                          AppIconButton(
                            icon: AppIcons.share,
                            tooltip: 'Share venue',
                            color: _showCollapsedAppBarTitle ? c.ink : c.onNavy,
                            backgroundColor: _showCollapsedAppBarTitle
                                ? null
                                : c.navy900.withValues(alpha: 0.72),
                            onPressed: () => _shareVenue(detail),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                ScrollProgressBar(controller: _scrollController),
              ],
            ),
          ),

          // Sticky crisp untruncated price bar
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: VenueStickyPriceBar(
              dateLabel: slotLabel,
              totalPaise: estTotal,
              caption: 'incl. GST & deposit',
              ctaLabel: ctaLabel,
              isLoading: quoteAsync.isLoading && quote == null,
              onCtaPressed: () => _openBookingFlow(detail, selection),
            ),
          ),
        ],
      ),
    );
  }
}

class _StickyTabsDelegate extends SliverPersistentHeaderDelegate {
  const _StickyTabsDelegate({
    required this.child,
    required this.backgroundColor,
    this.extent = 52,
    this.topInset = 0,
  });

  final Widget child;
  final Color backgroundColor;
  final double extent;
  final double topInset;

  @override
  double get minExtent => extent + topInset;

  @override
  double get maxExtent => extent + topInset;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return SizedBox.expand(
      child: ColoredBox(
        color: backgroundColor,
        child: Padding(
          padding: EdgeInsets.only(top: topInset),
          child: Align(
            alignment: Alignment.bottomLeft,
            child: child,
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_StickyTabsDelegate oldDelegate) =>
      oldDelegate.child != child ||
      oldDelegate.backgroundColor != backgroundColor ||
      oldDelegate.extent != extent ||
      oldDelegate.topInset != topInset;
}

class _VenueHeadingBlock extends StatelessWidget {
  const _VenueHeadingBlock({
    required this.detail,
    required this.onSeeAllFacilities,
  });

  final VenueDetailDto detail;
  final VoidCallback onSeeAllFacilities;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final isInstant = detail.summary.bookingMode == BookingMode.instant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(detail.summary.name, style: t.h1),
        SizedBox(height: s.xs),
        Wrap(
          spacing: s.md,
          runSpacing: s.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(AppIcons.locationPin, size: 15, color: c.inkMuted),
                SizedBox(width: s.xxs),
                Flexible(
                  child: Text(
                    detail.summary.campusLocation,
                    style: t.body.withColor(c.inkMuted),
                  ),
                ),
              ],
            ),
            AppMetaTag(
              icon: AppIcons.users,
              label: '${detail.summary.capacity} seats',
              tabular: true,
            ),
            AppRating(
              score: detail.summary.rating,
              reviewCount: detail.summary.reviewCount,
            ),
          ],
        ),
        SizedBox(height: s.xs),
        Row(
          children: [
            AppIcon(
              isInstant ? AppIcons.checkCircle : AppIcons.hourglass,
              size: 14,
              color: isInstant ? c.successInk : c.brassInk,
            ),
            SizedBox(width: s.xxs),
            Expanded(
              child: Text(
                isInstant
                    ? 'Instant booking · confirmation pass issues on payment'
                    : detail.needsPrincipalAlways
                        ? 'Office & Principal review required before confirmation'
                        : 'Office review required before confirmation',
                style: t.caption.withColor(c.inkMuted),
              ),
            ),
          ],
        ),
        if (detail.facilities.isNotEmpty) ...[
          SizedBox(height: s.md),
          const Align(
            alignment: Alignment.centerLeft,
            child: DrawRule(showOrnaments: true),
          ),
          SizedBox(height: s.md),
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final fac in detail.facilities.take(5))
                        Padding(
                          padding: EdgeInsets.only(right: s.md),
                          child: _AmenityCircle(
                            facility: fac,
                            onTap: () => _showFacilityModal(context, fac),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              AppTextButton(
                label: 'See all',
                onPressed: onSeeAllFacilities,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

void _showFacilityModal(BuildContext context, FacilityDto facility) {
  final c = context.colors;
  final s = context.space;
  final t = context.text;
  final desc = facility.description?.trim();
  AppDialog.show<void>(
    context,
    icon: resolveVenueIconKey(facility.iconKey),
    title: facility.name,
    body: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const StatusPill(
          label: 'Included with venue booking',
          tone: StatusTone.success,
        ),
        SizedBox(height: s.sm),
        Text(
          (desc != null && desc.isNotEmpty)
              ? desc
              : 'Provided on-site with standard setup and technical handover prior to your booked window.',
          style: t.body.withColor(c.inkMuted),
        ),
      ],
    ),
    actions: [
      AppPrimaryButton(
        label: 'Close',
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  );
}

class _AmenityCircle extends StatelessWidget {
  const _AmenityCircle({
    required this.facility,
    required this.onTap,
  });

  final FacilityDto facility;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    return Semantics(
      button: true,
      label: '${facility.name} details',
      child: InkWell(
        onTap: onTap,
        borderRadius: context.radii.mdBorder,
        child: SizedBox(
          width: 72,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: c.ivory100,
                  shape: BoxShape.circle,
                  border: Border.all(color: c.line),
                ),
                child: Center(
                  child: AppIcon(
                    resolveVenueIconKey(facility.iconKey),
                    size: 20,
                    color: c.isDark ? c.brass500 : c.navy900,
                  ),
                ),
              ),
              SizedBox(height: s.xxs),
              Text(
                facility.name,
                style: t.caption,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExpandedBookingCard extends StatelessWidget {
  const _ExpandedBookingCard({
    required this.detail,
    required this.selection,
    required this.availability,
    required this.quoteAsync,
    required this.onDateSelected,
    required this.onRangeChanged,
    required this.onJumpToAddons,
    required this.onBookPressed,
  });

  final VenueDetailDto detail;
  final VenueSelectionState selection;
  final List<DayAvailabilityDto> availability;
  final AsyncValue<PriceQuoteDto> quoteAsync;
  final ValueChanged<DateTime> onDateSelected;
  final void Function(double start, double end) onRangeChanged;
  final VoidCallback onJumpToAddons;
  final VoidCallback onBookPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final l10n = AppLocalizations.of(context);
    final isInstant = detail.summary.bookingMode == BookingMode.instant;

    final availMap = <DateTime, DayAvailabilityKind>{};
    final bookedForSelectedDay = <BookedSlotRange>[];
    for (final day in availability) {
      final key = DateTime(day.date.year, day.date.month, day.date.day);
      if (day.isBlackout || !day.isAvailable) {
        availMap[key] = DayAvailabilityKind.unavailable;
      } else if (day.bookedWindows.isNotEmpty) {
        availMap[key] = DayAvailabilityKind.limited;
      } else {
        availMap[key] = DayAvailabilityKind.available;
      }
      if (key.year == selection.selectedDate.year &&
          key.month == selection.selectedDate.month &&
          key.day == selection.selectedDate.day) {
        for (final w in day.bookedWindows) {
          bookedForSelectedDay.add(
            BookedSlotRange(
              startHour: w.startHour,
              endHour: w.endHour,
              isPendingHold: w.isPendingHold,
              label: w.label,
            ),
          );
        }
      }
    }

    return ClipRRect(
      borderRadius: context.radii.mdBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 3,
            decoration: const BoxDecoration(gradient: AppColors.gradKesari),
          ),
          LinenCard(
            borderRadius: BorderRadius.vertical(
              bottom: Radius.circular(context.radii.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('Estimate & availability', style: t.h2),
                    ),
                    Text(
                      detail.summary.halfDayRatePaise > 0
                          ? 'from ${formatInrFromPaise(detail.summary.halfDayRatePaise)} / half day + GST'
                          : 'from ${formatInrFromPaise(detail.summary.fullDayRatePaise)} / full day + GST',
                      style: t.caption.semibold.tabular.withColor(c.saffronInk),
                    ),
                  ],
                ),
                SizedBox(height: s.md),
                Builder(
                  builder: (context) {
                    final now = DateTime.now();
                    final leadDays = (detail.minLeadHours ?? 0) > 0
                        ? (detail.minLeadHours! / 24).ceil()
                        : 0;
                    final firstDate = DateTime(now.year, now.month, now.day)
                        .add(Duration(days: leadDays));
                    final safeSelected =
                        selection.selectedDate.isBefore(firstDate)
                            ? firstDate
                            : selection.selectedDate;
                    return MonthCalendar(
                      selectedDate: safeSelected,
                      onDateSelected: onDateSelected,
                      availabilityByDay: availMap,
                      firstDate: firstDate,
                      lastDate: DateTime(now.year, now.month, now.day)
                          .add(const Duration(days: 30)),
                    );
                  },
                ),
                SizedBox(height: s.md),
                DayTimelineSlotPicker(
                  startHour: selection.startHour,
                  endHour: selection.endHour,
                  bookedRanges: bookedForSelectedDay,
                  onRangeChanged: onRangeChanged,
                ),
                SizedBox(height: s.md),
                if (selection.totalAddonItems > 0) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${selection.totalAddonItems} add-on items selected',
                          style: t.caption.semibold,
                        ),
                      ),
                      AppTextButton(
                        label: 'Edit add-ons',
                        onPressed: onJumpToAddons,
                      ),
                    ],
                  ),
                  SizedBox(height: s.xs),
                ],
                quoteAsync.when(
                  loading: () => const AppSkeletonLine(height: 80),
                  error: (_, __) => Text(
                    'Select an available slot to view live estimate.',
                    style: t.caption.withColor(c.inkMuted),
                  ),
                  data: (quote) => PriceBreakdown(
                    items: [
                      for (final line in quote.lines)
                        PriceLineItemData(
                          label: line.label,
                          subtitle: line.subtitle,
                          amountPaise: line.amountPaise,
                        ),
                    ],
                    depositPaise: quote.depositPaise,
                    totalPaise: quote.totalPayablePaise,
                    taxNote: quote.taxSummaryNote,
                  ),
                ),
                SizedBox(height: s.lg),
                AppPrimaryButton(
                  label: isInstant ? l10n.bookNow : l10n.requestVenue,
                  trailingIcon: AppIcons.forward,
                  expanded: true,
                  onPressed: onBookPressed,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VenueTabBody extends ConsumerWidget {
  const _VenueTabBody({
    required this.tabIndex,
    required this.bundle,
    required this.selection,
    required this.availability,
    required this.onDateChanged,
    required this.onRangeChanged,
    required this.onAddonChanged,
    required this.showCompactCalendarInOverview,
  });

  final int tabIndex;
  final VenueDetailBundle bundle;
  final VenueSelectionState selection;
  final List<DayAvailabilityDto> availability;
  final ValueChanged<DateTime> onDateChanged;
  final void Function(double start, double end) onRangeChanged;
  final void Function(String addonId, int qty) onAddonChanged;
  final bool showCompactCalendarInOverview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useFakeApi = ref.watch(appEnvProvider).useFakeApi;
    return switch (tabIndex) {
      0 => _OverviewTab(
          bundle: bundle,
          selection: selection,
          availability: availability,
          onDateChanged: onDateChanged,
          onRangeChanged: onRangeChanged,
          showCompactCalendar: showCompactCalendarInOverview,
        ),
      1 => _FacilitiesTab(facilities: bundle.detail.facilities),
      2 => _AddonsTab(
          detail: bundle.detail,
          selection: selection,
          useFakeApi: useFakeApi,
          onAddonChanged: onAddonChanged,
        ),
      3 => _RulesTab(bundle: bundle),
      _ => _ReviewsTab(
          slug: bundle.detail.summary.slug,
          ratingAvg: bundle.detail.summary.rating,
          reviewCount: bundle.detail.summary.reviewCount,
        ),
    };
  }
}

class _OverviewTab extends StatelessWidget {
  const _OverviewTab({
    required this.bundle,
    required this.selection,
    required this.availability,
    required this.onDateChanged,
    required this.onRangeChanged,
    required this.showCompactCalendar,
  });

  final VenueDetailBundle bundle;
  final VenueSelectionState selection;
  final List<DayAvailabilityDto> availability;
  final ValueChanged<DateTime> onDateChanged;
  final void Function(double start, double end) onRangeChanged;
  final bool showCompactCalendar;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final detail = bundle.detail;
    final extras = bundle.extras;

    final availMap = <DateTime, DayAvailabilityKind>{};
    final bookedForSelectedDay = <BookedSlotRange>[];
    for (final day in availability) {
      final key = DateTime(day.date.year, day.date.month, day.date.day);
      if (day.isBlackout || !day.isAvailable) {
        availMap[key] = DayAvailabilityKind.unavailable;
      } else if (day.bookedWindows.isNotEmpty) {
        availMap[key] = DayAvailabilityKind.limited;
      } else {
        availMap[key] = DayAvailabilityKind.available;
      }
      if (key.year == selection.selectedDate.year &&
          key.month == selection.selectedDate.month &&
          key.day == selection.selectedDate.day) {
        for (final w in day.bookedWindows) {
          bookedForSelectedDay.add(
            BookedSlotRange(
              startHour: w.startHour,
              endHour: w.endHour,
              isPendingHold: w.isPendingHold,
              label: w.label,
            ),
          );
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpenSection(
          title: 'About this space',
          showTopRule: false,
          child: Text(
            sanitizePlainRichText(detail.description),
            style: t.bodyLarge,
          ),
        ),
        SizedBox(height: s.lg),
        OpenSection(
          title: 'Rates & schedule',
          child: Column(
            children: [
              PriceRow(
                label: 'Half-day slot (up to 6 hours)',
                amountPaise: detail.summary.halfDayRatePaise,
                badge: '+ GST',
              ),
              PriceRow(
                label: 'Full-day slot',
                amountPaise: detail.summary.fullDayRatePaise,
                badge: '+ GST',
              ),
              SizedBox(height: s.sm),
              Row(
                children: [
                  AppIcon(AppIcons.clock, size: 16, color: c.inkMuted),
                  SizedBox(width: s.xs),
                  Expanded(
                    child: Text(
                      detail.operatingHoursLabel,
                      style: t.body.withColor(c.inkMuted),
                    ),
                  ),
                ],
              ),
              if (detail.minLeadHours != null && detail.minLeadHours! >= 24) ...[
                SizedBox(height: s.xs),
                Row(
                  children: [
                    AppIcon(AppIcons.calendarCheck, size: 16, color: c.saffronInk),
                    SizedBox(width: s.xs),
                    Expanded(
                      child: Text(
                        detail.minLeadHours! % 24 == 0
                            ? 'Must be booked at least ${detail.minLeadHours! ~/ 24} days prior.'
                            : 'Must be booked at least ${detail.minLeadHours} hours prior.',
                        style: t.caption.semibold.withColor(c.saffronInk),
                      ),
                    ),
                  ],
                ),
              ],
              if (detail.weekendSurchargePercent > 0) ...[
                SizedBox(height: s.xs),
                Row(
                  children: [
                    AppIcon(AppIcons.info, size: 16, color: c.brass500),
                    SizedBox(width: s.xs),
                    Expanded(
                      child: Text(
                        'Weekends include a ${detail.weekendSurchargePercent}% surcharge.',
                        style: t.caption.withColor(c.inkMuted),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (extras.seatingLayouts.isNotEmpty) ...[
          SizedBox(height: s.lg),
          OpenSection(
            title: 'Capacity by seating layout',
            subtitle:
                'Tap any layout plate to inspect arrangement at full scale.',
            child: ResponsiveGrid(
              compactColumns: 2,
              mediumColumns: 4,
              expandedColumns: 4,
              children: [
                for (final entry in extras.seatingLayouts.entries)
                  _ClickableLayoutCard(
                    layoutName: entry.key,
                    capacity: entry.value,
                    onTap: () {
                      final assetUrl =
                          'asset://${VenueMediaResolver.resolveLayoutAsset(entry.key)}';
                      FullScreenGalleryViewer.open(
                        context,
                        items: [
                          VenueMediaDto(
                            id: 'layout-${entry.key}',
                            kind: MediaKind.photo,
                            thumbUrl: assetUrl,
                            cardUrl: assetUrl,
                            heroUrl: assetUrl,
                            fullUrl: assetUrl,
                            blurhash: '',
                            caption:
                                '${entry.key} seating — up to ${entry.value} guests',
                          ),
                        ],
                        captions: [
                          '${entry.key} arrangement · Up to ${entry.value} seated guests',
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
        if (extras.floorplanUrl != null ||
            extras.videoUrl != null ||
            extras.tour360Url != null) ...[
          SizedBox(height: s.lg),
          OpenSection(
            title: 'Media & floor plan',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (extras.floorplanUrl != null) ...[
                  _ClickableFloorplanPreview(
                    url: extras.floorplanUrl!,
                    caption:
                        extras.floorplanCaption ?? 'Architectural floor plan',
                    onTap: () => _openFloorplanLightbox(
                      context,
                      extras.floorplanUrl!,
                      extras.floorplanCaption,
                    ),
                  ),
                  SizedBox(height: s.sm),
                ],
                Wrap(
                  spacing: s.sm,
                  runSpacing: s.sm,
                  children: [
                    if (extras.floorplanUrl != null)
                      AppSecondaryButton(
                        label: 'View floor plan',
                        leadingIcon: AppIcons.layers,
                        onPressed: () => _openFloorplanLightbox(
                          context,
                          extras.floorplanUrl!,
                          extras.floorplanCaption,
                        ),
                      ),
                    if (extras.videoUrl != null)
                      AppSecondaryButton(
                        label: 'Venue walk-through',
                        leadingIcon: AppIcons.video,
                        onPressed: () => _openWalkthroughSheet(
                          context,
                          title: '${detail.summary.name} walk-through',
                          videoUrl: extras.videoUrl!,
                        ),
                      ),
                    AppSecondaryButton(
                      label: '360° campus view',
                      leadingIcon: AppIcons.compass,
                      onPressed: () => _openCampusVideoFullScreen(
                        context,
                        title: '${detail.summary.name} — 360° Campus View',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        if (showCompactCalendar) ...[
          SizedBox(height: s.lg),
          OpenSection(
            title: 'Availability & slot preview',
            subtitle: 'Select a date and adjust the 30-minute window.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MonthCalendar(
                  selectedDate: selection.selectedDate,
                  onDateSelected: onDateChanged,
                  availabilityByDay: availMap,
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 30)),
                ),
                SizedBox(height: s.md),
                DayTimelineSlotPicker(
                  startHour: selection.startHour,
                  endHour: selection.endHour,
                  bookedRanges: bookedForSelectedDay,
                  onRangeChanged: onRangeChanged,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  void _openFloorplanLightbox(
    BuildContext context,
    String url,
    String? caption,
  ) {
    FullScreenGalleryViewer.open(
      context,
      items: [
        VenueMediaDto(
          id: 'floorplan',
          kind: MediaKind.floorplan,
          thumbUrl: url,
          cardUrl: url,
          heroUrl: url,
          fullUrl: url,
          blurhash: '',
          caption: caption ?? 'Venue floor plan',
        ),
      ],
      captions: [caption ?? 'Pinch or double-tap to inspect floor plan'],
    );
  }

  void _openWalkthroughSheet(
    BuildContext context, {
    required String title,
    required String videoUrl,
  }) {
    final isAsset = videoUrl.startsWith('asset://');
    final assetPath = isAsset ? videoUrl.substring('asset://'.length) : null;
    final remoteUrl = isAsset ? null : videoUrl;

    AppBottomSheet.show<void>(
      context,
      title: title,
      subtitle: 'Architectural walkthrough preview',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: context.radii.mdBorder,
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: AtriumAssetVideoPlayer(
                key: const Key('venue-walkthrough-video-player'),
                assetPath: assetPath,
                networkUrl: remoteUrl,
                poster: const AppBundledImage(
                  assetPath: 'assets/hero/intro_hero@card.webp',
                  fallbackAsset: AppDecorAssets.archLightOnWall,
                  useCardFallback: true,
                ),
              ),
            ),
          ),
          if (!isAsset) ...[
            SizedBox(height: context.space.md),
            AppSecondaryButton(
              label: 'Copy video link',
              leadingIcon: AppIcons.externalLink,
              expanded: true,
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: videoUrl));
                if (!context.mounted) return;
                AppToast.show(context, message: 'Video link copied.');
              },
            ),
          ],
        ],
      ),
    );
  }

  void _openCampusVideoFullScreen(
    BuildContext context, {
    required String title,
  }) {
    final c = context.colors;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (ctx) => Scaffold(
          backgroundColor: c.navy950,
          appBar: AppBar(
            backgroundColor: c.navy900,
            foregroundColor: Colors.white,
            leading: IconButton(
              tooltip: 'Back',
              icon: const AppIcon(AppIcons.back, color: Colors.white),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            title: Text(
              title,
              style: context.text.h3.withColor(Colors.white),
            ),
          ),
          body: SizedBox.expand(
            child: AtriumAssetVideoPlayer(
              key: const Key('campus-360-aerial-video-player'),
              assetPath: VenueDetailRepository.campusAerial360VideoAssetPath,
              poster: ColoredBox(color: c.navy950),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClickableLayoutCard extends StatelessWidget {
  const _ClickableLayoutCard({
    required this.layoutName,
    required this.capacity,
    required this.onTap,
  });

  final String layoutName;
  final int capacity;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;

    return Semantics(
      button: true,
      label: 'Inspect $layoutName seating layout',
      child: Material(
        color: c.surface,
        borderRadius: r.mdBorder,
        child: InkWell(
          onTap: onTap,
          borderRadius: r.mdBorder,
          child: Container(
            padding: EdgeInsets.all(s.sm),
            decoration: BoxDecoration(
              borderRadius: r.mdBorder,
              border: Border.all(color: c.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: r.smBorder,
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: AppBundledImage(
                      assetPath:
                          VenueMediaResolver.resolveLayoutAsset(layoutName),
                      fallbackAsset: AppDecorAssets.hairlineGridIvory,
                      useCardFallback: true,
                    ),
                  ),
                ),
                SizedBox(height: s.xs),
                Text(layoutName, style: t.body.semibold),
                Text(
                  '$capacity guests',
                  style: t.caption.tabular.withColor(c.brassInk),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ClickableFloorplanPreview extends StatelessWidget {
  const _ClickableFloorplanPreview({
    required this.url,
    required this.caption,
    required this.onTap,
  });

  final String url;
  final String caption;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;

    return Semantics(
      button: true,
      label: 'Open floor plan lightbox',
      child: Material(
        color: c.surface,
        borderRadius: r.mdBorder,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 120,
            decoration: BoxDecoration(
              borderRadius: r.mdBorder,
              border: Border.all(color: c.line),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 140,
                  height: 120,
                  child: SjbNetworkImage(url: url),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.all(s.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Architectural floor plan',
                          style: t.body.semibold,
                        ),
                        SizedBox(height: s.xxs),
                        Text(
                          caption,
                          style: t.caption.withColor(c.inkMuted),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.only(right: s.md),
                  child: AppIcon(AppIcons.search, size: 18, color: c.brassInk),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FacilitiesTab extends StatelessWidget {
  const _FacilitiesTab({required this.facilities});

  final List<FacilityDto> facilities;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    if (facilities.isEmpty) {
      return const EmptyStateView(
        title: 'No facilities listed',
        message: 'Check with the administration office for equipment support.',
      );
    }

    return OpenSection(
      title: 'Included facilities',
      showTopRule: false,
      child: ResponsiveGrid(
        compactColumns: 2,
        mediumColumns: 3,
        children: [
          for (final f in facilities)
            Material(
              color: c.surface,
              borderRadius: context.radii.mdBorder,
              child: InkWell(
                onTap: () => _showFacilityModal(context, f),
                borderRadius: context.radii.mdBorder,
                child: Container(
                  padding: EdgeInsets.all(s.md),
                  decoration: BoxDecoration(
                    borderRadius: context.radii.mdBorder,
                    border: Border.all(color: c.line),
                  ),
                  child: Row(
                    children: [
                      AppIcon(
                        resolveVenueIconKey(f.iconKey),
                        size: 20,
                        color: c.isDark ? c.brass500 : c.navy900,
                      ),
                      SizedBox(width: s.sm),
                      Expanded(
                        child: Text(f.name, style: t.body.semibold),
                      ),
                      AppIcon(
                        AppIcons.chevronRight,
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
    );
  }
}

class _AddonsTab extends StatelessWidget {
  const _AddonsTab({
    required this.detail,
    required this.selection,
    required this.useFakeApi,
    required this.onAddonChanged,
  });

  final VenueDetailDto detail;
  final VenueSelectionState selection;
  final bool useFakeApi;
  final void Function(String addonId, int qty) onAddonChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    if (detail.addons.isEmpty) {
      return const EmptyStateView(
        title: 'No add-ons configured',
        message: 'This space does not list optional add-on equipment.',
      );
    }

    var addonsSubtotalPaise = 0;
    for (final a in detail.addons) {
      final qty = selection.addonQuantities[a.id] ?? 0;
      addonsSubtotalPaise += qty * a.unitPricePaise;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Optional equipment & services', style: t.h2),
            ),
            CountUp(
              value: addonsSubtotalPaise,
              formatter: formatInrFromPaise,
              style: t.h3.withColor(c.brassInk),
            ),
          ],
        ),
        SizedBox(height: s.xs),
        Text(
          'Tap any item to enlarge photo, inspect stock, or enter 100+ quantity directly.',
          style: t.body.withColor(c.inkMuted),
        ),
        SizedBox(height: s.md),
        for (final addon in detail.addons) ...[
          AddonRow(
            title: addon.name,
            description: addon.description,
            unitPricePaise: addon.unitPricePaise,
            unitLabel: VenueMediaResolver.formatAddonUnit(addon.unit),
            quantity: selection.addonQuantities[addon.id] ?? 0,
            maxQuantity: addon.maxQuantity,
            minQuantity: addon.minQty,
            isIncluded: addon.isIncluded,
            stockBadge:
                addon.availableStock != null && addon.availableStock! <= 5
                    ? '${addon.availableStock} left'
                    : null,
            icon: resolveVenueIconKey(addon.iconKey),
            thumbnail: SjbNetworkImage(
              url: VenueMediaResolver.resolveAddonImageUrl(
                addon,
                useFakeApi: useFakeApi,
              ),
            ),
            onTap: () => AddonDetailSheet.show(
              context,
              addon: addon,
              initialQuantity: selection.addonQuantities[addon.id] ?? 0,
              onApply: (qty) => onAddonChanged(addon.id, qty),
            ),
            onQuantityChanged: (qty) => onAddonChanged(addon.id, qty),
          ),
          SizedBox(height: s.sm),
        ],
      ],
    );
  }
}

class _RulesTab extends ConsumerWidget {
  const _RulesTab({required this.bundle});

  final VenueDetailBundle bundle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final detail = bundle.detail;
    final overrideTiers = bundle.extras.cancellationOverrideTiers;
    final settingsTiers =
        ref.watch(publicSettingsProvider).valueOrNull?.cancellationTiers ??
            const <Map<String, dynamic>>[];
    final rawTiers = overrideTiers.isNotEmpty ? overrideTiers : settingsTiers;
    final tierRows = formatCancellationTierRows(rawTiers);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpenSection(
          title: 'Campus & venue guidelines',
          showTopRule: false,
          child: detail.rules.isEmpty
              ? Text(
                  'Standard campus conduct and quiet hours apply.',
                  style: t.body,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final rule in detail.rules) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(top: s.xxs),
                            child: AppIcon(
                              AppIcons.check,
                              size: 16,
                              color: c.brass500,
                            ),
                          ),
                          SizedBox(width: s.sm),
                          Expanded(child: Text(rule, style: t.body)),
                        ],
                      ),
                      SizedBox(height: s.sm),
                    ],
                  ],
                ),
        ),
        SizedBox(height: s.lg),
        OpenSection(
          title: 'Cancellation & security deposit',
          child: LinenCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (tierRows.isNotEmpty)
                  for (var i = 0; i < tierRows.length; i++) ...[
                    Text(
                      '${tierRows[i].window}: ${tierRows[i].refund}',
                      style: i == 0 ? t.body.semibold : t.body,
                    ),
                    if (i < tierRows.length - 1) SizedBox(height: s.xs),
                  ]
                else ...[
                  Text(
                    '7 days or more before start: 100% rental refund',
                    style: t.body.semibold,
                  ),
                  SizedBox(height: s.xs),
                  Text(
                    '48 hours to 7 days before start: 50% rental refund',
                    style: t.body,
                  ),
                  SizedBox(height: s.xs),
                  Text(
                    'Within 48 hours of start: no rental refund',
                    style: t.body,
                  ),
                ],
                SizedBox(height: s.sm),
                Text(
                  'Refundable security deposit (not taxed) is released after post-event inspection.',
                  style: t.caption.withColor(c.inkMuted),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ReviewsTab extends ConsumerWidget {
  const _ReviewsTab({
    required this.slug,
    required this.ratingAvg,
    required this.reviewCount,
  });

  final String slug;
  final double ratingAvg;
  final int reviewCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final reviewsAsync = ref.watch(venueReviewsProvider(slug));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('Organiser reviews', style: t.h2)),
            AppRating(score: ratingAvg, reviewCount: reviewCount),
          ],
        ),
        SizedBox(height: s.md),
        reviewsAsync.when(
          loading: () => const AppSkeletonLine(height: 80),
          error: (err, _) => ErrorStateView(
            failure: err is AppFailure ? err : null,
            onRetry: () => ref.invalidate(venueReviewsProvider(slug)),
          ),
          data: (result) {
            if (result.items.isEmpty) {
              return const EmptyStateView(
                title: 'No written reviews yet',
                message:
                    'Verified organisers are invited to leave feedback after their event.',
                icon: AppIcons.star,
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final rev in result.items) ...[
                  LinenCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child:
                                  Text(rev.authorName, style: t.body.semibold),
                            ),
                            AppRating(score: rev.rating.toDouble()),
                          ],
                        ),
                        SizedBox(height: s.xxs),
                        Text(
                          '${rev.eventType ?? 'Event'} · ${formatDateIst(rev.createdAtUtc, includeYear: true)}',
                          style: t.caption.withColor(c.inkMuted),
                        ),
                        SizedBox(height: s.sm),
                        Text(rev.comment, style: t.body),
                      ],
                    ),
                  ),
                  SizedBox(height: s.sm),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Crisp, non-truncating bottom sticky price bar with tabular price & `<= 42%` CTA pill.
class VenueStickyPriceBar extends StatelessWidget {
  const VenueStickyPriceBar({
    required this.dateLabel,
    required this.totalPaise,
    required this.ctaLabel,
    required this.onCtaPressed,
    this.caption = 'incl. GST',
    this.isLoading = false,
    super.key,
  });

  final String dateLabel;
  final int totalPaise;
  final String ctaLabel;
  final VoidCallback? onCtaPressed;
  final String caption;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Container(
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        border: Border(top: BorderSide(color: c.line)),
        boxShadow: context.elevation.e3,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(s.lg, s.sm, s.lg, s.sm),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxCtaWidth = constraints.maxWidth * 0.42;
              return Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: formatInrFromPaise(totalPaise),
                                style: t.h3.tabular.withColor(c.brassInk),
                              ),
                              TextSpan(
                                text: '  $caption',
                                style: t.caption.withColor(c.inkMuted),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          dateLabel,
                          style: t.caption.semibold.withColor(c.ink),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: s.sm),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: maxCtaWidth,
                      minHeight: 44,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: isLoading || onCtaPressed == null
                            ? null
                            : AppColors.gradKesariCTA,
                        color: isLoading || onCtaPressed == null
                            ? c.primaryButtonFill
                                .withValues(alpha: AppColors.disabledOpacity)
                            : null,
                        borderRadius: r.fullBorder,
                      ),
                      child: FilledButton(
                        onPressed: isLoading ? null : onCtaPressed,
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: r.fullBorder,
                          ),
                          padding: EdgeInsets.symmetric(
                            horizontal: s.md,
                            vertical: s.sm,
                          ),
                        ),
                        child: isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  ctaLabel,
                                  maxLines: 1,
                                  style: t.body.semibold.withColor(
                                    Colors.white,
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CompactHeroNavButton extends StatelessWidget {
  const _CompactHeroNavButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final AppIcons icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final r = context.radii;
    return Semantics(
      button: true,
      label: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: c.navy900.withValues(alpha: 0.78),
            borderRadius: r.fullBorder,
            border: Border.all(color: c.lineOnDark),
          ),
          alignment: Alignment.center,
          child: AppIcon(icon, size: 17, color: c.onNavy),
        ),
      ),
    );
  }
}

/// Editorial tabs with sliding `gradGoldHairline` underline indicator (UIUX §6.4).
class _SaffronSlidingTabs extends StatelessWidget {
  const _SaffronSlidingTabs({
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final reduce = context.motionPrefs.reduceMotion;

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < tabs.length; i++)
              InkWell(
                onTap: () => onSelected(i),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      constraints:
                          BoxConstraints(minHeight: s.minTouchTarget - 4),
                      padding: EdgeInsets.symmetric(
                        horizontal: s.md,
                        vertical: s.xs,
                      ),
                      child: Center(
                        child: Text(
                          tabs[i],
                          style: (i == selectedIndex ? t.body.semibold : t.body)
                              .withColor(
                            i == selectedIndex ? c.ink : c.inkMuted,
                          ),
                        ),
                      ),
                    ),
                    AnimatedContainer(
                      duration: reduce ? Duration.zero : context.motion.fast,
                      curve: context.motion.curveEmphasizedDecel,
                      height: 2,
                      width: i == selectedIndex ? 48 : 0,
                      decoration: BoxDecoration(
                        gradient: i == selectedIndex
                            ? AppColors.gradGoldHairline
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
