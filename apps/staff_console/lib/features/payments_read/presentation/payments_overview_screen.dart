import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/payments_read/presentation/payments_controller.dart';
import 'package:staff_console/features/requests/presentation/requests_controller.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';

/// Shared live Refund modal wired by both `PaymentsOverviewScreen` and `app_router.dart`.
Future<void> showPaymentRefundDialog(
  BuildContext context,
  WidgetRef ref,
  StaffPaymentRecord payment,
) async {
  final amountCtrl = TextEditingController(
    text: (payment.amountPaise / 100).toStringAsFixed(0),
  );
  final reasonCtrl = TextEditingController();
  String? err;
  var saving = false;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AppDialog(
        icon: AppIcons.rupee,
        title: 'Issue refund · ${payment.bookingReference}',
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Captured amount: ${formatInrFromPaise(payment.amountPaise)}',
              style: ctx.text.body.semibold.tabular,
            ),
            SizedBox(height: ctx.space.md),
            AppTextField(
              controller: amountCtrl,
              label: 'Refund amount (₹)',
              keyboardType: TextInputType.number,
              errorText: err,
            ),
            SizedBox(height: ctx.space.sm),
            AppTextArea(
              controller: reasonCtrl,
              label: 'Refund reason',
              hintText: 'e.g. Cancelled per 7-day policy tier',
              minLines: 2,
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          AppSecondaryButton(
            label: 'Cancel',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          AppDestructiveButton(
            label: 'Confirm refund',
            filled: true,
            isLoading: saving,
            onPressed: () async {
              final rupees = double.tryParse(amountCtrl.text.trim()) ?? 0;
              final paise = (rupees * 100).round();
              if (paise <= 0 || paise > payment.amountPaise) {
                setDialogState(
                  () => err = 'Enter an amount between ₹1 and captured total.',
                );
                return;
              }
              if (reasonCtrl.text.trim().length < 3) {
                setDialogState(() => err = 'Enter a brief refund reason.');
                return;
              }
              setDialogState(() => saving = true);
              final auth = ref.read(authControllerProvider);
              final res =
                  await ref.read(staffConsoleRepositoryProvider).refundPayment(
                        paymentId: payment.id,
                        amountPaise: paise,
                        reason: reasonCtrl.text.trim(),
                        staffMe: auth.staffMe,
                      );
              if (!ctx.mounted) return;
              res.fold(
                ok: (_) {
                  ref.read(pendingRefundPaymentIdsProvider.notifier).update(
                        (ids) => <String>{...ids, payment.id},
                      );
                  ref.invalidate(paymentsTransactionsProvider);
                  Navigator.of(ctx).pop();
                  AppToast.show(
                    context,
                    message:
                        'Refund of ${formatInrFromPaise(paise)} submitted — processing at gateway.',
                    tone: AppToastTone.success,
                  );
                },
                err: (f) => setDialogState(() {
                  saving = false;
                  err = f.message;
                }),
              );
            },
          ),
        ],
      ),
    ),
  );
  amountCtrl.dispose();
  reasonCtrl.dispose();
}

/// Shared live Security Deposit release modal.
Future<void> showReleaseDepositDialog(
  BuildContext context,
  WidgetRef ref,
  StaffDepositRecord deposit,
) async {
  final deductionCtrl = TextEditingController(text: '0');
  final notesCtrl = TextEditingController();
  String? err;
  var saving = false;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AppDialog(
        icon: AppIcons.deposit,
        title: 'Release deposit · ${deposit.bookingReference}',
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Held deposit: ${formatInrFromPaise(deposit.amountPaise)}',
              style: ctx.text.body.semibold.tabular,
            ),
            SizedBox(height: ctx.space.md),
            AppTextField(
              controller: deductionCtrl,
              label: 'Deductions if any (₹)',
              keyboardType: TextInputType.number,
              errorText: err,
            ),
            SizedBox(height: ctx.space.sm),
            AppTextArea(
              controller: notesCtrl,
              label: 'Inspection notes',
              hintText: 'Hall inspected cleanly — full deposit released.',
              minLines: 2,
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          AppSecondaryButton(
            label: 'Cancel',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          AppPrimaryButton(
            label: 'Release deposit',
            isLoading: saving,
            onPressed: () async {
              final dedRupees = double.tryParse(deductionCtrl.text.trim()) ?? 0;
              final dedPaise = (dedRupees * 100).round();
              if (dedPaise < 0 || dedPaise > deposit.amountPaise) {
                setDialogState(
                  () => err = 'Deduction cannot exceed held deposit.',
                );
                return;
              }
              setDialogState(() => saving = true);
              final auth = ref.read(authControllerProvider);
              final res =
                  await ref.read(staffConsoleRepositoryProvider).releaseDeposit(
                        depositId: deposit.id,
                        deductionPaise: dedPaise,
                        notes: notesCtrl.text.trim(),
                        staffMe: auth.staffMe,
                      );
              if (!ctx.mounted) return;
              res.fold(
                ok: (_) {
                  ref.invalidate(paymentsDepositsProvider);
                  Navigator.of(ctx).pop();
                  AppToast.show(
                    context,
                    message:
                        'Released ${formatInrFromPaise(deposit.amountPaise - dedPaise)} deposit.',
                    tone: AppToastTone.success,
                  );
                },
                err: (f) => setDialogState(() {
                  saving = false;
                  err = f.message;
                }),
              );
            },
          ),
        ],
      ),
    ),
  );
  deductionCtrl.dispose();
  notesCtrl.dispose();
}

/// Shared live Invoice Reissue modal.
Future<void> showReissueInvoiceDialog(
  BuildContext context,
  WidgetRef ref,
  StaffInvoiceRecord invoice,
) async {
  final reasonCtrl = TextEditingController();
  String? err;
  var saving = false;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AppDialog(
        icon: AppIcons.invoiceDesign,
        title: 'Re-issue ${invoice.number}',
        body: AppTextArea(
          controller: reasonCtrl,
          label: 'Reason for re-issue',
          hintText: 'e.g. Updated organiser GSTIN or billing address.',
          errorText: err,
          minLines: 2,
          maxLines: 3,
        ),
        actions: [
          AppSecondaryButton(
            label: 'Cancel',
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          AppPrimaryButton(
            label: 'Re-issue invoice',
            isLoading: saving,
            onPressed: () async {
              if (reasonCtrl.text.trim().length < 5) {
                setDialogState(
                  () => err = 'Enter at least 5 characters explaining why.',
                );
                return;
              }
              setDialogState(() => saving = true);
              final auth = ref.read(authControllerProvider);
              final res =
                  await ref.read(staffConsoleRepositoryProvider).reissueInvoice(
                        invoiceId: invoice.id,
                        reason: reasonCtrl.text.trim(),
                        staffMe: auth.staffMe,
                      );
              if (!ctx.mounted) return;
              res.fold(
                ok: (_) {
                  ref.invalidate(paymentsInvoicesProvider);
                  Navigator.of(ctx).pop();
                  AppToast.show(
                    context,
                    message: 'Invoice ${invoice.number} re-issued.',
                    tone: AppToastTone.success,
                  );
                },
                err: (f) => setDialogState(() {
                  saving = false;
                  err = f.message;
                }),
              );
            },
          ),
        ],
      ),
    ),
  );
  reasonCtrl.dispose();
}

