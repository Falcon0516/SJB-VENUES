import 'dart:async';

import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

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
}
