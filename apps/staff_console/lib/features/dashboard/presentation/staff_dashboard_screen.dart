import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:staff_console/features/admin/presentation/widgets/broadcast_sms_panel.dart';
import 'package:staff_console/features/ai_assistant/principal_ai_panel.dart';
import 'package:staff_console/features/dashboard/presentation/dashboard_controller.dart';
import 'package:staff_console/features/dashboard/presentation/widgets/dashboard_analytics_row.dart'
    deferred as analytics_row;
import 'package:staff_console/features/requests/presentation/requests_controller.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';
import 'package:video_player/video_player.dart';

/// Home Dashboard (F-B1):
/// - Role-adaptive greeting banner (`principal_overview.webp`, `staff_home_desk.webp`, `staff_home_stone.webp`)
/// - Row 1: 4 KPI tiles (5 on large screens) with tabular 700 ms count-up & sparklines
/// - Row 2: Wide "Needs your decision" cards + "Today" schedule timeline
/// - Row 3: Deferred-loaded weekday×hour utilisation heatmap, revenue trend chart & activity feed
class StaffDashboardScreen extends ConsumerStatefulWidget {
  const StaffDashboardScreen({
    required this.onOpenRequest,
    required this.onOpenQueue,
    required this.onOpenCalendar,
    this.isOffline = false,
    super.key,
  });

  final ValueChanged<String> onOpenRequest;
  final VoidCallback onOpenQueue;
  final VoidCallback onOpenCalendar;
  final bool isOffline;

  @override
  ConsumerState<StaffDashboardScreen> createState() =>
      _StaffDashboardScreenState();
}

class _StaffDashboardScreenState extends ConsumerState<StaffDashboardScreen> {
  bool _showUpcoming7Days = false;
  late final Future<void> _analyticsLibraryFuture;

  @override
  void initState() {
    super.initState();
    _analyticsLibraryFuture = analytics_row.loadLibrary();
  }

  String _greetingForNow() {
    final istHour = toIstWallClock(DateTime.now().toUtc()).hour;
    if (istHour < 12) return 'Good morning';
    if (istHour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  Future<void> _approveFromDashboard(StaffConsoleBooking booking) async {
    final amount = formatInrFromPaise(booking.totalPayablePaise);
    final ok = await ConfirmationSheet.show(
      context,
      title: 'Approve ${booking.referenceCode}?',
      consequenceText:
          'The renter will be asked to pay $amount within ${booking.paymentDeadlineHours} hours.',
      confirmLabel: 'Confirm approval',
      details: Text(
        booking.plainEnglishSummary,
        style: context.text.body,
      ),
    );
    if (!ok || !mounted) return;

    final res = await ref.read(requestActionsProvider).decide(
          bookingId: booking.id,
          decision: ApprovalDecision.approve,
          expectedVersion: booking.version,
          paymentDeadlineHours: booking.paymentDeadlineHours,
        );
    if (!mounted) return;

    res.fold(
      ok: (outcome) {
        ref.invalidate(staffDashboardProvider);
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
                  ref.invalidate(staffDashboardProvider);
                },
        );
      },
      err: (err) => AppToast.show(
        context,
        message: err.message,
        tone: AppToastTone.danger,
      ),
    );
  }

