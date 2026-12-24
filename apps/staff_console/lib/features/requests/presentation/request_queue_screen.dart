import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/requests/presentation/requests_controller.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';

/// Request Queue Screen (F-B2):
/// - Desktop 56 px `StaffDataTable` with J/K/Enter/A/`/` keyboard shortcuts
/// - Saved views, filter bar, triage tabs, bulk selection with partial-result dialog
/// - Compact swipeable cards gated by `ConfirmationSheet` & 6-second Undo toast
class RequestQueueScreen extends ConsumerStatefulWidget {
  const RequestQueueScreen({
    required this.onOpenRequest,
    this.initialTriage,
    this.initialNeedsPrincipal,
    this.initialSearch,
    this.onFilterUrlSync,
    this.isOffline = false,
    super.key,
  });

  final ValueChanged<String> onOpenRequest;
  final QueueTriageTab? initialTriage;
  final bool? initialNeedsPrincipal;
  final String? initialSearch;
  final void Function(Map<String, String> queryParams)? onFilterUrlSync;
  final bool isOffline;

  @override
  ConsumerState<RequestQueueScreen> createState() => _RequestQueueScreenState();
}

class _RequestQueueScreenState extends ConsumerState<RequestQueueScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final FocusNode _keyboardFocus = FocusNode();

  final Set<String> _selectedIds = <String>{};
  final Set<String> _collapsingIds = <String>{};
  int _pageIndex = 0;
  static const int _pageSize = 15;
  int _focusedRowIndex = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initialSearch != null) {
      _searchController.text = widget.initialSearch!;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = ref.read(queueFilterProvider);
      var updated = current;
      if (widget.initialTriage != null) {
        updated = updated.copyWith(triageTab: widget.initialTriage);
      }
      if (widget.initialNeedsPrincipal != null) {
        updated = updated.copyWith(
          needsPrincipalOnly: widget.initialNeedsPrincipal,
        );
      }
      if (widget.initialSearch != null) {
        updated = updated.copyWith(searchQuery: widget.initialSearch);
      }
      if (updated != current) {
        ref.read(queueFilterProvider.notifier).state = updated;
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    _keyboardFocus.dispose();
    super.dispose();
  }

  void _updateFilters(QueueFilterState next) {
    setState(() {
      _pageIndex = 0;
      _focusedRowIndex = 0;
      _selectedIds.clear();
    });
    ref.read(queueFilterProvider.notifier).state = next;
    widget.onFilterUrlSync?.call({
      'tab': next.triageTab.name,
      if (next.needsPrincipalOnly) 'principal': '1',
      if (next.venueId != null) 'venue': next.venueId!,
      if (next.searchQuery.isNotEmpty) 'q': next.searchQuery,
    });
  }

  KeyEventResult _handleQueueKey(
    KeyEvent event,
    List<StaffConsoleBooking> visibleRows,
    AuthState auth,
  ) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (_searchFocus.hasFocus) return KeyEventResult.ignored;

    if (event.logicalKey == LogicalKeyboardKey.slash) {
      _searchFocus.requestFocus();
      return KeyEventResult.handled;
    }
    if (visibleRows.isEmpty) return KeyEventResult.ignored;

    if (event.logicalKey == LogicalKeyboardKey.keyJ ||
        event.logicalKey == LogicalKeyboardKey.arrowDown) {
      setState(() {
        _focusedRowIndex =
            (_focusedRowIndex + 1).clamp(0, visibleRows.length - 1);
      });
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyK ||
        event.logicalKey == LogicalKeyboardKey.arrowUp) {
      setState(() {
        _focusedRowIndex =
            (_focusedRowIndex - 1).clamp(0, visibleRows.length - 1);
      });
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter) {
      widget.onOpenRequest(visibleRows[_focusedRowIndex].id);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyA &&
        auth.hasPermission(PermissionCode.bookingsApprove)) {
      _quickApprove(visibleRows[_focusedRowIndex]);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<bool> _quickApprove(StaffConsoleBooking booking) async {
    final amountStr = formatInrFromPaise(booking.totalPayablePaise);
    final ok = await ConfirmationSheet.show(
      context,
      title: 'Approve ${booking.referenceCode}?',
      consequenceText:
          'The renter will be asked to pay $amountStr within ${booking.paymentDeadlineHours} hours.',
      confirmLabel: 'Confirm approval',
      details: Text(
        booking.plainEnglishSummary,
        style: context.text.body,
      ),
    );
    if (!ok || !mounted) return false;

    setState(() => _collapsingIds.add(booking.id));
    final res = await ref.read(requestActionsProvider).decide(
          bookingId: booking.id,
          decision: ApprovalDecision.approve,
          expectedVersion: booking.version,
          paymentDeadlineHours: booking.paymentDeadlineHours,
        );
    if (!mounted) return false;

    return res.fold(
      ok: (outcome) {
        Future<void>.delayed(context.motion.base, () {
          if (mounted) {
            setState(() => _collapsingIds.remove(booking.id));
          }
        });
        AppToast.show(
          context,
          message: 'Approved ${booking.referenceCode}.',
          tone: AppToastTone.success,
          actionLabel: outcome.undoToken == null ? null : 'Undo',
          duration: const Duration(seconds: 6),
          onAction: outcome.undoToken == null
              ? null
              : () async {
                  await ref.read(requestActionsProvider).undoDecision(
                        bookingId: booking.id,
                        undoToken: outcome.undoToken!,
                      );
                },
        );
        return true;
      },
      err: (err) {
        setState(() => _collapsingIds.remove(booking.id));
        AppToast.show(
          context,
          message: err.message,
          tone: AppToastTone.danger,
        );
        return false;
      },
    );
  }

  Future<bool> _quickReject(StaffConsoleBooking booking) async {
    final reasonCtrl = TextEditingController();
    String? error;

    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AppDialog(
          title: 'Reject ${booking.referenceCode}?',
          icon: AppIcons.alert,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'The slot will be released immediately and the organiser will receive your reason.',
                style: ctx.text.body,
              ),
              SizedBox(height: ctx.space.md),
              AppTextArea(
                controller: reasonCtrl,
                label: 'Rejection reason (minimum 10 characters)',
                requiredField: true,
                errorText: error,
                minLines: 2,
                maxLines: 4,
              ),
            ],
          ),
          actions: [
            AppSecondaryButton(
              label: 'Go back',
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            AppDestructiveButton(
              label: 'Confirm rejection',
              filled: true,
              onPressed: () {
                if (reasonCtrl.text.trim().length < 10) {
                  setDialogState(
                    () => error = 'Enter at least 10 characters.',
                  );
                  return;
                }
                Navigator.of(ctx).pop(reasonCtrl.text.trim());
              },
            ),
          ],
        ),
      ),
    );
    reasonCtrl.dispose();
    if (reason == null || !mounted) return false;

    final res = await ref.read(requestActionsProvider).decide(
          bookingId: booking.id,
          decision: ApprovalDecision.reject,
          expectedVersion: booking.version,
          reason: reason,
        );
    if (!mounted) return false;
    return res.fold(
      ok: (outcome) {
        AppToast.show(
          context,
          message: 'Rejected ${booking.referenceCode}.',
          tone: AppToastTone.warning,
          actionLabel: outcome.undoToken == null ? null : 'Undo',
          duration: const Duration(seconds: 6),
          onAction: outcome.undoToken == null
              ? null
              : () async {
                  await ref.read(requestActionsProvider).undoDecision(
                        bookingId: booking.id,
                        undoToken: outcome.undoToken!,
                      );
                },
        );
        return true;
      },
      err: (e) {
        AppToast.show(context, message: e.message, tone: AppToastTone.danger);
        return false;
      },
    );
  }

  Future<void> _handleBulkApprove(List<StaffConsoleBooking> allRows) async {
    final chosen = allRows
        .where((b) => _selectedIds.contains(b.id))
        .toList(growable: false);
    if (chosen.isEmpty) return;

    final eligibleCount = chosen.where((b) => b.isEligibleForBulkApprove).length;
    final skippedCount = chosen.length - eligibleCount;

    final confirmed = await ConfirmationSheet.show(
      context,
      title: 'Approve ${chosen.length} selected requests?',
      consequenceText: skippedCount > 0
          ? '$eligibleCount routine requests will be approved and asked to pay. '
              '$skippedCount item(s) flagged Needs Principal or with check warnings will be skipped for individual review.'
          : 'All $eligibleCount selected requests will be approved and renters notified to pay.',
      confirmLabel: 'Run bulk approval',
    );
    if (!confirmed || !mounted) return;

    final res = await ref.read(requestActionsProvider).bulkDecide(
          bookingIds: chosen.map((b) => b.id).toList(growable: false),
          decision: ApprovalDecision.approve,
        );
    if (!mounted) return;
    res.fold(
      ok: (outcome) {
        setState(_selectedIds.clear);
        if (outcome.failed == 0) {
          AppToast.show(
            context,
            message: 'Approved ${outcome.succeeded} routine request(s).',
            tone: AppToastTone.success,
          );
        } else {
          AppDialog.show<void>(
            context,
            title: 'Bulk approval summary',
            icon: AppIcons.info,
            body: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Approved ${outcome.succeeded} · Skipped ${outcome.failed}',
                    style: context.text.bodyLarge.semibold,
                  ),
                  SizedBox(height: context.space.sm),
                  for (final r in outcome.results)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: context.space.xxs),
                      child: Row(
                        children: [
                          AppIcon(
                            r.ok ? AppIcons.checkCircle : AppIcons.alert,
                            size: 16,
                            color: r.ok
                                ? context.colors.success
                                : context.colors.warning,
                          ),
                          SizedBox(width: context.space.xs),
                          Expanded(
                            child: Text(
                              '${r.referenceCode}: ${r.message ?? (r.ok ? 'Approved' : 'Skipped')}',
                              style: context.text.caption,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              AppPrimaryButton(
                label: 'Done',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          );
        }
      },
      err: (e) => AppToast.show(
        context,
        message: e.message,
        tone: AppToastTone.danger,
      ),
    );
  }

  Future<void> _openSaveViewDialog(QueueFilterState filters) async {
    final ctrl = TextEditingController();
    var pinned = true;
    String? err;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AppDialog(
          title: 'Save current view',
          icon: AppIcons.bookmark,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppTextField(
                controller: ctrl,
                label: 'View name',
                hintText: 'e.g. Auditorium pending > ₹25k',
                errorText: err,
              ),
              SizedBox(height: ctx.space.sm),
              ToggleWithDescription(
                title: 'Pin to filter bar',
                description: 'Keep this view visible as a one-tap chip.',
                value: pinned,
                onChanged: (v) => setDialogState(() => pinned = v),
              ),
            ],
          ),
          actions: [
            AppSecondaryButton(
              label: 'Cancel',
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
            AppPrimaryButton(
              label: 'Save view',
              onPressed: () {
                if (ctrl.text.trim().isEmpty) {
                  setDialogState(() => err = 'Enter a name for this view.');
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
            ),
          ],
        ),
      ),
    );
    final name = ctrl.text.trim();
    ctrl.dispose();
    if ((saved ?? false) && mounted) {
      await ref.read(savedViewsProvider.notifier).saveView(
            name: name,
            filters: filters,
            isPinned: pinned,
          );
    }
  }

  Future<void> _openFilterDialog(
    QueueFilterState filters,
    List<VenueSummaryDto> venues,
  ) async {
    var draft = filters;
    final applied = await showDialog<QueueFilterState>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final s = ctx.space;
          return AppDialog(
            title: 'Filter requests',
            icon: AppIcons.sliders,
            body: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppDropdown<String?>(
                    label: 'Venue',
                    items: [null, for (final v in venues) v.id],
                    value: draft.venueId,
                    itemLabel: (id) {
                      if (id == null) return 'All venues';
                      return venues
                          .firstWhere(
                            (v) => v.id == id,
                            orElse: () => venues.first,
                          )
                          .name;
                    },
                    onChanged: (id) => setDialogState(
                      () => draft = id == null
                          ? draft.copyWith(clearVenue: true)
                          : draft.copyWith(venueId: id),
                    ),
                  ),
                  SizedBox(height: s.md),
                  AppDropdown<RenterCategory?>(
                    label: 'Organiser type',
                    items: const [
                      null,
                      RenterCategory.externalOrganisation,
                      RenterCategory.externalIndividual,
                      RenterCategory.internal,
                    ],
                    value: draft.renterCategory,
                    itemLabel: (cat) => switch (cat) {
                      null => 'All organiser types',
                      RenterCategory.externalOrganisation =>
                        'External organisation',
                      RenterCategory.externalIndividual => 'External individual',
                      RenterCategory.internal => 'Internal college',
                    },
                    onChanged: (cat) => setDialogState(
                      () => draft = cat == null
                          ? draft.copyWith(clearRenterCategory: true)
                          : draft.copyWith(renterCategory: cat),
                    ),
                  ),
                  SizedBox(height: s.md),
                  ToggleWithDescription(
                    title: 'Needs Principal only',
                    description:
                        'Show only requests escalated for Principal review.',
                    value: draft.needsPrincipalOnly,
                    onChanged: (v) => setDialogState(
                      () => draft = draft.copyWith(needsPrincipalOnly: v),
                    ),
                  ),
                  SizedBox(height: s.sm),
                  AppCurrencyField(
                    label: 'Minimum booking amount',
                    initialPaise: draft.minAmountPaise,
                    onChangedPaise: (p) => setDialogState(
                      () => draft = p <= 0
                          ? draft.copyWith(clearMinAmount: true)
                          : draft.copyWith(minAmountPaise: p),
                    ),
                  ),
                  SizedBox(height: s.md),
                  AppDropdown<QueueSortOption>(
                    label: 'Sort order',
                    items: QueueSortOption.values,
                    value: draft.sort,
                    itemLabel: (o) => o.label,
                    onChanged: (o) {
                      if (o != null) {
                        setDialogState(() => draft = draft.copyWith(sort: o));
                      }
                    },
                  ),
                ],
              ),
            ),
            actions: [
              AppTextButton(
                label: 'Reset',
                onPressed: () => setDialogState(
                  () => draft = QueueFilterState(triageTab: filters.triageTab),
                ),
              ),
              AppSecondaryButton(
                label: 'Cancel',
                onPressed: () => Navigator.of(ctx).pop(),
              ),
              AppPrimaryButton(
                label: 'Apply filters',
                onPressed: () => Navigator.of(ctx).pop(draft),
              ),
            ],
          );
        },
      ),
    );
    if (applied != null && mounted) {
      _updateFilters(applied);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    if (!auth.hasPermission(PermissionCode.bookingsView)) {
      return const Center(
        child: ForbiddenStateView(
          message:
              'Your role does not include viewing venue booking requests.',
        ),
      );
    }

    final filters = ref.watch(queueFilterProvider);
    final queueAsync = ref.watch(requestsQueueProvider);
    final viewsAsync = ref.watch(savedViewsProvider);
    final venuesFuture = ref.watch(staffConsoleRepositoryProvider).listStaffVenues(
          staffMe: auth.staffMe,
        );
    final s = context.space;
    final c = context.colors;

    final rows = queueAsync.valueOrNull ?? const <StaffConsoleBooking>[];
    final start = _pageIndex * _pageSize;
    final end = (start + _pageSize).clamp(0, rows.length);
    final pageRows = start < rows.length
        ? rows.sublist(start, end)
        : const <StaffConsoleBooking>[];

    return Focus(
      focusNode: _keyboardFocus,
      onKeyEvent: (_, event) => _handleQueueKey(event, pageRows, auth),
      child: Stack(
        children: [
          Column(
            children: [
              if (widget.isOffline)
                OfflineBanner(
                  onRetry: () => ref.invalidate(requestsQueueProvider),
                ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.all(s.lg),
                  children: [
                    PageHeader(
                      title: 'Requests',
                      description:
                          'Review hall requests, verify checks, and record decisions.',
                      primaryAction: AppSecondaryButton(
                        label: 'Save view',
                        leadingIcon: AppIcons.bookmark,
                        onPressed: () => _openSaveViewDialog(filters),
                      ),
                    ),
                    AppTabs(
                      tabs: [for (final t in QueueTriageTab.values) t.label],
                      selectedIndex: filters.triageTab.index,
                      onSelected: (i) => _updateFilters(
                        filters.copyWith(triageTab: QueueTriageTab.values[i]),
                      ),
                    ),
                    SizedBox(height: s.md),

                    // Search + Filter row
                    FutureBuilder<Result<List<VenueSummaryDto>, AppFailure>>(
                      future: venuesFuture,
                      builder: (context, snap) {
                        final venues =
                            snap.data?.getOrNull ?? const <VenueSummaryDto>[];
                        return Row(
                          children: [
                            Expanded(
                              child: Focus(
                                focusNode: _searchFocus,
                                child: AppSearchField(
                                  controller: _searchController,
                                  hintText:
                                      'Search reference, organiser, or venue (press /)...',
                                  activeFilterCount: filters.activeFilterCount,
                                  onChanged: (q) => _updateFilters(
                                    filters.copyWith(searchQuery: q),
                                  ),
                                  onFilterTap: () =>
                                      _openFilterDialog(filters, venues),
                                ),
                              ),
                            ),
                            if (context.isExpanded) ...[
                              SizedBox(width: s.sm),
                              AppFilterChip(
                                label: 'Needs Principal',
                                leadingIcon: AppIcons.shieldCheck,
                                secondaryBrass: true,
                                selected: filters.needsPrincipalOnly,
                                onSelected: (v) => _updateFilters(
                                  filters.copyWith(needsPrincipalOnly: v),
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    ),

                    // Saved views chips
                    if (viewsAsync.hasValue &&
                        viewsAsync.value!.isNotEmpty) ...[
                      SizedBox(height: s.sm),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            Text(
                              'Saved views:',
                              style: context.text.caption.semibold,
                            ),
                            SizedBox(width: s.xs),
                            for (final view in viewsAsync.value!) ...[
                              AppFilterChip(
                                label: view.name,
                                leadingIcon: view.isPinned
                                    ? AppIcons.bookmark
                                    : null,
                                selected: false,
                                onSelected: (_) => _updateFilters(view.filters),
                              ),
                              SizedBox(width: s.xs),
                            ],
                            if (filters.activeFilterCount > 0)
                              AppTextButton(
                                label: 'Clear filters',
                                onPressed: () => _updateFilters(
                                  QueueFilterState(
                                    triageTab: filters.triageTab,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    SizedBox(height: s.md),

                    queueAsync.when(
                      loading: () => Column(
                        children: [
                          const ApprovalCardSkeleton(),
                          SizedBox(height: s.md),
                          const ApprovalCardSkeleton(),
                        ],
                      ),
                      error: (err, _) {
                        final failure = err is AppFailure ? err : null;
                        if (failure is ForbiddenFailure) {
                          return ForbiddenStateView(message: failure.message);
                        }
                        return ErrorStateView(
                          failure: failure,
                          onRetry: () => ref.invalidate(requestsQueueProvider),
                        );
                      },
                      data: (allRows) {
                        if (allRows.isEmpty) {
                          return const LinenCard(
                            child: EmptyStateView(
                              title: 'You are all caught up',
                              message:
                                  'No hall requests match your current filter.',
                              icon: AppIcons.checkCircle,
                            ),
                          );
                        }

                        if (context.isCompact) {
                          return Column(
                            children: [
                              for (final booking in pageRows) ...[
                                _CompactSwipeRequestCard(
                                  booking: booking,
                                  canApprove: auth.hasPermission(
                                        PermissionCode.bookingsApprove,
                                      ) &&
                                      booking.needsDecision,
                                  onTap: () => widget.onOpenRequest(booking.id),
                                  onApproveSwipe: () => _quickApprove(booking),
                                  onRejectSwipe: () => _quickReject(booking),
                                ),
                                SizedBox(height: s.md),
                              ],
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '${start + 1}–$end / ${allRows.length}',
                                    style: context.text.caption.tabular,
                                  ),
                                  Wrap(
                                    spacing: s.xs,
                                    children: [
                                      AppTextButton(
                                        label: 'Prev',
                                        onPressed: _pageIndex > 0
                                            ? () =>
                                                setState(() => _pageIndex -= 1)
                                            : null,
                                      ),
                                      AppTextButton(
                                        label: 'Next',
                                        onPressed: end < allRows.length
                                            ? () =>
                                                setState(() => _pageIndex += 1)
                                            : null,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          );
                        }

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: EdgeInsets.only(bottom: s.xs),
                              child: Text(
                                'Shortcuts: J / K move · Enter opens · A approves · / searches',
                                style: context.text.caption
                                    .withColor(c.inkMuted),
                              ),
                            ),
                            StaffDataTable<StaffConsoleBooking>(
                              rows: pageRows,
                              selectedIndices: {
                                for (var i = 0; i < pageRows.length; i++)
                                  if (_selectedIds.contains(pageRows[i].id)) i,
                              },
                              onSelectionChanged:
                                  auth.hasPermission(
                                    PermissionCode.bookingsApprove,
                                  )
                                      ? (index, {required selected}) {
                                          final id = pageRows[index].id;
                                          setState(() {
                                            if (selected) {
                                              _selectedIds.add(id);
                                            } else {
                                              _selectedIds.remove(id);
                                            }
                                          });
                                        }
                                      : null,
                              onRowOpen: (row) => widget.onOpenRequest(row.id),
                              rowActionsBuilder: (context, row) => Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AppIconButton(
                                    icon: AppIcons.eye,
                                    tooltip: 'Review request',
                                    size: 18,
                                    onPressed: () =>
                                        widget.onOpenRequest(row.id),
                                  ),
                                  if (row.needsDecision &&
                                      auth.hasPermission(
                                        PermissionCode.bookingsApprove,
                                      ))
                                    AppIconButton(
                                      icon: AppIcons.check,
                                      tooltip: 'Approve request',
                                      size: 18,
                                      color: c.success,
                                      onPressed: () => _quickApprove(row),
                                    ),
                                ],
                              ),
                              columns: [
                                StaffTableColumn<StaffConsoleBooking>(
                                  label: 'Organiser & Ref',
                                  flex: 3,
                                  cellBuilder: (context, row) {
                                    final isCollapsing =
                                        _collapsingIds.contains(row.id);
                                    return AnimatedSize(
                                      duration: context.motion.fast,
                                      child: AnimatedOpacity(
                                        duration: context.motion.fast,
                                        opacity: isCollapsing ? 0.25 : 1.0,
                                        child: Container(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: s.xxs,
                                          ),
                                          color: row.isNewRealtime
                                              ? c.brass100
                                                  .withValues(alpha: 0.45)
                                              : null,
                                          child: Row(
                                            children: [
                                              AppAvatar(
                                                name: row.renterName,
                                                size: 32,
                                                verified: row.renterVerified,
                                              ),
                                              SizedBox(width: s.sm),
                                              Expanded(
                                                child: Column(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      row.displayOrganiser,
                                                      style: context
                                                          .text.body.semibold,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                    Text(
                                                      '${row.referenceCode} · ${row.renterName}',
                                                      style: context
                                                          .text.caption.tabular,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                StaffTableColumn<StaffConsoleBooking>(
                                  label: 'Venue & Event',
                                  flex: 4,
                                  cellBuilder: (context, row) => Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(2),
                                            decoration: BoxDecoration(
                                              color: c.ivory100,
                                              borderRadius:
                                                  context.radii.smBorder,
                                              border: Border.all(color: c.line),
                                            ),
                                            child: AppIcon(
                                              row.venueIcon,
                                              size: 12,
                                              color: c.saffronInk,
                                            ),
                                          ),
                                          SizedBox(width: s.xs),
                                          Expanded(
                                            child: Text(
                                              row.eventName,
                                              style: context.text.body.semibold,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              row.venueName,
                                              style: context
                                                  .text.caption.semibold
                                                  .withColor(c.saffronInk),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (row
                                              .effectiveAiSummary.isNotEmpty) ...[
                                            Text(
                                              ' · ',
                                              style: context.text.caption
                                                  .withColor(c.inkMuted),
                                            ),
                                            Expanded(
                                              child: Text(
                                                row.effectiveAiSummary,
                                                style: context.text.caption
                                                    .withColor(c.inkMuted),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                StaffTableColumn<StaffConsoleBooking>(
                                  label: 'Date (IST)',
                                  flex: 2,
                                  cellBuilder: (context, row) => Text(
                                    formatDateIst(row.startsAtUtc),
                                    style: context.text.body.tabular,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                StaffTableColumn<StaffConsoleBooking>(
                                  label: 'Guests',
                                  numeric: true,
                                  cellBuilder: (context, row) => Text(
                                    '${row.attendees}',
                                    style: context.text.body.tabular,
                                  ),
                                ),
                                StaffTableColumn<StaffConsoleBooking>(
                                  label: 'Amount',
                                  flex: 2,
                                  numeric: true,
                                  cellBuilder: (context, row) => Text(
                                    formatInrFromPaise(row.totalPayablePaise),
                                    style: context.text.body.semibold.tabular,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                StaffTableColumn<StaffConsoleBooking>(
                                  label: 'Status',
                                  flex: 3,
                                  cellBuilder: (context, row) => Column(
                                    mainAxisSize: MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      BookingStatusPill(status: row.status),
                                      if (row.needsPrincipal ||
                                          row.isNewRealtime ||
                                          row.effectiveAiKeyword.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Wrap(
                                          spacing: 4,
                                          runSpacing: 2,
                                          children: [
                                            if (row.needsPrincipal)
                                              const StatusPill(
                                                label: 'Principal',
                                                tone: StatusTone.brass,
                                                icon: AppIcons.shieldCheck,
                                              ),
                                            if (row.isNewRealtime)
                                              const StatusPill(
                                                label: 'New',
                                                tone: StatusTone.brass,
                                              ),
                                            if (row
                                                .effectiveAiKeyword.isNotEmpty)
                                              StatusPill(
                                                label: row.effectiveAiKeyword,
                                                tone: StatusTone.info,
                                                icon: AppIcons.customise,
                                              ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                StaffTableColumn<StaffConsoleBooking>(
                                  label: 'Waiting',
                                  flex: 2,
                                  cellBuilder: (context, row) => Text(
                                    row.needsDecision
                                        ? formatRelativeTime(
                                            row.createdAtUtc,
                                            pastAsWaiting: true,
                                          )
                                        : formatRelativeTime(row.createdAtUtc),
                                    style: context.text.caption.semibold
                                        .withColor(
                                      row.needsDecision ? c.warning : c.inkMuted,
                                    ),
                                  ),
                                ),
                              ],
                              footer: PaginationFooter(
                                showingLabel:
                                    'Showing ${start + 1}–$end of ${allRows.length} requests',
                                hasPrevious: _pageIndex > 0,
                                hasNext: end < allRows.length,
                                onPrevious: () =>
                                    setState(() => _pageIndex -= 1),
                                onNext: () => setState(() => _pageIndex += 1),
                              ),
                            ),
                            SizedBox(height: s.xxl),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Sliding bulk action bar
          AnimatedPositioned(
            duration: context.motion.base,
            curve: context.motion.curveStandard,
            left: s.lg,
            right: s.lg,
            bottom: _selectedIds.isNotEmpty ? s.lg : -120,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: PlasterCard(
                  padding: EdgeInsets.symmetric(
                    horizontal: s.lg,
                    vertical: s.md,
                  ),
                  child: Wrap(
                    spacing: s.sm,
                    runSpacing: s.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(
                        '${_selectedIds.length} selected (routine eligible)',
                        style: context.text.body.semibold
                            .withColor(c.onNavy),
                      ),
                      Wrap(
                        spacing: s.xs,
                        runSpacing: s.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          AppTextButton(
                            label: 'Clear',
                            color: c.onNavyMuted,
                            onPressed: () => setState(_selectedIds.clear),
                          ),
                          AppPrimaryButton(
                            label: 'Approve eligible',
                            inverted: true,
                            onPressed: () => _handleBulkApprove(rows),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactSwipeRequestCard extends StatelessWidget {
  const _CompactSwipeRequestCard({
    required this.booking,
    required this.canApprove,
    required this.onTap,
    required this.onApproveSwipe,
    required this.onRejectSwipe,
  });

  final StaffConsoleBooking booking;
  final bool canApprove;
  final VoidCallback onTap;
  final Future<bool> Function() onApproveSwipe;
  final Future<bool> Function() onRejectSwipe;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;

    final card = ApprovalCard(
      summarySentence: booking.plainEnglishSummary,
      venueName: booking.venueName,
      venueIcon: booking.venueIcon,
      eventTitle: booking.eventName,
      organiserLabel: booking.organiserSubtitle,
      aiKeyword: booking.effectiveAiKeyword,
      aiSummary: booking.effectiveAiSummary,
      dateTimeLabel: formatDateTimeRangeIst(
        booking.startsAtUtc,
        booking.endsAtUtc,
      ),
      guestsLabel: formatGuests(booking.attendees),
      amountLabel: formatInrFromPaise(booking.totalPayablePaise),
      waitingLabel: booking.needsDecision
          ? formatRelativeTime(booking.createdAtUtc, pastAsWaiting: true)
          : formatRelativeTime(booking.createdAtUtc),
      needsPrincipal: booking.needsPrincipal,
      escalationReason: booking.escalationReasons.isNotEmpty
          ? booking.escalationReasons.first
          : null,
      onTapCard: onTap,
      onApprove: canApprove ? onApproveSwipe : onTap,
      onRequestChanges: onTap,
      onReject: canApprove ? onRejectSwipe : onTap,
    );

    if (!canApprove) return card;

    return Dismissible(
      key: ValueKey('swipe-${booking.id}'),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          return onApproveSwipe();
        }
        return onRejectSwipe();
      },
      background: Container(
        padding: EdgeInsets.symmetric(horizontal: s.lg),
        decoration: BoxDecoration(
          color: c.successSoft,
          borderRadius: r.mdBorder,
        ),
        alignment: Alignment.centerLeft,
        child: Row(
          children: [
            AppIcon(AppIcons.checkCircle, color: c.success),
            SizedBox(width: s.xs),
            Text(
              'Approve',
              style: context.text.body.semibold.withColor(c.success),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        padding: EdgeInsets.symmetric(horizontal: s.lg),
        decoration: BoxDecoration(
          color: c.dangerSoft,
          borderRadius: r.mdBorder,
        ),
        alignment: Alignment.centerRight,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              'Reject',
              style: context.text.body.semibold.withColor(c.danger),
            ),
            SizedBox(width: s.xs),
            AppIcon(AppIcons.close, color: c.danger),
          ],
        ),
      ),
      child: card,
    );
  }
}
