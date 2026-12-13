import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/customise/data/customiser_service.dart';
import 'package:venue_booking_app/features/customise/models/customise_models.dart';

final customiseControllerProvider =
    NotifierProvider<CustomiseController, CustomiseState>(
  CustomiseController.new,
);

/// Manages the single-screen AI Concierge natural-language prompt, loading state,
/// formatted response, and direct venue redirection matches.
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
    state = state.copyWith(query: prompt, clearError: true);
    await ask();
  }

  Future<void> ask() async {
    final trimmed = state.query.trim();
    if (trimmed.length < 3) {
      state = state.copyWith(
        error: const ValidationFailure(
          message:
              'Please enter a short question or event description (at least 3 characters).',
        ),
      );
      return;
    }

    state = state.copyWith(
      isAsking: true,
      isOffline: false,
      clearError: true,
    );

    final res = await _service.askConcierge(trimmed);
    res.fold(
      ok: (response) => state = state.copyWith(
        isAsking: false,
        isOffline: false,
        response: response,
      ),
      err: (failure) => state = state.copyWith(
        isAsking: false,
        isOffline: failure is NetworkFailure || failure is OfflineFailure,
        error: failure,
      ),
    );
  }
}
