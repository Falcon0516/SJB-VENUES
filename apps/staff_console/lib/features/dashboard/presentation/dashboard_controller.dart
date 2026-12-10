import 'dart:async';

import 'package:auth/auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';

final staffDashboardProvider =
    AsyncNotifierProvider<StaffDashboardNotifier, StaffDashboardRichData>(
  StaffDashboardNotifier.new,
);

class StaffDashboardNotifier extends AsyncNotifier<StaffDashboardRichData> {
  StreamSubscription<StaffRealtimeEvent>? _sub;

  @override
  Future<StaffDashboardRichData> build() async {
    final auth = ref.watch(authControllerProvider);
    final repo = ref.watch(staffConsoleRepositoryProvider);

    unawaited(_sub?.cancel());
    _sub = repo.realtimeEvents.listen((_) {
      ref.invalidateSelf();
    });
    ref.onDispose(() => _sub?.cancel());

    final res = await repo.getDashboard(staffMe: auth.staffMe);
    return res.fold(ok: (v) => v, err: (e) => throw e);
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}
