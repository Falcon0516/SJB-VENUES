import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/booking_flow/controllers/booking_draft_controller.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/booking_submitted_page.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/addons_step.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/details_step.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/review_step.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/slot_step.dart';

/// 4-step booking flow (Slot, Add-ons, Details, Review) with persistent `BookingDraft`.
class BookingFlowPage extends ConsumerStatefulWidget {
  const BookingFlowPage({
    required this.venueSlug,
    required this.onBack,
    required this.onOpenPayment,
    required this.onViewBooking,
    required this.onBackToExplore,
    this.prefill,
    this.editBookingDetail,
    super.key,
  });

  final String venueSlug;
  final BookingPrefillData? prefill;
  final BookingDetailDto? editBookingDetail;
  final VoidCallback onBack;
  final ValueChanged<String> onOpenPayment;
  final ValueChanged<String> onViewBooking;
  final VoidCallback onBackToExplore;

  @override
  ConsumerState<BookingFlowPage> createState() => _BookingFlowPageState();
}

class _BookingFlowPageState extends ConsumerState<BookingFlowPage> {
  static const List<BookingStepItem> _steps = [
    BookingStepItem(title: 'Slot'),
    BookingStepItem(title: 'Add-ons'),
    BookingStepItem(title: 'Details'),
    BookingStepItem(title: 'Review'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = ref.read(bookingDraftControllerProvider.notifier);
      if (widget.editBookingDetail != null) {
        controller.loadForEdit(widget.editBookingDetail!);
      } else {
        controller.initializeForSlug(
          widget.venueSlug,
          prefill: widget.prefill,
          forceReset: widget.prefill != null,
        );
      }
    });
  }

  void _handleNext(BookingDraft draft) {
    final controller = ref.read(bookingDraftControllerProvider.notifier);
    if (draft.currentStep == 0 && !draft.isSlotValid) {
      AppToast.show(
        context,
        message: 'Select a valid time window before continuing.',
        tone: AppToastTone.warning,
      );
      return;
    }
    if (draft.currentStep == 2 && !draft.isDetailsValid) {
      AppToast.show(
        context,
        message:
            'Complete event title, purpose (10+ chars), valid attendance/billing, and policy checks.',
        tone: AppToastTone.warning,
      );
      return;
    }
    if (draft.currentStep < 3) {
      controller.setStep(draft.currentStep + 1);
    }
  }

  Widget _buildStepContent(int step) {
    return switch (step) {
      0 => const SlotStepView(key: ValueKey('step-0')),
      1 => const AddonsStepView(key: ValueKey('step-1')),
      2 => const DetailsStepView(key: ValueKey('step-2')),
      _ => ReviewStepView(
          key: const ValueKey('step-3'),
          onBookingSubmitted: (booking, {required isInstant}) async {
            if (!mounted) return;
            if (isInstant) {
              widget.onOpenPayment(booking.summary.id);
            }
          },
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(bookingDraftControllerProvider);
    final controller = ref.read(bookingDraftControllerProvider.notifier);

    // If request-mode booking was just submitted, render confirmation page cleanly.
    final submitted = state.submittedBooking;
    if (submitted != null &&
        submitted.summary.status != BookingStatus.paymentPending) {
      return BookingSubmittedPage(
        booking: submitted,
        onViewBooking: () => widget.onViewBooking(submitted.summary.id),
        onBackToExplore: widget.onBackToExplore,
      );
    }

    final c = context.colors;
    final s = context.space;
    final draft = state.draft;
    final reduce = context.motionPrefs.reduceMotion;

    if (state.isLoading && draft == null) {
      return Scaffold(
        backgroundColor: c.ivory50,
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(s.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AppSkeletonLine(widthFraction: 0.45, height: 28),
                SizedBox(height: s.lg),
                const AppSkeletonBox(height: 64),
                SizedBox(height: s.lg),
                const Expanded(child: AppSkeletonBox()),
              ],
            ),
          ),
        ),
      );
    }

    if (state.loadFailure != null && draft == null) {
      return Scaffold(
        backgroundColor: c.ivory50,
        body: SafeArea(
          child: Center(
            child: state.loadFailure is ForbiddenFailure
                ? ForbiddenStateView(onBack: widget.onBack)
                : ErrorStateView(
                    failure: state.loadFailure,
                    onRetry: () => controller.initializeForSlug(
                      widget.venueSlug,
                      prefill: widget.prefill,
                    ),
                  ),
          ),
        ),
      );
    }

    if (draft == null) {
      return Scaffold(
        backgroundColor: c.ivory50,
        body: SafeArea(
          child: Center(
            child: EmptyStateView(
              title: 'No venue selected',
              message: 'Choose a campus venue from Explore to begin booking.',
              actionLabel: 'Browse venues',
              onAction: widget.onBackToExplore,
            ),
          ),
        ),
      );
    }

    final stepContent = AnimatedSwitcher(
      duration: reduce ? Duration.zero : context.motion.base,
      switchInCurve: context.motion.curveStandard,
      switchOutCurve: context.motion.curveStandard,
      transitionBuilder: (child, anim) {
        if (reduce) return FadeTransition(opacity: anim, child: child);
        return FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.04, 0),
              end: Offset.zero,
            ).animate(anim),
            child: child,
          ),
        );
      },
      child: _buildStepContent(draft.currentStep),
    );

    final isExpanded = context.isExpanded;

    return Scaffold(
      backgroundColor: c.ivory50,
      body: Column(
        children: [
          if (state.offlineMode)
            OfflineBanner(
              onRetry: () => controller.initializeForSlug(widget.venueSlug),
            ),
          Expanded(
            child: SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints:
                      BoxConstraints(maxWidth: s.renterContentMaxWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(s.lg, s.md, s.lg, s.sm),
                        child: Row(
                          children: [
                            AppIconButton(
                              icon: AppIcons.back,
                              tooltip: 'Back',
                              onPressed: () {
                                if (draft.currentStep > 0) {
                                  controller.setStep(draft.currentStep - 1);
                                } else {
                                  widget.onBack();
                                }
                              },
                            ),
                            SizedBox(width: s.xs),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    draft.isEditingExisting
                                        ? 'Edit & resubmit · ${draft.venueName}'
                                        : 'Book ${draft.venueName}',
                                    style: context.text.h2,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    draft.isInstantBooking
                                        ? 'Instant confirmation venue'
                                        : 'Request-to-book · pay after approval',
                                    style: context.text.caption,
                                  ),
                                ],
                              ),
                            ),
                            if (draft.currentStep < 3)
                              Text(
                                'Step ${draft.currentStep + 1} of 4',
                                style: context.text.caption.semibold.tabular,
                              ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: s.lg),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            BookingStepper(
                              steps: _steps,
                              currentIndex: draft.currentStep,
                              onStepTap: (idx) {
                                if (idx <= draft.currentStep) {
                                  controller.setStep(idx);
                                }
                              },
                            ),
                            SizedBox(height: s.xxs),
                            Container(
                              height: 2.5,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: c.line,
                                borderRadius: context.radii.fullBorder,
                              ),
                              alignment: Alignment.centerLeft,
                              child: TweenAnimationBuilder<double>(
                                tween: Tween<double>(
                                  end: (draft.currentStep + 1) / _steps.length,
                                ),
                                duration: reduce
                                    ? Duration.zero
                                    : context.motion.base,
                                curve: context.motion.curveEmphasizedDecel,
                                builder: (context, factor, child) {
                                  return FractionallySizedBox(
                                    widthFactor: factor.clamp(0.0, 1.0),
                                    child: child,
                                  );
                                },
                                child: Container(
                                  decoration: BoxDecoration(
                                    gradient: AppColors.gradKesari,
                                    borderRadius: context.radii.fullBorder,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: s.sm),
                      Divider(color: c.line, height: 1),
                      Expanded(
                        child: isExpanded
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 62,
                                    child: SingleChildScrollView(
                                      padding: EdgeInsets.fromLTRB(
                                        s.lg,
                                        s.lg,
                                        s.lg,
                                        s.huge,
                                      ),
                                      child: stepContent,
                                    ),
                                  ),
                                  Expanded(
                                    flex: 38,
                                    child: SingleChildScrollView(
                                      padding: EdgeInsets.fromLTRB(
                                        0,
                                        s.lg,
                                        s.lg,
                                        s.huge,
                                      ),
                                      child: _LiveSideSummaryCard(
                                        state: state,
                                        draft: draft,
                                        onContinue: draft.currentStep < 3
                                            ? () => _handleNext(draft)
                                            : null,
                                        onBackStep: draft.currentStep > 0
                                            ? () => controller
                                                .setStep(draft.currentStep - 1)
                                            : null,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : SingleChildScrollView(
                                padding: EdgeInsets.fromLTRB(
                                  s.lg,
                                  s.lg,
                                  s.lg,
                                  s.huge,
                                ),
                                child: stepContent,
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (!isExpanded && draft.currentStep < 3)
            StickyActionBar(
              child: Row(
                children: [
                  if (draft.currentStep > 0) ...[
                    AppSecondaryButton(
                      label: 'Back',
                      leadingIcon: AppIcons.back,
                      onPressed: () =>
                          controller.setStep(draft.currentStep - 1),
                    ),
                    SizedBox(width: s.md),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Estimated total', style: context.text.caption),
                        if (state.quote != null)
                          Text(
                            formatInrFromPaise(state.quote!.totalPayablePaise),
                            style: context.text.h3.tabular.withColor(
                              c.isDark ? c.brass500 : c.navy900,
                            ),
                          )
                        else
                          Text('Calculating...', style: context.text.caption),
                      ],
                    ),
                  ),
                  SizedBox(width: s.sm),
                  AppPrimaryButton(
                    label: 'Continue',
                    trailingIcon: AppIcons.forward,
                    onPressed: () => _handleNext(draft),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _LiveSideSummaryCard extends StatelessWidget {
  const _LiveSideSummaryCard({
    required this.state,
    required this.draft,
    this.onContinue,
    this.onBackStep,
  });

  final BookingDraftState state;
  final BookingDraft draft;
  final VoidCallback? onContinue;
  final VoidCallback? onBackStep;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final quote = state.quote;

    return ClipRRect(
      borderRadius: context.radii.mdBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 3,
            decoration: const BoxDecoration(gradient: AppColors.gradKesari),
          ),
          LinenCard(
            borderRadius: BorderRadius.vertical(
              bottom: Radius.circular(context.radii.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('BOOKING SNAPSHOT', style: t.overline),
                SizedBox(height: s.xxs),
                Text(draft.venueName, style: t.h2),
                SizedBox(height: s.xs),
                Text(
                  formatDateTimeRangeIst(draft.startsAtUtc, draft.endsAtUtc),
                  style: t.body.tabular.withColor(c.inkMuted),
                ),
                SizedBox(height: s.xs),
                Text(
                  '${draft.layout.label} layout · ${formatGuests(draft.attendees)}',
                  style: t.caption,
                ),
                SizedBox(height: s.md),
                Divider(color: c.line, height: 1),
                SizedBox(height: s.md),
                if (state.isQuoting && quote == null)
                  const AppSkeletonBox(height: 120)
                else if (quote != null)
                  PriceBreakdown(
                    items: buildPriceBreakdownLines(
                      quote,
                      isIntraState: draft.isIntraState,
                    ),
                    depositPaise: quote.depositPaise,
                    totalPaise: quote.totalPayablePaise,
                    animateTotal: false,
                  ),
                if (onContinue != null || onBackStep != null) ...[
                  SizedBox(height: s.lg),
                  Row(
                    children: [
                      if (onBackStep != null) ...[
                        AppSecondaryButton(
                          label: 'Back',
                          leadingIcon: AppIcons.back,
                          onPressed: onBackStep,
                        ),
                        SizedBox(width: s.sm),
                      ],
                      if (onContinue != null)
                        Expanded(
                          child: AppPrimaryButton(
                            label: 'Continue',
                            trailingIcon: AppIcons.forward,
                            expanded: true,
                            onPressed: onContinue,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
