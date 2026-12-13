import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

@immutable
class VenueReviewItem {
  const VenueReviewItem({
    required this.id,
    required this.authorName,
    required this.rating,
    required this.comment,
    required this.createdAtUtc,
    this.eventType,
  });

  final String id;
  final String authorName;
  final int rating;
  final String comment;
  final DateTime createdAtUtc;
  final String? eventType;
}

@immutable
class VenueReviewsResult {
  const VenueReviewsResult({
    required this.items,
    required this.hasMore,
    this.nextCursor,
  });

  final List<VenueReviewItem> items;
  final bool hasMore;
  final String? nextCursor;
}

@immutable
class VenueDetailExtras {
  const VenueDetailExtras({
    this.seatingLayouts = const <String, int>{},
    this.videoUrl,
    this.tour360Url,
    this.floorplanUrl,
    this.floorplanCaption,
    this.cancellationOverrideTiers = const <Map<String, dynamic>>[],
  });

  final Map<String, int> seatingLayouts;
  final String? videoUrl;
  final String? tour360Url;
  final String? floorplanUrl;
  final String? floorplanCaption;
  final List<Map<String, dynamic>> cancellationOverrideTiers;
}

@immutable
class VenueDetailBundle {
  const VenueDetailBundle({
    required this.detail,
    required this.extras,
    this.fromOfflineCache = false,
  });

  final VenueDetailDto detail;
  final VenueDetailExtras extras;
  final bool fromOfflineCache;
}

@immutable
class VenueSelectionState {
  const VenueSelectionState({
    required this.selectedDate,
    required this.startHour,
    required this.endHour,
    this.addonQuantities = const <String, int>{},
    this.renterCategory = RenterCategory.externalOrganisation,
  });

  final DateTime selectedDate;
  final double startHour;
  final double endHour;
  final Map<String, int> addonQuantities;
  final RenterCategory renterCategory;

  DateTime get startsAtUtc {
    final startMins = (startHour * 60).round();
    final istWall = DateTime.utc(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      startMins ~/ 60,
      startMins % 60,
    );
    return istWall.subtract(istUtcOffset);
  }

  DateTime get endsAtUtc {
    final endMins = (endHour * 60).round();
    final istWall = DateTime.utc(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      endMins ~/ 60,
      endMins % 60,
    );
    return istWall.subtract(istUtcOffset);
  }

  int get totalAddonItems =>
      addonQuantities.values.fold<int>(0, (sum, q) => sum + q);

  VenueSelectionState copyWith({
    DateTime? selectedDate,
    double? startHour,
    double? endHour,
    Map<String, int>? addonQuantities,
    RenterCategory? renterCategory,
  }) {
    return VenueSelectionState(
      selectedDate: selectedDate ?? this.selectedDate,
      startHour: startHour ?? this.startHour,
      endHour: endHour ?? this.endHour,
      addonQuantities: addonQuantities ?? this.addonQuantities,
      renterCategory: renterCategory ?? this.renterCategory,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is VenueSelectionState &&
          other.selectedDate == selectedDate &&
          other.startHour == startHour &&
          other.endHour == endHour &&
          mapEquals(other.addonQuantities, addonQuantities) &&
          other.renterCategory == renterCategory);

  @override
  int get hashCode => Object.hash(
        selectedDate,
        startHour,
        endHour,
        Object.hashAll(
          addonQuantities.entries.map((e) => Object.hash(e.key, e.value)),
        ),
        renterCategory,
      );
}

/// Strips HTML tags safely so server-authored rich text never renders raw markup.
String sanitizePlainRichText(String raw) {
  return raw
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp('</p>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp('<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .trim();
}
