import 'package:api_client/api_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/reports_executive/data/reports_repository.dart';
import 'package:staff_console/features/reports_executive/domain/reports_models.dart';

final reportsExecutiveRepositoryProvider =
    Provider<ReportsExecutiveRepository>((ref) {
  final config = ref.watch(apiConfigProvider);
  return ReportsExecutiveApiRepository(ref: ref, useFakeApi: config.useFakeApi);
});

final executiveOverviewProvider = FutureProvider.family<ExecutiveOverviewData,
    ({DateTime? from, DateTime? to, String? venueId})>((ref, filter) async {
  final res =
      await ref.watch(reportsExecutiveRepositoryProvider).getExecutiveOverview(
            fromUtc: filter.from,
            toUtc: filter.to,
            venueId: filter.venueId,
          );
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final operationalReportProvider = FutureProvider.family<OperationalReportData,
    ({CanonicalReportType type, DateTime? from, DateTime? to, String? venueId})>(
  (ref, filter) async {
    final res = await ref
        .watch(reportsExecutiveRepositoryProvider)
        .getOperationalReport(
          type: filter.type,
          fromUtc: filter.from,
          toUtc: filter.to,
          venueId: filter.venueId,
        );
    return res.fold(ok: (v) => v, err: (e) => throw e);
  },
);