  void _openBroadcastCenter(BuildContext context, AuthState auth) {
    final router = GoRouter.maybeOf(context);
    if (router != null &&
        auth.hasPermission(PermissionCode.notificationsEdit)) {
      router.go('/notifications?section=broadcast');
      return;
    }
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: ctx.colors.ivory50,
        shape: RoundedRectangleBorder(
          borderRadius: ctx.radii.lgBorder,
          side: BorderSide(color: ctx.colors.line),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120, maxHeight: 780),
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  ctx.space.lg,
                  ctx.space.md,
                  ctx.space.md,
                  ctx.space.sm,
                ),
                child: Row(
                  children: [
                    AppIcon(
                      AppIcons.send,
                      size: 18,
                      color: ctx.colors.brassInk,
                    ),
                    SizedBox(width: ctx.space.xs),
                    Expanded(
                      child: Text('Broadcast & HOD SMS', style: ctx.text.h3),
                    ),
                    AppIconButton(
                      icon: AppIcons.close,
                      tooltip: 'Close broadcast composer',
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
              ),
              Divider(color: ctx.colors.line, height: 1),
              const Expanded(child: BroadcastSmsPanel()),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final roles = auth.staffMe?.roles ?? const <String>[];
    final isPrincipal = roles.contains(StaffRoleName.principal.wireValue);
    final isSuperAdmin = roles.contains(StaffRoleName.superAdmin.wireValue);
    final isAdmin =
        roles.contains(StaffRoleName.administration.wireValue) || isSuperAdmin;
    final canBroadcast = isPrincipal ||
        isSuperAdmin ||
        auth.hasPermission(PermissionCode.notificationsEdit);

    final hasAnyAccess = auth.hasAnyPermission([
      PermissionCode.bookingsView,
      PermissionCode.reportsView,
      PermissionCode.paymentsView,
    ]);
    if (!hasAnyAccess) {
      return const Center(
        child: ForbiddenStateView(
          message:
              'Your staff account does not have dashboard permissions yet.',
        ),
      );
    }

    final dashboardAsync = ref.watch(staffDashboardProvider);
    final s = context.space;

    return Column(
      children: [
        if (widget.isOffline)
          OfflineBanner(
            onRetry: () => ref.invalidate(staffDashboardProvider),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () =>
                ref.read(staffDashboardProvider.notifier).refresh(),
            child: ListView(
              padding: EdgeInsets.all(s.md),
              children: [
                _DashboardHeroBanner(
                  greeting:
                      '${_greetingForNow()}, ${auth.user?.name ?? 'Staff'}',
                  dateLabel: formatDateIst(
                    DateTime.now().toUtc(),
                    includeYear: true,
                  ),
                  isPrincipal: isPrincipal,
                  isAdmin: isAdmin,
                  subtitle: isPrincipal
                      ? 'Requests awaiting your decision'
                      : 'Campus schedule and approval desk',
                  executiveSummary:
                      dashboardAsync.valueOrNull?.executiveSummaryParagraph,
                  onAskAi: auth.hasPermission(PermissionCode.bookingsView)
                      ? () => PrincipalAiDialog.show(context)
                      : null,
                  onSummarizeTodayAi:
                      auth.hasPermission(PermissionCode.bookingsView)
                          ? () => PrincipalAiDialog.show(
                                context,
                                initialScope: 'day',
                                date: DateTime.now().toUtc(),
                              )
                          : null,
                ),
                if (canBroadcast) ...[
                  SizedBox(height: s.sm),
                  _BroadcastQuickActionCard(
                    onOpen: () => _openBroadcastCenter(context, auth),
                  ),
                ],
                SizedBox(height: s.md),
                dashboardAsync.when(
                  loading: () => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const ResponsiveGrid(
                        expandedColumns: 4,
                        children: [
                          KpiTileSkeleton(),
                          KpiTileSkeleton(),
                          KpiTileSkeleton(),
                          KpiTileSkeleton(),
                        ],
                      ),
                      SizedBox(height: s.lg),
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
                      onRetry: () => ref.invalidate(staffDashboardProvider),
                    );
                  },
                  data: (data) => _buildLoadedDashboard(
                    context,
                    auth,
                    data,
                    isPrincipal: isPrincipal,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoadedDashboard(
    BuildContext context,
    AuthState auth,
    StaffDashboardRichData data, {
    required bool isPrincipal,
  }) {
    final s = context.space;
    final kpisToShow = [
      ...data.kpis,
      if (context.isLarge) data.utilisationKpi,
    ];

    final needsDecisionSection = OpenSection(
      title: 'Needs your decision',
      subtitle: isPrincipal
          ? 'Flagged campus requests requiring Principal sign-off.'
          : 'Requests ready for your review, oldest waiting first.',
      trailing: AppTextButton(
        label: 'View all',
        trailingIcon: AppIcons.chevronRight,
        onPressed: widget.onOpenQueue,
      ),
      child: data.pendingQueue.isEmpty
          ? const _CalmQueueEmptyCard()
          : Column(
              children: [
                for (final req in data.pendingQueue.take(4)) ...[
                  _DashboardDecisionCard(
                    booking: req,
                    onTapCard: () => widget.onOpenRequest(req.id),
                    onApprove: () {
                      final canApproveDirectly = auth.hasPermission(
                            PermissionCode.bookingsApprove,
                          ) &&
                          (!req.approvalProgress.blockAdminOnly || isPrincipal);
                      if (canApproveDirectly) {
                        _approveFromDashboard(req);
                      } else {
                        widget.onOpenRequest(req.id);
                      }
                    },
                    onRequestChanges: () => widget.onOpenRequest(req.id),
                    onReject: () => widget.onOpenRequest(req.id),
                  ),
                  SizedBox(height: s.md),
                ],
              ],
            ),
    );

    final scheduleEvents =
        _showUpcoming7Days ? data.upcoming7Days : data.todaySchedule;

    final todayTimelineSection = OpenSection(
      title: _showUpcoming7Days ? 'Next 7 days' : 'Today',
      subtitle: 'Events across campus venues (IST).',
      trailing: AppTextButton(
        label: 'Calendar',
        trailingIcon: AppIcons.calendar,
        onPressed: widget.onOpenCalendar,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSegmentedControl<bool>(
            segments: const {
              false: 'Today',
              true: 'Next 7 days',
            },
            selected: _showUpcoming7Days,
            onChanged: (v) => setState(() => _showUpcoming7Days = v),
          ),
          SizedBox(height: s.md),
          if (scheduleEvents.isEmpty)
            const LinenCard(
              child: EmptyStateView(
                title: 'Quiet schedule',
                message: 'No confirmed hall events or blocks in this window.',
              ),
            )
          else
            LinenCard(
              padding: EdgeInsets.all(s.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < scheduleEvents.take(6).length; i++) ...[
                    _TodayVenueItem(
                      event: scheduleEvents[i],
                      onTap: scheduleEvents[i].bookingId == null
                          ? widget.onOpenCalendar
                          : () => widget.onOpenRequest(
                                scheduleEvents[i].bookingId!,
                              ),
                    ),
                    if (i < scheduleEvents.take(6).length - 1)
                      Divider(color: context.colors.line, height: s.lg),
                  ],
                ],
              ),
            ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Row 1: Equal-height horizontal KPI strip inside OpenSection
        _DashboardKpiStrip(kpis: kpisToShow),
        SizedBox(height: s.xl),

        // Row 2: Wide Needs your decision + Right Today timeline
        if (context.isExpanded)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 7, child: needsDecisionSection),
              SizedBox(width: s.lg),
              Expanded(flex: 4, child: todayTimelineSection),
            ],
          )
        else ...[
          needsDecisionSection,
          SizedBox(height: s.xl),
          todayTimelineSection,
        ],

        SizedBox(height: s.xl),

        // Row 3: Deferred-loaded analytics (heatmap, revenue chart, recent activity)
        FutureBuilder<void>(
          future: _analyticsLibraryFuture,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const ApprovalCardSkeleton();
            }
            return analytics_row.DashboardAnalyticsSection(
              data: data,
              onOpenBooking: widget.onOpenRequest,
            );
          },
        ),
      ],
    );
  }
}

class _DashboardHeroBanner extends StatelessWidget {
  const _DashboardHeroBanner({
    required this.greeting,
    required this.dateLabel,
    required this.isPrincipal,
    required this.isAdmin,
    required this.subtitle,
    this.executiveSummary,
    this.onAskAi,
    this.onSummarizeTodayAi,
  });

