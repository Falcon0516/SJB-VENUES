import 'dart:convert';
import 'dart:io';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/auth/presentation/login_page.dart';

class _TestHttpOverrides extends HttpOverrides {}

class _FakeGoogleClient implements GoogleOAuthSignInClient {
  _FakeGoogleClient(this._onSignIn);

  final Future<GoogleOAuthTokens> Function(String clientId) _onSignIn;
  final List<String> seenClientIds = <String>[];
  bool signOutCalled = false;

  @override
  Future<GoogleOAuthTokens> signIn({required String clientId}) {
    seenClientIds.add(clientId);
    return _onSignIn(clientId);
  }

  @override
  Future<void> signOut() async {
    signOutCalled = true;
  }
}

void main() {
  group('LoginPage back navigation & PopScope', () {
    Future<GoRouter> pumpRouterLogin(
      WidgetTester tester, {
      required String initialLocation,
      required Size screenSize,
    }) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      late GoRouter router;
      router = GoRouter(
        initialLocation: initialLocation,
        routes: [
          GoRoute(
            path: '/explore',
            builder: (_, __) => const Scaffold(body: Text('EXPLORE_LANDING')),
          ),
          GoRoute(
            path: '/venues/:slug',
            builder: (_, state) => Scaffold(
              body: Text('VENUE:${state.pathParameters['slug']}'),
            ),
          ),
          GoRoute(
            path: '/login',
            builder: (_, state) => LoginPage(
              fromLocation: state.uri.queryParameters['from'],
            ),
          ),
        ],
      );

      tester.view.physicalSize = screenSize;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets('desktop expanded LoginPage shows Back button and escapes protected redirect to /explore',
        (tester) async {
      await pumpRouterLogin(
        tester,
        initialLocation: '/login?from=%2Fbookings',
        screenSize: const Size(1280, 900),
      );

      expect(find.text('Continue with Google'), findsOneWidget);
      final backFinder = find.text('Back');
      expect(backFinder, findsOneWidget);

      await tester.tap(backFinder);
      await tester.pumpAndSettle();
      expect(find.text('EXPLORE_LANDING'), findsOneWidget);
    });

    testWidgets('compact mobile LoginPage shows Back icon button and PopScope prevents exiting app',
        (tester) async {
      await pumpRouterLogin(
        tester,
        initialLocation: '/login?from=%2Fbookings',
        screenSize: const Size(390, 844),
      );

      expect(find.byTooltip('Back'), findsOneWidget);

      // Simulate Android system back while on root /login -> PopScope intercepts and opens /explore.
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      await nav.maybePop();
      await tester.pumpAndSettle();
      expect(find.text('EXPLORE_LANDING'), findsOneWidget);
    });

    testWidgets('LoginPage Back button returns to public target /venues/:slug when provided',
        (tester) async {
      await pumpRouterLogin(
        tester,
        initialLocation: '/login?from=%2Fvenues%2Fmain-auditorium',
        screenSize: const Size(390, 844),
      );

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('VENUE:main-auditorium'), findsOneWidget);
    });

    testWidgets(
        'LoginPage header fits tightly without excess space and full login card is visible without scrolling',
        (tester) async {
      for (final viewport in const [
        Size(1280, 720),
        Size(1366, 768),
        Size(1440, 900),
      ]) {
        await pumpRouterLogin(
          tester,
          initialLocation: '/login',
          screenSize: viewport,
        );
        expect(tester.takeException(), isNull);
        final headerFinder = find
            .ancestor(
              of: find.text('SJB INSTITUTE OF TECHNOLOGY'),
              matching: find.byType(DecoratedBox),
            )
            .first;
        final headerRect = tester.getRect(headerFinder);
        expect(headerRect.height, lessThanOrEqualTo(104.0));

        final privacyRect = tester.getRect(find.text('Privacy notice'));
        expect(privacyRect.bottom, lessThanOrEqualTo(viewport.height));
      }

      // Mobile compact header keeps all 5 logos in one tight row.
      await pumpRouterLogin(
        tester,
        initialLocation: '/login',
        screenSize: const Size(390, 844),
      );
      expect(tester.takeException(), isNull);
      final logosRowRect = tester.getRect(find.byType(SjbHeritageLogosRow));
      expect(logosRowRect.height, lessThanOrEqualTo(56.0));
    });
  });

  group('GoogleOAuthIdentityProvider', () {
    test('loads server client_id, calls GoogleSignIn client, and exchanges token on /auth/google',
        () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);

      Map<String, dynamic>? receivedPost;
      server.listen((HttpRequest req) async {
        req.response.persistentConnection = false;
        if (req.uri.path == '/api/v1/auth/google/config') {
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'enabled': true,
                'client_id': 'server-oauth-client.apps.googleusercontent.com',
              }),
            );
          await req.response.close();
          return;
        }
        if (req.uri.path == '/api/v1/auth/google') {
          final raw = await utf8.decoder.bind(req).join();
          receivedPost = (jsonDecode(raw) as Map).cast<String, dynamic>();
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'access_token': 'acc_google_123',
                'refresh_token': 'ref_google_123',
                'expires_at': '2026-12-31T00:00:00Z',
                'needs_password_setup': true,
                'user': {
                  'id': 'usr-google-1',
                  'name': 'Priya Google',
                  'email': 'priya@example.com',
                  'role_type': 'renter',
                  'renter_type': 'external_organisation',
                  'is_verified': true,
                  'locale': 'en',
                },
              }),
            );
          await req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });

      final prevOverrides = HttpOverrides.current;
      HttpOverrides.global = _TestHttpOverrides();
      addTearDown(() => HttpOverrides.global = prevOverrides);

      const liveEnv = AppEnv(
        apiBaseUrl: 'http://127.0.0.1',
        environment: AppEnvMode.local,
        authMode: AuthMode.dev,
        useFakeApi: false,
      );
      final dio = DioFactory.create(
        ApiConfig(baseUrl: 'http://127.0.0.1:${server.port}/api/v1', useFakeApi: false),
      );
      final repo = HttpAuthRepository(authDio: dio);
      final fakeGoogle = _FakeGoogleClient(
        (_) async => const GoogleOAuthTokens(
          idToken: 'eyJhbGciOiJSUzI1NiJ9.payload.sig',
          displayName: 'Priya Google',
        ),
      );
      final identity = GoogleOAuthIdentityProvider(
        authRepository: repo,
        env: liveEnv,
        signInClient: fakeGoogle,
      );

      final res = await identity.signInWithGoogle(
        emailHint: 'ignored@example.com',
        renterType: RenterType.externalOrganisation,
      );
      expect(res.isOk, isTrue);
      expect(fakeGoogle.seenClientIds, ['server-oauth-client.apps.googleusercontent.com']);
      expect(receivedPost, {
        'id_token': 'eyJhbGciOiJSUzI1NiJ9.payload.sig',
        'renter_type': 'external_organisation',
        'name': 'Priya Google',
      });

      await identity.signOut();
      expect(fakeGoogle.signOutCalled, isTrue);
    });

    test('maps canceled Google sign-in without falling back to dev account', () async {
      final repo = FakeApi();
      final fakeGoogle = _FakeGoogleClient(
        (_) async => throw const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
          description: 'User closed dialog',
        ),
      );
      const liveEnv = AppEnv(
        apiBaseUrl: 'http://127.0.0.1:8000/api/v1',
        environment: AppEnvMode.production,
        authMode: AuthMode.firebase,
        useFakeApi: false,
        googleOauthClientId: 'prod-web-client.apps.googleusercontent.com',
      );
      final identity = GoogleOAuthIdentityProvider(
        authRepository: repo,
        env: liveEnv,
        signInClient: fakeGoogle,
      );

      final res = await identity.signInWithGoogle(emailHint: 'unused@example.com');
      expect(res.isErr, isTrue);
      expect(res.errorOrNull?.message, 'Google sign-in was cancelled.');
    });

    test('surfaces Play Services SHA-1 / OAuth config diagnostics instead of cancelled when error [28444] occurs',
        () async {
      final repo = FakeApi();
      final fakeGoogle = _FakeGoogleClient(
        (_) async => throw const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
          description: '[28444] Developer console is not set up correctly.',
        ),
      );
      const liveEnv = AppEnv(
        apiBaseUrl: 'http://127.0.0.1:8000/api/v1',
        environment: AppEnvMode.production,
        authMode: AuthMode.firebase,
        useFakeApi: false,
        googleOauthClientId: 'prod-web-client.apps.googleusercontent.com',
      );
      final identity = GoogleOAuthIdentityProvider(
        authRepository: repo,
        env: liveEnv,
        signInClient: fakeGoogle,
      );

      final res = await identity.signInWithGoogle(emailHint: 'unused@example.com');
      expect(res.isErr, isTrue);
      expect(
        res.errorOrNull?.message,
        contains('edu.sjbit.venuehub.venue_booking_app'),
      );
      expect(res.errorOrNull?.message, contains('SHA-1'));
    });

    test('surfaces Play Services cooldown and provider configuration errors clearly',
        () async {
      final repo = FakeApi();
      const liveEnv = AppEnv(
        apiBaseUrl: 'http://127.0.0.1:8000/api/v1',
        environment: AppEnvMode.production,
        authMode: AuthMode.firebase,
        useFakeApi: false,
        googleOauthClientId: 'prod-web-client.apps.googleusercontent.com',
      );

      final cooldownIdentity = GoogleOAuthIdentityProvider(
        authRepository: repo,
        env: liveEnv,
        signInClient: _FakeGoogleClient(
          (_) async => throw const GoogleSignInException(
            code: GoogleSignInExceptionCode.canceled,
            description:
                '[28436] Caller has been temporarily blocked due to too many canceled sign-in prompts.',
          ),
        ),
      );
      final cooldownRes =
          await cooldownIdentity.signInWithGoogle(emailHint: 'unused@example.com');
      expect(cooldownRes.isErr, isTrue);
      expect(cooldownRes.errorOrNull?.message, contains('temporarily blocked'));

      final providerIdentity = GoogleOAuthIdentityProvider(
        authRepository: repo,
        env: liveEnv,
        signInClient: _FakeGoogleClient(
          (_) async => throw const GoogleSignInException(
            code: GoogleSignInExceptionCode.providerConfigurationError,
            description: 'Credential provider unavailable',
          ),
        ),
      );
      final providerRes =
          await providerIdentity.signInWithGoogle(emailHint: 'unused@example.com');
      expect(providerRes.isErr, isTrue);
      expect(providerRes.errorOrNull?.message, contains('Credential Manager'));
    });
  });
}