/// Shared real invoice PDF downloader saving to device Files / Downloads.
Future<void> downloadAndSaveInvoicePdf(
  BuildContext context,
  WidgetRef ref,
  StaffInvoiceRecord inv,
) async {
  final auth = ref.read(authControllerProvider);
  final res = await ref
      .read(staffConsoleRepositoryProvider)
      .downloadInvoicePdfBytes(invoiceId: inv.id, staffMe: auth.staffMe);
  if (!context.mounted) return;
  await res.fold(
    ok: (bytes) async {
      final saver = ref.read(deviceFileSaverProvider);
      await saveBytesWithFilesToast(
        context,
        saver,
        bytes: bytes,
        fileName: '${inv.number.isEmpty ? inv.id : inv.number}.pdf',
        mimeType: 'application/pdf',
        successLabel: 'Invoice ${inv.number}',
      );
    },
    err: (f) async {
      if (!context.mounted) return;
      AppToast.show(
        context,
        message: f.message,
        tone: AppToastTone.danger,
      );
    },
  );
}

enum PaymentsOverviewTab {
  transactions('Transactions'),
  pending('Pending payments'),
  deposits('Deposits due'),
  invoices('Invoices'),
  reconciliation('Daily reconciliation');

  const PaymentsOverviewTab(this.label);
  final String label;
}

/// Read-focused Payments overview (§8):
/// Transactions, Pending payments with live payment deadlines,
/// Deposits due for release, Invoices with GST breakdown preview,
/// and Daily reconciliation summary.
class PaymentsOverviewScreen extends ConsumerStatefulWidget {
  const PaymentsOverviewScreen({
    this.onOpenBooking,
    this.onBackHome,
    this.onIssueRefund,
    this.onReleaseDeposit,
    this.onReissueInvoice,
    this.onDownloadInvoicePdf,
    this.initialTab = PaymentsOverviewTab.transactions,
    this.isOffline = false,
    super.key,
  });

  final ValueChanged<String>? onOpenBooking;
  final VoidCallback? onBackHome;
  final ValueChanged<StaffPaymentRecord>? onIssueRefund;
  final ValueChanged<StaffDepositRecord>? onReleaseDeposit;
  final ValueChanged<StaffInvoiceRecord>? onReissueInvoice;
  final Future<void> Function(StaffInvoiceRecord inv)? onDownloadInvoicePdf;
  final PaymentsOverviewTab initialTab;
  final bool isOffline;

  @override
  ConsumerState<PaymentsOverviewScreen> createState() =>
      _PaymentsOverviewScreenState();
}

