import 'dart:async';

import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';

final savedViewsProvider =
    AsyncNotifierProvider<SavedViewsNotifier, List<SavedQueueView>>(
  SavedViewsNotifier.new,
);

class SavedViewsNotifier extends AsyncNotifier<List<SavedQueueView>> {
  @override
  Future<List<SavedQueueView>> build() async {
    final res = await ref.watch(staffConsoleRepositoryProvider).listSavedViews();
    return res.fold(ok: (v) => v, err: (e) => throw e);
  }

  Future<void> saveView({
    required String name,
    required QueueFilterState filters,
    String? existingId,
    bool isPinned = false,
  }) async {
    final res = await ref.read(staffConsoleRepositoryProvider).saveQueueView(
          name: name,
          filters: filters,
          existingId: existingId,
          isPinned: isPinned,
        );
    res.fold(
      ok: (_) => ref.invalidateSelf(),
      err: (e) => throw e,
    );
  }

  Future<void> deleteView(String id) async {
    await ref.read(staffConsoleRepositoryProvider).deleteSavedView(id);
    ref.invalidateSelf();
  }
}

final queueFilterProvider = StateProvider<QueueFilterState>(
  (ref) => const QueueFilterState(),
);

final requestsQueueProvider =
    AsyncNotifierProvider<RequestsQueueNotifier, List<StaffConsoleBooking>>(
  RequestsQueueNotifier.new,
);

class RequestsQueueNotifier extends AsyncNotifier<List<StaffConsoleBooking>> {
  StreamSubscription<StaffRealtimeEvent>? _sub;

