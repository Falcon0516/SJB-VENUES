import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.system);

final motionPreferencesProvider = StateProvider<MotionPreferences>(
  (ref) => const MotionPreferences(),
);

/// Persisted Kannada heritage title/trust toggle (`EN | ಕನ್ನಡ`).
class KannadaEnabledNotifier extends StateNotifier<bool> {
  KannadaEnabledNotifier(this._prefs)
      : super(_prefs?.getBool(storageKey) ?? false);

  static const String storageKey = 'sjb_kannada_heritage_enabled';

  final SharedPreferences? _prefs;

  Future<void> setEnabled({required bool enabled}) async {
    state = enabled;
    await _prefs?.setBool(storageKey, enabled);
  }

  Future<void> toggle() => setEnabled(enabled: !state);
}

final kannadaEnabledProvider =
    StateNotifierProvider<KannadaEnabledNotifier, bool>((ref) {
  SharedPreferences? prefs;
  try {
    prefs = ref.watch(sharedPreferencesProvider);
  } catch (_) {
    prefs = null;
  }
  return KannadaEnabledNotifier(prefs);
});

/// Opens the shared SJBIT Heritage sheet with the active Kannada toggle.
Future<void> showSjbHeritageSheet(
  BuildContext context, {
  required bool showKannada,
}) {
  return HeritageSheet.show(
    context,
    showKannada: showKannada,
    onVisitWebsite: () async {
      await Clipboard.setData(
        const ClipboardData(text: HeritageSheet.institutionalWebsite),
      );
      if (!context.mounted) return;
      Navigator.of(context).maybePop();
      AppToast.show(
        context,
        message: 'Website URL copied: ${HeritageSheet.institutionalWebsite}',
      );
    },
  );
}

final publicSettingsProvider = FutureProvider<PublicSettingsDto>((ref) async {
  final res = await ref.watch(settingsRepositoryProvider).getPublicSettings();
  return res.fold(
    ok: (settings) => settings,
    err: (failure) => throw failure,
  );
});

final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('Must be overridden in bootstrap'),
);

/// Shared bootstrapper: configures error zones, optional Sentry/Firebase hooks,
/// warms public settings, restores session, and launches the app inside [UncontrolledProviderScope].
Future<void> runRenterAppBootstrap({
  required Widget Function() appBuilder,
}) async {
  const logger = AppLogger(tag: 'RenterBootstrap');

  await runZonedGuarded<Future<void>>(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      FlutterError.onError = (details) {
        logger.error(
          'Unhandled Flutter error',
          details.exception,
          details.stack,
        );
        FlutterError.presentError(details);
      };

      PlatformDispatcher.instance.onError = (error, stack) {
        logger.error('Unhandled platform error', error, stack);
        return true;
      };

      final env = AppEnv.fromDartDefines();
      final prefs = await SharedPreferences.getInstance();

      // Optional Sentry / Firebase initialization hooks when configured via --dart-define
      if (env.sentryDsn.isNotEmpty) {
        logger.info('Sentry DSN configured (hook ready).');
      }
      if (env.authMode == AuthMode.firebase) {
        logger.info('Firebase auth mode configured (hook ready).');
      }

      final container = ProviderContainer(
        overrides: [
          appEnvProvider.overrideWithValue(env),
          sharedPreferencesProvider.overrideWithValue(prefs),
          tokenStorageProvider.overrideWithValue(
            SecureTokenStorage(namespace: 'renter'),
          ),
          expectedRoleTypeProvider.overrideWithValue(UserRoleType.renter),
          authAppScopeProvider.overrideWithValue('renter'),
          dioProvider.overrideWith((ref) {
            final dio = DioFactory.create(ref.watch(apiConfigProvider));
            dio.interceptors.insert(
              0,
              AuthRefreshInterceptor(
                dio: dio,
                storage: ref.watch(tokenStorageProvider),
                onRefreshToken: (refreshToken) async {
                  final res =
                      await ref.read(authRepositoryProvider).refreshSession(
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

      // Warm up public settings & auth state during bootstrap
      await Future.wait([
        container.read(publicSettingsProvider.future).catchError(
              (_) => const PublicSettingsDto(
                institutionName: 'SJB Institute of Technology',
                advanceWindowDays: 30,
                minLeadHours: 24,
                maxDurationHours: 72,
                holdMinutes: 15,
                paymentDeadlineHours: 24,
                contactPhone: '+91 80 2861 2445',
                contactEmail: 'venues@sjbit.edu.in',
                aiCustomiserEnabled: true,
                instantBookingEnabled: true,
                maintenanceMode: false,
              ),
            ),
        container.read(authControllerProvider.notifier).restoreSession(),
      ]);

      runApp(
        UncontrolledProviderScope(
          container: container,
          child: appBuilder(),
        ),
      );
    },
    (error, stack) {
      logger.error('Uncaught zone exception', error, stack);
    },
  );
}

/// Maps a Riverpod [AsyncValue] cleanly into shared design-system loading,
/// empty, forbidden, offline, error, and data widgets.
class AppAsyncView<T> extends StatelessWidget {
  const AppAsyncView({
    required this.value,
    required this.data,
    this.loading,
    this.isEmpty,
    this.emptyTitle = 'Nothing here yet',
    this.emptyMessage = 'There are no items to show right now.',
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
              child: const VenueCardSkeleton(),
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
        final empty = isEmpty?.call(item) ?? (item is Iterable && item.isEmpty);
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
void listenFailureToast<T>(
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
