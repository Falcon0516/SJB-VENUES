import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/slot_calendar_picker.dart';
import 'package:venue_booking_app/features/bookings/data/renter_bookings_service.dart';
import 'package:venue_booking_app/features/bookings/models/booking_extras.dart';

/// Reschedule sheet reusing [SlotCalendarPicker] and [DayTimelineSlotPicker]
/// with live availability check and price-difference settlement preview before confirming.
class RescheduleBookingSheet extends ConsumerStatefulWidget {
  const RescheduleBookingSheet({
    required this.booking,
    required this.onRescheduled,
    super.key,
  });

  final BookingDetailDto booking;
  final ValueChanged<BookingDetailDto> onRescheduled;

  static Future<void> show(
    BuildContext context, {
    required BookingDetailDto booking,
    required ValueChanged<BookingDetailDto> onRescheduled,
  }) {
    return AppBottomSheet.show<void>(
      context,
      title: 'Reschedule booking',
      subtitle:
          '${booking.summary.referenceCode} · ${booking.summary.venueName}',
      child: RescheduleBookingSheet(
        booking: booking,
        onRescheduled: onRescheduled,
      ),
    );
  }

  @override
  ConsumerState<RescheduleBookingSheet> createState() =>
      _RescheduleBookingSheetState();
}

