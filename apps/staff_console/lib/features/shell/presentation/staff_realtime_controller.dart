import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';

@immutable
class StaffRealtimeStatus {
  const StaffRealtimeStatus({
    this.connection = RealtimeConnectionState.connected,
    this.eventCount = 0,
    this.lastEvent,
    this.lastSyncedAtUtc,
  });

  final RealtimeConnectionState connection;
  final int eventCount;
  final StaffRealtimeEvent? lastEvent;
  final DateTime? lastSyncedAtUtc;

  StaffRealtimeStatus copyWith({
    RealtimeConnectionState? connection,
    int? eventCount,
    StaffRealtimeEvent? lastEvent,
    DateTime? lastSyncedAtUtc,
  }) {
    return StaffRealtimeStatus(
      connection: connection ?? this.connection,
      eventCount: eventCount ?? this.eventCount,
      lastEvent: lastEvent ?? this.lastEvent,
      lastSyncedAtUtc: lastSyncedAtUtc ?? this.lastSyncedAtUtc,
    );
  }
}

final staffAutoRefreshIntervalProvider = Provider<Duration?>(
  (ref) => const Duration(seconds: 5),
);

final staffRealtimeControllerProvider =
    NotifierProvider<StaffRealtimeController, StaffRealtimeStatus>(
  StaffRealtimeController.new,
);

/// Manages Staff Console SSE real-time stream state, reconnect status, and
/// live event counters (`request.created`, `request.decided`, `calendar.changed`, `payment.captured`).
class StaffRealtimeController extends Notifier<StaffRealtimeStatus> {
  StreamSubscription<StaffRealtimeEvent>? _sub;

  @override
  StaffRealtimeStatus build() {
    final repo = ref.watch(staffConsoleRepositoryProvider);
    _sub?.cancel();
    _sub = repo.realtimeEvents.listen(
      (event) {
        state = state.copyWith(
          connection: RealtimeConnectionState.connected,
          eventCount: state.eventCount + 1,
          lastEvent: event,
          lastSyncedAtUtc: event.occurredAtUtc,
        );
      },
      onError: (_) {
        state = state.copyWith(connection: RealtimeConnectionState.reconnecting);
      },
    );
    ref.onDispose(() {
      _sub?.cancel();
      _sub = null;
    });

    final offline =
        repo is FakeStaffConsoleRepository && repo.simulatedOffline;
    return StaffRealtimeStatus(
      connection: offline
          ? RealtimeConnectionState.offline
          : RealtimeConnectionState.connected,
      lastSyncedAtUtc: DateTime.now().toUtc(),
    );
  }

  void setOffline({required bool offline}) {
    final repo = ref.read(staffConsoleRepositoryProvider);
    if (repo is FakeStaffConsoleRepository) {
      repo.simulatedOffline = offline;
    }
    state = state.copyWith(
      connection: offline
          ? RealtimeConnectionState.offline
          : RealtimeConnectionState.connected,
    );
  }

  Future<void> reconnect() async {
    state = state.copyWith(connection: RealtimeConnectionState.reconnecting);
    final repo = ref.read(staffConsoleRepositoryProvider);
    final isOffline =
        repo is FakeStaffConsoleRepository && repo.simulatedOffline;
    state = state.copyWith(
      connection: isOffline
          ? RealtimeConnectionState.offline
          : RealtimeConnectionState.connected,
      lastSyncedAtUtc: DateTime.now().toUtc(),
    );
  }

  Future<void> simulateIncomingRequest({
    String eventName = 'Live Campus Forum',
    String organisationName = 'Academic Research Cell',
    int attendees = 160,
  }) async {
    final repo = ref.read(staffConsoleRepositoryProvider);
    if (repo is FakeStaffConsoleRepository) {
      await repo.simulateIncomingRequest(
        eventName: eventName,
        organisationName: organisationName,
        attendees: attendees,
      );
    }
  }
}
