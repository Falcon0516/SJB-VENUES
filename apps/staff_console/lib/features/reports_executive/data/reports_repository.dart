import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/reports_executive/domain/reports_models.dart';

typedef ExportedReportFile = ({
  Uint8List bytes,
  String fileName,
  String mimeType,
});

abstract interface class ReportsExecutiveRepository {
  Future<Result<ExecutiveOverviewData, AppFailure>> getExecutiveOverview({
    DateTime? fromUtc,
    DateTime? toUtc,
    String? venueId,
  });

  Future<Result<OperationalReportData, AppFailure>> getOperationalReport({
    required CanonicalReportType type,
    DateTime? fromUtc,
    DateTime? toUtc,
    String? venueId,
    String groupBy = 'month',
  });

  Future<Result<String, AppFailure>> exportReport({
    required CanonicalReportType type,
    required String format, // pdf | xlsx
    DateTime? fromUtc,
    DateTime? toUtc,
    String? venueId,
  });

  Future<Result<ExportedReportFile, AppFailure>> exportReportBytes({
    required CanonicalReportType type,
    required String format, // pdf | xlsx
    DateTime? fromUtc,
    DateTime? toUtc,
    String? venueId,
  });

  Future<Result<List<PriorityImpactBooking>, AppFailure>>
      previewPriorityImpact({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
  });

  Future<Result<PriorityReservationReceipt, AppFailure>>
      createPriorityReservation({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required BlockReason reason,
    required String title,
  });

  Future<Result<void, AppFailure>> undoPriorityReservation(String blockId);
}

class ReportsExecutiveApiRepository implements ReportsExecutiveRepository {
  ReportsExecutiveApiRepository({
    required Ref ref,
    required bool useFakeApi,
  })  : _ref = ref,
        _useFakeApi = useFakeApi;

  final Ref _ref;
  final bool _useFakeApi;

  Future<Result<T, AppFailure>> _guard<T>(Future<T> Function() action) async {
    try {
      return Result.ok(await action());
    } on AppFailure catch (err) {
      return Result.err(err);
    } on Exception {
      return const Result.err(
        UnexpectedFailure(
          message: 'Unable to load reports right now. Please try again.',
        ),
      );
    }
  }