class _RescheduleBookingSheetState
    extends ConsumerState<RescheduleBookingSheet> {
  final TextEditingController _reasonCtrl = TextEditingController();
  late DateTime _selectedDate;
  late double _startHour;
  late double _endHour;
  Map<DateTime, DayAvailabilityDto> _availability = const {};
  RescheduleQuotePreview? _preview;
  AppFailure? _error;
  bool _loadingAvail = true;
  bool _quoting = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final istStart = toIstWallClock(widget.booking.summary.startsAtUtc);
    final istEnd = toIstWallClock(widget.booking.summary.endsAtUtc);
    final shifted = istStart.add(const Duration(days: 1));
    final safeDate = shifted.weekday == DateTime.sunday
        ? shifted.add(const Duration(days: 1))
        : shifted;
    _selectedDate = DateTime(safeDate.year, safeDate.month, safeDate.day);
    _startHour = (istStart.hour + istStart.minute / 60.0).clamp(8.0, 18.0);
    _endHour = (istEnd.hour + istEnd.minute / 60.0).clamp(_startHour + 1.0, 20.0);
    _loadAvailability();
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  DateTime get _startsAtUtc {
    final mins = (_startHour * 60).round();
    return DateTime.utc(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      mins ~/ 60,
      mins % 60,
    ).subtract(istUtcOffset);
  }

  DateTime get _endsAtUtc {
    final mins = (_endHour * 60).round();
    return DateTime.utc(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      mins ~/ 60,
      mins % 60,
    ).subtract(istUtcOffset);
  }

  Future<void> _loadAvailability() async {
    setState(() => _loadingAvail = true);
    final res = await ref
        .read(renterBookingsServiceProvider)
        .loadAvailabilityForVenue(widget.booking.summary.venueId);
    if (!mounted) return;
    res.fold(
      ok: (days) {
        final map = <DateTime, DayAvailabilityDto>{};
        for (final d in days) {
          map[DateTime(d.date.year, d.date.month, d.date.day)] = d;
        }
        setState(() {
          _availability = map;
          _loadingAvail = false;
        });
        _refreshQuote();
      },
      err: (f) => setState(() {
        _error = f;
        _loadingAvail = false;
      }),
    );
  }

  Future<void> _refreshQuote() async {
    setState(() {
      _quoting = true;
      _error = null;
    });
    final res = await ref.read(renterBookingsServiceProvider).previewReschedule(
          booking: widget.booking,
          newStartsAtUtc: _startsAtUtc,
          newEndsAtUtc: _endsAtUtc,
        );
    if (!mounted) return;
    res.fold(
      ok: (p) => setState(() {
        _preview = p;
        _quoting = false;
      }),
      err: (f) => setState(() {
        _error = f;
        _quoting = false;
      }),
    );
  }

  String? _disabledReason(DateTime day) {
    final nowIst = toIstWallClock(DateTime.now().toUtc());
    final minAllowed = DateTime(nowIst.year, nowIst.month, nowIst.day)
        .add(const Duration(days: 2));
    final maxAllowed = DateTime(nowIst.year, nowIst.month, nowIst.day)
        .add(const Duration(days: 30));
    final target = DateTime(day.year, day.month, day.day);
    if (target.isBefore(minAllowed)) {
      return 'Rescheduling requires at least 48 hours notice.';
    }
    if (target.isAfter(maxAllowed)) {
      return 'Beyond the 30-day booking window.';
    }
    final avail = _availability[target];
    if (avail != null && (avail.isBlackout || !avail.isAvailable)) {
      return 'Venue closed or unavailable on this date.';
    }
    return null;
  }

  Future<void> _confirmReschedule() async {
    final preview = _preview;
    if (preview == null) return;

    final diff = preview.netDifferencePaise;
    final diffDesc = diff == 0
        ? 'No price difference applies.'
        : diff > 0
            ? 'An additional balance of ${formatInrFromPaise(diff)} will be due.'
            : 'A partial refund of ${formatInrFromPaise(diff.abs())} will be issued.';

    final ok = await ConfirmationSheet.show(
      context,
      title: 'Confirm new slot',
      consequenceText:
          'Your booking moves to ${formatDateTimeRangeIst(preview.startsAtUtc, preview.endsAtUtc)}. $diffDesc',
      confirmLabel: 'Confirm reschedule',
    );
    if (!ok || !mounted) return;

    setState(() => _submitting = true);
    final res = await ref.read(renterBookingsServiceProvider).confirmReschedule(
          booking: widget.booking,
          newStartsAtUtc: preview.startsAtUtc,
          newEndsAtUtc: preview.endsAtUtc,
          newTotalPaise: preview.newTotalPaise,
          reason: _reasonCtrl.text.trim(),
        );
    if (!mounted) return;
    res.fold(
      ok: (updated) {
        Navigator.of(context).pop();
        widget.onRescheduled(updated);
        AppToast.show(
          context,
          message: 'Booking ${updated.summary.referenceCode} rescheduled.',
          tone: AppToastTone.success,
        );
      },
      err: (f) => setState(() {
        _error = f;
        _submitting = false;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    if (_loadingAvail) {
      return const AppSkeletonBox(height: 220);
    }

    final availMap = <DateTime, DayAvailabilityKind>{};
    for (final e in _availability.entries) {
      availMap[e.key] = (!e.value.isAvailable || e.value.isBlackout)
          ? DayAvailabilityKind.unavailable
          : (e.value.bookedWindows.isNotEmpty
              ? DayAvailabilityKind.limited
              : DayAvailabilityKind.available);
    }
    final dayAvail = _availability[_selectedDate];
    final booked = [
      for (final w in dayAvail?.bookedWindows ?? const <BookedWindowDto>[])
        BookedSlotRange(
          startHour: w.startHour,
          endHour: w.endHour,
          isPendingHold: w.isPendingHold,
          label: w.label,
        ),
    ];

    final preview = _preview;
    final diff = preview?.netDifferencePaise ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SlotCalendarPicker(
          selectedDate: _selectedDate,
          availabilityByDay: availMap,
          disabledReasonResolver: _disabledReason,
          onDisabledDateTap: (_, reason) =>
              AppToast.show(context, message: reason),
          onDateSelected: (day) {
            setState(() => _selectedDate = DateTime(day.year, day.month, day.day));
            _refreshQuote();
          },
        ),
        SizedBox(height: s.md),
        DayTimelineSlotPicker(
          startHour: _startHour,
          endHour: _endHour,
          bookedRanges: booked,
          onRangeChanged: (sH, eH) {
            setState(() {
              _startHour = sH;
              _endHour = eH;
            });
            _refreshQuote();
          },
        ),
        SizedBox(height: s.md),
        if (_quoting)
          const AppSkeletonBox(height: 64)
        else if (preview != null)
          Container(
            padding: EdgeInsets.all(s.md),
            decoration: BoxDecoration(
              color: c.ivory100,
              borderRadius: r.mdBorder,
              border: Border.all(color: c.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('PRICE DIFFERENCE', style: t.overline),
                SizedBox(height: s.xxs),
                PriceRow(
                  label: 'Previous total',
                  amountPaise: preview.oldTotalPaise,
                ),
                PriceRow(
                  label: 'New slot total',
                  amountPaise: preview.newTotalPaise,
                ),
                Divider(color: c.line, height: 1),
                SizedBox(height: s.xs),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        diff == 0
                            ? 'No difference'
                            : (diff > 0
                                ? 'Additional payment due'
                                : 'Refund to be issued'),
                        style: t.body.semibold,
                      ),
                    ),
                    Text(
                      diff == 0
                          ? formatInrFromPaise(0)
                          : '${diff > 0 ? '+' : '-'}${formatInrFromPaise(diff.abs())}',
                      style: t.h3.tabular.withColor(
                        diff > 0 ? c.warning : c.success,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        if (_error != null) ...[
          SizedBox(height: s.sm),
          Text(_error!.message, style: t.caption.withColor(c.danger)),
        ],
        SizedBox(height: s.md),
        AppTextField(
          controller: _reasonCtrl,
          label: 'Reason (optional)',
          hintText: 'Schedule adjustment for guests',
        ),
        SizedBox(height: s.lg),
        AppPrimaryButton(
          label: 'Confirm reschedule',
          leadingIcon: AppIcons.calendarCheck,
          expanded: true,
          isLoading: _submitting,
          onPressed: (_submitting || preview == null) ? null : _confirmReschedule,
        ),
      ],
    );
  }
}
