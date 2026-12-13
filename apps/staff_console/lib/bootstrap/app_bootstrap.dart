import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final staffThemeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.light);

final staffMotionPreferencesProvider = StateProvider<MotionPreferences>(
  (ref) => const MotionPreferences(),
);

final staffSharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('Must be overridden in bootstrap'),
);

/// Prefix all Staff Console SharedPreferences keys with `sjb.staff.*` so web
/// localStorage never collides with the Renter app.
String staffPrefKey(String key) =>
    key.startsWith('sjb.staff.') ? key : 'sjb.staff.$key';

/// Provider overrides guaranteeing strict Staff Console session isolation.
List<Override> buildStaffSessionIsolationOverrides() => [
      tokenStorageProvider.overrideWithValue(
        SecureTokenStorage(namespace: 'staff'),
      ),
      expectedRoleTypeProvider.overrideWithValue(UserRoleType.staff),
      authAppScopeProvider.overrideWithValue('staff'),
    ];

/// Shared Staff Console bootstrapper: zone error handling, env, auth restoration,
/// and FakeApi/live API container initialization.
Future<void> runStaffConsoleBootstrap({
  required Widget Function() appBuilder,
}) async {
  const logger = AppLogger(tag: 'StaffBootstrap');

  await runZonedGuarded<Future<void>>(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      FlutterError.onError = (details) {
        logger.error(
          'Unhandled Staff Console Flutter error',
          details.exception,
          details.stack,
        );
        FlutterError.presentError(details);
      };

      PlatformDispatcher.instance.onError = (error, stack) {
        logger.error('Unhandled Staff Console platform error', error, stack);
        return true;
      };

      final env = AppEnv.fromDartDefines();
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          ...buildStaffSessionIsolationOverrides(),
          appEnvProvider.overrideWithValue(env),
          staffSharedPreferencesProvider.overrideWithValue(prefs),
          dioProvider.overrideWith((ref) {
            final dio = DioFactory.create(ref.watch(apiConfigProvider));
            dio.interceptors.insert(
              0,
              AuthRefreshInterceptor(
                dio: dio,
                storage: ref.watch(tokenStorageProvider),
                onRefreshToken: (refreshToken) async {
                  final res = await ref
                      .read(authRepositoryProvider)
                      .refreshSession(
                        refreshToken,
                        appScope: ref.read(authAppScopeProvider),
                      );
                  return res.fold(
                    ok: (session) => StoredTokens(
                      accessToken: session.accessToken,
                      refreshToken: session.refreshToken,
                    ),
                    err: (_) => null,
                  );
                },
                onRefreshFailed: () =>
                    ref.read(authControllerProvider.notifier).logout(),
              ),
            );
            return dio;
          }),
        ],
      );

      await container
          .read(authControllerProvider.notifier)
          .restoreSession(expectStaff: true);

      // Default demo staff session in FakeApi mode so the placeholder home renders immediately
      if (env.useFakeApi && !container.read(authControllerProvider).isStaff) {
        final auth = container.read(authControllerProvider.notifier);
        await auth.signInStaff(
          email: 'principal@sjbit.edu.in',
          password: 'demo-local-password',
        );
        await auth.verifyStaffTwoFactor('000000');
      }

      runApp(
        UncontrolledProviderScope(
          container: container,
          child: appBuilder(),
        ),
      );
    },
    (error, stack) {
      logger.error('Uncaught Staff Console zone exception', error, stack);
    },
  );
}

/// Maps a Riverpod [AsyncValue] cleanly into shared design-system loading,
/// empty, forbidden, offline, error, and data widgets.
class StaffAsyncView<T> extends StatelessWidget {
  const StaffAsyncView({
    required this.value,
    required this.data,
    this.loading,
    this.isEmpty,
    this.emptyTitle = 'You are all caught up',
    this.emptyMessage = 'No records match your current view.',
    this.onRetry,
    super.key,
  });

  final AsyncValue<T> value;
  final Widget Function(T item) data;
  final Widget? loading;
  final bool Function(T item)? isEmpty;
  final String emptyTitle;
  final String emptyMessage;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return value.when(
      loading: () =>
          loading ??
          Builder(
            builder: (context) => Padding(
              padding: EdgeInsets.all(context.space.lg),
              child: const ApprovalCardSkeleton(),
            ),
          ),
      error: (err, _) {
        final failure = err is AppFailure ? err : null;
        if (failure is ForbiddenFailure) {
          return ForbiddenStateView(onBack: onRetry);
        }
        return ErrorStateView(
          failure: failure,
          onRetry: onRetry,
        );
      },
      data: (item) {
        final empty = isEmpty?.call(item) ??
            (item is Iterable && item.isEmpty);
        if (empty) {
          return EmptyStateView(
            title: emptyTitle,
            message: emptyMessage,
          );
        }
        return data(item);
      },
    );
  }
}

/// Shows a restrained error toast whenever an [AsyncValue] enters an error state.
void listenStaffFailureToast<T>(
  WidgetRef ref,
  BuildContext context,
  ProviderListenable<AsyncValue<T>> provider,
) {
  ref.listen<AsyncValue<T>>(provider, (_, next) {
    if (next case AsyncError(:final error) when context.mounted) {
      final msg = error is AppFailure
          ? error.message
          : 'Something went wrong. Please try again.';
      AppToast.show(context, message: msg, tone: AppToastTone.danger);
    }
  });
}