class _PaymentsOverviewScreenState
    extends ConsumerState<PaymentsOverviewScreen> {
  late PaymentsOverviewTab _tab = widget.initialTab;
  String _search = '';
  PaymentStatus? _statusFilter;
  int _page = 0;
  static const int _pageSize = 15;

  void _refreshAll() {
    ref
      ..invalidate(paymentsTransactionsProvider)
      ..invalidate(paymentsDepositsProvider)
      ..invalidate(paymentsInvoicesProvider)
      ..invalidate(paymentsReconciliationProvider);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final canAnyPayments = auth.hasAnyPermission(const [
      PermissionCode.paymentsView,
      PermissionCode.depositsRelease,
      PermissionCode.invoicesView,
    ]);

    if (!canAnyPayments) {
      return ForbiddenStateView(
        message:
            'Payments, deposits, and invoice ledgers are restricted to Finance and Administration staff.',
        onBack: widget.onBackHome,
      );
    }

    final c = context.colors;
    final s = context.space;
    final bp = context.breakpoint;

    final canPaymentsView = auth.hasPermission(PermissionCode.paymentsView);
    final canDeposits =
        canPaymentsView || auth.hasPermission(PermissionCode.depositsRelease);
    final canInvoices =
        canPaymentsView || auth.hasPermission(PermissionCode.invoicesView);
    final canOpenBookings = auth.hasPermission(PermissionCode.bookingsView);
    final effectiveOpenBooking = canOpenBookings ? widget.onOpenBooking : null;
    final effectiveIssueRefund =
        auth.hasPermission(PermissionCode.paymentsRefund)
            ? (widget.onIssueRefund ??
                (p) => showPaymentRefundDialog(context, ref, p))
            : null;
    final effectiveReleaseDeposit =
        auth.hasPermission(PermissionCode.depositsRelease)
            ? (widget.onReleaseDeposit ??
                (d) => showReleaseDepositDialog(context, ref, d))
            : null;
    final effectiveReissueInvoice =
        auth.hasPermission(PermissionCode.invoicesReissue)
            ? (widget.onReissueInvoice ??
                (inv) => showReissueInvoiceDialog(context, ref, inv))
            : null;
    final effectiveDownloadPdf = widget.onDownloadInvoicePdf ??
        (inv) => downloadAndSaveInvoicePdf(context, ref, inv);

    final transactionsAsync = canPaymentsView
        ? ref.watch(paymentsTransactionsProvider)
        : const AsyncValue<List<StaffPaymentRecord>>.data(
            <StaffPaymentRecord>[],
          );
    final depositsAsync = canDeposits
        ? ref.watch(paymentsDepositsProvider)
        : const AsyncValue<List<StaffDepositRecord>>.data(
            <StaffDepositRecord>[],
          );
    final invoicesAsync = canInvoices
        ? ref.watch(paymentsInvoicesProvider)
        : const AsyncValue<List<StaffInvoiceRecord>>.data(
            <StaffInvoiceRecord>[],
          );
    final reconciliationAsync =
        canPaymentsView ? ref.watch(paymentsReconciliationProvider) : null;
    final bookingsAsync = auth.hasPermission(PermissionCode.bookingsView)
        ? ref.watch(requestsQueueProvider)
        : const AsyncValue<List<StaffConsoleBooking>>.data(
            <StaffConsoleBooking>[],
          );

    final hasOfflineError = widget.isOffline ||
        transactionsAsync.error is OfflineFailure ||
        depositsAsync.error is OfflineFailure ||
        invoicesAsync.error is OfflineFailure;

    return ColoredBox(
      color: c.ivory50,
      child: Column(
        children: [
          if (hasOfflineError)
            OfflineBanner(
              message:
                  'You are offline. Cached payment figures may not reflect latest captures.',
              onRetry: _refreshAll,
            ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(
                bp == AppBreakpoint.compact ? s.md : s.xl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeader(
                    title: 'Payments overview',
                    description:
                        'Read-focused ledger for venue transactions, awaiting payments, refundable deposits, GST invoices, and daily reconciliation.',
                    primaryAction: AppSecondaryButton(
                      label: 'Refresh ledger',
                      leadingIcon: AppIcons.refresh,
                      onPressed: _refreshAll,
                    ),
                  ),
                  if (canPaymentsView)
                    _SummaryKpis(
                      transactionsAsync: transactionsAsync,
                      depositsAsync: depositsAsync,
                      invoicesAsync: invoicesAsync,
                    ),
                  SizedBox(height: s.lg),
                  AppTabs(
                    tabs:
                        PaymentsOverviewTab.values.map((e) => e.label).toList(),
                    selectedIndex: _tab.index,
                    onSelected: (index) {
                      setState(() {
                        _tab = PaymentsOverviewTab.values[index];
                        _page = 0;
                      });
                    },
                  ),
                  SizedBox(height: s.md),
                  switch (_tab) {
                    PaymentsOverviewTab.transactions => canPaymentsView
                        ? _TransactionsSection(
                            transactionsAsync: transactionsAsync,
                            pendingRefundIds:
                                ref.watch(pendingRefundPaymentIdsProvider),
                            search: _search,
                            statusFilter: _statusFilter,
                            page: _page,
                            pageSize: _pageSize,
                            onSearchChanged: (v) => setState(() {
                              _search = v;
                              _page = 0;
                            }),
                            onStatusChanged: (v) => setState(() {
                              _statusFilter = v;
                              _page = 0;
                            }),
                            onPageChanged: (p) => setState(() => _page = p),
                            onOpenBooking: effectiveOpenBooking,
                            onIssueRefund: effectiveIssueRefund,
                            onRetry: () =>
                                ref.invalidate(paymentsTransactionsProvider),
                          )
                        : ForbiddenStateView(
                            message:
                                'Transaction ledger requires payments.view permission.',
                            onBack: widget.onBackHome,
                          ),
                    PaymentsOverviewTab.pending => canPaymentsView
                        ? _PendingPaymentsSection(
                            transactionsAsync: transactionsAsync,
                            bookingsAsync: bookingsAsync,
                            onOpenBooking: effectiveOpenBooking,
                            onRetry: _refreshAll,
                          )
                        : ForbiddenStateView(
                            message:
                                'Pending payment tracking requires payments.view permission.',
                            onBack: widget.onBackHome,
                          ),
                    PaymentsOverviewTab.deposits => canDeposits
                        ? _DepositsDueSection(
                            depositsAsync: depositsAsync,
                            canRelease: auth.hasPermission(
                              PermissionCode.depositsRelease,
                            ),
                            onReleaseDeposit: effectiveReleaseDeposit,
                            onOpenBooking: effectiveOpenBooking,
                            onRetry: () =>
                                ref.invalidate(paymentsDepositsProvider),
                          )
                        : ForbiddenStateView(
                            message:
                                'Deposit records require deposits.release or payments.view permission.',
                            onBack: widget.onBackHome,
                          ),
                    PaymentsOverviewTab.invoices => canInvoices
                        ? _InvoicesSection(
                            invoicesAsync: invoicesAsync,
                            onOpenBooking: effectiveOpenBooking,
                            onReissueInvoice: effectiveReissueInvoice,
                            onDownloadPdf: effectiveDownloadPdf,
                            onRetry: () =>
                                ref.invalidate(paymentsInvoicesProvider),
                          )
                        : ForbiddenStateView(
                            message:
                                'Invoice ledger requires invoices.view or payments.view permission.',
                            onBack: widget.onBackHome,
                          ),
                    PaymentsOverviewTab.reconciliation => canPaymentsView &&
                            reconciliationAsync != null
                        ? _ReconciliationSection(
                            reconciliationAsync: reconciliationAsync,
                            selectedDate: ref.watch(
                              paymentsReconciliationDateProvider,
                            ),
                            onDateChanged: (date) => ref
                                .read(
                                  paymentsReconciliationDateProvider.notifier,
                                )
                                .state = date,
                            onRetry: () =>
                                ref.invalidate(paymentsReconciliationProvider),
                          )
                        : ForbiddenStateView(
                            message:
                                'Daily reconciliation requires payments.view permission.',
                            onBack: widget.onBackHome,
                          ),
                  },
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryKpis extends StatelessWidget {
  const _SummaryKpis({
    required this.transactionsAsync,
    required this.depositsAsync,
    required this.invoicesAsync,
  });

  final AsyncValue<List<StaffPaymentRecord>> transactionsAsync;
  final AsyncValue<List<StaffDepositRecord>> depositsAsync;
  final AsyncValue<List<StaffInvoiceRecord>> invoicesAsync;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    if (transactionsAsync.isLoading && !transactionsAsync.hasValue) {
      return const _PaymentsKpiSkeleton();
    }

    final payments =
        transactionsAsync.valueOrNull ?? const <StaffPaymentRecord>[];
    final deposits = depositsAsync.valueOrNull ?? const <StaffDepositRecord>[];
    final invoices = invoicesAsync.valueOrNull ?? const <StaffInvoiceRecord>[];

    final capturedTotal = payments
        .where((p) => p.status == PaymentStatus.captured)
        .fold<int>(0, (sum, p) => sum + p.amountPaise);
    final pendingTotal = payments
        .where(
          (p) =>
              p.status == PaymentStatus.created ||
              p.status == PaymentStatus.authorized,
        )
        .fold<int>(0, (sum, p) => sum + p.amountPaise);
    final depositsDueTotal = deposits
        .where((d) => d.isDue && d.status == DepositStatus.held)
        .fold<int>(0, (sum, d) => sum + d.amountPaise);

    return ResponsiveGrid(
      largeColumns: 4,
      spacing: s.md,
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: context.radii.mdBorder,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 3,
                decoration: const BoxDecoration(gradient: AppColors.gradKesari),
              ),
              KpiTile(
                label: 'Captured payments',
                value: formatInrFromPaise(capturedTotal),
                icon: AppIcons.rupee,
                deltaLabel:
                    '${payments.where((p) => p.status == PaymentStatus.captured).length} settled',
              ),
            ],
          ),
        ),
        KpiTile(
          label: 'Pending capture',
          value: formatInrFromPaise(pendingTotal),
          icon: AppIcons.hourglass,
          deltaLabel:
              '${payments.where((p) => p.status == PaymentStatus.created || p.status == PaymentStatus.authorized).length} open',
        ),
        KpiTile(
          label: 'Deposits due release',
          value: formatInrFromPaise(depositsDueTotal),
          icon: AppIcons.deposit,
          deltaLabel:
              '${deposits.where((d) => d.isDue && d.status == DepositStatus.held).length} eligible',
        ),
        KpiTile(
          label: 'Invoices issued',
          value: '${invoices.length}',
          icon: AppIcons.receipt,
          deltaLabel: '18% GST compliant',
        ),
      ],
    );
  }
}

class _TransactionsSection extends StatelessWidget {
  const _TransactionsSection({
    required this.transactionsAsync,
    required this.search,
    required this.statusFilter,
    required this.page,
    required this.pageSize,
    required this.onSearchChanged,
    required this.onStatusChanged,
    required this.onPageChanged,
    required this.onRetry,
    this.pendingRefundIds = const <String>{},
    this.onOpenBooking,
    this.onIssueRefund,
  });

  final AsyncValue<List<StaffPaymentRecord>> transactionsAsync;
  final String search;
  final PaymentStatus? statusFilter;
  final int page;
  final int pageSize;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<PaymentStatus?> onStatusChanged;
  final ValueChanged<int> onPageChanged;
  final VoidCallback onRetry;
  final Set<String> pendingRefundIds;
  final ValueChanged<String>? onOpenBooking;
  final ValueChanged<StaffPaymentRecord>? onIssueRefund;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final t = context.text;
    final c = context.colors;
    final bp = context.breakpoint;

    return transactionsAsync.when(
      loading: () => const _PaymentsTableSkeleton(),
      error: (err, _) => ErrorStateView(
        failure: err is AppFailure ? err : null,
        message: 'Could not load transaction records.',
        onRetry: onRetry,
      ),
      data: (items) {
        final q = search.trim().toLowerCase();
        final filtered = items.where((p) {
          if (statusFilter != null && p.status != statusFilter) return false;
          if (q.isEmpty) return true;
          return p.bookingReference.toLowerCase().contains(q) ||
              p.venueName.toLowerCase().contains(q) ||
              p.renterName.toLowerCase().contains(q) ||
              (p.providerOrderId?.toLowerCase().contains(q) ?? false);
        }).toList();

        final start = page * pageSize;
        final end = (start + pageSize).clamp(0, filtered.length);
        final pageRows = start < filtered.length
            ? filtered.sublist(start, end)
            : <StaffPaymentRecord>[];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: s.sm,
              runSpacing: s.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 300,
                  child: AppSearchField(
                    hintText: 'Search reference, venue, renter, or order ID',
                    onChanged: onSearchChanged,
                  ),
                ),
                AppFilterChip(
                  label: 'All (${items.length})',
                  selected: statusFilter == null,
                  onSelected: (_) => onStatusChanged(null),
                ),
                AppFilterChip(
                  label: 'Captured',
                  selected: statusFilter == PaymentStatus.captured,
                  onSelected: (_) => onStatusChanged(
                    statusFilter == PaymentStatus.captured
                        ? null
                        : PaymentStatus.captured,
                  ),
                ),
                AppFilterChip(
                  label: 'Pending',
                  selected: statusFilter == PaymentStatus.created,
                  onSelected: (_) => onStatusChanged(
                    statusFilter == PaymentStatus.created
                        ? null
                        : PaymentStatus.created,
                  ),
                ),
                AppFilterChip(
                  label: 'Refunded',
                  selected: statusFilter == PaymentStatus.refunded,
                  onSelected: (_) => onStatusChanged(
                    statusFilter == PaymentStatus.refunded
                        ? null
                        : PaymentStatus.refunded,
                  ),
                ),
              ],
            ),
            SizedBox(height: s.md),
            if (filtered.isEmpty)
              const EmptyStateView(
                title: 'No matching transactions',
                message:
                    'No payment records match the current search or filter.',
                icon: AppIcons.receipt,
              )
            else if (bp == AppBreakpoint.compact)
              Column(
                children: [
                  for (final row in pageRows) ...[
                    InkWell(
                      onTap: () => _showTransactionDialog(context, row),
                      borderRadius: context.radii.mdBorder,
                      child: _HairlineBox(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    row.bookingReference,
                                    style: t.body.semibold.tabular,
                                  ),
                                ),
                                _buildRowStatusPill(row),
                              ],
                            ),
                            SizedBox(height: s.xs),
                            Text(row.venueName, style: t.bodyLarge),
                            Text(
                              '${row.renterName} · ${row.method.wireValue.toUpperCase()}',
                              style: t.caption.withColor(c.inkMuted),
                            ),
                            SizedBox(height: s.sm),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  formatInrFromPaise(row.amountPaise),
                                  style: t.h3.tabular,
                                ),
                                Text(
                                  formatDateIst(
                                    row.capturedAtUtc ?? row.createdAtUtc,
                                    includeYear: true,
                                  ),
                                  style: t.caption.withColor(c.inkMuted),
                                ),
                              ],
                            ),
                            if (onOpenBooking != null ||
                                onIssueRefund != null) ...[
                              SizedBox(height: s.sm),
                              Wrap(
                                spacing: s.xs,
                                children: [
                                  if (onOpenBooking != null)
                                    AppTextButton(
                                      label: 'Open booking',
                                      onPressed: () =>
                                          onOpenBooking!(row.bookingId),
                                    ),
                                  if (onIssueRefund != null &&
                                      row.status == PaymentStatus.captured &&
                                      !_isPendingGatewayRefund(row))
                                    AppSecondaryButton(
                                      label: 'Refund',
                                      onPressed: () => onIssueRefund!(row),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: s.sm),
                  ],
                  PaginationFooter(
                    showingLabel: 'Page ${page + 1}',
                    hasPrevious: page > 0,
                    hasNext: end < filtered.length,
                    onPrevious: page > 0 ? () => onPageChanged(page - 1) : null,
                    onNext: end < filtered.length
                        ? () => onPageChanged(page + 1)
                        : null,
                  ),
                ],
              )
            else
              StaffDataTable<StaffPaymentRecord>(
                rows: pageRows,
                onRowOpen: (row) => _showTransactionDialog(context, row),
                columns: [
                  StaffTableColumn(
                    label: 'Booking',
                    flex: 2,
                    cellBuilder: (_, row) => Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          row.bookingReference,
                          style: t.caption.semibold.tabular,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (row.providerOrderId != null)
                          Text(
                            row.providerOrderId!,
                            style: t.caption.withColor(c.inkMuted).tabular,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  StaffTableColumn(
                    label: 'Venue & Organiser',
                    flex: 3,
                    cellBuilder: (_, row) => Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          row.venueName,
                          style: t.caption.semibold,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          row.renterName,
                          style: t.caption.withColor(c.inkMuted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  StaffTableColumn(
                    label: 'Method',
                    cellBuilder: (_, row) => Text(
                      row.method.wireValue.toUpperCase(),
                      style: t.caption.semibold,
                    ),
                  ),
                  StaffTableColumn(
                    label: 'Date (IST)',
                    flex: 2,
                    cellBuilder: (_, row) => Text(
                      formatDateIst(
                        row.capturedAtUtc ?? row.createdAtUtc,
                        includeYear: true,
                      ),
                      style: t.body.tabular,
                    ),
                  ),
                  StaffTableColumn(
                    label: 'Status',
                    flex: 2,
                    cellBuilder: (_, row) => FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: _buildRowStatusPill(row),
                    ),
                  ),
                  StaffTableColumn(
                    label: 'Amount',
                    flex: 2,
                    numeric: true,
                    cellBuilder: (_, row) => Text(
                      formatInrFromPaise(row.amountPaise),
                      style: t.body.semibold.tabular,
                    ),
                  ),
                ],
                rowActionsBuilder: (_, row) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onIssueRefund != null &&
                        row.status == PaymentStatus.captured &&
                        !_isPendingGatewayRefund(row))
                      AppIconButton(
                        icon: AppIcons.refund,
                        tooltip: 'Issue refund',
                        onPressed: () => onIssueRefund!(row),
                      )
                    else
                      AppTextButton(
                        label: 'View',
                        onPressed: () => _showTransactionDialog(context, row),
                      ),
                  ],
                ),
                footer: PaginationFooter(
                  showingLabel:
                      'Showing ${start + 1}–$end of ${filtered.length}',
                  hasPrevious: page > 0,
                  hasNext: end < filtered.length,
                  onPrevious: page > 0 ? () => onPageChanged(page - 1) : null,
                  onNext: end < filtered.length
                      ? () => onPageChanged(page + 1)
                      : null,
                ),
              ),
          ],
        );
      },
    );
  }

  bool _isPendingGatewayRefund(StaffPaymentRecord row) =>
      row.status == PaymentStatus.captured && pendingRefundIds.contains(row.id);

  StatusPill _buildRowStatusPill(StaffPaymentRecord row) {
    final pendingRefund = _isPendingGatewayRefund(row);
    return StatusPill(
      label: pendingRefund
          ? 'Processing at gateway'
          : _paymentStatusLabel(row.status),
      tone: pendingRefund ? StatusTone.warning : _paymentStatusTone(row.status),
    );
  }

  void _showTransactionDialog(BuildContext context, StaffPaymentRecord row) {
    final s = context.space;
    final t = context.text;
    final pendingRefund = _isPendingGatewayRefund(row);
    AppDialog.show<void>(
      context,
      icon: AppIcons.receipt,
      title: 'Payment ${row.bookingReference}',
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: s.xs,
            runSpacing: s.xs,
            children: [
              AppChoiceChip(
                label: 'Ref ${row.bookingReference} · Copy',
                selected: false,
                onSelected: () => copyWithFeedback(
                  context,
                  row.bookingReference,
                  label: 'Reference copied',
                ),
              ),
              if (row.providerOrderId != null)
                AppChoiceChip(
                  label: '${row.providerOrderId!} · Copy',
                  selected: false,
                  onSelected: () => copyWithFeedback(
                    context,
                    row.providerOrderId!,
                    label: 'Gateway order ID',
                  ),
                ),
            ],
          ),
          SizedBox(height: s.sm),
          _KeyValueRow(label: 'Payment ID', value: row.id),
          _KeyValueRow(label: 'Venue', value: row.venueName),
          _KeyValueRow(label: 'Organiser', value: row.renterName),
          _KeyValueRow(
            label: 'Method',
            value: row.method.wireValue.toUpperCase(),
          ),
          _KeyValueRow(
            label: 'Status',
            value: pendingRefund
                ? '${_paymentStatusLabel(row.status)} · Processing at gateway'
                : _paymentStatusLabel(row.status),
          ),
          _KeyValueRow(
            label: 'Amount',
            value: formatInrFromPaise(row.amountPaise),
            emphasize: true,
          ),
          if (row.providerOrderId != null)
            _KeyValueRow(label: 'Gateway order', value: row.providerOrderId!),
          SizedBox(height: s.xs),
          Text(
            'Created: ${formatDateIst(row.createdAtUtc, includeYear: true)} ${formatTimeIst(row.createdAtUtc)}',
            style: t.caption,
          ),
        ],
      ),
      actions: [
        if (onIssueRefund != null &&
            row.status == PaymentStatus.captured &&
            !pendingRefund)
          AppDestructiveButton(
            label: 'Refund',
            onPressed: () {
              Navigator.of(context).pop();
              onIssueRefund!(row);
            },
          ),
        if (onOpenBooking != null)
          AppSecondaryButton(
            label: 'Open booking',
            onPressed: () {
              Navigator.of(context).pop();
              onOpenBooking!(row.bookingId);
            },
          ),
        AppPrimaryButton(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _PendingPaymentsSection extends StatelessWidget {
  const _PendingPaymentsSection({
    required this.transactionsAsync,
    required this.bookingsAsync,
    required this.onRetry,
    this.onOpenBooking,
  });

  final AsyncValue<List<StaffPaymentRecord>> transactionsAsync;
  final AsyncValue<List<StaffConsoleBooking>> bookingsAsync;
  final VoidCallback onRetry;
  final ValueChanged<String>? onOpenBooking;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final t = context.text;
    final c = context.colors;

    if (transactionsAsync.isLoading && !transactionsAsync.hasValue) {
      return const _PaymentsTableSkeleton();
    }
    if (transactionsAsync.hasError) {
      final err = transactionsAsync.error;
      return ErrorStateView(
        failure: err is AppFailure ? err : null,
        message: 'Could not load pending payments.',
        onRetry: onRetry,
      );
    }

    final pendingTx =
        (transactionsAsync.valueOrNull ?? const <StaffPaymentRecord>[])
            .where(
              (p) =>
                  p.status == PaymentStatus.created ||
                  p.status == PaymentStatus.authorized,
            )
            .toList();

    final awaitingBookings = (bookingsAsync.valueOrNull ??
            const <StaffConsoleBooking>[])
        .where((b) => b.status == BookingStatus.approved)
        .toList()
      ..sort((a, b) {
        final da = a.paymentDeadlineUtc ??
            a.decidedAtUtc?.add(Duration(hours: a.paymentDeadlineHours)) ??
            a.startsAtUtc;
        final db = b.paymentDeadlineUtc ??
            b.decidedAtUtc?.add(Duration(hours: b.paymentDeadlineHours)) ??
            b.startsAtUtc;
        return da.compareTo(db);
      });

    if (pendingTx.isEmpty && awaitingBookings.isEmpty) {
      return const EmptyStateView(
        title: 'No pending payments',
        message: 'All approved bookings and payment orders have settled.',
        icon: AppIcons.checkCircle,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (awaitingBookings.isNotEmpty) ...[
          const SectionHeader(
            title: 'Approved bookings awaiting payment',
            subtitle: 'Sorted by earliest payment deadline in IST.',
          ),
          SizedBox(height: s.sm),
          for (final b in awaitingBookings) ...[
            _PendingBookingCard(
              booking: b,
              onOpen: () => _openPendingBookingModal(context, b),
            ),
            SizedBox(height: s.sm),
          ],
          SizedBox(height: s.md),
        ],
        if (pendingTx.isNotEmpty) ...[
          const SectionHeader(
            title: 'Open payment orders',
            subtitle: 'Orders awaiting gateway capture confirmation.',
          ),
          SizedBox(height: s.sm),
          for (final tx in pendingTx) ...[
            InkWell(
              onTap: () => _openPendingOrderModal(context, tx),
              borderRadius: context.radii.mdBorder,
              child: _HairlineBox(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                tx.bookingReference,
                                style: t.body.semibold.tabular,
                              ),
                              SizedBox(width: s.sm),
                              StatusPill(
                                label: _paymentStatusLabel(tx.status),
                                tone: _paymentStatusTone(tx.status),
                              ),
                            ],
                          ),
                          SizedBox(height: s.xxs),
                          Text(
                            '${tx.venueName} · ${tx.renterName}',
                            style: t.body.withColor(c.inkMuted),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          formatInrFromPaise(tx.amountPaise),
                          style: t.h3.tabular,
                        ),
                        Text(
                          'Created ${formatRelativeTime(tx.createdAtUtc)}',
                          style: t.caption.withColor(c.inkMuted),
                        ),
                      ],
                    ),
                    SizedBox(width: s.sm),
                    AppIcon(
                      AppIcons.chevronRight,
                      size: 16,
                      color: c.inkMuted,
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: s.sm),
          ],
        ],
      ],
    );
  }

  void _openPendingBookingModal(
    BuildContext context,
    StaffConsoleBooking b,
  ) {
    final s = context.space;
    AppDialog.show<void>(
      context,
      icon: AppIcons.hourglass,
      title: 'Awaiting payment · ${b.referenceCode}',
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppChoiceChip(
            label: 'Ref ${b.referenceCode} · Copy',
            selected: false,
            onSelected: () => copyWithFeedback(
              context,
              b.referenceCode,
              label: 'Booking reference',
            ),
          ),
          SizedBox(height: s.sm),
          _KeyValueRow(label: 'Event', value: b.eventName),
          _KeyValueRow(label: 'Venue', value: b.venueName),
          _KeyValueRow(label: 'Organiser', value: b.organisationName),
          _KeyValueRow(
            label: 'Total payable',
            value: formatInrFromPaise(b.totalPayablePaise),
            emphasize: true,
          ),
        ],
      ),
      actions: [
        if (onOpenBooking != null)
          AppSecondaryButton(
            label: 'Open booking',
            onPressed: () {
              Navigator.of(context).pop();
              onOpenBooking!(b.id);
            },
          ),
        AppPrimaryButton(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  void _openPendingOrderModal(BuildContext context, StaffPaymentRecord tx) {
    final s = context.space;
    AppDialog.show<void>(
      context,
      icon: AppIcons.receipt,
      title: 'Open order · ${tx.bookingReference}',
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: s.xs,
            runSpacing: s.xs,
            children: [
              AppChoiceChip(
                label: 'Ref ${tx.bookingReference} · Copy',
                selected: false,
                onSelected: () => copyWithFeedback(
                  context,
                  tx.bookingReference,
                  label: 'Reference copied',
                ),
              ),
              if (tx.providerOrderId != null)
                AppChoiceChip(
                  label: '${tx.providerOrderId!} · Copy',
                  selected: false,
                  onSelected: () => copyWithFeedback(
                    context,
                    tx.providerOrderId!,
                    label: 'Order ID copied',
                  ),
                ),
            ],
          ),
          SizedBox(height: s.sm),
          _KeyValueRow(label: 'Order ID', value: tx.providerOrderId ?? tx.id),
          _KeyValueRow(label: 'Venue', value: tx.venueName),
          _KeyValueRow(label: 'Organiser', value: tx.renterName),
          _KeyValueRow(
            label: 'Amount',
            value: formatInrFromPaise(tx.amountPaise),
            emphasize: true,
          ),
        ],
      ),
      actions: [
        if (onOpenBooking != null)
          AppSecondaryButton(
            label: 'Open booking',
            onPressed: () {
              Navigator.of(context).pop();
              onOpenBooking!(tx.bookingId);
            },
          ),
        AppPrimaryButton(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _PendingBookingCard extends StatelessWidget {
  const _PendingBookingCard({required this.booking, this.onOpen});

  final StaffConsoleBooking booking;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final t = context.text;
    final c = context.colors;

    final deadline = booking.paymentDeadlineUtc ??
        (booking.decidedAtUtc ?? booking.createdAtUtc)
            .add(Duration(hours: booking.paymentDeadlineHours));
    final remaining = deadline.difference(DateTime.now().toUtc());
    final urgent = remaining.inHours < 6;

    return InkWell(
      onTap: onOpen,
      borderRadius: context.radii.mdBorder,
      child: LinenCard(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: s.sm,
                    runSpacing: s.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        booking.referenceCode,
                        style: t.body.semibold.tabular,
                      ),
                      StatusPill(
                        label: remaining.isNegative
                            ? 'Payment deadline passed'
                            : 'Due in ${formatDuration(remaining)}',
                        tone: remaining.isNegative
                            ? StatusTone.danger
                            : (urgent ? StatusTone.warning : StatusTone.brass),
                        icon: AppIcons.clock,
                      ),
                    ],
                  ),
                  SizedBox(height: s.xs),
                  Text(booking.eventName, style: t.h3),
                  Text(
                    '${booking.venueName} · ${booking.organisationName}',
                    style: t.body.withColor(c.inkMuted),
                  ),
                  SizedBox(height: s.xxs),
                  Text(
                    'Deadline: ${formatDateIst(deadline, includeYear: true)} ${formatTimeIst(deadline)}',
                    style: t.caption.withColor(c.inkMuted),
                  ),
                ],
              ),
            ),
            SizedBox(width: s.md),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatInrFromPaise(booking.totalPayablePaise),
                  style: t.h3.tabular,
                ),
                if (onOpen != null) ...[
                  SizedBox(height: s.xs),
                  AppSecondaryButton(
                    label: 'Inspect booking',
                    onPressed: onOpen,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DepositsDueSection extends StatelessWidget {
  const _DepositsDueSection({
    required this.depositsAsync,
    required this.canRelease,
    required this.onRetry,
    this.onReleaseDeposit,
    this.onOpenBooking,
  });

  final AsyncValue<List<StaffDepositRecord>> depositsAsync;
  final bool canRelease;
  final VoidCallback onRetry;
  final ValueChanged<StaffDepositRecord>? onReleaseDeposit;
  final ValueChanged<String>? onOpenBooking;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final t = context.text;
    final c = context.colors;
    final bp = context.breakpoint;

    return depositsAsync.when(
      loading: () => const _PaymentsTableSkeleton(),
      error: (err, _) => ErrorStateView(
        failure: err is AppFailure ? err : null,
        message: 'Could not load security deposits.',
        onRetry: onRetry,
      ),
      data: (deposits) {
        if (deposits.isEmpty) {
          return const EmptyStateView(
            title: 'No security deposits held',
            message:
                'Security deposits for active and completed bookings appear here.',
            icon: AppIcons.deposit,
          );
        }
        final sorted = List<StaffDepositRecord>.from(deposits)
          ..sort((a, b) {
            if (a.isDue != b.isDue) return a.isDue ? -1 : 1;
            return a.eligibleAtUtc.compareTo(b.eligibleAtUtc);
          });

        if (bp == AppBreakpoint.compact) {
          return Column(
            children: [
              for (final dep in sorted) ...[
                InkWell(
                  onTap: () => _openDepositDetail(context, dep),
                  borderRadius: context.radii.mdBorder,
                  child: _HairlineBox(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                dep.bookingReference,
                                style: t.body.semibold.tabular,
                              ),
                            ),
                            StatusPill(
                              label:
                                  dep.isDue && dep.status == DepositStatus.held
                                      ? 'Due for release'
                                      : _depositStatusLabel(dep.status),
                              tone:
                                  dep.isDue && dep.status == DepositStatus.held
                                      ? StatusTone.warning
                                      : _depositStatusTone(dep.status),
                            ),
                          ],
                        ),
                        SizedBox(height: s.xs),
                        Text(dep.venueName, style: t.bodyLarge),
                        Text(
                          dep.renterName,
                          style: t.caption.withColor(c.inkMuted),
                        ),
                        SizedBox(height: s.sm),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              formatInrFromPaise(dep.amountPaise),
                              style: t.h3.tabular,
                            ),
                            Text(
                              'Eligible ${formatDateIst(dep.eligibleAtUtc, includeYear: true)}',
                              style: t.caption.withColor(c.inkMuted),
                            ),
                          ],
                        ),
                        if (canRelease &&
                            onReleaseDeposit != null &&
                            dep.status == DepositStatus.held) ...[
                          SizedBox(height: s.sm),
                          AppSecondaryButton(
                            label: 'Release deposit',
                            onPressed: () => onReleaseDeposit!(dep),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                SizedBox(height: s.sm),
              ],
            ],
          );
        }

        return StaffDataTable<StaffDepositRecord>(
          rows: sorted,
          onRowOpen: (row) => _openDepositDetail(context, row),
          columns: [
            StaffTableColumn(
              label: 'Booking',
              flex: 2,
              cellBuilder: (_, dep) => Text(
                dep.bookingReference,
                style: t.body.semibold.tabular,
              ),
            ),
            StaffTableColumn(
              label: 'Venue & Organiser',
              flex: 3,
              cellBuilder: (_, dep) => Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    dep.venueName,
                    style: t.caption.semibold,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    dep.renterName,
                    style: t.caption.withColor(c.inkMuted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            StaffTableColumn(
              label: 'Eligible date',
              flex: 2,
              cellBuilder: (_, dep) => Text(
                formatDateIst(dep.eligibleAtUtc, includeYear: true),
                style: t.body.tabular,
              ),
            ),
            StaffTableColumn(
              label: 'Status',
              flex: 2,
              cellBuilder: (_, dep) => FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: StatusPill(
                  label: dep.isDue && dep.status == DepositStatus.held
                      ? 'Due for release'
                      : _depositStatusLabel(dep.status),
                  tone: dep.isDue && dep.status == DepositStatus.held
                      ? StatusTone.warning
                      : _depositStatusTone(dep.status),
                ),
              ),
            ),
            StaffTableColumn(
              label: 'Held amount',
              flex: 2,
              numeric: true,
              cellBuilder: (_, dep) => Text(
                formatInrFromPaise(dep.amountPaise),
                style: t.body.semibold.tabular,
              ),
            ),
          ],
          rowActionsBuilder: (_, dep) => canRelease &&
                  onReleaseDeposit != null &&
                  dep.status == DepositStatus.held
              ? AppSecondaryButton(
                  label: 'Release',
                  onPressed: () => onReleaseDeposit!(dep),
                )
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: StatusPill(
                    label: dep.isDue ? 'Ready' : 'Scheduled',
                    tone: dep.isDue ? StatusTone.brass : StatusTone.neutral,
                  ),
                ),
        );
      },
    );
  }

  void _openDepositDetail(BuildContext context, StaffDepositRecord dep) {
    final s = context.space;
    AppDialog.show<void>(
      context,
      icon: AppIcons.deposit,
      title: 'Security deposit · ${dep.bookingReference}',
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: s.xs,
            runSpacing: s.xs,
            children: [
              AppChoiceChip(
                label: 'Ref ${dep.bookingReference} · Copy',
                selected: false,
                onSelected: () => copyWithFeedback(
                  context,
                  dep.bookingReference,
                  label: 'Reference copied',
                ),
              ),
              AppChoiceChip(
                label: 'ID ${dep.id} · Copy',
                selected: false,
                onSelected: () => copyWithFeedback(
                  context,
                  dep.id,
                  label: 'Deposit ID copied',
                ),
              ),
            ],
          ),
          SizedBox(height: s.sm),
          _KeyValueRow(label: 'Venue', value: dep.venueName),
          _KeyValueRow(label: 'Organiser', value: dep.renterName),
          _KeyValueRow(
            label: 'Held amount',
            value: formatInrFromPaise(dep.amountPaise),
            emphasize: true,
          ),
          _KeyValueRow(
            label: 'Eligible release',
            value: formatDateIst(dep.eligibleAtUtc, includeYear: true),
          ),
          _KeyValueRow(
            label: 'Status',
            value: _depositStatusLabel(dep.status),
          ),
        ],
      ),
      actions: [
        if (canRelease &&
            onReleaseDeposit != null &&
            dep.status == DepositStatus.held)
          AppSecondaryButton(
            label: 'Release deposit',
            onPressed: () {
              Navigator.of(context).pop();
              onReleaseDeposit!(dep);
            },
          ),
        if (onOpenBooking != null)
          AppSecondaryButton(
            label: 'Open booking',
            onPressed: () {
              Navigator.of(context).pop();
              onOpenBooking!(dep.bookingId);
            },
          ),
        AppPrimaryButton(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _InvoicesSection extends StatelessWidget {
  const _InvoicesSection({
    required this.invoicesAsync,
    required this.onRetry,
    this.onOpenBooking,
    this.onReissueInvoice,
    this.onDownloadPdf,
  });

  final AsyncValue<List<StaffInvoiceRecord>> invoicesAsync;
  final VoidCallback onRetry;
  final ValueChanged<String>? onOpenBooking;
  final ValueChanged<StaffInvoiceRecord>? onReissueInvoice;
  final Future<void> Function(StaffInvoiceRecord inv)? onDownloadPdf;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final t = context.text;
    final c = context.colors;
    final bp = context.breakpoint;

    return invoicesAsync.when(
      loading: () => const _PaymentsTableSkeleton(),
      error: (err, _) => ErrorStateView(
        failure: err is AppFailure ? err : null,
        message: 'Could not load GST invoices.',
        onRetry: onRetry,
      ),
      data: (invoices) {
        if (invoices.isEmpty) {
          return const EmptyStateView(
            title: 'No invoices issued yet',
            message: 'Tax invoices appear here once venue payments settle.',
            icon: AppIcons.receipt,
          );
        }

        if (bp == AppBreakpoint.compact) {
          return Column(
            children: [
              for (final inv in invoices) ...[
                InkWell(
                  onTap: () => _openInvoicePreview(context, inv),
                  borderRadius: context.radii.mdBorder,
                  child: _HairlineBox(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                inv.number,
                                style: t.body.semibold.tabular,
                              ),
                            ),
                            StatusPill(
                              label: inv.gstSplitLabel,
                              tone: StatusTone.info,
                            ),
                          ],
                        ),
                        SizedBox(height: s.xs),
                        Text(inv.venueName, style: t.bodyLarge),
                        Text(
                          '${inv.bookingReference} · ${inv.renterName}',
                          style: t.caption.withColor(c.inkMuted),
                        ),
                        SizedBox(height: s.sm),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              formatInrFromPaise(inv.totalPaise),
                              style: t.h3.tabular,
                            ),
                            AppSecondaryButton(
                              label: 'View PDF',
                              leadingIcon: AppIcons.download,
                              onPressed: () =>
                                  _openInvoicePreview(context, inv),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: s.sm),
              ],
            ],
          );
        }

        return StaffDataTable<StaffInvoiceRecord>(
          rows: invoices,
          onRowOpen: (inv) => _openInvoicePreview(context, inv),
          columns: [
            StaffTableColumn(
              label: 'Invoice #',
              flex: 2,
              cellBuilder: (_, inv) => Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    inv.number,
                    style: t.caption.semibold.tabular,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    inv.bookingReference,
                    style: t.caption.withColor(c.inkMuted).tabular,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            StaffTableColumn(
              label: 'Venue & Organiser',
              flex: 3,
              cellBuilder: (_, inv) => Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    inv.venueName,
                    style: t.caption.semibold,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    inv.renterName,
                    style: t.caption.withColor(c.inkMuted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            StaffTableColumn(
              label: 'GST Split',
              flex: 2,
              cellBuilder: (_, inv) => FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: StatusPill(
                  label: inv.gstSplitLabel.split(' (').first,
                  tone: StatusTone.info,
                ),
              ),
            ),
            StaffTableColumn(
              label: 'Issued (IST)',
              flex: 2,
              cellBuilder: (_, inv) => Text(
                formatDateIst(inv.issuedAtUtc, includeYear: true),
                style: t.body.tabular,
              ),
            ),
            StaffTableColumn(
              label: 'Total',
              flex: 2,
              numeric: true,
              cellBuilder: (_, inv) => Text(
                formatInrFromPaise(inv.totalPaise),
                style: t.body.semibold.tabular,
              ),
            ),
          ],
          rowActionsBuilder: (_, inv) => AppTextButton(
            label: 'Preview',
            leadingIcon: AppIcons.eye,
            onPressed: () => _openInvoicePreview(context, inv),
          ),
        );
      },
    );
  }

  void _openInvoicePreview(BuildContext context, StaffInvoiceRecord inv) {
    final s = context.space;
    final t = context.text;
    final c = context.colors;

    AppDialog.show<void>(
      context,
      icon: AppIcons.invoiceDesign,
      title: 'Tax Invoice ${inv.number}',
      body: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'SJB Institute of Technology · Bengaluru, Karnataka',
                style: t.body.semibold,
              ),
              Text(
                'GSTIN 29AABCS0000A1Z5 · HSN/SAC 997212',
                style: t.caption.withColor(c.inkMuted),
              ),
              SizedBox(height: s.xs),
              Wrap(
                spacing: s.xs,
                runSpacing: s.xs,
                children: [
                  AppChoiceChip(
                    label: '${inv.number} · Copy',
                    selected: false,
                    onSelected: () => copyWithFeedback(
                      context,
                      inv.number,
                      label: 'Invoice number',
                    ),
                  ),
                  AppChoiceChip(
                    label: '${inv.bookingReference} · Copy',
                    selected: false,
                    onSelected: () => copyWithFeedback(
                      context,
                      inv.bookingReference,
                      label: 'Booking ref',
                    ),
                  ),
                ],
              ),
              SizedBox(height: s.md),
              _HairlineBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _KeyValueRow(
                      label: 'Booking ref',
                      value: inv.bookingReference,
                    ),
                    _KeyValueRow(label: 'Venue', value: inv.venueName),
                    _KeyValueRow(label: 'Organiser', value: inv.renterName),
                    _KeyValueRow(
                      label: 'Issued date',
                      value: formatDateIst(inv.issuedAtUtc, includeYear: true),
                    ),
                    Divider(height: s.md, color: c.line),
                    _KeyValueRow(
                      label: 'Taxable base',
                      value: formatInrFromPaise(inv.taxablePaise),
                    ),
                    _KeyValueRow(
                      label: 'GST (${inv.gstSplitLabel})',
                      value: formatInrFromPaise(inv.gstPaise),
                    ),
                    _KeyValueRow(
                      label: 'Security deposit (exempt)',
                      value: formatInrFromPaise(inv.depositPaise),
                    ),
                    Divider(height: s.md, color: c.line),
                    _KeyValueRow(
                      label: 'Invoice total',
                      value: formatInrFromPaise(inv.totalPaise),
                      emphasize: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (onReissueInvoice != null)
          AppTextButton(
            label: 'Re-issue',
            onPressed: () {
              Navigator.of(context).pop();
              onReissueInvoice!(inv);
            },
          ),
        if (onOpenBooking != null)
          AppSecondaryButton(
            label: 'Open booking',
            onPressed: () {
              Navigator.of(context).pop();
              onOpenBooking!(inv.bookingId);
            },
          ),
        AppPrimaryButton(
          label: 'Download PDF',
          leadingIcon: AppIcons.download,
          onPressed: () {
            Navigator.of(context).pop();
            if (onDownloadPdf != null) {
              onDownloadPdf!(inv);
            } else {
              AppToast.show(
                context,
                message: 'Prepared ${inv.number}.pdf for download.',
                tone: AppToastTone.success,
              );
            }
          },
        ),
      ],
    );
  }
}

