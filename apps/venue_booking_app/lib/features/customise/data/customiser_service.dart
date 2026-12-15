import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final customiserServiceProvider = Provider<CustomiserService>((ref) {
  return CustomiserService(ref);
});

/// Handles natural-language AI Concierge queries via `POST /api/v1/customiser/ask`.
class CustomiserService {
  CustomiserService(this._ref);

  final Ref _ref;

  Future<Result<CustomiserAskResponseDto, AppFailure>> askConcierge(
    String query, {
    List<Map<String, String>> history = const <Map<String, String>>[],
    String? confirmedIntent,
  }) {
    return _ref.read(customiserRepositoryProvider).askConcierge(
          query,
          history: history,
          confirmedIntent: confirmedIntent,
        );
  }
}
