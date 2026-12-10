import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/presentation/admin_providers.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';
import 'package:staff_console/features/reports_executive/domain/reports_models.dart';
import 'package:staff_console/features/reports_executive/presentation/reports_providers.dart';
import 'package:staff_console/features/reports_executive/presentation/widgets/calm_charts.dart';

enum ReportDatePreset { thisMonth, last30Days, thisQuarter, financialYear }

/// Principal Executive Overview & 9-Report Operational Analytics (prompt 14 §4 & §5).
class ReportsExecutiveScreen extends ConsumerStatefulWidget {
  const ReportsExecutiveScreen({
    this.initialTabIndex = 0,
    super.key,
  });

  final int initialTabIndex;

  @override
  ConsumerState<ReportsExecutiveScreen> createState() =>
      _ReportsExecutiveScreenState();
}

class _ReportsExecutiveScreenState
    extends ConsumerState<ReportsExecutiveScreen> {
  late int _tabIndex;
  late final DateTime _anchorUtc = DateTime.now().toUtc();
  ReportDatePreset _preset = ReportDatePreset.thisMonth;
  CanonicalReportType _selectedType = CanonicalReportType.utilisation;
  String? _venueId;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTabIndex;
  }

  ({DateTime from, DateTime to}) _dateRangeForPreset() {
    final now = _anchorUtc;
    return switch (_preset) {
      ReportDatePreset.thisMonth => (
          from: DateTime.utc(now.year, now.month),
          to: now,
        ),
      ReportDatePreset.last30Days => (
          from: now.subtract(const Duration(days: 30)),
          to: now,
        ),
      ReportDatePreset.thisQuarter => (
          from: now.subtract(const Duration(days: 90)),
          to: now,
        ),
      ReportDatePreset.financialYear => (
          from: DateTime.utc(now.month >= 4 ? now.year : now.year - 1, 4),
          to: now,
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final hasExecutive = auth.hasPermission(PermissionCode.reportsExecutive);
    final s = context.space;
    final c = context.colors;

    return AdminPermissionGate(
      viewPermission: PermissionCode.reportsView,
      editPermission: PermissionCode.reportsView,
      builder: (context, {required canEdit}) {
        final range = _dateRangeForPreset();
        final venues = ref.watch(adminVenuesProvider).valueOrNull ?? const [];
        final effectiveTab = hasExecutive ? _tabIndex : 1;

        final stackExportActions =
            context.isCompact || MediaQuery.textScalerOf(context).scale(1) >= 1.5;
        final exportActions = Wrap(
          spacing: s.xs,
          runSpacing: s.xs,
          children: [
            AppSecondaryButton(
              label: 'Export PDF',
              leadingIcon: AppIcons.download,
              onPressed: () => _export(
                effectiveTab == 0
                    ? CanonicalReportType.executiveSummary
                    : _selectedType,
                'pdf',
                range,
              ),
            ),
            AppSecondaryButton(
              label: 'Export Excel',
              leadingIcon: AppIcons.file,
              onPressed: () => _export(
                effectiveTab == 0
                    ? CanonicalReportType.executiveSummary
                    : _selectedType,
                'xlsx',
                range,
              ),
            ),
          ],
        );

        return ListView(
          padding: EdgeInsets.all(s.lg),
          children: [
            PageHeader(
              title: effectiveTab == 0
                  ? 'Executive Overview'
                  : 'Operational Reports',
              description:
                  'Hall utilisation, gross revenue, approval turnaround, and financial exports.',
              primaryAction: stackExportActions ? null : exportActions,
            ),
            if (stackExportActions) ...[
              exportActions,
              SizedBox(height: s.md),
            ],
            if (hasExecutive) ...[
              AppTabs(
                tabs: const ['Executive overview', 'Operational reports'],
                selectedIndex: effectiveTab,
                onSelected: (i) => setState(() => _tabIndex = i),
              ),
              SizedBox(height: s.md),
            ],
            LinenCard(
              padding: EdgeInsets.all(s.md),
              child: Wrap(
                spacing: s.md,
                runSpacing: s.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: s.xs,
                    children: [
                      for (final p in ReportDatePreset.values)
                        AppChoiceChip(
                          label: switch (p) {
                            ReportDatePreset.thisMonth => 'This month',
                            ReportDatePreset.last30Days => 'Last 30 days',
                            ReportDatePreset.thisQuarter => 'Quarter',
                            ReportDatePreset.financialYear => 'FY 2026–27',
                          },
                          selected: _preset == p,
                          onSelected: () => setState(() => _preset = p),
                        ),
                    ],
                  ),
                  if (venues.isNotEmpty)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 260),
                      child: AppDropdown<String>(
                        items: ['', for (final v in venues) v.id],
                        value: _venueId ?? '',
                        itemLabel: (id) => id.isEmpty
                            ? 'All campus venues'
                            : venues.firstWhere((v) => v.id == id).name,
                        onChanged: (v) => setState(
                          () => _venueId = (v == null || v.isEmpty) ? null : v,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(height: s.lg),
            if (effectiveTab == 0)
              _buildExecutiveTab(context, range, c)
            else
              _buildOperationalTab(context, range),
          ],
        );
      },
    );
  }

  Future<void> _export(
    CanonicalReportType type,
    String format,
    ({DateTime from, DateTime to}) range,
  ) async {
    final res = await ref.read(reportsExecutiveRepositoryProvider).exportReport(
          type: type,
          format: format,
          fromUtc: range.from,
          toUtc: range.to,
          venueId: _venueId,
        );
    if (!mounted) return;
    res.fold(
      ok: (msg) => AppToast.show(
        context,
        message: msg,
        tone: AppToastTone.success,
      ),
      err: (f) => AppToast.show(
        context,
        message: f.message,
        tone: AppToastTone.danger,
      ),
    );
  }

  Widget _buildExecutiveTab(
    BuildContext context,
    ({DateTime from, DateTime to}) range,
    AppColors c,
  ) {
    final filter = (from: range.from, to: range.to, venueId: _venueId);
    final asyncExec = ref.watch(executiveOverviewProvider(filter));
    final s = context.space;

    return StaffAsyncView<ExecutiveOverviewData>(
      value: asyncExec,
      loading: const KpiTileSkeleton(),
      onRetry: () => ref.invalidate(executiveOverviewProvider(filter)),
      data: (exec) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Principal home colonnade shadow executive banner (DESIGN_CONCEPT.md §5)
          Container(
            decoration: BoxDecoration(
              color: c.navy900,
              borderRadius: context.radii.mdBorder,
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Opacity(
                    opacity: 0.22,
                    child: Image(
                      image: AppDecorAssets.colonnadeShadow.fullImage(),
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all(s.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PRINCIPAL BRIEFING · ${exec.generatedAtLabel.toUpperCase()}',
                        style: context.text.overline.withColor(c.brass500),
                      ),
                      SizedBox(height: s.xs),
                      Text(
                        exec.summaryParagraph,
                        style: context.text.h3.withColor(c.onNavy),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: s.lg),
          ResponsiveGrid(
            children: [
              for (final kpi in exec.kpis)
                KpiTile(
                  label: kpi.label,
                  value: kpi.formattedValue,
                  numericValue: kpi.numericValue,
                  formatter: kpi.isCurrency ? formatInrFromPaise : null,
                  deltaLabel: kpi.deltaLabel,
                  deltaPositive: kpi.deltaPositive,
                  sparklineValues: kpi.sparkline,
                ),
            ],
          ),
          SizedBox(height: s.lg),
          ResponsiveGrid(
            expandedColumns: 2,
            children: [
              SummaryCard(
                overline: 'Hall utilisation',
                title: 'Booked vs operating hours (%)',
                child: CalmBarChart(
                  bars: exec.utilisationBars,
                  primaryLegend: 'Utilisation %',
                ),
              ),
              SummaryCard(
                overline: 'Monthly collections',
                title: 'Gross rental & GST',
                child: CalmBarChart(
                  bars: exec.revenueBars,
                  primaryLegend: 'Gross receipts',
                  secondaryLegend: 'GST collected',
                ),
              ),
            ],
          ),
          SizedBox(height: s.lg),
          SummaryCard(
            overline: 'Decision speed',
            title: 'Approval turnaround by role',
            child: Column(
              children: [
                for (final row in exec.turnaroundRows)
                  Container(
                    padding: EdgeInsets.symmetric(vertical: s.sm),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: c.line)),
                    ),
                    child: Wrap(
                      spacing: s.md,
                      runSpacing: s.xs,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text(
                          row.role,
                          style: context.text.body.semibold,
                        ),
                        Text(
                          'Median ${row.medianHours} · P90 ${row.p90Hours}',
                          style: context.text.body.tabular,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOperationalTab(
    BuildContext context,
    ({DateTime from, DateTime to}) range,
  ) {
    final s = context.space;
    final filter = (
      type: _selectedType,
      from: range.from,
      to: range.to,
      venueId: _venueId,
    );
    final asyncRep = ref.watch(operationalReportProvider(filter));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: s.xs,
          runSpacing: s.xs,
          children: [
            for (final type in CanonicalReportType.values
                .where((t) => t != CanonicalReportType.executiveSummary))
              AppChoiceChip(
                label: type.label,
                selected: _selectedType == type,
                onSelected: () => setState(() => _selectedType = type),
              ),
          ],
        ),
        SizedBox(height: s.lg),
        StaffAsyncView<OperationalReportData>(
          value: asyncRep,
          loading: const KpiTileSkeleton(),
          onRetry: () => ref.invalidate(operationalReportProvider(filter)),
          data: (rep) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SummaryCard(
                overline: rep.reportType.wireValue.replaceAll('_', ' '),
                title: rep.title,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(rep.subtitle, style: context.text.caption),
                    SizedBox(height: s.md),
                    CalmBarChart(bars: rep.bars),
                  ],
                ),
              ),
              SizedBox(height: s.lg),
              StaffDataTable<List<String>>(
                rows: rep.tableRows,
                onRowOpen: (_) {},
                columns: [
                  for (var i = 0; i < rep.tableHeaders.length; i++)
                    StaffTableColumn<List<String>>(
                      label: rep.tableHeaders[i],
                      numeric: i > 0,
                      cellBuilder: (_, row) => Text(
                        i < row.length ? row[i] : '',
                        style: i == 0
                            ? context.text.body.semibold
                            : context.text.body.tabular,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
