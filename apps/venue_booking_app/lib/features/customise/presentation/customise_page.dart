import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:dynamic_forms/dynamic_forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/customise/controllers/customise_controller.dart';
import 'package:venue_booking_app/features/customise/models/customise_models.dart';
import 'package:venue_booking_app/features/customise/presentation/widgets/customise_results_view.dart';

/// Customise ("Plan your event"): Guided 5-section dynamic form + Describe natural-language
/// planner with 60 ms staggered editable chips and ranked MatchGauge results.
class CustomisePage extends ConsumerStatefulWidget {
  const CustomisePage({
    required this.onOpenVenueBooking,
    super.key,
  });

  final void Function(String venueSlug, BookingPrefillData prefill)
      onOpenVenueBooking;

  @override
  ConsumerState<CustomisePage> createState() => _CustomisePageState();
}

class _CustomisePageState extends ConsumerState<CustomisePage> {
  final TextEditingController _describeCtrl = TextEditingController();

  @override
  void dispose() {
    _describeCtrl.dispose();
    super.dispose();
  }

  Future<void> _editChipDialog(ParsedRequirementChip chip) async {
    final ctrl = TextEditingController(text: chip.value.toString());
    await AppDialog.show<void>(
      context,
      title: 'Edit ${chip.label.toLowerCase()}',
      body: AppTextField(
        controller: ctrl,
        label: chip.label,
        autofocus: true,
      ),
      actions: [
        AppSecondaryButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppPrimaryButton(
          label: 'Update',
          onPressed: () {
            final raw = ctrl.text.trim();
            if (raw.isNotEmpty) {
              final notifier = ref.read(customiseControllerProvider.notifier);
              if (chip.key == 'occupancy') {
                final count = int.tryParse(raw) ?? 100;
                notifier.updateChipValue(chip, count, formatGuests(count));
              } else if (chip.key == 'budget_paise') {
                final rupees = int.tryParse(raw.replaceAll(',', '')) ?? 30000;
                final paise = rupees > 100000 ? rupees : rupees * 100;
                notifier.updateChipValue(
                  chip,
                  paise,
                  'Up to ${formatInrFromPaise(paise)}',
                );
              } else {
                notifier.updateChipValue(chip, raw, raw);
              }
            }
            Navigator.of(context).pop();
          },
        ),
      ],
    );
    ctrl.dispose();
  }

