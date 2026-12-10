import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/customise/data/customiser_service.dart';
import 'package:venue_booking_app/features/customise/models/customise_models.dart';

final customiseControllerProvider =
    NotifierProvider<CustomiseController, CustomiseState>(
  CustomiseController.new,
);

/// Manages Guided & Describe customiser modes, editable parsed chips,
/// offline form caching, and ranked venue recommendations.
class CustomiseController extends Notifier<CustomiseState> {
  CustomiserService get _service => ref.read(customiserServiceProvider);

  @override
  CustomiseState build() {
    Future.microtask(loadGuidedForm);
    return const CustomiseState(isLoadingForm: true);
  }

  Future<void> loadGuidedForm() async {
    state = state.copyWith(isLoadingForm: true, clearError: true);
    final res = await _service.loadGuidedSchema();
    res.fold(
      ok: (pair) => state = state.copyWith(
        schema: pair.$1,
        isOffline: pair.$2,
        isLoadingForm: false,
      ),
      err: (f) => state = state.copyWith(
        isLoadingForm: false,
        isOffline: f is NetworkFailure || f is OfflineFailure,
        error: f,
      ),
    );
  }

  void setMode(CustomiseInputMode mode) {
    state = state.copyWith(
      mode: mode,
      resultsVisible: false,
      clearError: true,
    );
  }

  void updateGuidedAnswers(Map<String, dynamic> answers) {
    state = state.copyWith(guidedAnswers: answers, clearError: true);
  }

  void updateDescribeText(String text) {
    state = state.copyWith(describeText: text, clearError: true);
  }

  void applyExamplePrompt(String prompt) {
    state = state.copyWith(
      describeText: prompt,
      describeCollapsed: false,
      parsedChips: const <ParsedRequirementChip>[],
      resultsVisible: false,
      clearError: true,
    );
  }

  void expandDescribeField() {
    state = state.copyWith(
      describeCollapsed: false,
      resultsVisible: false,
    );
  }

  Future<void> parseDescription() async {
    final text = state.describeText.trim();
    if (text.length < 4) {
      state = state.copyWith(
        error: const ValidationFailure(
          message: 'Tell us a little more about your event (e.g. guests and date).',
        ),
      );
      return;
    }

    state = state.copyWith(
      describeCollapsed: true,
      isParsing: true,
      resultsVisible: false,
      clearError: true,
    );

    final res = await _service.parseDescription(text);
    res.fold(
      ok: (chips) => state = state.copyWith(
        isParsing: false,
        parsedChips: chips,
      ),
      err: (f) => state = state.copyWith(
        isParsing: false,
        describeCollapsed: false,
        error: f,
      ),
    );
  }

  void removeChip(ParsedRequirementChip chip) {
    final next = state.parsedChips
        .where((c) => !(c.key == chip.key && c.value == chip.value))
        .toList();
    state = state.copyWith(parsedChips: next);
  }

  void updateChipValue(
    ParsedRequirementChip target,
    Object newValue,
    String newDisplay,
  ) {
    final next = state.parsedChips
        .map(
          (c) => (c.key == target.key && c.value == target.value)
              ? c.copyWith(value: newValue, displayText: newDisplay)
              : c,
        )
        .toList();
    state = state.copyWith(parsedChips: next);
  }

  void addChip(ParsedRequirementChip chip) {
    final exists = state.parsedChips
        .any((c) => c.key == chip.key && c.value == chip.value);
    if (exists) return;
    state = state.copyWith(parsedChips: [...state.parsedChips, chip]);
  }

  Map<String, dynamic> _answersFromChips() {
    final map = <String, dynamic>{};
    final facilities = <String>[];
    for (final chip in state.parsedChips) {
      if (chip.key.startsWith('facility:')) {
        facilities.add(chip.value.toString());
      } else {
        map[chip.key] = chip.value;
      }
    }
    if (facilities.isNotEmpty) {
      map['facilities'] = facilities;
    }
    return map;
  }

  Future<void> findVenuesFromGuided() async {
    await _runRecommend(state.guidedAnswers);
  }

  Future<void> findVenuesFromChips() async {
    await _runRecommend(_answersFromChips());
  }

  Future<void> includeMissingPreference(String facilityKey) async {
    if (state.mode == CustomiseInputMode.guided) {
      final next = Map<String, dynamic>.from(state.guidedAnswers);
      final list = List<String>.from(
        (next['facilities'] as List?)?.map((e) => e.toString()) ?? const [],
      );
      if (!list.contains(facilityKey)) list.add(facilityKey);
      next['facilities'] = list;
      state = state.copyWith(
        guidedAnswers: next,
        missingPromptDismissed: true,
      );
      await _runRecommend(next);
    } else {
      addChip(
        ParsedRequirementChip(
          key: 'facility:$facilityKey',
          label: 'Facility',
          value: facilityKey,
          displayText: facilityKey.replaceAll('_', ' '),
          icon: AppIcons.generator,
        ),
      );
      state = state.copyWith(missingPromptDismissed: true);
      await _runRecommend(_answersFromChips());
    }
  }

  void dismissMissingPrompt() {
    state = state.copyWith(missingPromptDismissed: true);
  }

  void backToEdit() {
    state = state.copyWith(resultsVisible: false);
  }

  Future<void> _runRecommend(Map<String, dynamic> answers) async {
    if (state.isOffline) {
      state = state.copyWith(
        error: const OfflineFailure(
          message: 'You are offline. Reconnect to load live venue matches.',
        ),
      );
      return;
    }

    state = state.copyWith(
      isLoadingResults: true,
      resultsVisible: true,
      missingPromptDismissed: false,
      clearError: true,
    );

    final res = await _service.recommend(answers);
    res.fold(
      ok: (items) => state = state.copyWith(
        isLoadingResults: false,
        results: items,
      ),
      err: (f) => state = state.copyWith(
        isLoadingResults: false,
        error: f,
      ),
    );
  }
}