  final String greeting;
  final String dateLabel;
  final bool isPrincipal;
  final bool isAdmin;
  final String subtitle;
  final String? executiveSummary;
  final VoidCallback? onAskAi;
  final VoidCallback? onSummarizeTodayAi;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final bannerPath = isPrincipal
        ? 'assets/decor/banners/principal_overview.webp'
        : (isAdmin
            ? 'assets/decor/banners/staff_home_desk.webp'
            : 'assets/decor/banners/staff_home_stone.webp');

    return Container(
      decoration: BoxDecoration(
        color: c.navy900,
        borderRadius: r.lgBorder,
        border: Border.all(color: c.lineOnDark),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: Opacity(
              opacity: 0.16,
              child: Image(
                image: AppDecorAssets.navyPlasterTile.cardImage(),
                repeat: ImageRepeat.repeat,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0.85,
              child: Image.asset(
                bannerPath,
                fit: BoxFit.cover,
                alignment: Alignment.centerRight,
                errorBuilder: (_, __, ___) => Image(
                  image: AppDecorAssets.colonnadeShadow.cardImage(),
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    c.navy950.withValues(alpha: 0.95),
                    c.navy950.withValues(alpha: 0.88),
                    c.navy900.withValues(alpha: 0.12),
                  ],
                  stops: const [0.0, 0.44, 0.65],
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                opacity: 0.45,
                child: DecoratedBox(
                  decoration: BoxDecoration(gradient: AppColors.gradSunrise),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(s.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: s.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Home',
                        style: t.overline.withColor(c.brass500),
                      ),
                      Text(
                        '·',
                        style: t.overline.withColor(c.onNavyMuted),
                      ),
                      Text(
                        dateLabel.toUpperCase(),
                        style: t.overline.withColor(c.brass500),
                      ),
                    ],
                  ),
                  SizedBox(height: s.xs),
                  Text(
                    greeting,
                    style: t.h1.withColor(c.onNavy),
                  ),
                  SizedBox(height: s.xxs),
                  Text(
                    subtitle,
                    style: t.bodyLarge.withColor(c.onNavyMuted),
                  ),
                  if (isPrincipal &&
                      executiveSummary != null &&
                      executiveSummary!.isNotEmpty) ...[
                    SizedBox(height: s.sm),
                    Container(
                      padding: EdgeInsets.all(s.sm),
                      decoration: BoxDecoration(
                        color: c.navy950.withValues(alpha: 0.55),
                        borderRadius: r.smBorder,
                        border: Border(
                          left: BorderSide(color: c.brass500, width: 2),
                        ),
                      ),
                      child: Text(
                        executiveSummary!,
                        style: t.body.withColor(c.onNavy),
                      ),
                    ),
                  ],
                  if (onAskAi != null || onSummarizeTodayAi != null) ...[
                    SizedBox(height: s.md),
                    Wrap(
                      spacing: s.sm,
                      runSpacing: s.xs,
                      children: [
                        if (onAskAi != null)
                          AppPrimaryButton(
                            label: 'Ask AI Advisor',
                            leadingIcon: AppIcons.customise,
                            inverted: true,
                            onPressed: onAskAi,
                          ),
                        if (onSummarizeTodayAi != null)
                          OutlinedButton.icon(
                            onPressed: onSummarizeTodayAi,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: c.onNavy,
                              side: BorderSide(color: c.brass500),
                              minimumSize: Size(
                                s.minTouchTarget,
                                s.buttonHeight,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: r.mdBorder,
                              ),
                            ),
                            icon: AppIcon(
                              AppIcons.calendar,
                              size: 18,
                              color: c.brass500,
                            ),
                            label: Text(
                              'Summarize Today (AI)',
                              style: t.body.semibold.withColor(c.onNavy),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TodayVenueItem extends StatelessWidget {
  const _TodayVenueItem({
    required this.event,
    required this.onTap,
  });

  final StaffCalendarEvent event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return InkWell(
      onTap: onTap,
      borderRadius: context.radii.smBorder,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: s.xxs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 3,
              height: 40,
              decoration: BoxDecoration(
                color: event.colorKey == CalendarColorKey.confirmed
                    ? c.success
                    : (event.colorKey == CalendarColorKey.institutePriority
                        ? c.brass500
                        : c.info),
                borderRadius: context.radii.fullBorder,
              ),
            ),
            SizedBox(width: s.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(event.venueName, style: t.caption.semibold),
                  Text(
                    event.title,
                    style: t.body.semibold,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${formatTimeIst(event.startsAtUtc, includeIstSuffix: false)} – '
                    '${formatTimeIst(event.endsAtUtc)}',
                    style: t.caption.tabular,
                  ),
                ],
              ),
            ),
            AppIcon(AppIcons.chevronRight, size: 16, color: c.inkMuted),
          ],
        ),
      ),
    );
  }
}

class _BroadcastQuickActionCard extends StatelessWidget {
  const _BroadcastQuickActionCard({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final infoRow = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: c.brass100,
            borderRadius: r.mdBorder,
            border: Border.all(color: c.brass500),
          ),
          child: Center(
            child: AppIcon(AppIcons.send, size: 18, color: c.brassInk),
          ),
        ),
        SizedBox(width: s.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Principal Announcements & Termux SMS',
                style: t.body.semibold,
              ),
              Text(
                'Send instant in-app alerts & <=160-char SMS to Department HODs, renters, or staff.',
                style: t.caption.withColor(c.inkMuted),
              ),
            ],
          ),
        ),
      ],
    );

    return LinenCard(
      padding: EdgeInsets.symmetric(horizontal: s.lg, vertical: s.md),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 640) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                infoRow,
                SizedBox(height: s.sm),
                AppPrimaryButton(
                  label: 'Broadcast & HOD SMS',
                  leadingIcon: AppIcons.send,
                  expanded: true,
                  onPressed: onOpen,
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: infoRow),
              SizedBox(width: s.md),
              AppPrimaryButton(
                label: 'Broadcast & HOD SMS',
                leadingIcon: AppIcons.send,
                onPressed: onOpen,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _DashboardKpiStrip extends StatelessWidget {
  const _DashboardKpiStrip({required this.kpis});

  final List<KpiMetricDto> kpis;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final useGrid = context.isCompact || textScale >= 1.5 || kpis.length <= 1;

    if (useGrid) {
      return OpenSection(
        title: 'Key metrics',
        child: ResponsiveGrid(
          expandedColumns: 2,
          children: [
            for (var i = 0; i < kpis.length; i++)
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: r.mdBorder,
                  border: Border.all(color: c.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (i == 0)
                      Container(
                        height: 3,
                        decoration:
                            const BoxDecoration(gradient: AppColors.gradKesari),
                      ),
                    Padding(
                      padding: EdgeInsets.all(s.md),
                      child: _KpiStripCellContent(kpi: kpis[i]),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }

    return OpenSection(
      title: 'Key metrics',
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: r.mdBorder,
          border: Border.all(color: c.line),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < kpis.length; i++) ...[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        height: 3,
                        decoration: i == 0
                            ? const BoxDecoration(
                                gradient: AppColors.gradKesari,
                              )
                            : const BoxDecoration(),
                      ),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.all(s.md),
                          child: _KpiStripCellContent(kpi: kpis[i]),
                        ),
                      ),
                    ],
                  ),
                ),
                if (i < kpis.length - 1) Container(width: 1, color: c.line),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _KpiStripCellContent extends StatelessWidget {
  const _KpiStripCellContent({required this.kpi});

  final KpiMetricDto kpi;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          kpi.label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: t.caption.semibold.withColor(c.inkMuted),
        ),
        SizedBox(height: s.sm),
        Text(
          kpi.valueLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: t.h2.tabular,
        ),
        SizedBox(height: s.xs),
        Row(
          children: [
            Expanded(
              child: Text(
                kpi.deltaLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.caption.withColor(
                  kpi.deltaLabel.isEmpty
                      ? c.inkMuted
                      : (kpi.deltaPositive ? c.successInk : c.dangerInk),
                ),
              ),
            ),
            if (kpi.sparkline.isNotEmpty) ...[
              SizedBox(width: s.xs),
              Sparkline(
                width: 48,
                height: 18,
                values: kpi.sparkline,
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _CalmQueueEmptyCard extends StatefulWidget {
  const _CalmQueueEmptyCard();

  @override
  State<_CalmQueueEmptyCard> createState() => _CalmQueueEmptyCardState();
}

class _CalmQueueEmptyCardState extends State<_CalmQueueEmptyCard> {
  VideoPlayerController? _controller;
  bool _videoReady = false;

  @override
  void initState() {
    super.initState();
    _initAtriumLoop();
  }

  Future<void> _initAtriumLoop() async {
    try {
      final ctrl = VideoPlayerController.asset(
        'assets/videos/empty_atrium_calm_loop.mp4',
      );
      _controller = ctrl;
      await ctrl.setLooping(true);
      await ctrl.setVolume(0);
      await ctrl.initialize();
      await ctrl.play();
      if (mounted) {
        setState(() => _videoReady = true);
      }
    } catch (_) {
      // Static brass desk bell illustration remains visible in headless tests.
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final reduceMotion = context.motionPrefs.reduceMotion;

    return Container(
      padding: EdgeInsets.all(s.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: r.mdBorder,
        border: Border.all(color: c.line),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: r.mdBorder,
            child: SizedBox(
              width: 72,
              height: 72,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    'assets/decor/objects/brass_desk_bell@card.webp',
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => ColoredBox(
                      color: c.ivory100,
                      child: Padding(
                        padding: EdgeInsets.all(s.sm),
                        child: Image(
                          image: (c.isDark
                                  ? AppDecorAssets.diyaIllustrationDark128
                                  : AppDecorAssets.diyaIllustrationLight128)
                              .fullImage(),
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => AppIcon(
                            AppIcons.diya,
                            size: 28,
                            color: c.brassInk,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_videoReady && !reduceMotion && _controller != null)
                    IgnorePointer(
                      child: Opacity(
                        opacity: 0.45,
                        child: FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: _controller!.value.size.width > 0
                                ? _controller!.value.size.width
                                : 160,
                            height: _controller!.value.size.height > 0
                                ? _controller!.value.size.height
                                : 160,
                            child: VideoPlayer(_controller!),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(width: s.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('You are all caught up', style: t.h3),
                SizedBox(height: s.xxs),
                Text(
                  'Every pending hall request has been reviewed and answered.',
                  style: t.body.withColor(c.inkMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardDecisionCard extends StatelessWidget {
  const _DashboardDecisionCard({
    required this.booking,
    required this.onTapCard,
    required this.onApprove,
    required this.onRequestChanges,
    required this.onReject,
  });

  final StaffConsoleBooking booking;
  final VoidCallback onTapCard;
  final VoidCallback onApprove;
  final VoidCallback onRequestChanges;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final leftBarColor = booking.needsPrincipal ? c.saffron400 : c.warning;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: r.mdBorder,
        border: Border.all(
          color: booking.needsPrincipal ? c.saffron400 : c.line,
        ),
        boxShadow: context.elevation.e1,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTapCard,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 3, color: leftBarColor),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.all(s.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: s.sm,
                        runSpacing: s.xs,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: s.sm,
                              vertical: s.xxs,
                            ),
                            decoration: BoxDecoration(
                              color: c.ivory100,
                              borderRadius: r.smBorder,
                              border: Border.all(color: c.line),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AppIcon(
                                  booking.venueIcon,
                                  size: 14,
                                  color: c.saffronInk,
                                ),
                                SizedBox(width: s.xxs),
                                Flexible(
                                  child: Text(
                                    booking.venueName,
                                    style: t.caption.semibold.withColor(c.ink),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (booking.effectiveAiKeyword.isNotEmpty)
                            StatusPill(
                              label: booking.effectiveAiKeyword,
                              tone: StatusTone.brass,
                              icon: AppIcons.customise,
                            ),
                          if (booking.needsPrincipal)
                            const StatusPill(
                              label: 'Needs Principal',
                              tone: StatusTone.brass,
                              icon: AppIcons.shieldCheck,
                            ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppIcon(
                                AppIcons.clock,
                                size: 14,
                                color: c.warningInk,
                              ),
                              SizedBox(width: s.xxs),
                              Flexible(
                                child: Text(
                                  formatRelativeTime(
                                    booking.createdAtUtc,
                                    pastAsWaiting: true,
                                  ),
                                  style: t.caption.semibold
                                      .withColor(c.warningInk),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      SizedBox(height: s.sm),
                      Text(
                        booking.eventName,
                        style: t.h3.withColor(c.ink),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        booking.organiserSubtitle,
                        style: t.caption.semibold.withColor(c.saffronInk),
                      ),
                      SizedBox(height: s.xs),
                      Text(
                        booking.effectiveAiSummary,
                        style: t.body.withColor(c.inkMuted),
                      ),
                      if (booking.escalationReasons.isNotEmpty) ...[
                        SizedBox(height: s.xs),
                        Text(
                          booking.escalationReasons.first,
                          style: t.caption.withColor(c.inkMuted),
                        ),
                      ],
                      SizedBox(height: s.md),
                      Wrap(
                        spacing: s.lg,
                        runSpacing: s.xs,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppIcon(
                                AppIcons.calendar,
                                size: 15,
                                color: c.inkMuted,
                              ),
                              SizedBox(width: s.xs),
                              Flexible(
                                child: Text(
                                  formatDateTimeRangeIst(
                                    booking.startsAtUtc,
                                    booking.endsAtUtc,
                                  ),
                                  style: t.body,
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppIcon(
                                AppIcons.users,
                                size: 15,
                                color: c.inkMuted,
                              ),
                              SizedBox(width: s.xs),
                              Flexible(
                                child: Text(
                                  formatGuests(booking.attendees),
                                  style: t.body,
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppIcon(
                                AppIcons.rupee,
                                size: 15,
                                color: c.inkMuted,
                              ),
                              SizedBox(width: s.xs),
                              Flexible(
                                child: Text(
                                  formatInrFromPaise(booking.totalPayablePaise),
                                  style: t.body.semibold.tabular,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      SizedBox(height: s.md),
                      Divider(color: c.line, height: 1),
                      SizedBox(height: s.md),
                      Wrap(
                        spacing: s.sm,
                        runSpacing: s.sm,
                        children: [
                          StaffCalmApproveButton(
                            label: 'Approve',
                            onPressed: onApprove,
                          ),
                          AppSecondaryButton(
                            label: 'Request changes',
                            leadingIcon: AppIcons.requestChanges,
                            onPressed: onRequestChanges,
                          ),
                          AppDestructiveButton(
                            label: 'Reject',
                            leadingIcon: AppIcons.close,
                            onPressed: onReject,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