  Future<void> _addRequirementSheet() async {
    const candidates = [
      ('power_backup', 'Power backup', AppIcons.generator),
      ('wheelchair_access', 'Wheelchair access', AppIcons.wheelchairAccess),
      ('air_conditioning', 'Air conditioning', AppIcons.airConditioning),
      ('live_streaming', 'Live streaming', AppIcons.liveStreaming),
      ('green_room', 'Green rooms', AppIcons.greenRoom),
      ('stage', 'Proscenium stage', AppIcons.stage),
    ];

    await AppBottomSheet.show<void>(
      context,
      title: 'Add requirement',
      subtitle: 'Tap any facility to include it in your match criteria.',
      child: Wrap(
        spacing: context.space.xs,
        runSpacing: context.space.xs,
        children: [
          for (final c in candidates)
            AppFilterChip(
              label: c.$2,
              leadingIcon: c.$3,
              selected: false,
              onSelected: (_) {
                ref.read(customiseControllerProvider.notifier).addChip(
                      ParsedRequirementChip(
                        key: 'facility:${c.$1}',
                        label: 'Facility',
                        value: c.$1,
                        displayText: c.$2,
                        icon: c.$3,
                      ),
                    );
                Navigator.of(context).pop();
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(customiseControllerProvider);
    final controller = ref.read(customiseControllerProvider.notifier);
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    if (_describeCtrl.text != state.describeText &&
        state.describeText.isNotEmpty &&
        _describeCtrl.text.isEmpty) {
      _describeCtrl.text = state.describeText;
    }

    return Material(
      color: c.ivory50,
      child: Column(
        children: [
        if (state.isOffline)
          OfflineBanner(
            message:
                'You are offline. Guided form renders from cache; reconnect to view live matches.',
            onRetry: controller.loadGuidedForm,
          ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(s.lg, s.lg, s.lg, s.huge),
            children: [
              const PageHeader(
                title: 'Plan your event',
                description:
                    'Answer a few structured questions or describe your event in plain language.',
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: AppSegmentedControl<CustomiseInputMode>(
                  segments: const {
                    CustomiseInputMode.guided: 'Guided',
                    CustomiseInputMode.describe: 'Describe',
                  },
                  selected: state.mode,
                  onChanged: controller.setMode,
                ),
              ),
              SizedBox(height: s.lg),
              if (state.error != null) ...[
                Container(
                  padding: EdgeInsets.all(s.md),
                  decoration: BoxDecoration(
                    color: c.dangerSoft,
                    borderRadius: r.mdBorder,
                    border: Border.all(color: c.danger),
                  ),
                  child: Row(
                    children: [
                      AppIcon(AppIcons.alert, size: 18, color: c.danger),
                      SizedBox(width: s.sm),
                      Expanded(child: Text(state.error!.message, style: t.body)),
                    ],
                  ),
                ),
                SizedBox(height: s.md),
              ],
              if (state.resultsVisible)
                CustomiseResultsView(
                  results: state.results,
                  isLoading: state.isLoadingResults,
                  answers: state.guidedAnswers,
                  missingPromptDismissed: state.missingPromptDismissed,
                  error: state.error,
                  onEditPreferences: controller.backToEdit,
                  onRetry: controller.findVenuesFromGuided,
                  onAcceptMissingPreference: controller.includeMissingPreference,
                  onDismissMissingPreference: controller.dismissMissingPrompt,
                  onViewAndBook: (rec, prefill) {
                    widget.onOpenVenueBooking(rec.venue.slug, prefill);
                  },
                )
              else if (state.mode == CustomiseInputMode.guided)
                _buildGuidedView(context, state, controller)
              else
                _buildDescribeView(context, state, controller),
            ],
          ),
        ),
        ],
      ),
    );
  }

  Widget _buildGuidedView(
    BuildContext context,
    CustomiseState state,
    CustomiseController controller,
  ) {
    if (state.isLoadingForm && state.schema == null) {
      return const AppSkeletonBox(height: 260);
    }
    final schema = state.schema;
    if (schema == null) {
      return ErrorStateView(
        failure: state.error,
        onRetry: controller.loadGuidedForm,
      );
    }
    return DynamicFormRenderer(
      schema: schema,
      answers: state.guidedAnswers,
      submitLabel: state.isOffline ? 'Offline — connect to match' : 'Find matching venues',
      onChanged: controller.updateGuidedAnswers,
      onSubmit: state.isOffline ? null : controller.findVenuesFromGuided,
    );
  }

  Widget _buildDescribeView(
    BuildContext context,
    CustomiseState state,
    CustomiseController controller,
  ) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedCrossFade(
          duration: context.motionPrefs.effectiveDuration(context.motion.base),
          crossFadeState: state.describeCollapsed
              ? CrossFadeState.showSecond
              : CrossFadeState.showFirst,
          firstChild: OpenSection(
            title: 'Describe your event',
            subtitle: 'Include guest count, AV equipment, or budget preference.',
            showTopRule: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTextArea(
                  controller: _describeCtrl,
                  label: 'Event brief',
                  hintText:
                      'Tell us about your event: who is coming, what you need, your budget',
                  minLines: 4,
                  onChanged: controller.updateDescribeText,
                ),
                SizedBox(height: s.md),
                Align(
                  alignment: Alignment.centerRight,
                  child: AppPrimaryButton(
                    label: 'Extract requirements',
                    trailingIcon: AppIcons.forward,
                    isLoading: state.isParsing,
                    onPressed: controller.parseDescription,
                  ),
                ),
              ],
            ),
          ),
          secondChild: Container(
            padding: EdgeInsets.all(s.md),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: r.mdBorder,
              border: Border.all(color: c.line),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    state.describeText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.body.withColor(c.inkMuted),
                  ),
                ),
                SizedBox(width: s.sm),
                AppTextButton(
                  label: 'Edit',
                  leadingIcon: AppIcons.edit,
                  onPressed: controller.expandDescribeField,
                ),
              ],
            ),
          ),
        ),

        if (!state.describeCollapsed) ...[
          SizedBox(height: s.md),
          Text('Example descriptions', style: t.caption.semibold),
          SizedBox(height: s.xs),
          for (final ex in kCustomiserExamplePrompts)
            Align(
              alignment: Alignment.centerLeft,
              child: AppTextButton(
                label: ex,
                onPressed: () {
                  _describeCtrl.text = ex;
                  controller.applyExamplePrompt(ex);
                },
              ),
            ),
        ],

        if (state.isParsing) ...[
          SizedBox(height: s.lg),
          const AppSkeletonLine(widthFraction: 0.55, height: 18),
          SizedBox(height: s.sm),
          const AppSkeletonLine(widthFraction: 0.78, height: 18),
          SizedBox(height: s.sm),
          const AppSkeletonLine(widthFraction: 0.42, height: 18),
        ] else if (state.parsedChips.isNotEmpty) ...[
          SizedBox(height: s.xl),
          OpenSection(
            title: 'Confirmed requirements',
            subtitle: 'Tap any chip to adjust or remove before matching.',
            showTopRule: false,
            trailing: AppSecondaryButton(
              label: 'Add requirement',
              leadingIcon: AppIcons.plus,
              onPressed: _addRequirementSheet,
            ),
            child: StaggeredList(
              staggerStep: context.motion.staggerBase,
              riseOffset: 12,
              children: [
                Wrap(
                  spacing: s.xs,
                  runSpacing: s.xs,
                  children: [
                    for (final chip in state.parsedChips)
                      AppInputChip(
                        label: chip.displayText,
                        icon: chip.icon,
                        onTap: () => _editChipDialog(chip),
                        onDeleted: () => controller.removeChip(chip),
                      ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(height: s.lg),
          AppPrimaryButton(
            label: 'Confirm and find venues',
            leadingIcon: AppIcons.search,
            expanded: true,
            onPressed: state.isOffline ? null : controller.findVenuesFromChips,
          ),
        ],
      ],
    );
  }
}