  @override
  Future<List<StaffConsoleBooking>> build() async {
    final filters = ref.watch(queueFilterProvider);
    final auth = ref.watch(authControllerProvider);
    final repo = ref.watch(staffConsoleRepositoryProvider);

    unawaited(_sub?.cancel());
    _sub = repo.realtimeEvents.listen((event) {
      if (event.type == StaffRealtimeEventType.requestCreated ||
          event.type == StaffRealtimeEventType.requestUpdated ||
          event.type == StaffRealtimeEventType.requestDecided) {
        ref.invalidateSelf();
      }
    });
    ref.onDispose(() => _sub?.cancel());

    final res = await repo.listBookings(
      staffMe: auth.staffMe,
      filters: filters,
    );
    return res.fold(ok: (v) => v, err: (e) => throw e);
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}

final requestDetailProvider = FutureProvider.autoDispose
    .family<StaffConsoleBooking, String>((ref, bookingId) async {
  final auth = ref.watch(authControllerProvider);
  final repo = ref.watch(staffConsoleRepositoryProvider);
  final sub = repo.realtimeEvents.listen((event) {
    if (event.bookingId == bookingId) {
      ref.invalidateSelf();
    }
  });
  ref.onDispose(sub.cancel);
  final res = await repo.getBookingDetail(bookingId, staffMe: auth.staffMe);
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final requestActionsProvider = Provider<RequestActions>((ref) {
  return RequestActions(ref);
});

class RequestActions {
  const RequestActions(this._ref);
  final Ref _ref;

  Future<Result<DecisionOutcome, AppFailure>> decide({
    required String bookingId,
    required ApprovalDecision decision,
    required int expectedVersion,
    int? paymentDeadlineHours,
    String? note,
    List<String> conditions = const <String>[],
    String? reason,
  }) async {
    final auth = _ref.read(authControllerProvider);
    final res = await _ref.read(staffConsoleRepositoryProvider).decideBooking(
          bookingId: bookingId,
          decision: decision,
          expectedVersion: expectedVersion,
          staffMe: auth.staffMe,
          paymentDeadlineHours: paymentDeadlineHours,
          note: note,
          conditions: conditions,
          reason: reason,
        );
    if (res.isOk ||
        res.errorOrNull?.code == ErrorCode.alreadyDecided ||
        res.errorOrNull?.code == ErrorCode.versionConflict) {
      _ref
        ..invalidate(requestDetailProvider(bookingId))
        ..invalidate(requestsQueueProvider);
    }
    return res;
  }

  Future<Result<StaffConsoleBooking, AppFailure>> undoDecision({
    required String bookingId,
    required String undoToken,
  }) async {
    final auth = _ref.read(authControllerProvider);
    final res = await _ref.read(staffConsoleRepositoryProvider).undoDecision(
          bookingId: bookingId,
          undoToken: undoToken,
          staffMe: auth.staffMe,
        );
    if (res.isOk) {
      _ref
        ..invalidate(requestDetailProvider(bookingId))
        ..invalidate(requestsQueueProvider);
    }
    return res;
  }

  Future<Result<BulkDecisionOutcome, AppFailure>> bulkDecide({
    required List<String> bookingIds,
    required ApprovalDecision decision,
    String? reason,
  }) async {
    final auth = _ref.read(authControllerProvider);
    final res = await _ref.read(staffConsoleRepositoryProvider).bulkDecide(
          bookingIds: bookingIds,
          decision: decision,
          staffMe: auth.staffMe,
          reason: reason,
        );
    if (res.isOk) {
      _ref.invalidate(requestsQueueProvider);
    }
    return res;
  }

  Future<Result<StaffTimelineEntry, AppFailure>> addNote({
    required String bookingId,
    required String note,
  }) async {
    final auth = _ref.read(authControllerProvider);
    final res = await _ref.read(staffConsoleRepositoryProvider).addNote(
          bookingId: bookingId,
          note: note,
          staffMe: auth.staffMe,
        );
    if (res.isOk) {
      _ref.invalidate(requestDetailProvider(bookingId));
    }
    return res;
  }

  Future<Result<StaffTimelineEntry, AppFailure>> logCall({
    required String bookingId,
    required String outcome,
    String? notes,
    int? durationMinutes,
    String? contactPhone,
  }) async {
    final auth = _ref.read(authControllerProvider);
    final res = await _ref.read(staffConsoleRepositoryProvider).logCall(
          bookingId: bookingId,
          outcome: outcome,
          notes: notes,
          durationMinutes: durationMinutes,
          contactPhone: contactPhone,
          staffMe: auth.staffMe,
        );
    if (res.isOk) {
      _ref.invalidate(requestDetailProvider(bookingId));
    }
    return res;
  }

  Future<Result<StaffConsoleBooking, AppFailure>> overrideBooking({
    required String bookingId,
    required String action,
    required String reason,
  }) async {
    final auth = _ref.read(authControllerProvider);
    final res = await _ref.read(staffConsoleRepositoryProvider).overrideBooking(
          bookingId: bookingId,
          action: action,
          reason: reason,
          staffMe: auth.staffMe,
        );
    if (res.isOk) {
      _ref
        ..invalidate(requestDetailProvider(bookingId))
        ..invalidate(requestsQueueProvider);
    }
    return res;
  }

  Future<Result<StaffBookingDocument, AppFailure>> verifyDocument({
    required String bookingId,
    required String documentId,
    required bool verified,
    String? note,
  }) async {
    final auth = _ref.read(authControllerProvider);
    final res = await _ref.read(staffConsoleRepositoryProvider).verifyDocument(
          bookingId: bookingId,
          documentId: documentId,
          verified: verified,
          note: note,
          staffMe: auth.staffMe,
        );
    if (res.isOk) {
      _ref
        ..invalidate(requestDetailProvider(bookingId))
        ..invalidate(requestsQueueProvider);
    }
    return res;
  }

  Future<Result<Uint8List, AppFailure>> downloadDocumentBytes({
    required String documentId,
    String? fallbackUrl,
  }) {
    final auth = _ref.read(authControllerProvider);
    return _ref.read(staffConsoleRepositoryProvider).downloadDocumentBytes(
          documentId: documentId,
          fallbackUrl: fallbackUrl,
          staffMe: auth.staffMe,
        );
  }
}
