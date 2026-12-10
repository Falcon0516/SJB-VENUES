import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/l10n/app_localizations.dart';

final renterRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = ref.watch(authRefreshListenableProvider);

  return GoRouter(
    initialLocation: '/explore',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final loc = state.matchedLocation;
      final needsAuth = loc.startsWith('/bookings') || loc.startsWith('/profile');
      if (needsAuth) {
        return AuthRouteGuards.requiresAuth(auth, state);
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        pageBuilder: (context, state) => NoTransitionPage(
          child: Scaffold(
            body: SplashSequence(
              onComplete: () => context.go('/explore'),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const _PlaceholderLoginPage(),
      ),
      GoRoute(
        path: '/forbidden',
        builder: (context, state) => Scaffold(
          body: Center(
            child: ForbiddenStateView(
              onBack: () => context.go('/explore'),
            ),
          ),
        ),
      ),
      ShellRoute(
        builder: (context, state, child) {
          final loc = state.matchedLocation;
          final idx = switch (loc) {
            '/customise' => 1,
            '/bookings' => 2,
            '/profile' => 3,
            _ => 0,
          };
          final l10n = AppLocalizations.of(context);
          return AdaptiveScaffold(
            selectedIndex: idx,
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
          );
        },
        routes: [
          GoRoute(
            path: '/explore',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: _PlaceholderExplorePage(),
            ),
          ),
          GoRoute(
            path: '/venues/:slug',
            pageBuilder: (context, state) {
              final slug = state.pathParameters['slug'] ?? 'main-auditorium';
              return CustomTransitionPage<void>(
                key: state.pageKey,
                child: _PlaceholderVenuePage(slug: slug),
                transitionsBuilder: (ctx, anim, sec, child) =>
                    FadeTransition(opacity: anim, child: child),
              );
            },
          ),
          GoRoute(
            path: '/customise',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: _PlaceholderSectionPage(
                title: 'Plan your event',
                description:
                    'Guided customiser and natural-language venue matching wired to FakeApi.',
              ),
            ),
          ),
          GoRoute(
            path: '/bookings',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: _PlaceholderSectionPage(
                title: 'Your bookings',
                description: 'Upcoming passes, pending requests, and receipts.',
              ),
            ),
          ),
          GoRoute(
            path: '/bookings/:id',
            builder: (context, state) => _PlaceholderSectionPage(
              title: 'Booking ${state.pathParameters['id']}',
              description: 'Booking timeline, QR pass, and payment details.',
            ),
          ),
          GoRoute(
            path: '/profile',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: _PlaceholderSectionPage(
                title: 'Organisation & profile',
                description: 'Billing details, uploaded documents, and preferences.',
              ),
            ),
          ),
        ],
      ),
    ],
  );
});

class _PlaceholderExplorePage extends ConsumerWidget {
  const _PlaceholderExplorePage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.space;
    final venuesFuture = ref.watch(venuesRepositoryProvider).listVenues();

    return FutureBuilder(
      future: venuesFuture,
      builder: (context, snapshot) {
        final venues = snapshot.data?.getOrNull?.items ?? const <VenueSummaryDto>[];
        return ListView(
          padding: EdgeInsets.fromLTRB(s.lg, s.lg, s.lg, s.huge),
          children: [
            PageHeader(
              title: AppLocalizations.of(context).appTitle,
              description: AppLocalizations.of(context).brandTagline,
              primaryAction: AppSecondaryButton(
                label: 'Play Splash',
                leadingIcon: AppIcons.video,
                onPressed: () => context.go('/splash'),
              ),
            ),
            if (snapshot.connectionState == ConnectionState.waiting)
              const ResponsiveGrid(
                children: [
                  VenueCardSkeleton(),
                  VenueCardSkeleton(),
                  VenueCardSkeleton(),
                ],
              )
            else if (venues.isEmpty)
              EmptyStateView(
                title: AppLocalizations.of(context).emptyVenuesTitle,
                message: AppLocalizations.of(context).emptyVenuesBody,
              )
            else
              ResponsiveGrid(
                children: [
                  for (final v in venues)
                    VenueCard(
                      name: v.name,
                      campusLocation: v.campusLocation,
                      capacity: v.capacity,
                      hourlyRatePaise: v.hourlyRatePaise,
                      rating: v.rating,
                      isInstantBook: v.bookingMode == BookingMode.instant,
                      availableOnSelectedDate: v.availableOnSelectedDate,
                      image: SjbNetworkImage.fromMedia(
                        v.coverMedia,
                        logicalWidth: 360,
                        devicePixelRatio:
                            MediaQuery.devicePixelRatioOf(context),
                      ),
                      onTap: () => context.go('/venues/${v.slug}'),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _PlaceholderVenuePage extends ConsumerWidget {
  const _PlaceholderVenuePage({required this.slug});
  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.space;
    return FutureBuilder(
      future: ref.watch(venuesRepositoryProvider).getVenueBySlug(slug),
      builder: (context, snapshot) {
        final detail = snapshot.data?.getOrNull;
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Padding(
            padding: EdgeInsets.all(s.lg),
            child: const VenueCardSkeleton(),
          );
        }
        if (detail == null) {
          return ErrorStateView(
            onRetry: () => context.go('/explore'),
            retryLabel: 'Back to Explore',
          );
        }
        return ListView(
          padding: EdgeInsets.all(s.lg),
          children: [
            PageHeader(
              title: detail.summary.name,
              description: detail.summary.campusLocation,
              primaryAction: AppSecondaryButton(
                label: 'Back',
                leadingIcon: AppIcons.back,
                onPressed: () => context.go('/explore'),
              ),
            ),
            LinenCard(
              child: Text(detail.description, style: context.text.bodyLarge),
            ),
          ],
        );
      },
    );
  }
}

class _PlaceholderSectionPage extends StatelessWidget {
  const _PlaceholderSectionPage({
    required this.title,
    required this.description,
  });

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    return ListView(
      padding: EdgeInsets.all(s.lg),
      children: [
        PageHeader(title: title, description: description),
        const LinenCard(
          child: EmptyStateView(
            title: 'Foundation ready',
            message:
                'Design system, core formatters, dynamic forms, auth, and FakeApi are wired.',
            icon: AppIcons.checkCircle,
          ),
        ),
      ],
    );
  }
}

class _PlaceholderLoginPage extends ConsumerWidget {
  const _PlaceholderLoginPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.space;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: EdgeInsets.all(s.lg),
            child: LinenCard(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const BrandWordmark(showMark: true),
                  SizedBox(height: s.lg),
                  Text('Welcome', style: context.text.h1),
                  SizedBox(height: s.xs),
                  Text(
                    'Sign in to view your bookings and saved documents.',
                    style: context.text.body,
                  ),
                  SizedBox(height: s.lg),
                  AppPrimaryButton(
                    label: 'Continue with Dev Google (FakeApi)',
                    expanded: true,
                    onPressed: () async {
                      await ref
                          .read(authControllerProvider.notifier)
                          .signInWithGoogle();
                      if (context.mounted) context.go('/explore');
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
