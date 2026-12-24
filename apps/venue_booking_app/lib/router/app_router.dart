import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/auth/auth.dart';
import 'package:venue_booking_app/features/booking_flow/booking_flow.dart';
import 'package:venue_booking_app/features/bookings/controllers/bookings_controller.dart';
import 'package:venue_booking_app/features/explore/explore.dart';
import 'package:venue_booking_app/features/intro/intro.dart';
import 'package:venue_booking_app/features/notifications/notifications.dart';
import 'package:venue_booking_app/features/profile/controllers/profile_controller.dart';
import 'package:venue_booking_app/features/splash/splash.dart';
import 'package:venue_booking_app/features/venues/domain/venue_media_resolver.dart';
import 'package:venue_booking_app/features/venues/venues.dart';
import 'package:venue_booking_app/l10n/app_localizations.dart';

/// Optional initial location override for widget/integration tests.
final routerInitialLocationProvider = Provider<String>((ref) => '/splash');

/// Foreground background auto-refresh interval for Venue Hub (defaults to 5s).
final renterAutoRefreshIntervalProvider = Provider<Duration?>(
  (ref) => const Duration(seconds: 3),
);

/// Coordinates the 3 px Saffron navigation progress hairline on route transitions (M12).
final topNavProgressControllerProvider =
    Provider<TopNavProgressController>((ref) {
  final controller = TopNavProgressController();
  ref.onDispose(controller.dispose);
  return controller;
});

final renterRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = ref.watch(authRefreshListenableProvider);
  final initialLocation = ref.watch(routerInitialLocationProvider);
  final navProgressController = ref.watch(topNavProgressControllerProvider);

  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: refreshListenable,
    observers: [AppNavigationProgressObserver(navProgressController)],
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final loc = state.matchedLocation;

      if (loc == '/') {
        return '/splash';
      }

      final needsAuth = loc.startsWith('/bookings') ||
          loc.startsWith('/payments') ||
          loc.startsWith('/profile') ||
          loc.startsWith('/notifications');

      if (!loc.startsWith('/login') &&
          !loc.startsWith('/otp') &&
          loc != '/splash' &&
          loc != '/intro' &&
          loc != '/forbidden') {
        final guardRedirect = AuthRouteGuards.requiresRenter(
          auth,
          state,
          isLoginRequired: needsAuth,
        );
        if (guardRedirect != null) {
          return guardRedirect;
        }
      }

      if (loc == '/login' && auth.isRenter) {
        final from = state.uri.queryParameters['from'];
        if (from != null && from.isNotEmpty) {
          return sanitizeAuthReturnRoute(from);
        }
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        pageBuilder: (context, state) => NoTransitionPage<void>(
          key: state.pageKey,
          child: SplashPage(
            fromLocation: state.uri.queryParameters['from'],
          ),
        ),
      ),
      GoRoute(
        path: '/intro',
        pageBuilder: (context, state) => _fadeSlidePage(
          key: state.pageKey,
          child: IntroPage(
            fromLocation: state.uri.queryParameters['from'],
          ),
        ),
      ),
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) => _fadeSlidePage(
          key: state.pageKey,
          child: LoginPage(
            fromLocation: state.uri.queryParameters['from'],
          ),
        ),
      ),
      GoRoute(
        path: '/login/phone',
        pageBuilder: (context, state) => _horizontalStepPage(
          key: state.pageKey,
          child: PhoneLoginPage(
            fromLocation: state.uri.queryParameters['from'],
          ),
        ),
      ),
      GoRoute(
        path: '/login/email',
        pageBuilder: (context, state) => _horizontalStepPage(
          key: state.pageKey,
          child: EmailLoginPage(
            fromLocation: state.uri.queryParameters['from'],
          ),
        ),
      ),
      GoRoute(
        path: '/otp',
        pageBuilder: (context, state) {
          final qp = state.uri.queryParameters;
          return _horizontalStepPage(
            key: state.pageKey,
            child: OtpVerificationPage(
              channel: OtpChannel.fromWire(qp['channel']),
              identifier: qp['identifier'] ?? '',
              renterType: RenterType.fromWire(
                qp['renterType'] ?? RenterType.externalIndividual.wireValue,
              ),
              fromLocation: qp['from'],
            ),
          );
        },
      ),
      GoRoute(
        path: '/set-password',
        pageBuilder: (context, state) => _horizontalStepPage(
          key: state.pageKey,
          child: SetPasswordPage(
            fromLocation: state.uri.queryParameters['from'],
          ),
        ),
      ),
      GoRoute(
        path: '/onboarding/profile',
        pageBuilder: (context, state) => _horizontalStepPage(
          key: state.pageKey,
          child: ProfileOnboardingPage(
            fromLocation: state.uri.queryParameters['from'],
          ),
        ),
      ),
      GoRoute(
        path: '/policies/:key',
        builder: (context, state) => PolicyViewerPage(
          policyKey: state.pathParameters['key'] ?? 'terms',
        ),
      ),
      GoRoute(
        path: '/forbidden',
        builder: (context, state) => _InstitutionalEmblemStatePage(
          child: ForbiddenStateView(
            onBack: () => context.go('/explore'),
          ),
        ),
      ),
      ShellRoute(
        builder: (context, state, child) {
          final router = GoRouter.of(context);
          final l10n = AppLocalizations.of(context);

          return ListenableBuilder(
            listenable: router.routerDelegate,
            builder: (context, _) {
              final config = router.routerDelegate.currentConfiguration;
              final loc = config.isEmpty
                  ? state.matchedLocation
                  : config.last.matchedLocation;
              final idx = switch (loc) {
                '/customise' => 1,
                _ when loc.startsWith('/bookings') => 2,
                _ when loc.startsWith('/profile') => 3,
                _ => 0,
              };
              final hideCompactNav = loc.startsWith('/venues/') ||
                  loc.startsWith('/payments/') ||
                  loc.startsWith('/notifications') ||
                  loc.startsWith('/profile/') ||
                  loc.startsWith('/help');

              return Consumer(
                builder: (context, ref, _) {
                  final user = ref.watch(effectiveRenterUserProvider);
                  final unreadCount =
                      ref.watch(unreadNotificationCountProvider).valueOrNull ??
                          0;

                  final env = ref.watch(appEnvProvider);
                  final brandingLogoRaw = ref
                      .watch(publicSettingsProvider)
                      .valueOrNull
                      ?.branding
                      ?.logoUrl
                      ?.trim();
                  final brandingLogoUrl = (brandingLogoRaw != null &&
                          brandingLogoRaw.isNotEmpty)
                      ? env.normalizeAssetUrl(brandingLogoRaw)
                      : null;

                  return _RenterRealtimeNotificationHost(
                    isSignedIn: user != null,
                    useFakeApi: env.useFakeApi,
                    currentLocation: loc,
                    onOpenNotification: (item) {
                      ref
                          .read(notificationsControllerProvider.notifier)
                          .markRead(item.id);
                      final bookingId = item.bookingId;
                      if (bookingId != null && bookingId.isNotEmpty) {
                        if (item.event == NotificationEvent.approvedPayNow) {
                          context.push(A08Routes.payment(bookingId));
                        } else {
                          context.push(A08Routes.bookingDetail(bookingId));
                        }
                      } else {
                        context.push(A08Routes.notifications);
                      }
                    },
                    child: AdaptiveScaffold(
                      selectedIndex: idx,
                      showNavOnCompact: !hideCompactNav,
                      headerBanner: brandingLogoUrl == null
                          ? null
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                InkWell(
                                  onTap: () => showSjbHeritageSheet(
                                    context,
                                    showKannada:
                                        ref.read(kannadaEnabledProvider),
                                  ),
                                  customBorder: const CircleBorder(),
                                  child: ClipOval(
                                    child: SizedBox(
                                      width: 32,
                                      height: 32,
                                      child: SjbNetworkImage(
                                        url: brandingLogoUrl,
                                        fit: BoxFit.contain,
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(width: context.space.xs),
                                Flexible(
                                  child: InkWell(
                                    onTap: () => showSjbHeritageSheet(
                                      context,
                                      showKannada:
                                          ref.read(kannadaEnabledProvider),
                                    ),
                                    borderRadius: context.radii.smBorder,
                                    child: const BrandWordmark(
                                      size: BrandWordmarkSize.compact,
                                      showRule: false,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                      onHeritageTap: () => showSjbHeritageSheet(
                        context,
                        showKannada: ref.read(kannadaEnabledProvider),
                      ),
                      onDestinationSelected: (next) {
                        switch (next) {
                          case 0:
                            context.go('/explore');
                          case 1:
                            context.go('/customise');
                          case 2:
                            context.go('/bookings');
                          case 3:
                            context.go('/profile');
                        }
                      },
                      topActions: [
                        AppIconButton(
                          icon: AppIcons.bell,
                          tooltip: 'Notifications',
                          badgeCount: unreadCount,
                          onPressed: () => context.push('/notifications'),
                        ),
                        SizedBox(width: context.space.xs),
                        if (user != null)
                          InkWell(
                            onTap: () => context.go('/profile'),
                            borderRadius: context.radii.fullBorder,
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: context.space.xs,
                                vertical: context.space.xxs,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Builder(
                                    builder: (context) {
                                      final profileState =
                                          ref.watch(profileControllerProvider);
                                      final env = ref.watch(appEnvProvider);
                                      return AppAvatar(
                                        name: user.name,
                                        image: VenueMediaResolver
                                            .resolveAvatarProvider(
                                          useFakeApi: env.useFakeApi,
                                          photoUrl:
                                              profileState.profile.avatarUrl,
                                          memoryBytes:
                                              profileState.avatarPreviewBytes,
                                          originBaseUrl: env.originBaseUrl,
                                        ),
                                        size: 32,
                                        verified: user.isVerified,
                                      );
                                    },
                                  ),
                                  SizedBox(width: context.space.xs),
                                  Text(
                                    user.name.split(' ').first,
                                    style: context.text.body.semibold,
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          AppSecondaryButton(
                            label: 'Sign in',
                            leadingIcon: AppIcons.profile,
                            onPressed: () => context.push('/login'),
                          ),
                      ],
                      destinations: [
                        AdaptiveNavDestination(
                          icon: AppIcons.explore,
                          label: l10n.navExplore,
                        ),
                        AdaptiveNavDestination(
                          icon: AppIcons.customise,
                          label: l10n.navCustomise,
                        ),
                        AdaptiveNavDestination(
                          icon: AppIcons.bookings,
                          label: l10n.navBookings,
                        ),
                        AdaptiveNavDestination(
                          icon: AppIcons.profile,
                          label: l10n.navProfile,
                        ),
                      ],
                      body: child,
                    ),
                  );
                },
              );
            },
          );
        },
        routes: [
          GoRoute(
            path: '/explore',
            pageBuilder: (context, state) => NoTransitionPage<void>(
              key: const ValueKey('explore-shell-page'),
              child: ExplorePage(
                initialQueryParams: state.uri.queryParameters,
              ),
            ),
          ),
          GoRoute(
            path: '/venues/:slug',
            pageBuilder: (context, state) {
              final slug = state.pathParameters['slug'] ?? 'main-auditorium';
              final qp = state.uri.queryParameters;
              return _verticalDetailPage(
                key: state.pageKey,
                child: VenueDetailPage(
                  slug: slug,
                  initialDateParam: qp['date'],
                  initialAddonsParam: qp['addons'],
                ),
              );
            },
          ),
          ...buildA08Routes(),
        ],
      ),
    ],
    errorBuilder: (context, state) => _InstitutionalEmblemStatePage(
      child: EmptyStateView(
        title: 'Page not found',
        message:
            'The requested campus venue route could not be located. Return to Explore to continue.',
        actionLabel: 'Back home',
        onAction: () => context.go('/explore'),
      ),
    ),
  );
});

/// Emblem-only institutional state wrapper for Forbidden & 404 routes (UIUX §12.2:
/// zero Swamiji portraits on Forbidden/Error/404 surfaces).
class _InstitutionalEmblemStatePage extends StatelessWidget {
  const _InstitutionalEmblemStatePage({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final emblem = HeritageContent.of(context).emblem;

    return Scaffold(
      backgroundColor: c.ivory50,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(s.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                HeritageMedallion(
                  image: emblem.toImageProvider(),
                  semanticLabel: emblem.semanticLabel,
                  size: 56,
                  isEmblem: true,
                  svgAssetPath: emblem.isSvg ? emblem.resolvedFile : null,
                  package: emblem.package,
                  idleRotate: false,
                ),
                SizedBox(height: s.md),
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

CustomTransitionPage<void> _fadeSlidePage({
  required LocalKey key,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: key,
    child: child,
    transitionsBuilder: (context, animation, _, page) {
      if (context.motionPrefs.reduceMotion) {
        return FadeTransition(opacity: animation, child: page);
      }
      final curved = CurvedAnimation(
        parent: animation,
        curve: context.motion.curveStandard,
      );
      return FadeTransition(opacity: curved, child: page);
    },
  );
}

CustomTransitionPage<void> _horizontalStepPage({
  required LocalKey key,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: key,
    child: child,
    transitionsBuilder: (context, animation, _, page) {
      if (context.motionPrefs.reduceMotion) {
        return FadeTransition(opacity: animation, child: page);
      }
      final curved = CurvedAnimation(
        parent: animation,
        curve: context.motion.curveStandard,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.06, 0),
            end: Offset.zero,
          ).animate(curved),
          child: page,
        ),
      );
    },
  );
}

CustomTransitionPage<void> _verticalDetailPage({
  required LocalKey key,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: key,
    child: child,
    transitionsBuilder: (context, animation, _, page) {
      if (context.motionPrefs.reduceMotion) {
        return FadeTransition(opacity: animation, child: page);
      }
      final curved = CurvedAnimation(
        parent: animation,
        curve: context.motion.curveStandard,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(curved),
          child: page,
        ),
      );
    },
  );
}

/// Manages live SSE + 15-second foreground notification polling while the
/// renter is signed in and displays a crisp non-intrusive top toast/banner
/// when a new approval, confirmation, or broadcast arrives.
class _RenterRealtimeNotificationHost extends ConsumerStatefulWidget {
  const _RenterRealtimeNotificationHost({
    required this.isSignedIn,
    required this.useFakeApi,
    required this.currentLocation,
    required this.onOpenNotification,
    required this.child,
  });

  final bool isSignedIn;
  final bool useFakeApi;
  final String currentLocation;
  final ValueChanged<RenterNotificationItem> onOpenNotification;
  final Widget child;

  @override
  ConsumerState<_RenterRealtimeNotificationHost> createState() =>
      _RenterRealtimeNotificationHostState();
}

class _RenterRealtimeNotificationHostState
    extends ConsumerState<_RenterRealtimeNotificationHost>
    with WidgetsBindingObserver {
  Timer? _bannerTimer;
  Timer? _autoRefreshTimer;
  bool _isForeground = true;
  int _lastShownSeq = 0;
  RenterNotificationItem? _activeBanner;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncRealtimeSubscription();
    _scheduleAutoRefreshTimer();
  }

  @override
  void didUpdateWidget(covariant _RenterRealtimeNotificationHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isSignedIn != widget.isSignedIn ||
        oldWidget.useFakeApi != widget.useFakeApi) {
      _syncRealtimeSubscription();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isForeground = state == AppLifecycleState.resumed;
    _isForeground = isForeground;
    ref
        .read(notificationsControllerProvider.notifier)
        .setForeground(isForeground: isForeground);
    if (isForeground) {
      _refreshVisibleScreens();
    }
  }

  void _scheduleAutoRefreshTimer() {
    _autoRefreshTimer?.cancel();
    final interval = ref.read(renterAutoRefreshIntervalProvider);
    if (interval == null || interval <= Duration.zero) return;
    _autoRefreshTimer =
        Timer.periodic(interval, (_) => _refreshVisibleScreens());
  }

  void _refreshVisibleScreens() {
    if (!mounted || !_isForeground) return;
    final loc = widget.currentLocation.split('?').first;

    ref.invalidate(publicSettingsProvider);

    if (loc.startsWith('/explore') || loc == '/customise') {
      ref
        ..invalidate(exploreFeedProvider)
        ..invalidate(exploreAllActiveVenuesProvider)
        ..invalidate(exploreBannersProvider);
    } else if (loc.startsWith('/venues/')) {
      ref
        ..invalidate(venueDetailProvider)
        ..invalidate(venueAvailabilityProvider)
        ..invalidate(venueLiveQuoteProvider);
    }

    if (widget.isSignedIn) {
      ref
        ..invalidate(upcomingBookingProvider)
        ..invalidate(unreadNotificationCountProvider);
      unawaited(
        ref.read(notificationsControllerProvider.notifier).refreshSilently(),
      );
      if (loc.startsWith('/bookings/')) {
        final bookingId = loc.substring('/bookings/'.length);
        unawaited(
          ref.read(bookingsListControllerProvider.notifier).refreshSilently(),
        );
        if (bookingId.isNotEmpty) {
          unawaited(
            ref
                .read(bookingDetailControllerProvider(bookingId).notifier)
                .refreshSilently(),
          );
        }
      } else if (loc.startsWith('/bookings')) {
        unawaited(
          ref.read(bookingsListControllerProvider.notifier).refreshSilently(),
        );
      } else if (loc.startsWith('/profile')) {
        unawaited(
          ref.read(profileControllerProvider.notifier).refreshSilently(),
        );
      }
    }
  }

  void _syncRealtimeSubscription() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notifier = ref.read(notificationsControllerProvider.notifier);
      if (widget.isSignedIn && !widget.useFakeApi) {
        notifier.startRealtimeSync(
          onRemoteChange: () {
            if (mounted) {
              _refreshVisibleScreens();
            }
          },
        );
      } else {
        notifier.stopRealtimeSync();
      }
    });
  }

  void _showBanner(RenterNotificationItem item, int seq) {
    _bannerTimer?.cancel();
    setState(() {
      _lastShownSeq = seq;
      _activeBanner = item;
    });
    _bannerTimer = Timer(const Duration(seconds: 5), _dismissBanner);
  }

  void _dismissBanner() {
    _bannerTimer?.cancel();
    _bannerTimer = null;
    if (mounted && _activeBanner != null) {
      setState(() => _activeBanner = null);
    }
    ref.read(notificationsControllerProvider.notifier).dismissBanner();
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _autoRefreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<Duration?>(renterAutoRefreshIntervalProvider, (prev, next) {
      if (prev != next) _scheduleAutoRefreshTimer();
    });
    ref.listen<NotificationsState>(notificationsControllerProvider,
        (prev, next) {
      final banner = next.incomingBanner;
      if (banner != null && next.bannerSeq > _lastShownSeq) {
        _showBanner(banner, next.bannerSeq);
      }
    });

    final banner = _activeBanner;
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Stack(
      children: [
        widget.child,
        if (banner != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(s.md, s.sm, s.md, 0),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Material(
                      color: c.navy900,
                      elevation: 6,
                      borderRadius: r.mdBorder,
                      child: InkWell(
                        borderRadius: r.mdBorder,
                        onTap: () {
                          final tapped = banner;
                          _dismissBanner();
                          widget.onOpenNotification(tapped);
                        },
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: s.md,
                            vertical: s.sm,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: r.mdBorder,
                            border: Border.all(color: c.brass500),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: c.navy700,
                                  borderRadius: r.smBorder,
                                ),
                                child: Center(
                                  child: AppIcon(
                                    AppIcons.bell,
                                    size: 16,
                                    color: c.brass500,
                                  ),
                                ),
                              ),
                              SizedBox(width: s.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      banner.title.isNotEmpty
                                          ? banner.title
                                          : 'New notification',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          t.body.semibold.withColor(c.onNavy),
                                    ),
                                    if (banner.body.trim().isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        banner.body.trim(),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            t.caption.withColor(c.onNavyMuted),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              SizedBox(width: s.xs),
                              AppIconButton(
                                icon: AppIcons.close,
                                tooltip: 'Dismiss',
                                size: 16,
                                color: c.onNavyMuted,
                                onPressed: _dismissBanner,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
