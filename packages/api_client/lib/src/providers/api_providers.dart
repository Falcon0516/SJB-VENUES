import 'package:api_client/src/config/api_config.dart';
import 'package:api_client/src/fake/fake_api.dart';
import 'package:api_client/src/repositories/repositories.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final appEnvProvider = Provider<AppEnv>((ref) => AppEnv.fromDartDefines());

final apiConfigProvider = Provider<ApiConfig>((ref) {
  return ApiConfig.fromEnv(ref.watch(appEnvProvider));
});

final dioInterceptorsProvider = Provider<List<Interceptor>>((ref) => const []);

final dioProvider = Provider<Dio>((ref) {
  return DioFactory.create(
    ref.watch(apiConfigProvider),
    extraInterceptors: ref.watch(dioInterceptorsProvider),
  );
});

/// Single shared FakeApi instance (overridden seamlessly when OpenAPI client is plugged in).
final fakeApiProvider = Provider<FakeApi>((ref) => FakeApi());

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return ref.watch(fakeApiProvider);
});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return ref.watch(fakeApiProvider);
});

final venuesRepositoryProvider = Provider<VenuesRepository>((ref) {
  return ref.watch(fakeApiProvider);
});

final availabilityRepositoryProvider = Provider<AvailabilityRepository>((ref) {
  return ref.watch(fakeApiProvider);
});

final pricingRepositoryProvider = Provider<PricingRepository>((ref) {
  return ref.watch(fakeApiProvider);
});

final bookingsRepositoryProvider = Provider<BookingsRepository>((ref) {
  return ref.watch(fakeApiProvider);
});

final customiserRepositoryProvider = Provider<CustomiserRepository>((ref) {
  return ref.watch(fakeApiProvider);
});

final formsRepositoryProvider = Provider<FormsRepository>((ref) {
  return ref.watch(fakeApiProvider);
});

final staffRepositoryProvider = Provider<StaffRepository>((ref) {
  return ref.watch(fakeApiProvider);
});

final mediaRepositoryProvider = Provider<MediaRepository>((ref) {
  return ref.watch(fakeApiProvider);
});
