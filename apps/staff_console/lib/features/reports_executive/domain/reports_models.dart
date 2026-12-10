import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

enum CanonicalReportType {
  executiveSummary('executive_summary', 'Executive overview'),
  utilisation('utilisation', 'Venue utilisation'),
  revenue('revenue', 'Revenue & GST'),
  peakHours('peak_hours', 'Peak hours'),
  approvalTurnaround('approval_turnaround', 'Approval turnaround'),
  internalVsExternal('internal_vs_external', 'Internal vs external'),
  topRenters('top_renters', 'Top external renters'),
  cancellationsAndRefunds('cancellations_and_refunds', 'Cancellations & refunds'),
  deposits('deposits', 'Security deposits');

  const CanonicalReportType(this.wireValue, this.label);
  final String wireValue;
  final String label;
}

@immutable
class ReportChartBar {
  const ReportChartBar({
    required this.label,
    required this.value,
    required this.valueLabel,
    this.secondaryValue,
    this.secondaryLabel,
  });

  final String label;
  final double value;
  final String valueLabel;
  final double? secondaryValue;
  final String? secondaryLabel;
}

@immutable
class ExecutiveMetricTileData {
  const ExecutiveMetricTileData({
    required this.label,
    required this.formattedValue,
    this.numericValue,
    this.isCurrency = false,
    this.deltaLabel,
    this.deltaPositive = true,
    this.sparkline = const [],
  });

  final String label;
  final String formattedValue;
  final int? numericValue;
  final bool isCurrency;
  final String? deltaLabel;
  final bool deltaPositive;
  final List<double> sparkline;
}

@immutable
class ExecutiveOverviewData {
  const ExecutiveOverviewData({
    required this.summaryParagraph,
    required this.kpis,
    required this.utilisationBars,
    required this.revenueBars,
    required this.turnaroundRows,
    required this.generatedAtLabel,
  });

  final String summaryParagraph;
  final List<ExecutiveMetricTileData> kpis;
  final List<ReportChartBar> utilisationBars;
  final List<ReportChartBar> revenueBars;
  final List<({String role, String medianHours, String p90Hours})>
      turnaroundRows;
  final String generatedAtLabel;
}

@immutable
class OperationalReportData {
  const OperationalReportData({
    required this.reportType,
    required this.title,
    required this.subtitle,
    required this.bars,
    required this.tableHeaders,
    required this.tableRows,
  });

  final CanonicalReportType reportType;
  final String title;
  final String subtitle;
  final List<ReportChartBar> bars;
  final List<String> tableHeaders;
  final List<List<String>> tableRows;
}

@immutable
class PriorityImpactBooking {
  const PriorityImpactBooking({
    required this.bookingId,
    required this.referenceCode,
    required this.renterName,
    required this.dateTimeLabel,
    required this.status,
    required this.refundPercent,
  });

  final String bookingId;
  final String referenceCode;
  final String renterName;
  final String dateTimeLabel;
  final BookingStatus status;
  final int refundPercent;
}

@immutable
class PriorityReservationReceipt {
  const PriorityReservationReceipt({
    required this.blockId,
    required this.venueName,
    required this.title,
    required this.affectedBookings,
    required this.undoDeadlineSeconds,
  });

  final String blockId;
  final String venueName;
  final String title;
  final List<PriorityImpactBooking> affectedBookings;
  final int undoDeadlineSeconds;
}
