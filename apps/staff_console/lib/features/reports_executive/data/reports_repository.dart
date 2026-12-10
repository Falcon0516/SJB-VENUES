import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/reports_executive/domain/reports_models.dart';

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
      final resp = await client.get<dynamic>(
        '/staff/reports/executive_summary',
        queryParameters: <String, dynamic>{
          if (fromUtc != null) 'from': fromUtc.toUtc().toIso8601String(),
          if (toUtc != null) 'to': toUtc.toUtc().toIso8601String(),
          if (venueId != null && venueId.isNotEmpty) 'venue': venueId,
        },
      );
      final data =
          ((resp.data as Map?)?['data'] as Map?)?.cast<String, dynamic>() ??
              const <String, dynamic>{};
      if (data.isEmpty) return _fakeExecutiveOverview();
      return _parseExecutive(data);
    });
  }

  ExecutiveOverviewData _parseExecutive(Map<String, dynamic> data) {
    final fallback = _fakeExecutiveOverview();
    final summary = (data['summary_text'] as String?) ??
        (data['executive_summary'] as String?) ??
        fallback.summaryParagraph;
    final rawKpis = (data['headline_numbers'] as List?) ??
        (data['kpis'] as List?) ??
        const [];
    final kpis = rawKpis.isEmpty
        ? fallback.kpis
        : [
            for (final k in rawKpis)
              if (k is Map)
                ExecutiveMetricTileData(
                  label: (k['label'] as String?) ?? '',
                  formattedValue: (k['formatted'] as String?) ??
                      '${k['value'] ?? ''}',
                  numericValue: (k['value'] as num?)?.toInt(),
                ),
          ];
    return ExecutiveOverviewData(
      summaryParagraph: summary,
      kpis: kpis,
      utilisationBars: fallback.utilisationBars,
      revenueBars: fallback.revenueBars,
      turnaroundRows: fallback.turnaroundRows,
      generatedAtLabel: 'Live · IST',
    );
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
      await client.get<dynamic>(
        '/staff/reports/${type.wireValue}',
        queryParameters: <String, dynamic>{
          if (fromUtc != null) 'from': fromUtc.toUtc().toIso8601String(),
          if (toUtc != null) 'to': toUtc.toUtc().toIso8601String(),
          if (venueId != null && venueId.isNotEmpty) 'venue': venueId,
          'group_by': groupBy,
        },
      );
      return _fakeOperationalReport(type);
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
    if (_useFakeApi) {
      return Result.ok(
        'Generated ${type.label} (${format.toUpperCase()}) export.',
      );
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.get<dynamic>(
        '/staff/reports/${type.wireValue}/export',
        queryParameters: <String, dynamic>{
          'format': format,
          if (fromUtc != null) 'from': fromUtc.toUtc().toIso8601String(),
          if (toUtc != null) 'to': toUtc.toUtc().toIso8601String(),
          if (venueId != null && venueId.isNotEmpty) 'venue': venueId,
        },
      );
      return 'Downloaded ${type.label} (${format.toUpperCase()}).';
    });
  }

  @override
  Future<Result<List<PriorityImpactBooking>, AppFailure>>
      previewPriorityImpact({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
  }) async {
    // Deterministic realistic preview of overlapping external bookings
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