class _ReconciliationSection extends StatelessWidget {
  const _ReconciliationSection({
    required this.reconciliationAsync,
    required this.selectedDate,
    required this.onDateChanged,
    required this.onRetry,
  });

  final AsyncValue<StaffReconciliationSummary> reconciliationAsync;
  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateChanged;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final t = context.text;
    final c = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinenCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Settlement date (IST)', style: t.overline),
                    SizedBox(height: s.xxs),
                    Text(
                      formatDateIst(selectedDate, includeYear: true),
                      style: t.h3,
                    ),
                  ],
                ),
              ),
              AppTextButton(
                label: 'Previous day',
                leadingIcon: AppIcons.chevronLeft,
                onPressed: () => onDateChanged(
                  selectedDate.subtract(const Duration(days: 1)),
                ),
              ),
              SizedBox(width: s.xs),
              AppTextButton(
                label: 'Next day',
                leadingIcon: AppIcons.chevronRight,
                onPressed: () => onDateChanged(
                  selectedDate.add(const Duration(days: 1)),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: s.md),
        reconciliationAsync.when(
          loading: () => const _PaymentsKpiSkeleton(),
          error: (err, _) => ErrorStateView(
            failure: err is AppFailure ? err : null,
            message: 'Could not load daily reconciliation summary.',
            onRetry: onRetry,
          ),
          data: (summary) {
            final clean = summary.mismatchCount == 0;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ResponsiveGrid(
                  largeColumns: 4,
                  spacing: s.md,
                  children: [
                    KpiTile(
                      label: 'Total captured',
                      value: formatInrFromPaise(summary.totalCapturedPaise),
                      icon: AppIcons.rupee,
                    ),
                    KpiTile(
                      label: 'Gateway records',
                      value: '${summary.totalRecords}',
                      icon: AppIcons.receipt,
                    ),
                    KpiTile(
                      label: 'Matched',
                      value: '${summary.matchedCount}',
                      icon: AppIcons.checkCircle,
                    ),
                    KpiTile(
                      label: 'Mismatches',
                      value: '${summary.mismatchCount}',
                      icon: AppIcons.alert,
                    ),
                  ],
                ),
                SizedBox(height: s.md),
                _HairlineBox(
                  child: Row(
                    children: [
                      AppIcon(
                        clean ? AppIcons.shieldCheck : AppIcons.alert,
                        size: 20,
                        color: clean ? c.success : c.warning,
                      ),
                      SizedBox(width: s.sm),
                      Expanded(
                        child: Text(
                          clean
                              ? 'Daily reconciliation balanced for ${formatDateIst(summary.dateIst, includeYear: true)}: ${summary.matchedCount} of ${summary.totalRecords} records matched.'
                              : '${summary.mismatchCount} gateway discrepancy item(s) flagged for review on ${formatDateIst(summary.dateIst, includeYear: true)}.',
                          style: t.body,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _HairlineBox extends StatelessWidget {
  const _HairlineBox({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    return Container(
      padding: EdgeInsets.all(s.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: r.mdBorder,
        border: Border.all(color: c.line),
      ),
      child: child,
    );
  }
}

class _KeyValueRow extends StatelessWidget {
  const _KeyValueRow({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final c = context.colors;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: context.space.xxs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: emphasize ? t.body.semibold : t.body.withColor(c.inkMuted),
            ),
          ),
          SizedBox(width: context.space.sm),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: emphasize ? t.body.semibold.tabular : t.body.tabular,
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentsKpiSkeleton extends StatelessWidget {
  const _PaymentsKpiSkeleton();

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    return ResponsiveGrid(
      largeColumns: 4,
      spacing: s.md,
      children: const [
        AppSkeletonBox(height: 96),
        AppSkeletonBox(height: 96),
        AppSkeletonBox(height: 96),
        AppSkeletonBox(height: 96),
      ],
    );
  }
}

class _PaymentsTableSkeleton extends StatelessWidget {
  const _PaymentsTableSkeleton();

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    return _HairlineBox(
      child: Column(
        children: [
          for (var i = 0; i < 4; i++) ...[
            const AppSkeletonLine(height: 20),
            if (i < 3) SizedBox(height: s.md),
          ],
        ],
      ),
    );
  }
}

String _paymentStatusLabel(PaymentStatus status) => switch (status) {
      PaymentStatus.created => 'Created',
      PaymentStatus.authorized => 'Authorized',
      PaymentStatus.captured => 'Captured',
      PaymentStatus.failed => 'Failed',
      PaymentStatus.refunded => 'Refunded',
      PaymentStatus.partiallyRefunded => 'Partial refund',
    };

StatusTone _paymentStatusTone(PaymentStatus status) => switch (status) {
      PaymentStatus.captured => StatusTone.success,
      PaymentStatus.created || PaymentStatus.authorized => StatusTone.warning,
      PaymentStatus.failed => StatusTone.danger,
      PaymentStatus.refunded ||
      PaymentStatus.partiallyRefunded =>
        StatusTone.info,
    };

String _depositStatusLabel(DepositStatus status) => switch (status) {
      DepositStatus.held => 'Held',
      DepositStatus.released => 'Released',
      DepositStatus.partiallyReleased => 'Partially released',
      DepositStatus.forfeited => 'Forfeited',
    };

StatusTone _depositStatusTone(DepositStatus status) => switch (status) {
      DepositStatus.held => StatusTone.brass,
      DepositStatus.released => StatusTone.success,
      DepositStatus.partiallyReleased => StatusTone.info,
      DepositStatus.forfeited => StatusTone.danger,
    };
