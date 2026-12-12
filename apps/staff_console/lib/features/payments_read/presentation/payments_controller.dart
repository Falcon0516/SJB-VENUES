import 'dart:async';

import 'package:auth/auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';

mixin _RealtimeLedgerRefreshMixin<T> on AsyncNotifier<T> {
  StreamSubscription<StaffRealtimeEvent>? _sub;

  void bindLedgerRealtime() {
    _sub ??= ref.watch(staffConsoleRepositoryProvider).realtimeEvents.listen(
      (event) {
        if (event.type == StaffRealtimeEventType.paymentCaptured ||
            event.type == StaffRealtimeEventType.requestDecided) {
          ref.invalidateSelf();
        }
      },
    );
    ref.onDispose(() {
      _sub?.cancel();
      _sub = null;
    });
  }
}

final paymentsTransactionsProvider =
    AsyncNotifierProvider<PaymentsTransactionsNotifier, List<StaffPaymentRecord>>(
  PaymentsTransactionsNotifier.new,
);

class PaymentsTransactionsNotifier
    extends AsyncNotifier<List<StaffPaymentRecord>>
    with _RealtimeLedgerRefreshMixin<List<StaffPaymentRecord>> {
  @override
  Future<List<StaffPaymentRecord>> build() async {
    bindLedgerRealtime();

    final staffMe = ref.watch(authControllerProvider.select((a) => a.staffMe));
    final res = await ref
        .watch(staffConsoleRepositoryProvider)
        .listPayments(staffMe: staffMe);
    return res.fold(ok: (v) => v, err: (e) => throw e);
  }
}

final paymentsDepositsProvider =
    AsyncNotifierProvider<PaymentsDepositsNotifier, List<StaffDepositRecord>>(
  PaymentsDepositsNotifier.new,
);

class PaymentsDepositsNotifier extends AsyncNotifier<List<StaffDepositRecord>>
    with _RealtimeLedgerRefreshMixin<List<StaffDepositRecord>> {
  @override
  Future<List<StaffDepositRecord>> build() async {
    bindLedgerRealtime();

    final staffMe = ref.watch(authControllerProvider.select((a) => a.staffMe));
    final res = await ref
        .watch(staffConsoleRepositoryProvider)
        .listDeposits(staffMe: staffMe);
    return res.fold(ok: (v) => v, err: (e) => throw e);
  }
}

final paymentsInvoicesProvider =
    AsyncNotifierProvider<PaymentsInvoicesNotifier, List<StaffInvoiceRecord>>(
  PaymentsInvoicesNotifier.new,
);

class PaymentsInvoicesNotifier extends AsyncNotifier<List<StaffInvoiceRecord>>
    with _RealtimeLedgerRefreshMixin<List<StaffInvoiceRecord>> {
  @override
  Future<List<StaffInvoiceRecord>> build() async {
    bindLedgerRealtime();

    final staffMe = ref.watch(authControllerProvider.select((a) => a.staffMe));
    final res = await ref
        .watch(staffConsoleRepositoryProvider)
        .listInvoices(staffMe: staffMe);
    return res.fold(ok: (v) => v, err: (e) => throw e);
  }
}

final pendingRefundPaymentIdsProvider = StateProvider<Set<String>>((ref) {
  return <String>{};
});

final paymentsReconciliationDateProvider = StateProvider<DateTime>((ref) {
  final nowIst = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
  return DateTime(nowIst.year, nowIst.month, nowIst.day);
});

final paymentsReconciliationProvider =
    AsyncNotifierProvider<PaymentsReconciliationNotifier, StaffReconciliationSummary>(
  PaymentsReconciliationNotifier.new,
);

class PaymentsReconciliationNotifier
    extends AsyncNotifier<StaffReconciliationSummary>
    with _RealtimeLedgerRefreshMixin<StaffReconciliationSummary> {
  @override
  Future<StaffReconciliationSummary> build() async {
    bindLedgerRealtime();

    final date = ref.watch(paymentsReconciliationDateProvider);
    final staffMe = ref.watch(authControllerProvider.select((a) => a.staffMe));
    final res = await ref
        .watch(staffConsoleRepositoryProvider)
        .getReconciliation(date, staffMe: staffMe);
    return res.fold(ok: (v) => v, err: (e) => throw e);
  }
}
