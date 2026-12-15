import 'package:api_client/src/config/api_config.dart';
import 'package:api_client/src/fake/fake_api.dart';
import 'package:api_client/src/http/http_auth_repository.dart';
import 'package:api_client/src/http/http_repositories.dart';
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

/// Single shared FakeApi instance (used when `USE_FAKE_API=true`).
final fakeApiProvider = Provider<FakeApi>((ref) => FakeApi());

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final config = ref.watch(apiConfigProvider);
  if (config.useFakeApi) {
    return ref.watch(fakeApiProvider);
  }
  return HttpAuthRepository(
    authDio: DioFactory.create(config),
    readAppDio: () => ref.read(dioProvider),
  );
});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  if (ref.watch(apiConfigProvider).useFakeApi) {
    return ref.watch(fakeApiProvider);
  }
  return HttpSettingsRepository(ref.watch(dioProvider));
});

final venuesRepositoryProvider = Provider<VenuesRepository>((ref) {
  if (ref.watch(apiConfigProvider).useFakeApi) {
    return ref.watch(fakeApiProvider);
  }
  return HttpVenuesRepository(ref.watch(dioProvider));
});

final availabilityRepositoryProvider = Provider<AvailabilityRepository>((ref) {
  if (ref.watch(apiConfigProvider).useFakeApi) {
    return ref.watch(fakeApiProvider);
  }
  return HttpAvailabilityRepository(ref.watch(dioProvider));
});

final pricingRepositoryProvider = Provider<PricingRepository>((ref) {
  if (ref.watch(apiConfigProvider).useFakeApi) {
    return ref.watch(fakeApiProvider);
  }
  return HttpPricingRepository(ref.watch(dioProvider));
});

final bookingsRepositoryProvider = Provider<BookingsRepository>((ref) {
  if (ref.watch(apiConfigProvider).useFakeApi) {
    return ref.watch(fakeApiProvider);
  }
  return HttpBookingsRepository(ref.watch(dioProvider));
});

final customiserRepositoryProvider = Provider<CustomiserRepository>((ref) {
  if (ref.watch(apiConfigProvider).useFakeApi) {
    return ref.watch(fakeApiProvider);
  }
  return HttpCustomiserRepository(ref.watch(dioProvider));
});

final formsRepositoryProvider = Provider<FormsRepository>((ref) {
  if (ref.watch(apiConfigProvider).useFakeApi) {
    return ref.watch(fakeApiProvider);
  }
  return HttpFormsRepository(ref.watch(dioProvider));
});

final staffRepositoryProvider = Provider<StaffRepository>((ref) {
  if (ref.watch(apiConfigProvider).useFakeApi) {
    return ref.watch(fakeApiProvider);
  }
  return HttpStaffRepository(ref.watch(dioProvider));
});

final staffAiRepositoryProvider = Provider<StaffAiRepository>((ref) {
  if (ref.watch(apiConfigProvider).useFakeApi) {
    return ref.watch(fakeApiProvider);
  }
  return HttpStaffAiRepository(ref.watch(dioProvider));
});

final mediaRepositoryProvider = Provider<MediaRepository>((ref) {
  if (ref.watch(apiConfigProvider).useFakeApi) {
    return ref.watch(fakeApiProvider);
  }
  return HttpMediaRepository(ref.watch(dioProvider));
});

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  if (ref.watch(apiConfigProvider).useFakeApi) {
    return ref.watch(fakeApiProvider);
  }
  return HttpProfileRepository(ref.watch(dioProvider));
});

final adminApiProvider = Provider<AdminApi>((ref) {
  if (ref.watch(apiConfigProvider).useFakeApi) {
    return ref.watch(fakeApiProvider);
  }
  return HttpAdminApi(ref.watch(dioProvider));
});
