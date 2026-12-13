import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _QueuedMockAdapter implements HttpClientAdapter {
  _QueuedMockAdapter();

  int protectedCallCount = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == '/protected') {
      protectedCallCount += 1;
      final authHeader = options.headers['Authorization'] as String?;
      if (authHeader == 'Bearer new_access_token') {
        return ResponseBody.fromString('{"ok":true}', 200);
      }
      return ResponseBody.fromString(
        '{"code":"UNAUTHENTICATED","message":"Expired"}',
        401,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    return ResponseBody.fromString('{}', 200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('AuthRefreshInterceptor', () {
    test('coalesces parallel 401 requests into a single refresh call and retries',
        () async {
      final storage = MemoryTokenStorage(
        initial: const StoredTokens(
          accessToken: 'expired_token',
          refreshToken: 'valid_refresh',
        ),
      );
      final dio = Dio(BaseOptions(baseUrl: 'https://test.local'))
        ..httpClientAdapter = _QueuedMockAdapter();

      var refreshCalls = 0;
      var logoutCalls = 0;

      dio.interceptors.add(
        AuthRefreshInterceptor(
          dio: dio,
          storage: storage,
          onRefreshToken: (refresh) async {
            refreshCalls += 1;
            await Future<void>.delayed(const Duration(milliseconds: 25));
            return const StoredTokens(
              accessToken: 'new_access_token',
              refreshToken: 'rotated_refresh',
            );
          },
          onRefreshFailed: () async {
            logoutCalls += 1;
          },
        ),
      );

      final responses = await Future.wait([
        dio.get<dynamic>('/protected'),
        dio.get<dynamic>('/protected'),
        dio.get<dynamic>('/protected'),
      ]);

      expect(refreshCalls, 1);
      expect(logoutCalls, 0);
      expect(responses.every((r) => r.statusCode == 200), isTrue);
      expect(await storage.readAccessToken(), 'new_access_token');
      expect(await storage.readRefreshToken(), 'rotated_refresh');
    });

    test('triggers logout and clears storage when refresh fails', () async {
      final storage = MemoryTokenStorage(
        initial: const StoredTokens(
          accessToken: 'expired_token',
          refreshToken: 'bad_refresh',
        ),
      );
      final dio = Dio(BaseOptions(baseUrl: 'https://test.local'))
        ..httpClientAdapter = _QueuedMockAdapter();

      var logoutCalls = 0;
      dio.interceptors.add(
        AuthRefreshInterceptor(
          dio: dio,
          storage: storage,
          onRefreshToken: (_) async => null,
          onRefreshFailed: () async {
            logoutCalls += 1;
          },
        ),
      );

      await expectLater(
        () => dio.get<dynamic>('/protected'),
        throwsA(isA<DioException>()),
      );

      expect(logoutCalls, 1);
      expect(await storage.readAccessToken(), isNull);
      expect(await storage.readRefreshToken(), isNull);
    });
  });

  group('AuthController & route guards', () {
    test('staff 2FA loads permissions and AuthRouteGuards checks permissions',
        () async {
      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(authControllerProvider.notifier);
      final challengeOk = await controller.signInStaff(
        email: 'principal@sjbit.local',
        password: 'Password123!',
      );
      expect(challengeOk, isTrue);
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.twoFactorPending,
      );

      final verified = await controller.verifyStaffTwoFactor('000000');
      expect(verified, isTrue);

      final state = container.read(authControllerProvider);
      expect(state.isStaff, isTrue);
      expect(state.hasPermission(PermissionCode.bookingsApprove), isTrue);
      expect(state.hasPermission(PermissionCode.configTaxInvoice), isFalse);
    });

    testWidgets('AuthRouteGuards enforces auth, staff, and permission checks in GoRouter',
        (tester) async {
      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
        ],
      );
      addTearDown(container.dispose);

      final router = GoRouter(
        initialLocation: '/admin/pricing',
        refreshListenable: container.read(authRefreshListenableProvider),
        redirect: (context, state) {
          final auth = container.read(authControllerProvider);
          if (state.matchedLocation == '/login' ||
              state.matchedLocation == '/forbidden') {
            return null;
          }
          if (state.matchedLocation == '/admin/pricing') {
            return AuthRouteGuards.requiresPermission(
              auth,
              state,
              PermissionCode.pricingEdit,
            );
          }
          if (state.matchedLocation == '/admin/audit') {
            return AuthRouteGuards.requiresAnyPermission(
              auth,
              state,
              const [PermissionCode.auditView, PermissionCode.rolesManage],
            );
          }
          return null;
        },
        routes: [
          GoRoute(
            path: '/login',
            builder: (_, __) => const Text('LoginScreen'),
          ),
          GoRoute(
            path: '/forbidden',
            builder: (_, __) => const Text('ForbiddenScreen'),
          ),
          GoRoute(
            path: '/admin/pricing',
            builder: (_, __) => const Text('PricingScreen'),
          ),
          GoRoute(
            path: '/admin/audit',
            builder: (_, __) => const Text('AuditScreen'),
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      expect(find.text('LoginScreen'), findsOneWidget);

      // Sign in as Principal (has audit.view, does NOT have pricing.edit)
      final ctrl = container.read(authControllerProvider.notifier);
      await ctrl.signInStaff(
        email: 'principal@sjbit.local',
        password: 'Password123!',
      );
      await ctrl.verifyStaffTwoFactor('000000');

      router.go('/admin/pricing');
      await tester.pumpAndSettle();
      expect(find.text('ForbiddenScreen'), findsOneWidget);

      router.go('/admin/audit');
      await tester.pumpAndSettle();
      expect(find.text('AuditScreen'), findsOneWidget);
    });
  });

  group('Multi-app session isolation', () {
    test(
        'SecureTokenStorage isolates renter and staff refresh keys on Web without collision',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final renterStorage = SecureTokenStorage(
        namespace: 'renter',
        isWebOverride: true,
      );
      final staffStorage = SecureTokenStorage(
        namespace: 'staff',
        isWebOverride: true,
      );

      expect(renterStorage.refreshStorageKey, 'sjb_renter_refresh_token');
      expect(staffStorage.refreshStorageKey, 'sjb_staff_refresh_token');
      expect(renterStorage.accessStorageKey, 'sjb_renter_access_token');
      expect(staffStorage.accessStorageKey, 'sjb_staff_access_token');

      await renterStorage.saveTokens(
        const StoredTokens(
          accessToken: 'renter_acc',
          refreshToken: 'renter_ref',
        ),
      );
      await staffStorage.saveTokens(
        const StoredTokens(
          accessToken: 'staff_acc',
          refreshToken: 'staff_ref',
        ),
      );

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('sjb_renter_refresh_token'), 'renter_ref');
      expect(prefs.getString('sjb_staff_refresh_token'), 'staff_ref');
      expect(await renterStorage.readRefreshToken(), 'renter_ref');
      expect(await staffStorage.readRefreshToken(), 'staff_ref');

      await renterStorage.clear();
      expect(await renterStorage.readRefreshToken(), isNull);
      expect(await staffStorage.readRefreshToken(), 'staff_ref');
    });

    test(
        'AuthController(expectedRoleType: renter) rejects staff token in restoreSession without calling logout',
        () async {
      final spyAuthRepo = _SpyAuthRepository();
      final storage = MemoryTokenStorage(
        initial: const StoredTokens(
          accessToken: 'old_staff_acc',
          refreshToken: 'fake_refresh_staff_token_123456',
        ),
      );

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(spyAuthRepo),
          authControllerProvider.overrideWith(
            () => AuthController(
              expectedRoleType: UserRoleType.renter,
              appScope: 'renter',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(authControllerProvider.notifier).restoreSession();

      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.signedOut);
      expect(state.isSignedIn, isFalse);
      expect(state.isRenter, isFalse);
      expect(spyAuthRepo.lastRefreshScope, 'renter');
      expect(spyAuthRepo.logoutCalls, 0);
      expect(await storage.readRefreshToken(), isNull);
      expect(await storage.readAccessToken(), isNull);
    });

    test(
        'AuthController uses expectedRoleTypeProvider/authAppScopeProvider and resetToSignedOutLocally avoids /auth/logout',
        () async {
      final spyAuthRepo = _SpyAuthRepository();
      final storage = MemoryTokenStorage();

      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(spyAuthRepo),
          expectedRoleTypeProvider.overrideWithValue(UserRoleType.staff),
          authAppScopeProvider.overrideWithValue('staff'),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(authControllerProvider.notifier);
      // Backing out of Staff 2FA resets locally without revoking backend session.
      await ctrl.signInStaff(
        email: 'principal@sjbit.local',
        password: 'pw',
      );
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.twoFactorPending,
      );
      ctrl.resetToSignedOutLocally();
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.signedOut,
      );
      expect(spyAuthRepo.logoutCalls, 0);

      // Interactive Google sign-in as renter is rejected when expectedRoleType is staff.
      final ok = await ctrl.signInWithGoogle();
      expect(ok, isFalse);
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.signedOut,
      );
      expect(spyAuthRepo.logoutCalls, 0);
      expect(await storage.readRefreshToken(), isNull);
    });

    testWidgets('AuthRouteGuards.requiresRenter blocks staff and enforces login when required',
        (tester) async {
      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
        ],
      );
      addTearDown(container.dispose);

      final router = GoRouter(
        initialLocation: '/explore',
        refreshListenable: container.read(authRefreshListenableProvider),
        redirect: (context, state) {
          final auth = container.read(authControllerProvider);
          if (state.matchedLocation == '/login') return null;
          return AuthRouteGuards.requiresRenter(
            auth,
            state,
            isLoginRequired: state.matchedLocation == '/bookings',
          );
        },
        routes: [
          GoRoute(
            path: '/login',
            builder: (_, __) => const Text('RenterLogin'),
          ),
          GoRoute(
            path: '/explore',
            builder: (_, __) => const Text('ExplorePage'),
          ),
          GoRoute(
            path: '/bookings',
            builder: (_, __) => const Text('BookingsPage'),
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      expect(find.text('ExplorePage'), findsOneWidget);

      router.go('/bookings');
      await tester.pumpAndSettle();
      expect(find.text('RenterLogin'), findsOneWidget);

      // Sign in as staff -> even public /explore redirects cleanly to /login.
      final ctrl = container.read(authControllerProvider.notifier);
      await ctrl.signInStaff(
        email: 'principal@sjbit.local',
        password: 'pw',
      );
      await ctrl.verifyStaffTwoFactor('000000');
      router.go('/explore');
      await tester.pumpAndSettle();
      expect(find.text('RenterLogin'), findsOneWidget);
    });
  });
}

class _SpyAuthRepository extends FakeApi {
  int logoutCalls = 0;
  String? lastRefreshScope;

  @override
  Future<Result<TokenSessionDto, AppFailure>> refreshSession(
    String refreshToken, {
    String? appScope,
  }) {
    lastRefreshScope = appScope;
    // Intentionally return a staff session even when appScope is 'renter'
    // to exercise AuthController's client-side roleType enforcement.
    return super.refreshSession(refreshToken);
  }

  @override
  Future<Result<void, AppFailure>> logout({String? refreshToken}) async {
    logoutCalls += 1;
    return super.logout(refreshToken: refreshToken);
  }
}
