import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/features/auth/auth.dart';
import 'package:venue_booking_app/features/explore/data/explore_repository.dart';
import 'package:venue_booking_app/features/explore/domain/explore_models.dart';
import 'package:venue_booking_app/features/explore/presentation/explore_providers.dart';
import 'package:venue_booking_app/features/explore/presentation/widgets/explore_filter_sheet.dart';
import 'package:venue_booking_app/features/splash/splash.dart';
import 'package:venue_booking_app/l10n/app_localizations.dart';

class ExplorePage extends ConsumerStatefulWidget {
  const ExplorePage({this.initialQueryParams = const {}, super.key});

  final Map<String, String> initialQueryParams;

  @override
  ConsumerState<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends ConsumerState<ExplorePage> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final Debouncer _searchDebouncer = Debouncer(
    delay: Duration.zero,
  );

  bool _hasAnimatedEntrance = false;
  bool _searchFocused = false;
  bool _didHydrateQueryParams = false;

  @override
  void initState() {
    super.initState();
    _searchFocusNode.addListener(() {
      if (mounted) {
        setState(() => _searchFocused = _searchFocusNode.hasFocus);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didHydrateQueryParams) {
      _didHydrateQueryParams = true;
      if (widget.initialQueryParams.isNotEmpty) {
        final parsed =
            ExploreFilterState.fromQueryParams(widget.initialQueryParams);
        _searchController.text = parsed.query;
        Future<void>.microtask(() {
          if (mounted) {
            ref.read(exploreFilterProvider.notifier).state = parsed;
          }
        });
      } else {
        final current = ref.read(exploreFilterProvider);
        _searchController.text = current.query;
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _searchDebouncer.dispose();
    super.dispose();
  }

  void _updateFilter(ExploreFilterState next) {
    ref.read(exploreFilterProvider.notifier).state = next;
    ref.read(exploreVisibleLimitProvider.notifier).state =
        ExploreRepository.pageLimit;
    final qp = next.toQueryParams();
    final target = Uri(path: '/explore', queryParameters: qp.isEmpty ? null : qp);
    if (mounted) {
      GoRouter.of(context).replace<void>(target.toString());
    }
  }

  Future<void> _openFilterPanel() async {
    final current = ref.read(exploreFilterProvider);
    final updated = await showExploreFilters(context: context, initial: current);
    if (updated != null && mounted) {
      _updateFilter(updated);
    }
  }

  void _onSearchSubmitted(String query) {
    final trimmed = query.trim();
    if (trimmed.isNotEmpty) {
      ref.read(recentSearchesProvider.notifier).add(trimmed);
    }
    _updateFilter(ref.read(exploreFilterProvider).copyWith(query: trimmed));
    _searchFocusNode.unfocus();
  }

  Future<void> _onRefresh() async {
    ref
      ..invalidate(exploreFeedProvider)
      ..invalidate(exploreBannersProvider)
      ..invalidate(upcomingBookingProvider);
    await ref.read(exploreFeedProvider.future).catchError(
          (_) => const ExploreFeedResult(
            venues: [],
            totalCount: 0,
            hasMore: false,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final l10n = AppLocalizations.of(context);

    final filter = ref.watch(exploreFilterProvider);
    final feedAsync = ref.watch(exploreFeedProvider);
    final favourites = ref.watch(exploreFavouritesProvider);
    final recentSearches = ref.watch(recentSearchesProvider);
    final bannersAsync = ref.watch(exploreBannersProvider);
    final dismissedBanners = ref.watch(dismissedBannersProvider);
    final upcomingAsync = ref.watch(upcomingBookingProvider);
    final unreadCount = ref.watch(unreadNotificationCountProvider).valueOrNull ?? 0;
    final user = ref.watch(effectiveRenterUserProvider);
    final clock = ref.watch(exploreClockProvider);
    final greeting = buildExploreGreeting(
      userName: user?.name,
      nowUtc: clock.nowUtc(),
    );

    final isOfflineBannerVisible =
        feedAsync.valueOrNull?.fromOfflineCache ?? false;

    return ColoredBox(
      color: c.ivory50,
      child: AppPullToRefreshIndicator(
        onRefresh: _onRefresh,
        child: CustomScrollView(
          slivers: [
            if (isOfflineBannerVisible)
              SliverToBoxAdapter(
                child: OfflineBanner(
                  message: l10n.offlineNotice,
                  onRetry: _onRefresh,
                ),
              ),

            // Navy greeting header curving smoothly into ivory canvas
            SliverToBoxAdapter(
              child: _ExploreNavyHeader(
                greeting: greeting,
                tagline: l10n.brandTagline,
                userName: user?.name ?? 'Guest',
                isSignedIn: user != null,
                unreadCount: unreadCount,
                onAvatarTap: () =>
                    context.go(user != null ? '/profile' : '/login'),
                onBellTap: () => context.push('/notifications'),
              ),
            ),

            // Search bar, recent searches & horizontal category chips
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(s.lg, s.md, s.lg, s.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Focus(
                      focusNode: _searchFocusNode,
                      child: TextField(
                        controller: _searchController,
                        onChanged: (value) {
                          _searchDebouncer(() {
                            if (!mounted) return;
                            _updateFilter(
                              ref
                                  .read(exploreFilterProvider)
                                  .copyWith(query: value),
                            );
                          });
                        },
                        onSubmitted: _onSearchSubmitted,
                        style: t.body,
                        decoration: InputDecoration(
                          hintText: l10n.searchHint,
                          prefixIcon: Padding(
                            padding: EdgeInsets.symmetric(horizontal: s.sm),
                            child: AppIcon(
                              AppIcons.search,
                              size: 18,
                              color: c.inkMuted,
                            ),
                          ),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 40,
                          ),
                          suffixIcon: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_searchController.text.isNotEmpty)
                                IconButton(
                                  tooltip: 'Clear search',
                                  onPressed: () {
                                    _searchController.clear();
                                    _updateFilter(
                                      filter.copyWith(query: ''),
                                    );
                                  },
                                  icon: AppIcon(
                                    AppIcons.close,
                                    size: 16,
                                    color: c.inkMuted,
                                  ),
                                ),
                              Padding(
                                padding: EdgeInsets.only(right: s.xs),
                                child: InkWell(
                                  onTap: _openFilterPanel,
                                  borderRadius: context.radii.smBorder,
                                  child: Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: s.sm,
                                      vertical: s.xs,
                                    ),
                                    decoration: BoxDecoration(
                                      color: filter.activeBadgeCount > 0
                                          ? c.navy900
                                          : c.ivory100,
                                      borderRadius: context.radii.smBorder,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        AppIcon(
                                          AppIcons.sliders,
                                          size: 16,
                                          color: filter.activeBadgeCount > 0
                                              ? c.onNavy
                                              : c.ink,
                                        ),
                                        if (filter.activeBadgeCount > 0) ...[
                                          SizedBox(width: s.xxs),
                                          Text(
                                            '${filter.activeBadgeCount}',
                                            style: t.caption.tabular
                                                .withColor(c.brass500),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_searchFocused && recentSearches.isNotEmpty) ...[
                      SizedBox(height: s.sm),
                      Wrap(
                        spacing: s.xs,
                        runSpacing: s.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('Recent:', style: t.caption),
                          for (final item in recentSearches)
                            AppInputChip(
                              label: item,
                              icon: AppIcons.history,
                              onTap: () {
                                _searchController.text = item;
                                _onSearchSubmitted(item);
                              },
                              onDeleted: () => ref
                                  .read(recentSearchesProvider.notifier)
                                  .remove(item),
                            ),
                        ],
                      ),
                    ],
                    SizedBox(height: s.md),
                    SizedBox(
                      height: s.categoryChipHeight,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: kExploreCategories.length,
                        separatorBuilder: (_, __) => SizedBox(width: s.xs),
                        itemBuilder: (context, index) {
                          final item = kExploreCategories[index];
                          return CategoryChip(
                            label: item.label,
                            icon: item.icon,
                            selected: filter.category.toLowerCase() ==
                                item.key.toLowerCase(),
                            onTap: () => _updateFilter(
                              filter.copyWith(category: item.key),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Active filter chips bar
            if (filter.hasAnyFilter)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(s.lg, s.xs, s.lg, s.sm),
                  child: Wrap(
                    spacing: s.xs,
                    runSpacing: s.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (filter.query.trim().isNotEmpty)
                        AppInputChip(
                          label: '"${filter.query.trim()}"',
                          icon: AppIcons.search,
                          onDeleted: () {
                            _searchController.clear();
                            _updateFilter(filter.copyWith(query: ''));
                          },
                        ),
                      if (filter.category != 'all')
                        AppInputChip(
                          label: filter.category,
                          icon: AppIcons.building,
                          onDeleted: () => _updateFilter(
                            filter.copyWith(category: 'all'),
                          ),
                        ),
                      if (filter.minCapacity != null)
                        AppInputChip(
                          label: '${filter.minCapacity}+ guests',
                          icon: AppIcons.users,
                          onDeleted: () => _updateFilter(
                            filter.copyWith(clearCapacity: true),
                          ),
                        ),
                      if (filter.selectedDate != null)
                        AppInputChip(
                          label: formatDateIst(filter.selectedDate!),
                          icon: AppIcons.calendar,
                          onDeleted: () => _updateFilter(
                            filter.copyWith(clearDate: true),
                          ),
                        ),
                      if (filter.pricingMode != ExplorePricingFilter.all)
                        AppInputChip(
                          label: filter.pricingMode.label,
                          icon: AppIcons.rupee,
                          onDeleted: () => _updateFilter(
                            filter.copyWith(
                              pricingMode: ExplorePricingFilter.all,
                            ),
                          ),
                        ),
                      if (filter.instantOnly)
                        AppInputChip(
                          label: 'Instant book',
                          icon: AppIcons.checkCircle,
                          onDeleted: () => _updateFilter(
                            filter.copyWith(instantOnly: false),
                          ),
                        ),
                      for (final facKey in filter.facilityKeys)
                        AppInputChip(
                          label: kExploreFacilityFilters
                              .firstWhere(
                                (f) => f.key == facKey,
                                orElse: () => ExploreFacilityFilterItem(
                                  key: facKey,
                                  label: facKey,
                                  icon: AppIcons.check,
                                ),
                              )
                              .label,
                          onDeleted: () {
                            final next = List<String>.from(filter.facilityKeys)
                              ..remove(facKey);
                            _updateFilter(filter.copyWith(facilityKeys: next));
                          },
                        ),
                      if (filter.minHourlyPaise != null ||
                          filter.maxHourlyPaise != null)
                        AppInputChip(
                          label:
                              '${formatInrFromPaise(filter.minHourlyPaise ?? ExploreFilterState.minSliderHourlyPaise)}–${formatInrFromPaise(filter.maxHourlyPaise ?? ExploreFilterState.maxSliderHourlyPaise)}/hr',
                          onDeleted: () => _updateFilter(
                            filter.copyWith(clearPriceRange: true),
                          ),
                        ),
                      if (filter.sort != ExploreSortOption.recommended)
                        AppInputChip(
                          label: filter.sort.label,
                          icon: AppIcons.sort,
                          onDeleted: () => _updateFilter(
                            filter.copyWith(
                              sort: ExploreSortOption.recommended,
                            ),
                          ),
                        ),
                      AppTextButton(
                        label: 'Clear all',
                        onPressed: () {
                          _searchController.clear();
                          _updateFilter(const ExploreFilterState());
                        },
                      ),
                    ],
                  ),
                ),
              ),

            // Main content (upcoming event, banner, featured hero, all venues)
            feedAsync.when(
              loading: () => SliverPadding(
                padding: EdgeInsets.fromLTRB(s.lg, s.md, s.lg, s.huge),
                sliver: const SliverToBoxAdapter(
                  child: ResponsiveGrid(
                    children: [
                      VenueCardSkeleton(),
                      VenueCardSkeleton(),
                      VenueCardSkeleton(),
                    ],
                  ),
                ),
              ),
              error: (err, _) => SliverPadding(
                padding: EdgeInsets.fromLTRB(s.lg, s.lg, s.lg, s.huge),
                sliver: SliverToBoxAdapter(
                  child: ErrorStateView(
                    failure: err is AppFailure ? err : null,
                    onRetry: _onRefresh,
                  ),
                ),
              ),
              data: (feed) {
                final venues = feed.venues;
                if (venues.isEmpty) {
                  return SliverPadding(
                    padding: EdgeInsets.fromLTRB(s.lg, s.lg, s.lg, s.huge),
                    sliver: SliverToBoxAdapter(
                      child: EmptyStateView(
                        title: l10n.emptyVenuesTitle,
                        message: l10n.emptyVenuesBody,
                        icon: AppIcons.search,
                        actionLabel: 'Clear filters',
                        onAction: () {
                          _searchController.clear();
                          _updateFilter(const ExploreFilterState());
                        },
                      ),
                    ),
                  );
                }

                final shouldAnimateEntrance = !_hasAnimatedEntrance;
                if (!_hasAnimatedEntrance) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _hasAnimatedEntrance = true;
                  });
                }

                final featured = venues.first;
                final showFeaturedHero = !filter.hasAnyFilter;
                final upcoming = upcomingAsync.valueOrNull;
                final visibleBanners = (bannersAsync.valueOrNull ?? const [])
                    .where((b) => !dismissedBanners.contains(b.id))
                    .toList(growable: false);

                return SliverPadding(
                  padding: EdgeInsets.fromLTRB(s.lg, s.md, s.lg, s.huge),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      if (upcoming != null && !filter.hasAnyFilter) ...[
                        UpcomingEventCard(
                          venueName: upcoming.venueName,
                          eventTitle: upcoming.eventName,
                          dateRangeLabel: formatDateTimeRangeIst(
                            upcoming.startsAtUtc,
                            upcoming.endsAtUtc,
                          ),
                          countdownLabel: formatRelativeTime(
                            upcoming.startsAtUtc,
                            now: clock.nowUtc(),
                          ),
                          status: upcoming.status,
                          thumbnail: upcoming.venueThumbUrl == null
                              ? null
                              : SjbNetworkImage(
                                  url: upcoming.venueThumbUrl!,
                                ),
                          onTap: () => context.go('/bookings/${upcoming.id}'),
                        ),
                        SizedBox(height: s.lg),
                      ],
                      if (visibleBanners.isNotEmpty && !filter.hasAnyFilter) ...[
                        _CmsBannerStrip(
                          banner: visibleBanners.first,
                          onDismiss: () => ref
                              .read(dismissedBannersProvider.notifier)
                              .dismiss(visibleBanners.first.id),
                          onAction: (route) => context.go(route),
                        ),
                        SizedBox(height: s.lg),
                      ],
                      if (showFeaturedHero) ...[
                        SectionHeader(
                          title: l10n.featuredVenues,
                          subtitle:
                              'Flagship auditoriums and daylit campus spaces.',
                        ),
                        SizedBox(height: s.md),
                        _FeaturedPhotoBleedHero(
                          venue: featured,
                          isFavourited: favourites.contains(featured.id),
                          onToggleFavourite: () => ref
                              .read(exploreFavouritesProvider.notifier)
                              .toggle(featured.id),
                          onTap: () => _openVenue(featured.slug, filter),
                        ),
                        SizedBox(height: s.xl),
                      ],
                      if (MediaQuery.textScalerOf(context).scale(1) > 1.35) ...[
                        SectionHeader(
                          title: filter.hasAnyFilter
                              ? 'Matching venues (${feed.totalCount})'
                              : l10n.allVenues,
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: AppTextButton(
                            label: filter.sort.label,
                            leadingIcon: AppIcons.sort,
                            onPressed: _openFilterPanel,
                          ),
                        ),
                      ] else
                        SectionHeader(
                          title: filter.hasAnyFilter
                              ? 'Matching venues (${feed.totalCount})'
                              : l10n.allVenues,
                          trailing: AppTextButton(
                            label: filter.sort.label,
                            leadingIcon: AppIcons.sort,
                            onPressed: _openFilterPanel,
                          ),
                        ),
                      SizedBox(height: s.md),
                      ResponsiveGrid(
                        children: [
                          for (var i = 0; i < venues.length; i++)
                            _ExploreVenueTile(
                              venue: venues[i],
                              isFavourited: favourites.contains(venues[i].id),
                              animateEntrance: shouldAnimateEntrance,
                              staggerDelay: context.motion.staggerBase * i,
                              onToggleFavourite: () => ref
                                  .read(exploreFavouritesProvider.notifier)
                                  .toggle(venues[i].id),
                              onTap: () => _openVenue(venues[i].slug, filter),
                            ),
                        ],
                      ),
                      if (feed.hasMore) ...[
                        SizedBox(height: s.lg),
                        Center(
                          child: AppSecondaryButton(
                            label: 'Show more venues',
                            leadingIcon: AppIcons.chevronDown,
                            onPressed: () {
                              final cur = ref.read(exploreVisibleLimitProvider);
                              ref
                                  .read(exploreVisibleLimitProvider.notifier)
                                  .state = cur + ExploreRepository.pageLimit;
                            },
                          ),
                        ),
                      ],
                    ]),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openVenue(String slug, ExploreFilterState filter) {
    final qp = <String, String>{};
    if (filter.selectedDate != null) {
      final d = filter.selectedDate!;
      qp['date'] =
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    }
    final uri = Uri(
      path: '/venues/$slug',
      queryParameters: qp.isEmpty ? null : qp,
    );
    context.push(uri.toString());
  }
}

class _ExploreNavyHeader extends StatelessWidget {
  const _ExploreNavyHeader({
    required this.greeting,
    required this.tagline,
    required this.userName,
    required this.isSignedIn,
    required this.unreadCount,
    required this.onAvatarTap,
    required this.onBellTap,
  });

  final String greeting;
  final String tagline;
  final String userName;
  final bool isSignedIn;
  final int unreadCount;
  final VoidCallback onAvatarTap;
  final VoidCallback onBellTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;

    return Stack(
      children: [
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: c.navy900,
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              const Positioned.fill(
                child: Opacity(
                  opacity: 0.24,
                  child: AppBundledImage(
                    assetPath: 'assets/hero/explore_header.webp',
                    fallbackAsset: AppDecorAssets.navyPlaster,
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        c.navy950.withValues(alpha: 0.25),
                        c.navy900.withValues(alpha: 0.92),
                      ],
                    ),
                  ),
                ),
              ),
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(s.lg, s.md, s.lg, s.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const BrandMark(
                            size: 28,
                            variant: BrandMarkVariant.ivory,
                          ),
                          SizedBox(width: s.sm),
                          Expanded(
                            child: Text(
                              'SJB Venue Hub',
                              style: t.bodyLarge.semibold.withColor(c.onNavy),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          AppIconButton(
                            icon: AppIcons.bell,
                            tooltip: 'Notifications',
                            color: c.onNavy,
                            badgeCount: unreadCount,
                            onPressed: onBellTap,
                          ),
                          SizedBox(width: s.xs),
                          Semantics(
                            button: true,
                            label: isSignedIn
                                ? 'Open profile for $userName'
                                : 'Sign in to account',
                            child: InkWell(
                              onTap: onAvatarTap,
                              borderRadius: r.fullBorder,
                              child: AppAvatar(
                                name: userName,
                                verified: isSignedIn,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: s.lg),
                      Text(
                        greeting,
                        style: t.h1.withColor(c.onNavy),
                      ),
                      SizedBox(height: s.xxs),
                      Text(
                        tagline,
                        style: t.body.withColor(c.onNavyMuted),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        // Bottom curved ivory lip dissolving header into canvas
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            height: 18,
            decoration: BoxDecoration(
              color: c.ivory50,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(r.lg),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CmsBannerStrip extends StatelessWidget {
  const _CmsBannerStrip({
    required this.banner,
    required this.onDismiss,
    required this.onAction,
  });

  final ExploreCmsBanner banner;
  final VoidCallback onDismiss;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    return PlasterCard(
      padding: EdgeInsets.all(s.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIcon(AppIcons.compass, size: 20, color: c.brass500),
          SizedBox(width: s.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  banner.title,
                  style: t.body.semibold.withColor(c.onNavy),
                ),
                SizedBox(height: s.xxs),
                Text(
                  banner.body,
                  style: t.caption.withColor(c.onNavyMuted),
                ),
                if (banner.actionLabel != null &&
                    banner.actionRoute != null) ...[
                  SizedBox(height: s.xs),
                  AppTextButton(
                    label: banner.actionLabel!,
                    color: c.brass500,
                    trailingIcon: AppIcons.forward,
                    onPressed: () => onAction(banner.actionRoute!),
                  ),
                ],
              ],
            ),
          ),
          AppIconButton(
            icon: AppIcons.close,
            tooltip: 'Dismiss announcement',
            color: c.onNavyMuted,
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

class _FeaturedPhotoBleedHero extends StatelessWidget {
  const _FeaturedPhotoBleedHero({
    required this.venue,
    required this.isFavourited,
    required this.onToggleFavourite,
    required this.onTap,
  });

  final VenueSummaryDto venue;
  final bool isFavourited;
  final VoidCallback onToggleFavourite;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final aspect = context.isCompact ? 4 / 5 : 16 / 9;

    final heroCard = PhotoBleedCard(
      aspectRatio: aspect,
      title: venue.name,
      subtitle: '${venue.campusLocation} · ${venue.capacity} seats',
      availableOnSelectedDate: venue.availableOnSelectedDate,
      onTap: onTap,
      image: ParallaxImage(
        child: SjbNetworkImage.fromMedia(
          venue.coverMedia,
          logicalWidth: 960,
          devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
        ),
      ),
      topTrailing: _BookmarkButton(
        saved: isFavourited,
        onPressed: onToggleFavourite,
      ),
      bottomAccessory: Wrap(
        spacing: s.xs,
        runSpacing: s.xs,
        children: [
          Container(
            padding: EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xxs),
            decoration: BoxDecoration(
              color: c.navy950.withValues(alpha: 0.78),
              borderRadius: context.radii.smBorder,
              border: Border.all(color: c.lineOnDark),
            ),
            child: Text(
              'from ${formatInrFromPaise(venue.hourlyRatePaise)}/hr',
              style: t.caption.semibold.tabular.withColor(c.brass500),
            ),
          ),
          Container(
            padding: EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xxs),
            decoration: BoxDecoration(
              color: c.navy950.withValues(alpha: 0.78),
              borderRadius: context.radii.smBorder,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(AppIcons.star, size: 13, color: c.brass500),
                SizedBox(width: s.xxs),
                Text(
                  '${venue.rating.toStringAsFixed(1)} (${venue.reviewCount})',
                  style: t.caption.tabular.withColor(c.onNavy),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (context.isExpanded) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 440),
        child: heroCard,
      );
    }
    return heroCard;
  }
}

class _ExploreVenueTile extends StatelessWidget {
  const _ExploreVenueTile({
    required this.venue,
    required this.isFavourited,
    required this.animateEntrance,
    required this.staggerDelay,
    required this.onToggleFavourite,
    required this.onTap,
  });

  final VenueSummaryDto venue;
  final bool isFavourited;
  final bool animateEntrance;
  final Duration staggerDelay;
  final VoidCallback onToggleFavourite;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final card = Stack(
      children: [
        VenueCard(
          name: venue.name,
          campusLocation: venue.campusLocation,
          capacity: venue.capacity,
          hourlyRatePaise: venue.hourlyRatePaise,
          rating: venue.rating,
          isInstantBook: venue.bookingMode == BookingMode.instant,
          availableOnSelectedDate: venue.availableOnSelectedDate,
          image: ParallaxImage(
            child: SjbNetworkImage.fromMedia(
              venue.coverMedia,
              logicalWidth: 420,
              devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
            ),
          ),
          onTap: onTap,
        ),
        Positioned(
          top: s.xs,
          right: s.xs,
          child: _BookmarkButton(
            saved: isFavourited,
            onPressed: onToggleFavourite,
          ),
        ),
      ],
    );

    if (!animateEntrance) return card;
    return StaggeredItem(
      delay: staggerDelay,
      child: card,
    );
  }
}

class _BookmarkButton extends StatelessWidget {
  const _BookmarkButton({
    required this.saved,
    required this.onPressed,
  });

  final bool saved;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppIconButton(
      icon: AppIcons.bookmark,
      tooltip: saved ? 'Remove from saved venues' : 'Save venue',
      color: saved ? c.navy950 : c.onNavy,
      backgroundColor:
          saved ? c.brass500 : c.navy900.withValues(alpha: 0.72),
      borderColor: saved ? c.brass500 : c.lineOnDark,
      onPressed: onPressed,
    );
  }
}
