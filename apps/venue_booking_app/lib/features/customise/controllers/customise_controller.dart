import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/customise/data/customiser_service.dart';
import 'package:venue_booking_app/features/customise/models/customise_models.dart';

final customiseControllerProvider =
    NotifierProvider<CustomiseController, CustomiseState>(
  CustomiseController.new,
);

/// Manages the single-screen AI Concierge natural-language prompt, multi-turn
/// clarification history, structured answer blocks, and venue redirections.
class CustomiseController extends Notifier<CustomiseState> {
  CustomiserService get _service => ref.read(customiserServiceProvider);

  @override
  CustomiseState build() => const CustomiseState();

  void updateQuery(String text) {
    state = state.copyWith(query: text, clearError: true);
  }

  void clear() {
    state = const CustomiseState();
  }

  Future<void> askPrompt(String prompt) async {
    state = state.copyWith(
      query: prompt,
      history: const <Map<String, String>>[],
      clearConfirmedIntent: true,
      clearResponse: true,
      clearError: true,
    );
    await ask();
  }

  /// Sends a multi-turn follow-up reply (e.g. confirming occupancy/activity)
  /// preserving active conversation history.
  Future<void> submitFollowUp(String reply) async {
    final trimmed = reply.trim();
    if (trimmed.length < 3) {
      state = state.copyWith(
        error: const ValidationFailure(
          message:
              'Please enter at least 3 characters to clarify your event.',
        ),
      );
      return;
    }
    final baseQuery = state.query.trim();
    final updatedContext =
        baseQuery.isEmpty ? trimmed : '$baseQuery · $trimmed';
    state = state.copyWith(query: updatedContext, clearError: true);
    await ask(overrideQuery: trimmed);
  }

  /// Applies a selected clarification chip/option, appends its context, and
  /// re-runs `askConcierge` with multi-turn `history` and `confirmedIntent`.
  Future<void> answerClarification(ClarifyingOptionDto option) async {
    final appendText = option.queryAppend.trim().isNotEmpty
        ? option.queryAppend.trim()
        : option.label.trim();
    final intent = option.intent.trim().isEmpty ? null : option.intent.trim();
    final baseQuery = state.query.trim();
    final updatedContext =
        baseQuery.isEmpty ? appendText : '$baseQuery · $appendText';
    state = state.copyWith(
      query: updatedContext,
      confirmedIntent: intent,
      clearError: true,
    );
    await ask(
      overrideQuery: appendText,
      confirmedIntent: intent,
    );
  }

  Future<void> ask({
    String? overrideQuery,
    String? confirmedIntent,
  }) async {
    final trimmed = (overrideQuery ?? state.query).trim();
    if (trimmed.length < 3) {
      state = state.copyWith(
        error: const ValidationFailure(
          message:
              'Please enter a short question or event description (at least 3 characters).',
        ),
      );
      return;
    }

    final cleanIntent =
        (confirmedIntent ?? '').trim().isNotEmpty ? confirmedIntent!.trim() : null;
    final isFollowUp = overrideQuery != null ||
        cleanIntent != null ||
        (state.response?.needsClarification ?? false);
    final activeHistory = isFollowUp
        ? List<Map<String, String>>.from(state.history)
        : const <Map<String, String>>[];
    final effectiveIntent =
        isFollowUp ? (cleanIntent ?? state.confirmedIntent) : null;

    state = state.copyWith(
      isAsking: true,
      isOffline: false,
      history: activeHistory,
      confirmedIntent: effectiveIntent,
      clearConfirmedIntent: effectiveIntent == null,
      clearError: true,
    );

    final res = await _service.askConcierge(
      trimmed,
      history: activeHistory,
      confirmedIntent: effectiveIntent,
    );
    res.fold(
      ok: (response) {
        final nextHistory = <Map<String, String>>[
          ...activeHistory,
          <String, String>{'role': 'user', 'content': trimmed},
          <String, String>{'role': 'assistant', 'content': response.answer},
        ];
        state = state.copyWith(
          isAsking: false,
          isOffline: false,
          response: response,
          history: nextHistory,
        );
      },
      err: (failure) => state = state.copyWith(
        isAsking: false,
        isOffline: failure is NetworkFailure || failure is OfflineFailure,
        error: failure,
      ),
    );
  }
}
