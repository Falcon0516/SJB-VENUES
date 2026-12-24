import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/booking_flow/controllers/booking_draft_controller.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/slot_calendar_picker.dart';

/// Step 1 — Month availability calendar + sliding DayTimelineSlotPicker / Daily range selector
/// with live debounced INR quote and optional instant 15-minute hold banner.
class SlotStepView extends ConsumerStatefulWidget {
  const SlotStepView({super.key});

  @override
  ConsumerState<SlotStepView> createState() => _SlotStepViewState();
}

class _SlotStepViewState extends ConsumerState<SlotStepView> {
  String? _disabledReasonBanner;
  Timer? _holdTicker;
  Duration _holdRemaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    _syncHoldRemaining();
    _holdTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) _syncHoldRemaining();
    });
  }

  void _syncHoldRemaining() {
    final expires = ref.read(bookingDraftControllerProvider).draft?.holdExpiresAtUtc;
    if (expires == null) {
      if (_holdRemaining != Duration.zero) {
        setState(() => _holdRemaining = Duration.zero);
      }
      return;
    }
    final rem = expires.difference(DateTime.now().toUtc());
    setState(() => _holdRemaining = rem.isNegative ? Duration.zero : rem);
  }

  @override
  void dispose() {
    _holdTicker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(bookingDraftControllerProvider);
    final controller = ref.read(bookingDraftControllerProvider.notifier);
    final draft = state.draft;
    if (draft == null) return const SizedBox.shrink();

    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final availabilityMap = <DateTime, DayAvailabilityKind>{};
    for (final entry in state.availabilityByDate.entries) {
      final day = entry.value;
      if (!day.isAvailable || day.isBlackout) {
        availabilityMap[entry.key] = DayAvailabilityKind.unavailable;
      } else if (day.bookedWindows.isNotEmpty) {
        availabilityMap[entry.key] = DayAvailabilityKind.limited;
      } else {
        availabilityMap[entry.key] = DayAvailabilityKind.available;
      }
    }

    final selectedKey = DateTime(
      draft.selectedDateLocal.year,
      draft.selectedDateLocal.month,
      draft.selectedDateLocal.day,
    );
    final dayAvail = state.availabilityByDate[selectedKey];
    final bookedRanges = [
      for (final w in dayAvail?.bookedWindows ?? const <BookedWindowDto>[])
        BookedSlotRange(
          startHour: w.startHour,
          endHour: w.endHour,
          isPendingHold: w.isPendingHold,
          label: w.label,
        ),
    ];

    final holdActive = draft.holdId != null && _holdRemaining > Duration.zero;
    final mins = _holdRemaining.inMinutes.toString().padLeft(2, '0');
    final secs = (_holdRemaining.inSeconds % 60).toString().padLeft(2, '0');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpenSection(
          title: 'Choose date and slot',
          subtitle:
              'Bookings open up to ${state.advanceWindowDays} days ahead. All times are shown in IST.',
          showTopRule: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppSegmentedControl<BookingSlotMode>(
                segments: const {
                  BookingSlotMode.hourly: 'Half-day (up to 6h) + GST',
                  BookingSlotMode.daily: 'Full-day + GST',
                },
                selected: draft.slotMode,
                onChanged: controller.setSlotMode,
              ),
              SizedBox(height: s.md),
              SlotCalendarPicker(
                selectedDate: draft.selectedDateLocal,
                rangeEndDate: draft.slotMode == BookingSlotMode.daily
                    ? draft.rangeEndDateLocal
                    : null,
                availabilityByDay: availabilityMap,
                disabledReasonResolver: controller.disabledDateReason,
                onDisabledDateTap: (_, reason) {
                  setState(() => _disabledReasonBanner = reason);
                  AppToast.show(context, message: reason);
                },
                onDateSelected: (day) {
                  setState(() => _disabledReasonBanner = null);
                  controller.selectDate(day);
                },
              ),
              SizedBox(height: s.sm),
              Wrap(
                spacing: s.md,
                runSpacing: s.xs,
                children: [
                  _CalendarDotLegend(color: c.success, label: 'Open'),
                  _CalendarDotLegend(color: c.warning, label: 'Partially booked'),
                  _CalendarDotLegend(
                    color: c.inkMuted.withValues(alpha: AppColors.disabledOpacity),
                    label: 'Outside window / closed',
                  ),
                ],
              ),
              if (_disabledReasonBanner != null) ...[
                SizedBox(height: s.sm),
                Container(
                  padding: EdgeInsets.all(s.sm),
                  decoration: BoxDecoration(
                    color: c.brass100,
                    borderRadius: r.smBorder,
                    border: Border.all(color: c.brass500),
                  ),
                  child: Row(
                    children: [
                      AppIcon(AppIcons.info, size: 16, color: c.brass500),
                      SizedBox(width: s.xs),
                      Expanded(
                        child: Text(_disabledReasonBanner!, style: t.caption),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),

        SizedBox(height: s.xl),

        AnimatedSwitcher(
          duration: context.motionPrefs.effectiveDuration(context.motion.base),
          child: draft.slotMode == BookingSlotMode.hourly
              ? OpenSection(
                  key: ValueKey('hourly-${draft.selectedDateIso}'),
                  title: 'Time window',
                  subtitle:
                      'Drag the brass handles to snap in 30-minute increments (${formatDateIst(draft.startsAtUtc, includeYear: true)}).',
                  child: LinenCard(
                    child: DayTimelineSlotPicker(
                      startHour: draft.startHour,
                      endHour: draft.endHour,
                      minHour: draft.operatingStartHour,
                      maxHour: draft.operatingEndHour,
                      bookedRanges: bookedRanges,
                      onRangeChanged: controller.setTimeRange,
                    ),
                  ),
                )
              : OpenSection(
                  key: ValueKey('daily-${draft.selectedDateIso}-${draft.rangeEndDateIso}'),
                  title: 'Selected date range',
                  subtitle:
                      'Tap start and end dates on the calendar above (maximum ${(state.maxDurationHours / 24).ceil()} days).',
                  child: LinenCard(
                    child: Row(
                      children: [
                        AppIcon(AppIcons.calendarCheck, size: 22, color: c.brass500),
                        SizedBox(width: s.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${formatPlural(draft.selectedDaysCount, 'day')} selected',
                                style: t.h3.tabular,
                              ),
                              SizedBox(height: s.xxs),
                              Text(
                                formatDateTimeRangeIst(
                                  draft.startsAtUtc,
                                  draft.endsAtUtc,
                                ),
                                style: t.caption.tabular,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),

        SizedBox(height: s.lg),

        // Live debounced price preview
        Container(
          padding: EdgeInsets.all(s.md),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: r.mdBorder,
            border: Border.all(color: c.line),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ESTIMATED TOTAL (BASE + GST & DEPOSIT)',
                      style: t.overline,
                    ),
                    SizedBox(height: s.xxs),
                    if (state.isQuoting && state.quote == null)
                      const AppSkeletonLine(widthFraction: 0.4, height: 24)
                    else if (state.quote != null)
                      CountUp(
                        value: state.quote!.totalPayablePaise,
                        formatter: formatInrFromPaise,
                        style: t.h2.withColor(c.isDark ? c.brass500 : c.navy900),
                      ),
                    if (state.quote != null)
                      Text(
                        'Includes ${formatInrFromPaise(state.quote!.depositPaise)} refundable deposit',
                        style: t.caption,
                      ),
                  ],
                ),
              ),
              if (draft.isInstantBooking) ...[
                SizedBox(width: s.md),
                if (holdActive)
                  StatusPill(
                    label: 'Held $mins:$secs',
                    tone: StatusTone.brass,
                    icon: AppIcons.hourglass,
                  )
                else
                  AppSecondaryButton(
                    label: 'Hold slot',
                    leadingIcon: AppIcons.lock,
                    isLoading: state.isHolding,
                    onPressed: controller.createInstantHold,
                  ),
              ],
            ],
          ),
        ),

        if (draft.isInstantBooking && holdActive) ...[
          SizedBox(height: s.sm),
          Container(
            padding: EdgeInsets.all(s.sm),
            decoration: BoxDecoration(
              color: c.brass100,
              borderRadius: r.smBorder,
            ),
            child: Row(
              children: [
                AppIcon(AppIcons.clock, size: 16, color: c.brass500),
                SizedBox(width: s.xs),
                Expanded(
                  child: Text(
                    'Held for you for ${state.holdMinutes} minutes ($mins:$secs remaining).',
                    style: t.caption.semibold.tabular,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _CalendarDotLegend extends StatelessWidget {
  const _CalendarDotLegend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        SizedBox(width: context.space.xs),
        Text(label, style: context.text.caption),
      ],
    );
  }
}