  @override
  Future<Result<ExecutiveOverviewData, AppFailure>> getExecutiveOverview({
    DateTime? fromUtc,
    DateTime? toUtc,
    String? venueId,
  }) async {
    if (_useFakeApi) return Result.ok(_fakeExecutiveOverview());
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final query = <String, dynamic>{
        if (fromUtc != null) 'from': fromUtc.toUtc().toIso8601String(),
        if (toUtc != null) 'to': toUtc.toUtc().toIso8601String(),
        if (venueId != null && venueId.isNotEmpty) 'venue': venueId,
      };
      final resp = await client.get<dynamic>(
        '/staff/reports/executive_summary',
        queryParameters: query,
      );
      final root = _unwrapMap(resp.data);
      final data = _unwrapData(root);

      Future<Map<String, dynamic>?> safeFetch(String path) async {
        try {
          final r = await client.get<dynamic>(path, queryParameters: query);
          return _unwrapData(_unwrapMap(r.data));
        } on Exception {
          return null;
        }
      }

      final secondary = await Future.wait([
        safeFetch('/staff/reports/utilisation'),
        safeFetch('/staff/reports/revenue'),
        safeFetch('/staff/reports/approval_turnaround'),
      ]);

      return _parseExecutive(
        data,
        utilData: secondary[0],
        revData: secondary[1],
        turnaroundData: secondary[2],
      );
    });
  }

  Map<String, dynamic> _unwrapMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v));
    }
    return const <String, dynamic>{};
  }

  Map<String, dynamic> _unwrapData(Map<String, dynamic> root) {
    final inner = root['data'];
    if (inner is Map) return _unwrapMap(inner);
    return root;
  }

  List<Map<String, dynamic>> _unwrapList(dynamic raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map) _unwrapMap(item),
    ];
  }

  ExecutiveOverviewData _parseExecutive(
    Map<String, dynamic> data, {
    Map<String, dynamic>? utilData,
    Map<String, dynamic>? revData,
    Map<String, dynamic>? turnaroundData,
  }) {
    final summary = (data['summary_paragraph'] as String?) ??
        (data['summary_text'] as String?) ??
        (data['executive_summary'] as String?) ??
        'Executive telemetry loaded.';

    final rawKpis = (data['headline_numbers'] as List?) ??
        (data['kpis'] as List?) ??
        const [];
    final kpis = <ExecutiveMetricTileData>[
      for (final k in rawKpis)
        if (k is Map)
          ExecutiveMetricTileData(
            label: (k['label'] as String?) ?? '',
            formattedValue: (k['formatted'] as String?) ?? '${k['value'] ?? ''}',
            numericValue: (k['value'] as num?)?.toInt(),
            isCurrency: k['is_currency'] == true,
            deltaLabel: k['delta_label'] as String?,
          ),
    ];

    if (kpis.isEmpty && data['numbers'] is Map) {
      final n = _unwrapMap(data['numbers']);
      final netPaise = (n['net_revenue_paise'] as num?)?.toInt() ?? 0;
      final utilPct = (n['utilisation_percent'] as num?)?.toDouble() ?? 0.0;
      final confirmed = (n['confirmed_bookings'] as num?)?.toInt() ?? 0;
      final total = (n['total_bookings'] as num?)?.toInt() ?? 0;
      final medianHrs =
          (n['median_turnaround_hours'] as num?)?.toDouble() ?? 0.0;
      final pendingPrincipal =
          (n['pending_principal_approvals'] as num?)?.toInt() ?? 0;
      kpis.addAll([
        ExecutiveMetricTileData(
          label: 'Net revenue',
          formattedValue: formatInrFromPaise(netPaise),
          numericValue: netPaise,
          isCurrency: true,
        ),
        ExecutiveMetricTileData(
          label: 'Hall utilisation',
          formattedValue: '${utilPct.round()}%',
          numericValue: utilPct.round(),
        ),
        ExecutiveMetricTileData(
          label: 'Confirmed bookings',
          formattedValue: '$confirmed',
          numericValue: confirmed,
          deltaLabel: '$total total in window',
        ),
        ExecutiveMetricTileData(
          label: 'Median approval time',
          formattedValue: '${medianHrs.toStringAsFixed(1)} hrs',
        ),
        ExecutiveMetricTileData(
          label: 'Awaiting Principal',
          formattedValue: '$pendingPrincipal',
          numericValue: pendingPrincipal,
        ),
      ]);
    }

    final utilVenues = utilData == null
        ? _unwrapList(data['utilisation_bars'])
        : _unwrapList(utilData['venues']);
    final utilisationBars = [
      for (final v in utilVenues)
        ReportChartBar(
          label: _shortLabel(
            (v['venue_name'] ?? v['label'] ?? '').toString(),
          ),
          value: ((v['utilisation_percent'] ?? v['value'] ?? 0) as num)
              .toDouble(),
          valueLabel:
              '${((v['utilisation_percent'] ?? v['value'] ?? 0) as num).toDouble().round()}%',
        ),
    ];

    final revSeries = revData == null
        ? _unwrapList(data['revenue_bars'])
        : (_unwrapList(revData['series']).isNotEmpty
            ? _unwrapList(revData['series'])
            : _unwrapList(revData['by_venue']));
    final revenueBars = [
      for (final item in revSeries)
        ReportChartBar(
          label: _shortLabel(
            (item['period'] ?? item['venue_name'] ?? item['label'] ?? '')
                .toString(),
          ),
          value: ((item['gross_paise'] ?? item['net_paise'] ?? item['value'] ?? 0)
                  as num)
              .toDouble(),
          valueLabel: _compactInr(
            ((item['gross_paise'] ?? item['net_paise'] ?? item['value'] ?? 0)
                    as num)
                .toInt(),
          ),
          secondaryValue: (item['refunds_paise'] as num?)?.toDouble(),
          secondaryLabel: item['refunds_paise'] != null
              ? _compactInr((item['refunds_paise'] as num).toInt())
              : null,
        ),
    ];

    final roleRows = turnaroundData == null
        ? _unwrapList(data['turnaround_rows'])
        : _unwrapList(turnaroundData['by_role']);
    final turnaroundRows = [
      for (final r in roleRows)
        (
          role: _titleCaseRole((r['role'] ?? '').toString()),
          medianHours: r['median_hours'] is num
              ? '${(r['median_hours'] as num).toStringAsFixed(1)} hrs'
              : '${r['median_hours'] ?? '—'}',
          p90Hours: r['p90_hours'] is num
              ? '${(r['p90_hours'] as num).toStringAsFixed(1)} hrs'
              : '${r['p90_hours'] ?? '—'}',
        ),
    ];

    return ExecutiveOverviewData(
      summaryParagraph: summary,
      kpis: kpis,
      utilisationBars: utilisationBars,
      revenueBars: revenueBars,
      turnaroundRows: turnaroundRows,
      generatedAtLabel: 'Live · IST',
    );
  }

  String _shortLabel(String raw) {
    final trimmed = raw.trim();
    if (trimmed.length <= 14) return trimmed;
    return '${trimmed.substring(0, 13)}…';
  }

  String _titleCaseRole(String raw) {
    final cleaned = raw.replaceAll('_', ' ').trim();
    if (cleaned.isEmpty) return 'Staff';
    return cleaned[0].toUpperCase() + cleaned.substring(1);
  }

  String _compactInr(int paise) {
    final rupees = paise / 100.0;
    if (rupees >= 100000) {
      return '₹${(rupees / 100000).toStringAsFixed(2)}L';
    }
    if (rupees >= 1000) {
      return '₹${(rupees / 1000).toStringAsFixed(1)}K';
    }
    return formatInrFromPaise(paise);
  }

  @override
  Future<Result<OperationalReportData, AppFailure>> getOperationalReport({
    required CanonicalReportType type,
    DateTime? fromUtc,
    DateTime? toUtc,
    String? venueId,
    String groupBy = 'month',
  }) async {
    if (_useFakeApi) return Result.ok(_fakeOperationalReport(type));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>(
        '/staff/reports/${type.wireValue}',
        queryParameters: <String, dynamic>{
          if (fromUtc != null) 'from': fromUtc.toUtc().toIso8601String(),
          if (toUtc != null) 'to': toUtc.toUtc().toIso8601String(),
          if (venueId != null && venueId.isNotEmpty) 'venue': venueId,
          'group_by': groupBy,
        },
      );
      final data = _unwrapData(_unwrapMap(resp.data));
      return _parseOperationalReport(type, data);
    });
  }

  OperationalReportData _parseOperationalReport(
    CanonicalReportType type,
    Map<String, dynamic> data,
  ) {
    switch (type) {
      case CanonicalReportType.executiveSummary:
        final exec = _parseExecutive(data);
        return OperationalReportData(
          reportType: type,
          title: 'Executive Summary',
          subtitle: exec.summaryParagraph,
          bars: exec.utilisationBars,
          tableHeaders: const ['Metric', 'Value'],
          tableRows: [
            for (final k in exec.kpis) [k.label, k.formattedValue],
          ],
        );

      case CanonicalReportType.utilisation:
        final venues = _unwrapList(data['venues']);
        final overall =
            (data['overall_utilisation_percent'] as num?)?.toDouble() ?? 0.0;
        return OperationalReportData(
          reportType: type,
          title: 'Venue Utilisation Report',
          subtitle:
              'Overall campus utilisation: ${overall.toStringAsFixed(1)}%',
          bars: [
            for (final v in venues)
              ReportChartBar(
                label: _shortLabel((v['venue_name'] ?? '').toString()),
                value: ((v['utilisation_percent'] ?? 0) as num).toDouble(),
                valueLabel:
                    '${((v['utilisation_percent'] ?? 0) as num).toDouble().round()}%',
              ),
          ],
          tableHeaders: const ['Venue', 'Bookings', 'Booked hrs', 'Utilisation'],
          tableRows: [
            for (final v in venues)
              [
                (v['venue_name'] ?? 'Venue').toString(),
                '${v['booking_count'] ?? 0}',
                '${((v['booked_hours'] ?? 0) as num).toDouble().toStringAsFixed(1)} hrs',
                '${((v['utilisation_percent'] ?? 0) as num).toDouble().toStringAsFixed(1)}%',
              ],
          ],
        );

      case CanonicalReportType.revenue:
        final items = _unwrapList(data['by_venue']).isNotEmpty
            ? _unwrapList(data['by_venue'])
            : _unwrapList(data['series']);
        final netTotal = (data['net_paise'] as num?)?.toInt() ?? 0;
        return OperationalReportData(
          reportType: type,
          title: 'Revenue, GST & Net Collections',
          subtitle: 'Net collected: ${formatInrFromPaise(netTotal)}',
          bars: [
            for (final item in items)
              ReportChartBar(
                label: _shortLabel(
                  (item['venue_name'] ?? item['period'] ?? '').toString(),
                ),
                value: ((item['gross_paise'] ?? 0) as num).toDouble(),
                valueLabel:
                    _compactInr(((item['gross_paise'] ?? 0) as num).toInt()),
                secondaryValue:
                    ((item['refunds_paise'] ?? 0) as num).toDouble(),
                secondaryLabel:
                    _compactInr(((item['refunds_paise'] ?? 0) as num).toInt()),
              ),
          ],
          tableHeaders: const [
            'Venue / Period',
            'Count',
            'Gross',
            'Refunds',
            'Net',
          ],
          tableRows: [
            for (final item in items)
              [
                (item['venue_name'] ?? item['period'] ?? 'Item').toString(),
                '${item['booking_count'] ?? item['payment_count'] ?? 0}',
                formatInrFromPaise(
                  ((item['gross_paise'] ?? 0) as num).toInt(),
                ),
                formatInrFromPaise(
                  ((item['refunds_paise'] ?? 0) as num).toInt(),
                ),
                formatInrFromPaise(((item['net_paise'] ?? 0) as num).toInt()),
              ],
          ],
        );

      case CanonicalReportType.peakHours:
        final byHour = _unwrapList(data['by_hour']);
        final peakLabel = (data['peak_hour_label'] as String?) ?? 'Daytime';
        final peakDay = (data['peak_weekday'] as String?) ?? 'Weekdays';
        return OperationalReportData(
          reportType: type,
          title: 'Peak Hours & Weekday Heatmap',
          subtitle: 'Peak window: $peakLabel · Busiest day: $peakDay',
          bars: [
            for (final h in byHour.take(10))
              ReportChartBar(
                label: (h['label'] ?? '${h['hour']}:00').toString(),
                value: ((h['booking_count'] ?? 0) as num).toDouble(),
                valueLabel: '${h['booking_count'] ?? 0}',
              ),
          ],
          tableHeaders: const ['Hour window', 'Bookings', 'Booked hours'],
          tableRows: [
            for (final h in byHour)
              [
                (h['label'] ?? '${h['hour']}:00').toString(),
                '${h['booking_count'] ?? 0}',
                '${((h['booked_hours'] ?? 0) as num).toDouble().toStringAsFixed(1)} hrs',
              ],
          ],
        );

      case CanonicalReportType.approvalTurnaround:
        final byRole = _unwrapList(data['by_role']);
        final overallMed =
            (data['overall_median_hours'] as num?)?.toDouble() ?? 0.0;
        return OperationalReportData(
          reportType: type,
          title: 'Approval Turnaround Time',
          subtitle:
              'Overall median turnaround: ${overallMed.toStringAsFixed(1)} hrs',
          bars: [
            for (final r in byRole)
              ReportChartBar(
                label: _titleCaseRole((r['role'] ?? '').toString()),
                value: ((r['median_hours'] ?? 0) as num).toDouble(),
                valueLabel:
                    '${((r['median_hours'] ?? 0) as num).toDouble().toStringAsFixed(1)}h',
                secondaryValue: ((r['p90_hours'] ?? 0) as num).toDouble(),
                secondaryLabel:
                    '${((r['p90_hours'] ?? 0) as num).toDouble().toStringAsFixed(1)}h',
              ),
          ],
          tableHeaders: const ['Role', 'Decided', 'Median hrs', 'P90 hrs', 'SLA breaches'],
          tableRows: [
            for (final r in byRole)
              [
                _titleCaseRole((r['role'] ?? '').toString()),
                '${r['decided_count'] ?? 0}',
                '${((r['median_hours'] ?? 0) as num).toDouble().toStringAsFixed(1)} hrs',
                '${((r['p90_hours'] ?? 0) as num).toDouble().toStringAsFixed(1)} hrs',
                '${r['sla_breach_count'] ?? 0}',
              ],
          ],
        );

      case CanonicalReportType.internalVsExternal:
        final segments = _unwrapList(data['segments']);
        return OperationalReportData(
          reportType: type,
          title: 'Internal vs External Share',
          subtitle:
              'Total bookings across segments: ${data['total_bookings'] ?? 0}',
          bars: [
            for (final seg in segments)
              ReportChartBar(
                label: _shortLabel((seg['segment'] ?? '').toString()),
                value: ((seg['share_percent'] ?? 0) as num).toDouble(),
                valueLabel:
                    '${((seg['share_percent'] ?? 0) as num).toDouble().round()}%',
              ),
          ],
          tableHeaders: const ['Segment', 'Bookings', 'Hours', 'Revenue', 'Share'],
          tableRows: [
            for (final seg in segments)
              [
                (seg['segment'] ?? '').toString(),
                '${seg['booking_count'] ?? 0}',
                '${((seg['booked_hours'] ?? 0) as num).toDouble().toStringAsFixed(1)} hrs',
                formatInrFromPaise(
                  ((seg['revenue_paise'] ?? 0) as num).toInt(),
                ),
                '${((seg['share_percent'] ?? 0) as num).toDouble().toStringAsFixed(1)}%',
              ],
          ],
        );

      case CanonicalReportType.topRenters:
        final renters = _unwrapList(data['renters']);
        return OperationalReportData(
          reportType: type,
          title: 'Top External Renters',
          subtitle: 'Renters sorted by total settled collections.',
          bars: [
            for (final r in renters.take(6))
              ReportChartBar(
                label: _shortLabel(
                  (r['organisation'] ?? r['name'] ?? '').toString(),
                ),
                value: ((r['total_paise'] ?? 0) as num).toDouble(),
                valueLabel:
                    _compactInr(((r['total_paise'] ?? 0) as num).toInt()),
              ),
          ],
          tableHeaders: const ['Renter / Org', 'Bookings', 'Cancelled', 'Total'],
          tableRows: [
            for (final r in renters)
              [
                (r['organisation'] ?? r['name'] ?? 'Renter').toString(),
                '${r['booking_count'] ?? 0}',
                '${r['cancelled_count'] ?? 0}',
                formatInrFromPaise(((r['total_paise'] ?? 0) as num).toInt()),
              ],
          ],
        );

      case CanonicalReportType.cancellationsAndRefunds:
        final refundsByStatus = _unwrapList(data['refunds_by_status']);
        final totalRefunded =
            (data['total_refunded_paise'] as num?)?.toInt() ?? 0;
        final cancelRate =
            (data['cancellation_rate_percent'] as num?)?.toDouble() ?? 0.0;
        return OperationalReportData(
          reportType: type,
          title: 'Cancellations & Credit Notes',
          subtitle:
              'Cancellation rate ${cancelRate.toStringAsFixed(1)}% · Refunded ${formatInrFromPaise(totalRefunded)}',
          bars: [
            for (final r in refundsByStatus)
              ReportChartBar(
                label: _titleCaseRole((r['status'] ?? '').toString()),
                value: ((r['count'] ?? 0) as num).toDouble(),
                valueLabel: '${r['count'] ?? 0}',
              ),
          ],
          tableHeaders: const ['Refund status', 'Count', 'Amount'],
          tableRows: [
            for (final r in refundsByStatus)
              [
                _titleCaseRole((r['status'] ?? '').toString()),
                '${r['count'] ?? 0}',
                formatInrFromPaise(((r['amount_paise'] ?? 0) as num).toInt()),
              ],
          ],
        );

      case CanonicalReportType.deposits:
        final held = (data['held_paise'] as num?)?.toInt() ?? 0;
        final released = (data['released_paise'] as num?)?.toInt() ?? 0;
        final deducted = (data['deducted_paise'] as num?)?.toInt() ?? 0;
        final items = _unwrapList(data['items']);
        return OperationalReportData(
          reportType: type,
          title: 'Security Deposits Ledger',
          subtitle:
              'Held ${formatInrFromPaise(held)} · Released ${formatInrFromPaise(released)} · Deducted ${formatInrFromPaise(deducted)}',
          bars: [
            ReportChartBar(
              label: 'Held',
              value: held.toDouble(),
              valueLabel: _compactInr(held),
            ),
            ReportChartBar(
              label: 'Released',
              value: released.toDouble(),
              valueLabel: _compactInr(released),
            ),
            ReportChartBar(
              label: 'Deducted',
              value: deducted.toDouble(),
              valueLabel: _compactInr(deducted),
            ),
          ],
          tableHeaders: const ['Booking ref', 'Venue', 'Renter', 'Amount', 'Status'],
          tableRows: [
            for (final it in items)
              [
                (it['booking_reference'] ?? '').toString(),
                (it['venue_name'] ?? '').toString(),
                (it['renter_name'] ?? '').toString(),
                formatInrFromPaise(((it['amount_paise'] ?? 0) as num).toInt()),
                _titleCaseRole((it['status'] ?? '').toString()),
              ],
          ],
        );
    }
  }

  @override
  Future<Result<ExportedReportFile, AppFailure>> exportReportBytes({
    required CanonicalReportType type,
    required String format,
    DateTime? fromUtc,
    DateTime? toUtc,
    String? venueId,
  }) async {
    final cleanFormat = format.toLowerCase() == 'xlsx' ? 'xlsx' : 'pdf';
    final fileName = 'sjb_${type.wireValue}.$cleanFormat';
    final mimeType = cleanFormat == 'pdf'
        ? 'application/pdf'
        : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

    if (_useFakeApi) {
      final rep = _fakeOperationalReport(type);
      final csvSummary = [
        rep.title,
        rep.tableHeaders.join(','),
        for (final row in rep.tableRows) row.join(','),
      ].join('\n');
      return Result.ok((
        bytes: Uint8List.fromList(csvSummary.codeUnits),
        fileName: cleanFormat == 'xlsx'
            ? 'sjb_${type.wireValue}.csv'
            : fileName,
        mimeType: cleanFormat == 'xlsx' ? 'text/csv' : mimeType,
      ),);
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<List<int>>(
        '/staff/reports/${type.wireValue}/export',
        queryParameters: <String, dynamic>{
          'format': cleanFormat,
          if (fromUtc != null) 'from': fromUtc.toUtc().toIso8601String(),
          if (toUtc != null) 'to': toUtc.toUtc().toIso8601String(),
          if (venueId != null && venueId.isNotEmpty) 'venue': venueId,
        },
        options: Options(responseType: ResponseType.bytes),
      );
      final raw = resp.data;
      if (raw == null || raw.isEmpty) {
        throw const UnexpectedFailure(
          message: 'Export returned empty report bytes.',
        );
      }
      return (
        bytes: Uint8List.fromList(raw),
        fileName: fileName,
        mimeType: mimeType,
      );
    });
  }

  @override
  Future<Result<String, AppFailure>> exportReport({
    required CanonicalReportType type,
    required String format,
    DateTime? fromUtc,
    DateTime? toUtc,
    String? venueId,
  }) async {
    final bytesRes = await exportReportBytes(
      type: type,
      format: format,
      fromUtc: fromUtc,
      toUtc: toUtc,
      venueId: venueId,
    );
    return bytesRes.fold(
      ok: (f) => Result.ok('Downloaded ${f.fileName} (${format.toUpperCase()}).'),
      err: Result.err,
    );
  }

  @override
  Future<Result<List<PriorityImpactBooking>, AppFailure>>
      previewPriorityImpact({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
  }) async {
    if (_useFakeApi) {
      return Result.ok([
        if (venueId == 'ven-main-auditorium')
          PriorityImpactBooking(
            bookingId: 'bk-overlap-1',
            referenceCode: 'VH-2026-0418',
            renterName: 'Rotary Club of Kengeri',
            dateTimeLabel: formatDateTimeRangeIst(startsAtUtc, endsAtUtc),
            status: BookingStatus.approved,
            refundPercent: 100,
          ),
      ]);
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      try {
        final resp = await client.post<dynamic>(
          '/staff/priority-reservations/preview',
          data: <String, dynamic>{
            'venue_id': venueId,
            'starts_at': startsAtUtc.toUtc().toIso8601String(),
            'ends_at': endsAtUtc.toUtc().toIso8601String(),
          },
        );
        final root = _unwrapMap(resp.data);
        final rawList = _unwrapList(
          root['affected_bookings'] ??
              root['impacted_bookings'] ??
              root['items'] ??
              root['data'],
        );
        return [
          for (final a in rawList)
            PriorityImpactBooking(
              bookingId: (a['booking_id'] ?? a['id'] ?? '').toString(),
              referenceCode: (a['reference'] ?? a['reference_code'] ?? '')
                  .toString(),
              renterName: (a['renter_name'] ?? 'Renter').toString(),
              dateTimeLabel: formatDateTimeRangeIst(
                _parseUtcOrFallback(a['starts_at'], startsAtUtc),
                _parseUtcOrFallback(a['ends_at'], endsAtUtc),
              ),
              status: BookingStatus.fromWire(
                (a['status'] as String?) ?? 'approved',
              ),
              refundPercent: (a['refund_percent'] as num?)?.toInt() ?? 100,
            ),
        ];
      } on DioException catch (err) {
        final code = err.response?.statusCode;
        if (code != 404 && code != 405) rethrow;
        // Fallback: inspect live /staff/calendar overlaps when /preview isn't exposed.
        final calResp = await client.get<dynamic>(
          '/staff/calendar',
          queryParameters: <String, dynamic>{
            'from': startsAtUtc.toUtc().toIso8601String(),
            'to': endsAtUtc.toUtc().toIso8601String(),
            'venues': venueId,
          },
        );
        final calMap = _unwrapMap(calResp.data);
        final events = _unwrapList(calMap['events'] ?? calMap['items']);
        final impacts = <PriorityImpactBooking>[];
        for (final ev in events) {
          final bookingId = (ev['booking_id'] ?? '').toString();
          final statusRaw = (ev['status'] as String?) ?? 'approved';
          if (bookingId.isEmpty || statusRaw == 'cancelled') continue;
          final evStart = _parseUtcOrFallback(ev['starts_at'], startsAtUtc);
          final evEnd = _parseUtcOrFallback(ev['ends_at'], endsAtUtc);
          if (evStart.isBefore(endsAtUtc) && evEnd.isAfter(startsAtUtc)) {
            impacts.add(
              PriorityImpactBooking(
                bookingId: bookingId,
                referenceCode: (ev['reference'] ?? ev['title'] ?? bookingId)
                    .toString(),
                renterName: (ev['renter_name'] ?? 'External renter').toString(),
                dateTimeLabel: formatDateTimeRangeIst(evStart, evEnd),
                status: BookingStatus.fromWire(statusRaw),
                refundPercent: 100,
              ),
            );
          }
        }
        return impacts;
      }
    });
  }

  DateTime _parseUtcOrFallback(dynamic raw, DateTime fallback) {
    if (raw is String && raw.isNotEmpty) {
      return DateTime.tryParse(raw)?.toUtc() ?? fallback;
    }
    return fallback;
  }

  @override
  Future<Result<PriorityReservationReceipt, AppFailure>>
      createPriorityReservation({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required BlockReason reason,
    required String title,
  }) async {
    if (_useFakeApi) {
      final impacted = (await previewPriorityImpact(
        venueId: venueId,
        startsAtUtc: startsAtUtc,
        endsAtUtc: endsAtUtc,
      ))
          .getOrNull ??
          const [];
      return Result.ok(
        PriorityReservationReceipt(
          blockId: 'prio-${DateTime.now().millisecondsSinceEpoch}',
          venueName: venueId == 'ven-main-auditorium'
              ? 'Main Auditorium'
              : 'Selected campus venue',
          title: title,
          affectedBookings: impacted,
          undoDeadlineSeconds: 30,
        ),
      );
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        '/staff/priority-reservations',
        data: <String, dynamic>{
          'venue_id': venueId,
          'starts_at': startsAtUtc.toUtc().toIso8601String(),
          'ends_at': endsAtUtc.toUtc().toIso8601String(),
          'reason': reason.wireValue,
          'title': title,
        },
      );
      final d = (resp.data as Map).cast<String, dynamic>();
      final affectedRaw = (d['affected_bookings'] as List?) ?? const [];
      return PriorityReservationReceipt(
        blockId: (d['block_id'] ?? d['id'] ?? '').toString(),
        venueName: (d['venue_name'] as String?) ?? 'Campus venue',
        title: title,
        affectedBookings: [
          for (final a in affectedRaw)
            if (a is Map)
              PriorityImpactBooking(
                bookingId: (a['booking_id'] ?? '').toString(),
                referenceCode: (a['reference'] as String?) ?? '',
                renterName: (a['renter_name'] as String?) ?? '',
                dateTimeLabel: formatDateTimeRangeIst(startsAtUtc, endsAtUtc),
                status: BookingStatus.fromWire(
                  (a['status'] as String?) ?? 'approved',
                ),
                refundPercent: (a['refund_percent'] as num?)?.toInt() ?? 100,
              ),
        ],
        undoDeadlineSeconds: 30,
      );
    });
  }

  @override
  Future<Result<void, AppFailure>> undoPriorityReservation(
    String blockId,
  ) async {
    if (_useFakeApi) return const Result.ok(null);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.post<dynamic>(
        '/staff/priority-reservations/$blockId/undo',
        data: const <String, dynamic>{'reason': 'Principal undo'},
      );
    });
  }

  ExecutiveOverviewData _fakeExecutiveOverview() {
    return const ExecutiveOverviewData(
      summaryParagraph:
          'Campus halls reached 68% daytime utilisation this month across 24 external and internal events, generating ₹4,82,500 in gross collections with an average approval turnaround of 6.4 hours.',
      kpis: [
        ExecutiveMetricTileData(
          label: 'Gross revenue (MTD)',
          formattedValue: '₹4,82,500',
          numericValue: 48250000,
          isCurrency: true,
          deltaLabel: '+18% vs last month',
          sparkline: [21, 28, 34, 39, 44, 48],
        ),
        ExecutiveMetricTileData(
          label: 'Hall utilisation',
          formattedValue: '68%',
          deltaLabel: '+6 pts vs last month',
          sparkline: [52, 56, 61, 63, 66, 68],
        ),
        ExecutiveMetricTileData(
          label: 'Confirmed bookings',
          formattedValue: '24',
          numericValue: 24,
          deltaLabel: '18 external · 6 internal',
          sparkline: [14, 16, 19, 20, 22, 24],
        ),
        ExecutiveMetricTileData(
          label: 'Median approval time',
          formattedValue: '6.4 hrs',
          deltaLabel: 'Within 48 hr SLA',
          sparkline: [11, 9, 8, 7.5, 6.8, 6.4],
        ),
        ExecutiveMetricTileData(
          label: 'Awaiting Principal',
          formattedValue: '2',
          numericValue: 2,
          deltaLabel: '1 exceeds 48 hr target',
          deltaPositive: false,
          sparkline: [1, 3, 2, 4, 3, 2],
        ),
        ExecutiveMetricTileData(
          label: 'Deposits held',
          formattedValue: '₹65,000',
          numericValue: 6500000,
          isCurrency: true,
          deltaLabel: '1 deposit due for release',
          sparkline: [45, 50, 55, 60, 65, 65],
        ),
      ],
      utilisationBars: [
        ReportChartBar(label: 'Main Aud.', value: 82, valueLabel: '82%'),
        ReportChartBar(label: 'Gallery', value: 64, valueLabel: '64%'),
        ReportChartBar(label: 'CSC Hall', value: 71, valueLabel: '71%'),
        ReportChartBar(label: 'Dept Hall', value: 58, valueLabel: '58%'),
        ReportChartBar(label: 'Stadium', value: 54, valueLabel: '54%'),
        ReportChartBar(label: 'Board Rm', value: 76, valueLabel: '76%'),
      ],
      revenueBars: [
        ReportChartBar(
          label: 'Jul',
          value: 295000,
          valueLabel: '₹2.95L',
          secondaryValue: 53100,
          secondaryLabel: 'GST ₹53.1K',
        ),
        ReportChartBar(
          label: 'Aug',
          value: 340000,
          valueLabel: '₹3.40L',
          secondaryValue: 61200,
          secondaryLabel: 'GST ₹61.2K',
        ),
        ReportChartBar(
          label: 'Sep',
          value: 410000,
          valueLabel: '₹4.10L',
          secondaryValue: 73800,
          secondaryLabel: 'GST ₹73.8K',
        ),
        ReportChartBar(
          label: 'Oct',
          value: 385000,
          valueLabel: '₹3.85L',
          secondaryValue: 69300,
          secondaryLabel: 'GST ₹69.3K',
        ),
        ReportChartBar(
          label: 'Nov',
          value: 445000,
          valueLabel: '₹4.45L',
          secondaryValue: 80100,
          secondaryLabel: 'GST ₹80.1K',
        ),
        ReportChartBar(
          label: 'Dec',
          value: 482500,
          valueLabel: '₹4.82L',
          secondaryValue: 86850,
          secondaryLabel: 'GST ₹86.8K',
        ),
      ],
      turnaroundRows: [
        (role: 'Administration', medianHours: '4.2 hrs', p90Hours: '14.5 hrs'),
        (role: 'Principal', medianHours: '8.6 hrs', p90Hours: '26.0 hrs'),
        (role: 'Combined flow', medianHours: '11.4 hrs', p90Hours: '34.2 hrs'),
      ],
      generatedAtLabel: 'Updated just now · IST',
    );
  }

  OperationalReportData _fakeOperationalReport(CanonicalReportType type) {
    return switch (type) {
      CanonicalReportType.utilisation ||
      CanonicalReportType.executiveSummary =>
        const OperationalReportData(
          reportType: CanonicalReportType.utilisation,
          title: 'Venue Utilisation Report',
          subtitle: 'Booked hours vs operating hours across campus venues.',
          bars: [
            ReportChartBar(label: 'Main Aud.', value: 82, valueLabel: '82%'),
            ReportChartBar(label: 'Board Rm', value: 76, valueLabel: '76%'),
            ReportChartBar(label: 'CSC Hall', value: 71, valueLabel: '71%'),
            ReportChartBar(label: 'Gallery', value: 64, valueLabel: '64%'),
            ReportChartBar(label: 'Dept Hall', value: 58, valueLabel: '58%'),
            ReportChartBar(label: 'Stadium', value: 54, valueLabel: '54%'),
          ],
          tableHeaders: ['Venue', 'Booked hrs', 'Operating hrs', 'Utilisation'],
          tableRows: [
            ['Main Auditorium', '196 hrs', '240 hrs', '82%'],
            ['Board Room', '182 hrs', '240 hrs', '76%'],
            ['CSC Seminar Hall', '170 hrs', '240 hrs', '71%'],
            ['SJBIT Gallery', '154 hrs', '240 hrs', '64%'],
            ['Department Seminar Hall', '139 hrs', '240 hrs', '58%'],
            ['Indoor Stadium', '130 hrs', '240 hrs', '54%'],
          ],
        ),
      CanonicalReportType.revenue => const OperationalReportData(
          reportType: CanonicalReportType.revenue,
          title: 'Revenue & GST Collection Report',
          subtitle: 'Taxable rental + add-ons, GST collected, and net receipts.',
          bars: [
            ReportChartBar(label: 'Main Aud.', value: 245000, valueLabel: '₹2.45L'),
            ReportChartBar(label: 'Stadium', value: 112000, valueLabel: '₹1.12L'),
            ReportChartBar(label: 'Gallery', value: 64500, valueLabel: '₹64.5K'),
            ReportChartBar(label: 'CSC Hall', value: 36000, valueLabel: '₹36.0K'),
            ReportChartBar(label: 'Dept Hall', value: 25000, valueLabel: '₹25.0K'),
          ],
          tableHeaders: ['Venue', 'Taxable value', 'GST (18%)', 'Total collected'],
          tableRows: [
            ['Main Auditorium', '₹2,07,627', '₹37,373', '₹2,45,000'],
            ['Indoor Stadium', '₹94,915', '₹17,085', '₹1,12,000'],
            ['SJBIT Gallery', '₹54,661', '₹9,839', '₹64,500'],
            ['CSC Seminar Hall', '₹30,508', '₹5,492', '₹36,000'],
            ['Department Seminar Hall', '₹21,186', '₹3,814', '₹25,000'],
          ],
        ),
      CanonicalReportType.peakHours => const OperationalReportData(
          reportType: CanonicalReportType.peakHours,
          title: 'Peak Booking Hours',
          subtitle: 'Distribution of external event start hours (IST).',
          bars: [
            ReportChartBar(label: '8–10 am', value: 42, valueLabel: '42%'),
            ReportChartBar(label: '10–12 pm', value: 85, valueLabel: '85%'),
            ReportChartBar(label: '12–2 pm', value: 64, valueLabel: '64%'),
            ReportChartBar(label: '2–4 pm', value: 78, valueLabel: '78%'),
            ReportChartBar(label: '4–6 pm', value: 52, valueLabel: '52%'),
            ReportChartBar(label: '6–8 pm', value: 24, valueLabel: '24%'),
          ],
          tableHeaders: ['Time window (IST)', 'Bookings', 'Peak day'],
          tableRows: [
            ['10:00 am – 12:00 pm', '19', 'Saturday'],
            ['2:00 pm – 4:00 pm', '16', 'Friday'],
            ['8:00 am – 10:00 am', '11', 'Saturday'],
          ],
        ),
      CanonicalReportType.approvalTurnaround => const OperationalReportData(
          reportType: CanonicalReportType.approvalTurnaround,
          title: 'Approval Turnaround Time',
          subtitle: 'Median and 90th percentile decision hours vs 48-hour SLA.',
          bars: [
            ReportChartBar(label: 'Admin', value: 4.2, valueLabel: '4.2h'),
            ReportChartBar(label: 'Principal', value: 8.6, valueLabel: '8.6h'),
            ReportChartBar(label: 'Combined', value: 11.4, valueLabel: '11.4h'),
          ],
          tableHeaders: ['Role', 'Median hours', 'P90 hours', 'SLA met'],
          tableRows: [
            ['Administration', '4.2 hrs', '14.5 hrs', '96%'],
            ['Principal', '8.6 hrs', '26.0 hrs', '91%'],
            ['Combined workflow', '11.4 hrs', '34.2 hrs', '94%'],
          ],
        ),
      CanonicalReportType.internalVsExternal => const OperationalReportData(
          reportType: CanonicalReportType.internalVsExternal,
          title: 'Internal vs External Share',
          subtitle: 'Campus academic events vs paid external bookings.',
          bars: [
            ReportChartBar(label: 'Ext. Org', value: 58, valueLabel: '58%'),
            ReportChartBar(label: 'Ext. Indiv', value: 17, valueLabel: '17%'),
            ReportChartBar(label: 'Internal', value: 25, valueLabel: '25%'),
          ],
          tableHeaders: ['Category', 'Bookings', 'Hours', 'Revenue'],
          tableRows: [
            ['External organisations', '14', '112 hrs', '₹3,95,000'],
            ['External individuals', '4', '28 hrs', '₹87,500'],
            ['Internal institute blocks', '6', '54 hrs', '₹0 (waived)'],
          ],
        ),
      CanonicalReportType.topRenters => const OperationalReportData(
          reportType: CanonicalReportType.topRenters,
          title: 'Top External Renters',
          subtitle: 'Repeat organisations sorted by total settled revenue.',
          bars: [
            ReportChartBar(label: 'Rotary Club', value: 146424, valueLabel: '₹1.46L'),
            ReportChartBar(label: 'KTA Summit', value: 97616, valueLabel: '₹97.6K'),
            ReportChartBar(label: 'Bengaluru Edu', value: 64500, valueLabel: '₹64.5K'),
          ],
          tableHeaders: ['Organisation', 'Bookings', 'Preferred venue', 'Total'],
          tableRows: [
            ['Rotary Club of Kengeri', '3', 'Main Auditorium', '₹1,46,424'],
            ['Karnataka Tech Association', '2', 'Main Auditorium', '₹97,616'],
            ['Bengaluru Design Guild', '2', 'SJBIT Gallery', '₹64,500'],
          ],
        ),
      CanonicalReportType.cancellationsAndRefunds =>
        const OperationalReportData(
          reportType: CanonicalReportType.cancellationsAndRefunds,
          title: 'Cancellations & Credit Notes',
          subtitle: 'Breakdown by cancellation tier and issued refunds.',
          bars: [
            ReportChartBar(label: '100% tier', value: 2, valueLabel: '2'),
            ReportChartBar(label: '50% tier', value: 1, valueLabel: '1'),
            ReportChartBar(label: '0% tier', value: 0, valueLabel: '0'),
          ],
          tableHeaders: ['Tier', 'Count', 'Refunded', 'Credit notes'],
          tableRows: [
            ['>= 168 hrs (100%)', '2', '₹34,000', '2 issued'],
            ['48–168 hrs (50%)', '1', '₹20,000', '1 issued'],
            ['< 48 hrs (0%)', '0', '₹0', '0 issued'],
          ],
        ),
      CanonicalReportType.deposits => const OperationalReportData(
          reportType: CanonicalReportType.deposits,
          title: 'Security Deposits Ledger',
          subtitle: 'Held, due for release, and released with deductions.',
          bars: [
            ReportChartBar(label: 'Held', value: 65000, valueLabel: '₹65K'),
            ReportChartBar(label: 'Due', value: 15000, valueLabel: '₹15K'),
            ReportChartBar(label: 'Released', value: 90000, valueLabel: '₹90K'),
          ],
          tableHeaders: ['Status', 'Bookings', 'Gross deposit', 'Deductions'],
          tableRows: [
            ['Currently held', '13', '₹65,000', '—'],
            ['Due for release (>=72h)', '3', '₹15,000', 'Pending'],
            ['Released', '18', '₹90,000', '₹2,500'],
          ],
        ),
    };
  }
}
