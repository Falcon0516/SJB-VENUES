import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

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
import 'package:venue_booking_app/features/auth/auth.dart';
import 'package:venue_booking_app/features/explore/data/explore_repository.dart';
import 'package:venue_booking_app/features/explore/domain/explore_models.dart';
import 'package:venue_booking_app/features/explore/presentation/explore_providers.dart';
import 'package:venue_booking_app/features/explore/presentation/widgets/explore_filter_sheet.dart';
import 'package:venue_booking_app/features/explore/presentation/widgets/venue_hub_heritage_header.dart';
import 'package:venue_booking_app/features/notifications/notifications.dart';
import 'package:venue_booking_app/features/profile/controllers/profile_controller.dart';
import 'package:venue_booking_app/features/splash/splash.dart';
import 'package:venue_booking_app/features/venues/domain/venue_media_resolver.dart';
import 'package:venue_booking_app/features/venues/presentation/venue_detail_providers.dart';
import 'package:venue_booking_app/l10n/app_localizations.dart';

class ExplorePage extends ConsumerStatefulWidget {
  const ExplorePage({this.initialQueryParams = const {}, super.key});

  final Map<String, String> initialQueryParams;

  @override
  ConsumerState<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends ConsumerState<ExplorePage> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final Debouncer _searchDebouncer = Debouncer(
    delay: Duration.zero,
  );

