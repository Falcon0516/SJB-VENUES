import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/customise/controllers/customise_controller.dart';
import 'package:venue_booking_app/features/customise/models/customise_models.dart';
import 'package:venue_booking_app/features/customise/presentation/widgets/customise_ask_results_view.dart';

/// Pure Natural-Language AI Concierge screen: plain prompt area, clickable
/// example prompts covering occupancy/budget/rules/indoor sports, formatted
/// answer card, and direct venue-detail & booking redirection CTAs.
class CustomisePage extends ConsumerStatefulWidget {
  const CustomisePage({
    required this.onOpenVenueBooking,
    this.onOpenVenueDetail,
    super.key,
  });

  final void Function(String venueSlug, BookingPrefillData prefill)
      onOpenVenueBooking;
  final ValueChanged<String>? onOpenVenueDetail;

  @override
  ConsumerState<CustomisePage> createState() => _CustomisePageState();
}

class _CustomisePageState extends ConsumerState<CustomisePage> {
  final TextEditingController _promptCtrl = TextEditingController();

  @override
  void dispose() {
    _promptCtrl.dispose();
    super.dispose();
  }

  void _openVenueDetail(String slug) {
    final cb = widget.onOpenVenueDetail;
    if (cb != null) {
      cb(slug);
      return;
    }
    GoRouter.maybeOf(context)?.push('/venues/$slug');
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(customiseControllerProvider);
    final controller = ref.read(customiseControllerProvider.notifier);
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    if (_promptCtrl.text != state.query &&
        state.query.isNotEmpty &&
        _promptCtrl.text.isEmpty) {
      _promptCtrl.text = state.query;
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: c.isDark ? AppColors.gradDawnDark : AppColors.gradDawn,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            if (state.isOffline)
              OfflineBanner(
                message:
                    'Unable to reach AI Concierge. Check your connection and try again.',
                onRetry: controller.ask,
              ),
            Expanded(
              child: SafeArea(
                bottom: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints:
                        BoxConstraints(maxWidth: s.renterContentMaxWidth),
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(s.lg, s.lg, s.lg, s.huge),
                      children: [
                        const PageHeader(
                          title: 'Ask AI or describe your event',
                          description:
                              'Describe your event, ask about occupancy limits, rules, or budget, and jump straight to matching campus venues.',
                        ),
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: DrawRule(showOrnaments: true),
                        ),
                        SizedBox(height: s.md),
                        ClipRRect(
                          borderRadius: r.mdBorder,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                height: 3,
                                decoration: const BoxDecoration(
                                  gradient: AppColors.gradKesari,
                                ),
                              ),
                              LinenCard(
                                borderRadius: BorderRadius.vertical(
                                  bottom: Radius.circular(r.md),
                                ),
                                padding: EdgeInsets.all(s.lg),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    AppTextArea(
                                      controller: _promptCtrl,
                                      label: 'Ask anything',
                                      hintText:
                                          'e.g. Venue suitable for indoor badminton tournament for 60 participants, or rules for Indoor Stadium',
                                      onChanged: controller.updateQuery,
                                    ),
                                    SizedBox(height: s.md),
                                    Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: s.sm,
                                      runSpacing: s.xs,
                                      children: [
                                        AppTextButton(
                                          label: 'Clear',
                                          leadingIcon: AppIcons.close,
                                          onPressed: (state.isAsking ||
                                                  (_promptCtrl.text.isEmpty &&
                                                      state.response == null &&
                                                      state.error == null))
                                              ? null
                                              : () {
                                                  _promptCtrl.clear();
                                                  controller.clear();
                                                },
                                        ),
                                        AppPrimaryButton(
                                          label: 'Ask & Find Venues',
                                          trailingIcon: AppIcons.forward,
                                          isLoading: state.isAsking,
                                          onPressed: controller.ask,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: s.lg),
                        Text(
                          'Example prompts',
                          style: t.caption.semibold.withColor(c.inkMuted),
                        ),
                        SizedBox(height: s.xs),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final prompt in kCustomiserExamplePrompts) ...[
                              Material(
                                color: c.surface,
                                borderRadius: r.mdBorder,
                                child: InkWell(
                                  borderRadius: r.mdBorder,
                                  onTap: state.isAsking
                                      ? null
                                      : () {
                                          _promptCtrl.text = prompt;
                                          _promptCtrl.selection =
                                              TextSelection.collapsed(
                                            offset: prompt.length,
                                          );
                                          controller.askPrompt(prompt);
                                        },
                                  child: Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: s.md,
                                      vertical: s.sm,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: r.mdBorder,
                                      border: Border.all(color: c.line),
                                    ),
                                    child: Row(
                                      children: [
                                        AppIcon(
                                          AppIcons.chat,
                                          size: 16,
                                          color: c.brassInk,
                                        ),
                                        SizedBox(width: s.sm),
                                        Expanded(
                                          child: Text(
                                            prompt,
                                            style: t.body.withColor(c.ink),
                                          ),
                                        ),
                                        SizedBox(width: s.xs),
                                        AppIcon(
                                          AppIcons.chevronRight,
                                          size: 16,
                                          color: c.inkMuted,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(height: s.xs),
                            ],
                          ],
                        ),
                        if (state.error != null) ...[
                          SizedBox(height: s.md),
                          Container(
                            padding: EdgeInsets.all(s.md),
                            decoration: BoxDecoration(
                              color: c.dangerSoft,
                              borderRadius: r.mdBorder,
                              border: Border.all(color: c.danger),
                            ),
                            child: Row(
                              children: [
                                AppIcon(
                                  AppIcons.alert,
                                  size: 18,
                                  color: c.danger,
                                ),
                                SizedBox(width: s.sm),
                                Expanded(
                                  child: Text(
                                    state.error!.message,
                                    style: t.body,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (state.isAsking) ...[
                          SizedBox(height: s.lg),
                          const VenueCardSkeleton(),
                          SizedBox(height: s.md),
                          const ApprovalCardSkeleton(),
                        ] else if (state.response != null) ...[
                          SizedBox(height: s.xl),
                          CustomiseAskResultsView(
                            response: state.response!,
                            isAsking: state.isAsking,
                            activeQueryContext:
                                (state.confirmedIntent != null ||
                                        state.history.length > 2)
                                    ? state.query
                                    : null,
                            onClarificationSelected:
                                controller.answerClarification,
                            onFollowUpSubmitted: controller.submitFollowUp,
                            onOpenVenueDetail: _openVenueDetail,
                            onBookVenue: widget.onOpenVenueBooking,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