  bool _hasAnimatedEntrance = false;
  bool _searchFocused = false;
  bool _didHydrateQueryParams = false;
  late final List<FocusNode> _heritageFocusNodes = List<FocusNode>.generate(
    kVenueHubHeaderHeritageItems.length,
    (i) => FocusNode(
      debugLabel: 'venue_hub_heritage_${kVenueHubHeaderHeritageItems[i].id}',
    ),
  );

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
    for (final node in _heritageFocusNodes) {
      node.dispose();
    }
    _scrollController.dispose();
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
    final target =
        Uri(path: '/explore', queryParameters: qp.isEmpty ? null : qp);
    if (mounted) {
      GoRouter.of(context).replace<void>(target.toString());
    }
  }

  Future<void> _openFilterPanel() async {
    final current = ref.read(exploreFilterProvider);
    final updated =
        await showExploreFilters(context: context, initial: current);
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
      ..invalidate(exploreAllActiveVenuesProvider)
      ..invalidate(exploreBannersProvider)
      ..invalidate(publicSettingsProvider)
      ..invalidate(upcomingBookingProvider)
      ..invalidate(unreadNotificationCountProvider);
    unawaited(
      ref.read(notificationsControllerProvider.notifier).refreshSilently(),
    );
    await Future.wait<void>([
      ref
          .read(exploreFeedProvider.future)
          .then<void>((_) {})
          .catchError((_) {}),
      ref
          .read(exploreAllActiveVenuesProvider.future)
          .then<void>((_) {})
          .catchError((_) {}),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final l10n = AppLocalizations.of(context);
    final env = ref.watch(appEnvProvider);
    final branding = ref.watch(publicSettingsProvider).valueOrNull?.branding;
    final brandAccentColor = parseHexColor(branding?.accentColor);

    final filter = ref.watch(exploreFilterProvider);
    final feedAsync = ref.watch(exploreFeedProvider);
    final categoryCoverUrls = ref.watch(exploreCategoryCoverUrlsProvider);
    final banners = ref.watch(exploreBannersProvider).valueOrNull ??
        const <ExploreCmsBanner>[];
    final dismissedIds = ref.watch(dismissedBannersProvider);
    final activeBanners = banners
        .where((b) => !dismissedIds.contains(b.id))
        .toList(growable: false);
    final favourites = ref.watch(exploreFavouritesProvider);
    final recentSearches = ref.watch(recentSearchesProvider);
    final upcomingAsync = ref.watch(upcomingBookingProvider);
    final unreadCount =
        ref.watch(unreadNotificationCountProvider).valueOrNull ?? 0;
    final user = ref.watch(effectiveRenterUserProvider);
    final profileState = ref.watch(profileControllerProvider);
    final clock = ref.watch(exploreClockProvider);
    final greeting = buildExploreGreeting(
      userName: user?.name,
      nowUtc: clock.nowUtc(),
    );
    final avatarProvider = VenueMediaResolver.resolveAvatarProvider(
      useFakeApi: env.useFakeApi,
      photoUrl: profileState.profile.avatarUrl,
      memoryBytes: profileState.avatarPreviewBytes,
      originBaseUrl: env.originBaseUrl,
    );

    final isOfflineBannerVisible =
        feedAsync.valueOrNull?.fromOfflineCache ?? false;
    final topPad = MediaQuery.paddingOf(context).top;

    final textScale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final isMobileStacked = viewportWidth <= 640;
    final bp = context.breakpoint;
    final headerBodyHeight = switch (bp) {
      AppBreakpoint.compact => 136.0,
      AppBreakpoint.medium => 136.0,
      AppBreakpoint.expanded => 150.0,
      AppBreakpoint.large => 150.0,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: c.isDark ? AppColors.gradDawnDark : AppColors.gradDawn,
      ),
      child: AppPullToRefreshIndicator(
        onRefresh: _onRefresh,
        child: CustomScrollView(
          controller: _scrollController,
          slivers: [
            if (isOfflineBannerVisible)
              SliverToBoxAdapter(
                child: SafeArea(
                  bottom: false,
                  child: OfflineBanner(
                    message: l10n.offlineNotice,
                    onRetry: _onRefresh,
                  ),
                ),
              ),

            // Dark saffron-washed atrium header with Heritage lockup and pinned Search Bar
            SliverPersistentHeader(
              pinned: true,
              delegate: _ExploreAtriumHeaderDelegate(
                topPadding: isOfflineBannerVisible ? 0 : topPad,
                textScale: textScale,
                headerBodyHeight: headerBodyHeight,
                isMobileStacked: isMobileStacked,
                heritageFocusNodes: _heritageFocusNodes,
                userName: user?.name ?? 'Guest',
                isSignedIn: user != null,
                avatarImage: avatarProvider,
                unreadCount: unreadCount,
                activeFilterCount: filter.activeBadgeCount,
                isSearchFocused: _searchFocused,
                searchController: _searchController,
                searchFocusNode: _searchFocusNode,
                searchHint: l10n.searchHint,
                onSearchChanged: (value) {
                  _searchDebouncer(() {
                    if (!mounted) return;
                    _updateFilter(
                      ref.read(exploreFilterProvider).copyWith(query: value),
                    );
                  });
                },
                onSearchClear: () {
                  _searchController.clear();
                  _updateFilter(filter.copyWith(query: ''));
                },
                onSearchSubmitted: _onSearchSubmitted,
                onFilterTap: _openFilterPanel,
                onAvatarTap: () =>
                    context.go(user != null ? '/profile' : '/login'),
                onBellTap: () => context.push('/notifications'),
              ),
            ),

            // Recent searches & category thumbnail strip (live covers with bundled fallback)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(s.lg, s.sm, s.lg, s.xs),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_searchFocused && recentSearches.isNotEmpty) ...[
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
                      SizedBox(height: s.sm),
                    ],
                    SizedBox(
                      height: 78 + (textScale - 1.0) * 20,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: kExploreCategories.length,
                        separatorBuilder: (_, __) => SizedBox(width: s.xs),
                        itemBuilder: (context, index) {
                          final item = kExploreCategories[index];
                          final selected = filter.category.toLowerCase() ==
                              item.key.toLowerCase();
                          return _CategoryThumbnailPill(
                            item: item,
                            liveCoverUrl: categoryCoverUrls[item.key],
                            selected: selected,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              _updateFilter(
                                filter.copyWith(category: item.key),
                              );
                            },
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
                          label: kExploreCategories
                              .firstWhere(
                                (c) =>
                                    c.key.toLowerCase() ==
                                    filter.category.toLowerCase(),
                                orElse: () => ExploreCategoryItem(
                                  key: filter.category,
                                  label: filter.category,
                                  icon: AppIcons.building,
                                ),
                              )
                              .label,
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
                              '${formatInrFromPaise(filter.minHourlyPaise ?? ExploreFilterState.minSliderHourlyPaise)}–${formatInrFromPaise(filter.maxHourlyPaise ?? ExploreFilterState.maxSliderHourlyPaise)} + GST',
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

            // Main content: Featured immediately above the fold, slim Customise bar, All venues
            feedAsync.when(
              loading: () => SliverPadding(
                padding: EdgeInsets.fromLTRB(s.lg, s.sm, s.lg, s.huge),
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
                        illustration: const AtriumEmptyIllustration(
                          objectAssetPath:
                              'assets/decor/objects/brass_loupe@card.webp',
                        ),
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

                return SliverPadding(
                  padding: EdgeInsets.fromLTRB(s.lg, s.sm, s.lg, s.huge),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      if (activeBanners.isNotEmpty) ...[
                        _ExploreAnnouncementStrip(
                          banner: activeBanners.first,
                          accentColor: brandAccentColor,
                          onAction: activeBanners.first.actionRoute == null
                              ? null
                              : () {
                                  final route =
                                      activeBanners.first.actionRoute!;
                                  if (route.startsWith('/venues/')) {
                                    context.push(route);
                                  } else {
                                    context.go(route);
                                  }
                                },
                          onDismiss: () => ref
                              .read(dismissedBannersProvider.notifier)
                              .dismiss(activeBanners.first.id),
                        ),
                        SizedBox(height: s.md),
                      ],
                      if (showFeaturedHero) ...[
                        SectionHeader(
                          title: l10n.featuredVenues,
                          subtitle: greeting,
                        ),
                        SizedBox(height: s.xxs),
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: DrawRule(showOrnaments: true),
                        ),
                        SizedBox(height: s.sm),
                        _FeaturedMultiPhotoHero(
                          venue: featured,
                          scrollController: _scrollController,
                          useFakeApi: env.useFakeApi,
                          originBaseUrl: env.originBaseUrl,
                          isFavourited: favourites.contains(featured.id),
                          onToggleFavourite: () => ref
                              .read(exploreFavouritesProvider.notifier)
                              .toggle(featured.id),
                          onTap: () => _openVenue(featured.slug, filter),
                        ),
                        SizedBox(height: s.md),
                        _CompactCustomiseBar(
                          onTap: () => context.go('/customise'),
                        ),
                        if (upcoming != null) ...[
                          SizedBox(height: s.md),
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
                                    url: VenueMediaResolver.resolveMediaUrl(
                                      upcoming.venueThumbUrl!,
                                      venueSlug: upcoming.venueName,
                                      useFakeApi: env.useFakeApi,
                                      originBaseUrl: env.originBaseUrl,
                                    ),
                                  ),
                            onTap: () => context.go('/bookings/${upcoming.id}'),
                          ),
                        ],
                        SizedBox(height: s.lg),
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
                              useFakeApi: env.useFakeApi,
                              originBaseUrl: env.originBaseUrl,
                              isFavourited: favourites.contains(venues[i].id),
                              animateEntrance: shouldAnimateEntrance,
                              staggerDelay: StaggerGrid.delayFor(
                                i,
                                step: const Duration(milliseconds: 48),
                              ),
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
    ref.invalidate(venueDetailProvider(slug));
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

class _ExploreAtriumHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _ExploreAtriumHeaderDelegate({
    required this.topPadding,
    required this.textScale,
    required this.headerBodyHeight,
    required this.isMobileStacked,
    required this.heritageFocusNodes,
    required this.userName,
    required this.isSignedIn,
    required this.avatarImage,
    required this.unreadCount,
    required this.activeFilterCount,
    required this.isSearchFocused,
    required this.searchController,
    required this.searchFocusNode,
    required this.searchHint,
    required this.onSearchChanged,
    required this.onSearchClear,
    required this.onSearchSubmitted,
    required this.onFilterTap,
    required this.onAvatarTap,
    required this.onBellTap,
  });

  final double topPadding;
  final double textScale;
  final double headerBodyHeight;
  final bool isMobileStacked;
  final List<FocusNode> heritageFocusNodes;
  final String userName;
  final bool isSignedIn;
  final ImageProvider? avatarImage;
  final int unreadCount;
  final int activeFilterCount;
  final bool isSearchFocused;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final String searchHint;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onSearchClear;
  final ValueChanged<String> onSearchSubmitted;
  final VoidCallback onFilterTap;
  final VoidCallback onAvatarTap;
  final VoidCallback onBellTap;

  @override
  double get minExtent => topPadding + 78 + (textScale - 1.0) * 14;

  @override
  double get maxExtent =>
      topPadding + headerBodyHeight + (textScale - 1.0) * 28;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;

    final span = (maxExtent - minExtent).clamp(1.0, double.infinity);
    final collapseT = (shrinkOffset / span).clamp(0.0, 1.0);
    final brandOpacity = (1.0 - collapseT * 2.0).clamp(0.0, 1.0);
    final disableBlur = context.motionPrefs.disableHeaderScale;
    final viewPad = MediaQuery.paddingOf(context);

    final rightActions = <Widget>[
      DecoratedBox(
        decoration: SjbSaffronHeaderTokens.navyChipDecoration(r.fullBorder),
        child: AppIconButton(
          icon: AppIcons.bell,
          tooltip: 'Notifications',
          color: SjbSaffronHeaderTokens.chipIconAccent,
          badgeCount: unreadCount,
          onPressed: onBellTap,
        ),
      ),
      SizedBox(width: s.xs),
      Semantics(
        button: true,
        label: isSignedIn ? 'Open profile for $userName' : 'Sign in to account',
        child: DecoratedBox(
          decoration: SjbSaffronHeaderTokens.navyChipDecoration(r.fullBorder),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: InkWell(
              onTap: onAvatarTap,
              borderRadius: r.fullBorder,
              child: AppAvatar(
                name: userName,
                image: avatarImage,
                size: 36,
                verified: isSignedIn,
              ),
            ),
          ),
        ),
      ),
    ];

    return ClipRect(
      child: SjbSaffronHeaderBand(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (collapseT > 0.05 && !disableBlur)
              ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(
                    sigmaX: 12 * collapseT,
                    sigmaY: 12 * collapseT,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                s.lg + viewPad.left,
                topPadding + s.xxs,
                s.lg + viewPad.right,
                s.xs + 4,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (brandOpacity > 0.04)
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          if (isMobileStacked) {
                            if (constraints.maxHeight < 28) {
                              return const SizedBox.shrink();
                            }
                            return Opacity(
                              opacity: brandOpacity,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: VenueHubHeritageLogos(
                                          logoSize: math.min<double>(
                                            constraints.maxHeight,
                                            56,
                                          ),
                                          focusNodes: heritageFocusNodes,
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: s.sm),
                                  ...rightActions,
                                ],
                              ),
                            );
                          }

                          if (constraints.maxHeight < 28) {
                            return const SizedBox.shrink();
                          }
                          return Opacity(
                            opacity: brandOpacity,
                            child: Row(
                              children: [
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: constraints.maxWidth * 0.44,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: VenueHubHeritageLogos(
                                      logoSize: constraints.maxHeight,
                                      focusNodes: heritageFocusNodes,
                                    ),
                                  ),
                                ),
                                SizedBox(width: s.sm),
                                Expanded(
                                  child: SizedBox(
                                    height: constraints.maxHeight,
                                    child: const VenueHubHeaderTitleLockup(),
                                  ),
                                ),
                                SizedBox(width: s.sm),
                                ...rightActions,
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  if (brandOpacity > 0.04) SizedBox(height: s.xxs),
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: r.fullBorder,
                      boxShadow: const <BoxShadow>[
                        BoxShadow(
                          color: SjbSaffronHeaderTokens.searchShadowNavy,
                          blurRadius: 24,
                          offset: Offset(0, 8),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: r.fullBorder,
                      child: AnimatedContainer(
                        duration: context.motionPrefs
                            .effectiveDuration(context.motion.fast),
                        height: 52,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: c.isDark
                              ? c.navy950.withValues(alpha: 0.94)
                              : c.surface,
                          borderRadius: r.fullBorder,
                          border: Border.all(
                            color: isSearchFocused
                                ? SjbSaffronHeaderTokens.brandSaffronAccent
                                : SjbSaffronHeaderTokens.chipBorder,
                            width: isSearchFocused ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            SizedBox(width: s.md),
                            AppIcon(
                              AppIcons.search,
                              size: 18,
                              color: c.isDark
                                  ? c.saffron400
                                  : SjbSaffronHeaderTokens.chipIconAccent,
                            ),
                            SizedBox(width: s.sm),
                            Expanded(
                              child: DefaultTextHeightBehavior(
                                textHeightBehavior: const TextHeightBehavior(
                                  applyHeightToFirstAscent: false,
                                  applyHeightToLastDescent: false,
                                  leadingDistribution:
                                      TextLeadingDistribution.even,
                                ),
                                child: Focus(
                                  focusNode: searchFocusNode,
                                  child: TextField(
                                    controller: searchController,
                                    onChanged: onSearchChanged,
                                    onSubmitted: onSearchSubmitted,
                                    textAlignVertical: TextAlignVertical.center,
                                    strutStyle: StrutStyle.disabled,
                                    style: t.body
                                        .withColor(
                                          c.isDark ? c.onNavy : c.ink,
                                        )
                                        .copyWith(
                                          height: 1,
                                          leadingDistribution:
                                              TextLeadingDistribution.even,
                                          textBaseline: TextBaseline.alphabetic,
                                        ),
                                    cursorColor: c.isDark
                                        ? c.saffron400
                                        : SjbSaffronHeaderTokens
                                            .brandSaffronAccent,
                                    textInputAction: TextInputAction.search,
                                    decoration: InputDecoration(
                                      hintText: searchHint,
                                      hintStyle: t.body
                                          .withColor(
                                            c.isDark
                                                ? c.onNavyMuted
                                                : c.inkMuted,
                                          )
                                          .copyWith(
                                            height: 1,
                                            leadingDistribution:
                                                TextLeadingDistribution.even,
                                            textBaseline:
                                                TextBaseline.alphabetic,
                                          ),
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      errorBorder: InputBorder.none,
                                      disabledBorder: InputBorder.none,
                                      filled: false,
                                      isCollapsed: true,
                                      constraints: const BoxConstraints(),
                                      contentPadding: const EdgeInsets.only(
                                        bottom: 6,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (searchController.text.isNotEmpty)
                              IconButton(
                                tooltip: 'Clear search',
                                onPressed: onSearchClear,
                                icon: AppIcon(
                                  AppIcons.close,
                                  size: 16,
                                  color: c.isDark
                                      ? c.onNavyMuted
                                      : c.inkMuted,
                                ),
                              ),
                            SizedBox(width: s.xs),
                            Padding(
                              padding: EdgeInsets.only(right: s.xs),
                              child: Semantics(
                                button: true,
                                label: 'Filter venues',
                                child: InkWell(
                                  onTap: onFilterTap,
                                  borderRadius: r.fullBorder,
                                  child: Container(
                                    height: 36,
                                    constraints: const BoxConstraints(
                                      minWidth: 36,
                                    ),
                                    padding: EdgeInsets.symmetric(
                                      horizontal:
                                          activeFilterCount > 0 ? s.sm : s.xs,
                                    ),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: activeFilterCount > 0
                                          ? (c.isDark
                                              ? c.saffron400
                                              : SjbSaffronHeaderTokens
                                                  .brandSaffronAccent)
                                          : (c.isDark
                                              ? c.navy700
                                              : SjbSaffronHeaderTokens
                                                  .sidebarActiveFill),
                                      borderRadius: r.fullBorder,
                                      border: Border.all(
                                        color: activeFilterCount > 0
                                            ? (c.isDark
                                                ? c.saffron400
                                                : SjbSaffronHeaderTokens
                                                    .brandSaffronAccent)
                                            : (c.isDark
                                                ? c.lineOnDark
                                                : SjbSaffronHeaderTokens
                                                    .chipBorder),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        AppIcon(
                                          AppIcons.sliders,
                                          size: 16,
                                          color: activeFilterCount > 0
                                              ? (c.isDark
                                                  ? c.navy950
                                                  : c.surface)
                                              : (c.isDark
                                                  ? c.onNavy
                                                  : SjbSaffronHeaderTokens
                                                      .brandSaffron),
                                        ),
                                        if (activeFilterCount > 0) ...[
                                          SizedBox(width: s.xxs),
                                          Text(
                                            '$activeFilterCount',
                                            style: t.caption.semibold.tabular
                                                .withColor(
                                              c.isDark
                                                  ? c.navy950
                                                  : c.surface,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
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

  @override
  bool shouldRebuild(covariant _ExploreAtriumHeaderDelegate old) {
    return old.topPadding != topPadding ||
        old.textScale != textScale ||
        old.headerBodyHeight != headerBodyHeight ||
        old.isMobileStacked != isMobileStacked ||
        old.heritageFocusNodes != heritageFocusNodes ||
        old.userName != userName ||
        old.isSignedIn != isSignedIn ||
        old.avatarImage != avatarImage ||
        old.unreadCount != unreadCount ||
        old.activeFilterCount != activeFilterCount ||
        old.isSearchFocused != isSearchFocused ||
        old.searchHint != searchHint;
  }
}

class _ExploreAnnouncementStrip extends StatelessWidget {
  const _ExploreAnnouncementStrip({
    required this.banner,
    required this.onDismiss,
    this.accentColor,
    this.onAction,
  });

  final ExploreCmsBanner banner;
  final Color? accentColor;
  final VoidCallback? onAction;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;
    final effectiveAccent = accentColor ?? c.brass500;

    return Container(
      padding: EdgeInsets.fromLTRB(s.md, s.sm, s.xs, s.sm),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: r.mdBorder,
        border: Border.all(color: effectiveAccent.withValues(alpha: 0.45)),
        boxShadow: context.elevation.e1,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: s.xxs),
            child: AppIcon(
              AppIcons.info,
              size: 18,
              color: effectiveAccent,
            ),
          ),
          SizedBox(width: s.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(banner.title, style: t.body.semibold),
                if (banner.body.isNotEmpty) ...[
                  SizedBox(height: s.xxs),
                  Text(
                    banner.body,
                    style: t.caption.withColor(c.inkMuted),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (onAction != null && banner.actionLabel != null) ...[
                  SizedBox(height: s.xs),
                  AppTextButton(
                    label: banner.actionLabel!,
                    onPressed: onAction,
                  ),
                ],
              ],
            ),
          ),
          AppIconButton(
            icon: AppIcons.close,
            tooltip: 'Dismiss announcement',
            size: 16,
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

class _CategoryThumbnailPill extends StatelessWidget {
  const _CategoryThumbnailPill({
    required this.item,
    required this.selected,
    required this.onTap,
    this.liveCoverUrl,
  });

  final ExploreCategoryItem item;
  final bool selected;
  final VoidCallback onTap;
  final String? liveCoverUrl;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;

    final thumbPath = item.assetPath ?? 'assets/hero/intro_hero@card.webp';
    final resolvedLiveCoverUrl = liveCoverUrl?.trim();
    final hasLiveCover =
        resolvedLiveCoverUrl != null && resolvedLiveCoverUrl.isNotEmpty;

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: Material(
        color: selected ? c.navy900 : c.surface,
        borderRadius: r.mdBorder,
        child: InkWell(
          onTap: onTap,
          borderRadius: r.mdBorder,
          child: AnimatedContainer(
            duration:
                context.motionPrefs.effectiveDuration(context.motion.fast),
            curve: context.motion.curveStandard,
            width: 96,
            padding: EdgeInsets.fromLTRB(s.xxs, s.xxs, s.xxs, 2),
            decoration: BoxDecoration(
              borderRadius: r.mdBorder,
              border: Border.all(
                color: selected ? c.saffron400 : c.line,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Column(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: r.smBorder,
                    child: SizedBox(
                      width: double.infinity,
                      child: hasLiveCover
                          ? SjbNetworkImage(
                              url: resolvedLiveCoverUrl,
                            )
                          : AppBundledImage(
                              assetPath: thumbPath,
                              fallbackAsset: AppDecorAssets.archLightOnWall,
                              useCardFallback: true,
                            ),
                    ),
                  ),
                ),
                SizedBox(height: s.xxs),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: s.xxs),
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: t.caption.semibold.withColor(
                      selected ? c.onNavy : c.ink,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                AnimatedContainer(
                  duration: context.motionPrefs
                      .effectiveDuration(context.motion.fast),
                  curve: context.motion.curveStandard,
                  height: 2,
                  width: selected ? 44 : 0,
                  decoration: BoxDecoration(
                    gradient: selected ? AppColors.gradKesari : null,
                    borderRadius: r.fullBorder,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactCustomiseBar extends StatelessWidget {
  const _CompactCustomiseBar({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;

    return Semantics(
      button: true,
      label: 'Match space with Customise wizard',
      child: Material(
        color: c.saffron100,
        borderRadius: r.mdBorder,
        child: InkWell(
          onTap: onTap,
          borderRadius: r.mdBorder,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xxs),
            decoration: BoxDecoration(
              borderRadius: r.mdBorder,
              border: Border.all(color: c.saffron400.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: r.smBorder,
                  child: SizedBox(
                    width: 34,
                    height: 34,
                    child: Image.asset(
                      AppDecorAssets.customiserBlueprintThumb.fullPath,
                      package: AppDecorAsset.package,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                SizedBox(width: s.sm),
                Expanded(
                  child: Text(
                    'Need recommendations? Customise by guests & setup',
                    style: t.caption.semibold.withColor(c.ink),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                SizedBox(width: s.xs),
                AppIcon(AppIcons.forward, size: 16, color: c.saffronInk),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FeaturedMultiPhotoHero extends StatefulWidget {
  const _FeaturedMultiPhotoHero({
    required this.venue,
    required this.scrollController,
    required this.useFakeApi,
    required this.isFavourited,
    required this.onToggleFavourite,
    required this.onTap,
    this.originBaseUrl,
  });

  final VenueSummaryDto venue;
  final ScrollController scrollController;
  final bool useFakeApi;
  final String? originBaseUrl;
  final bool isFavourited;
  final VoidCallback onToggleFavourite;
  final VoidCallback onTap;

  @override
  State<_FeaturedMultiPhotoHero> createState() =>
      _FeaturedMultiPhotoHeroState();
}

class _FeaturedMultiPhotoHeroState extends State<_FeaturedMultiPhotoHero> {
  final PageController _pageController = PageController();
  int _pageIndex = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;
    final venue = widget.venue;
    final gallery = VenueMediaResolver.buildVenueGallery(
      slug: venue.slug,
      name: venue.name,
      category: venue.category,
      originBaseUrl: widget.originBaseUrl,
      coverMedia: venue.coverMedia,
      useFakeApi: widget.useFakeApi,
    );
    final aspect = context.isCompact ? 4 / 3 : 16 / 9;

    final photoStack = Stack(
      fit: StackFit.expand,
      children: [
        ParallaxHero(
          controller: widget.scrollController,
          factor: 0.14,
          enableScale: false,
          child: PageView.builder(
            controller: _pageController,
            itemCount: gallery.length,
            onPageChanged: (i) => setState(() => _pageIndex = i),
            itemBuilder: (context, index) => SjbNetworkImage.fromMedia(
              gallery[index],
              logicalWidth: 900,
              devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: c.isDark
                ? AppColors.gradScrimWarmDark
                : AppColors.gradScrimWarm,
          ),
        ),
        Positioned(
          top: s.sm,
          left: s.sm,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: s.sm,
              vertical: s.xxs,
            ),
            decoration: BoxDecoration(
              color: c.navy900.withValues(alpha: 0.90),
              borderRadius: r.fullBorder,
              border: Border.all(color: c.saffron400),
            ),
            child: Text(
              venue.bookingMode == BookingMode.instant
                  ? 'Instant book'
                  : 'Featured hall',
              style: t.caption.semibold.withColor(c.saffron400),
            ),
          ),
        ),
        Positioned(
          top: s.sm,
          right: s.sm,
          child: _AnimatedBookmarkButton(
            saved: widget.isFavourited,
            onPressed: widget.onToggleFavourite,
          ),
        ),
        Positioned(
          left: s.md,
          right: s.md,
          bottom: s.md,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      venue.name,
                      style: t.h2.withColor(c.onNavy),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${venue.campusLocation} · ${venue.capacity} seats',
                      style: t.caption.withColor(c.onNavyMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (gallery.length > 1)
                _GalleryDots(
                  count: gallery.length,
                  activeIndex: _pageIndex,
                ),
            ],
          ),
        ),
      ],
    );

    final card = Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: r.lgBorder,
        border: Border.all(color: c.line),
        boxShadow: context.elevation.e2,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 3,
              decoration: const BoxDecoration(gradient: AppColors.gradKesari),
            ),
            if (context.isExpanded)
              SizedBox(height: 320, child: photoStack)
            else
              AspectRatio(aspectRatio: aspect, child: photoStack),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      venue.halfDayRatePaise > 0
                          ? 'from ${formatInrFromPaise(venue.halfDayRatePaise)} / half day + GST'
                          : 'from ${formatInrFromPaise(venue.fullDayRatePaise)} / full day + GST',
                      style: t.bodyLarge.semibold.tabular.withColor(c.brassInk),
                    ),
                  ),
                  if (venue.availableOnSelectedDate)
                    Padding(
                      padding: EdgeInsets.only(right: s.sm),
                      child: Text(
                        'Available',
                        style: t.caption.semibold.withColor(c.brassInk),
                      ),
                    ),
                  AppRating(
                    score: venue.rating,
                    reviewCount: venue.reviewCount,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return card;
  }
}

class _ExploreVenueTile extends StatefulWidget {
  const _ExploreVenueTile({
    required this.venue,
    required this.useFakeApi,
    required this.isFavourited,
    required this.animateEntrance,
    required this.staggerDelay,
    required this.onToggleFavourite,
    required this.onTap,
    this.originBaseUrl,
  });

  final VenueSummaryDto venue;
  final bool useFakeApi;
  final String? originBaseUrl;
  final bool isFavourited;
  final bool animateEntrance;
  final Duration staggerDelay;
  final VoidCallback onToggleFavourite;
  final VoidCallback onTap;

  @override
  State<_ExploreVenueTile> createState() => _ExploreVenueTileState();
}

class _ExploreVenueTileState extends State<_ExploreVenueTile> {
  final PageController _pageController = PageController();
  int _pageIndex = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;
    final venue = widget.venue;
    final gallery = VenueMediaResolver.buildVenueGallery(
      slug: venue.slug,
      name: venue.name,
      category: venue.category,
      originBaseUrl: widget.originBaseUrl,
      coverMedia: venue.coverMedia,
      useFakeApi: widget.useFakeApi,
    );

    final card = Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: r.mdBorder,
        border: Border.all(color: c.line),
        boxShadow: context.elevation.e1,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: 3 / 2,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PageView.builder(
                    controller: _pageController,
                    itemCount: gallery.length,
                    onPageChanged: (i) => setState(() => _pageIndex = i),
                    itemBuilder: (context, index) => SjbNetworkImage.fromMedia(
                      gallery[index],
                      logicalWidth: 460,
                      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [c.scrimTop, c.scrimBottom],
                        stops: const [0.5, 1.0],
                      ),
                    ),
                  ),
                  if (venue.bookingMode == BookingMode.instant)
                    Positioned(
                      top: s.sm,
                      left: s.sm,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: s.xs,
                          vertical: s.xxs,
                        ),
                        decoration: BoxDecoration(
                          color: c.navy900.withValues(alpha: 0.88),
                          borderRadius: r.smBorder,
                        ),
                        child: Text(
                          'Instant book',
                          style: t.caption.withColor(c.brass500),
                        ),
                      ),
                    ),
                  Positioned(
                    top: s.xs,
                    right: s.xs,
                    child: _AnimatedBookmarkButton(
                      saved: widget.isFavourited,
                      onPressed: widget.onToggleFavourite,
                    ),
                  ),
                  if (gallery.length > 1)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: s.xs,
                      child: Center(
                        child: _GalleryDots(
                          count: gallery.length,
                          activeIndex: _pageIndex,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.all(s.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          venue.name,
                          style: t.h3,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      SizedBox(width: s.xs),
                      AppRating(score: venue.rating),
                    ],
                  ),
                  SizedBox(height: s.xxs),
                  Text(
                    '${venue.campusLocation} · ${venue.capacity} seats',
                    style: t.caption.withColor(c.inkMuted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: s.xs),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          venue.halfDayRatePaise > 0
                              ? 'from ${formatInrFromPaise(venue.halfDayRatePaise)} / half day + GST'
                              : 'from ${formatInrFromPaise(venue.fullDayRatePaise)} / full day + GST',
                          style: t.body.semibold.tabular.withColor(c.brassInk),
                        ),
                      ),
                      if (venue.availableOnSelectedDate)
                        Text(
                          'Available on selected date',
                          style: t.caption.semibold.withColor(c.brassInk),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (!widget.animateEntrance) return card;
    return ScrollReveal(
      delay: widget.staggerDelay,
      child: card,
    );
  }
}

class _GalleryDots extends StatelessWidget {
  const _GalleryDots({
    required this.count,
    required this.activeIndex,
  });

  final int count;
  final int activeIndex;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: context.motion.fast,
            margin: const EdgeInsets.symmetric(horizontal: 2.5),
            width: i == activeIndex ? 14 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == activeIndex
                  ? c.brass500
                  : c.onNavy.withValues(alpha: 0.55),
              borderRadius: context.radii.fullBorder,
            ),
          ),
      ],
    );
  }
}

class _AnimatedBookmarkButton extends StatefulWidget {
  const _AnimatedBookmarkButton({
    required this.saved,
    required this.onPressed,
  });

  final bool saved;
  final VoidCallback onPressed;

  @override
  State<_AnimatedBookmarkButton> createState() =>
      _AnimatedBookmarkButtonState();
}

class _AnimatedBookmarkButtonState extends State<_AnimatedBookmarkButton> {
  double _scale = 1;

  void _handleTap() {
    HapticFeedback.selectionClick();
    setState(() => _scale = 1.18);
    widget.onPressed();
    Future<void>.delayed(context.motion.fast, () {
      if (mounted) {
        setState(() => _scale = 1.0);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AnimatedScale(
      scale: _scale,
      duration: context.motion.fast,
      curve: context.motion.curveStandard,
      child: AppIconButton(
        icon: AppIcons.bookmark,
        tooltip: widget.saved ? 'Remove from saved venues' : 'Save venue',
        color: widget.saved ? c.navy950 : c.onNavy,
        backgroundColor:
            widget.saved ? c.brass500 : c.navy900.withValues(alpha: 0.72),
        borderColor: widget.saved ? c.brass500 : c.lineOnDark,
        onPressed: _handleTap,
      ),
    );
  }
}
