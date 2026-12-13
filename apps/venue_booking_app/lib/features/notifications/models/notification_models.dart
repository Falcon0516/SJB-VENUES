import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

@immutable
class RenterNotificationItem {
  const RenterNotificationItem({
    required this.id,
    required this.event,
    required this.title,
    required this.body,
    required this.isRead,
    required this.createdAtUtc,
    this.eventWire,
    this.bookingId,
    this.bookingReference,
  });

  factory RenterNotificationItem.fromJson(Map<String, dynamic> json) {
    final rawSubject = json['subject']?.toString().trim();
    final rawTitle = json['title']?.toString().trim();
    final resolvedTitle = (rawSubject != null && rawSubject.isNotEmpty)
        ? rawSubject
        : (rawTitle ?? '');

    final rawEvent = (json['event'] as String?)?.trim() ?? 'booking_requested';
    final rawRef = (json['booking_reference'] ?? json['reference'])
        ?.toString()
        .trim();

    return RenterNotificationItem(
      id: (json['id'] ?? '').toString(),
      event: NotificationEvent.fromWire(rawEvent),
      eventWire: rawEvent,
      title: resolvedTitle,
      body: (json['body'] as String?) ?? '',
      isRead: (json['is_read'] as bool?) ?? (json['read_at'] != null),
      createdAtUtc: DateTime.tryParse(
            (json['created_at'] as String?) ??
                (json['created_at_utc'] as String?) ??
                '',
          )?.toUtc() ??
          DateTime.now().toUtc(),
      bookingId: json['booking_id']?.toString(),
      bookingReference: (rawRef != null && rawRef.isNotEmpty) ? rawRef : null,
    );
  }

  final String id;
  final NotificationEvent event;
  final String? eventWire;
  final String title;
  final String body;
  final bool isRead;
  final DateTime createdAtUtc;
  final String? bookingId;
  final String? bookingReference;

  RenterNotificationItem copyWith({bool? isRead}) => RenterNotificationItem(
        id: id,
        event: event,
        eventWire: eventWire,
        title: title,
        body: body,
        isRead: isRead ?? this.isRead,
        createdAtUtc: createdAtUtc,
        bookingId: bookingId,
        bookingReference: bookingReference,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'event': eventWire ?? event.wireValue,
        'subject': title,
        'title': title,
        'body': body,
        'is_read': isRead,
        'created_at': createdAtUtc.toIso8601String(),
        'created_at_utc': createdAtUtc.toIso8601String(),
        'booking_id': bookingId,
        'booking_reference': bookingReference,
      };
}

@immutable
class NotificationChannelPreferences {
  const NotificationChannelPreferences({
    this.pushEnabled = true,
    this.emailEnabled = true,
    this.inAppEnabled = true,
    this.smsEnabled = true,
    this.quietHoursEnabled = true,
    this.quietStartHour = 22,
    this.quietEndHour = 7,
    this.mutedEvents = const <String>[],
  });

  factory NotificationChannelPreferences.fromJson(Map<String, dynamic> json) {
    final hasMutedChannels = json['muted_channels'] is List;
    final mutedChannels = hasMutedChannels
        ? (json['muted_channels'] as List)
            .map((e) => e.toString().trim().toLowerCase())
            .toSet()
        : const <String>{};

    return NotificationChannelPreferences(
      pushEnabled: hasMutedChannels
          ? !mutedChannels.contains('push')
          : ((json['push_enabled'] as bool?) ?? true),
      emailEnabled: hasMutedChannels
          ? !mutedChannels.contains('email')
          : ((json['email_enabled'] as bool?) ?? true),
      inAppEnabled: hasMutedChannels
          ? !mutedChannels.contains('in_app')
          : ((json['in_app_enabled'] as bool?) ?? true),
      smsEnabled: hasMutedChannels
          ? !mutedChannels.contains('sms')
          : ((json['sms_enabled'] as bool?) ?? true),
      quietHoursEnabled: (json['quiet_hours_enabled'] as bool?) ?? true,
      quietStartHour: _parseHour(
        json['quiet_start_hour'] ?? json['quiet_start_ist'],
        fallback: 22,
      ),
      quietEndHour: _parseHour(
        json['quiet_end_hour'] ?? json['quiet_end_ist'],
        fallback: 7,
      ),
      mutedEvents: (json['muted_events'] as List?)
              ?.map((e) => e.toString())
              .where((s) => s.trim().isNotEmpty)
              .toList() ??
          const <String>[],
    );
  }

  static int _parseHour(Object? raw, {required int fallback}) {
    if (raw is num) return raw.toInt().clamp(0, 23);
    if (raw is String && raw.isNotEmpty) {
      final first = raw.split(':').first.trim();
      final parsed = int.tryParse(first);
      if (parsed != null) return parsed.clamp(0, 23);
    }
    return fallback;
  }

  final bool pushEnabled;
  final bool emailEnabled;
  final bool inAppEnabled;
  final bool smsEnabled;
  final bool quietHoursEnabled;
  final int quietStartHour;
  final int quietEndHour;
  final List<String> mutedEvents;

  String get quietStartIst => '${quietStartHour.toString().padLeft(2, '0')}:00';
  String get quietEndIst => '${quietEndHour.toString().padLeft(2, '0')}:00';

  List<String> get mutedChannels => [
        if (!pushEnabled) 'push',
        if (!emailEnabled) 'email',
        if (!smsEnabled) 'sms',
        if (!inAppEnabled) 'in_app',
      ];

  NotificationChannelPreferences copyWith({
    bool? pushEnabled,
    bool? emailEnabled,
    bool? inAppEnabled,
    bool? smsEnabled,
    bool? quietHoursEnabled,
    int? quietStartHour,
    int? quietEndHour,
    List<String>? mutedEvents,
  }) =>
      NotificationChannelPreferences(
        pushEnabled: pushEnabled ?? this.pushEnabled,
        emailEnabled: emailEnabled ?? this.emailEnabled,
        inAppEnabled: inAppEnabled ?? this.inAppEnabled,
        smsEnabled: smsEnabled ?? this.smsEnabled,
        quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
        quietStartHour: (quietStartHour ?? this.quietStartHour).clamp(0, 23),
        quietEndHour: (quietEndHour ?? this.quietEndHour).clamp(0, 23),
        mutedEvents: mutedEvents ?? this.mutedEvents,
      );

  /// Emits canonical backend `NotificationPreferencesPayload` keys.
  Map<String, dynamic> toJson() => {
        'quiet_hours_enabled': quietHoursEnabled,
        'quiet_start_hour': quietStartHour.clamp(0, 23),
        'quiet_end_hour': quietEndHour.clamp(0, 23),
        'muted_events': mutedEvents,
        'muted_channels': mutedChannels,
      };

  String encode() => jsonEncode(toJson());
}

@immutable
class RenterSseEvent {
  const RenterSseEvent({
    required this.rawData,
    this.id,
    this.event,
    this.payload,
  });

  final String? id;
  final String? event;
  final String rawData;
  final Map<String, dynamic>? payload;
}

@immutable
class NotificationsState {
  const NotificationsState({
    this.items = const <RenterNotificationItem>[],
    this.unreadOnly = false,
    this.preferences = const NotificationChannelPreferences(),
    this.registeredDeviceToken,
    this.serverUnreadCount,
    this.incomingBanner,
    this.bannerSeq = 0,
    this.isLoading = false,
    this.isOffline = false,
    this.error,
  });

  final List<RenterNotificationItem> items;
  final bool unreadOnly;
  final NotificationChannelPreferences preferences;
  final String? registeredDeviceToken;
  final int? serverUnreadCount;
  final RenterNotificationItem? incomingBanner;
  final int bannerSeq;
  final bool isLoading;
  final bool isOffline;
  final AppFailure? error;

  int get unreadCount =>
      serverUnreadCount ?? items.where((n) => !n.isRead).length;

  List<RenterNotificationItem> get visibleItems =>
      unreadOnly ? items.where((n) => !n.isRead).toList() : items;

  NotificationsState copyWith({
    List<RenterNotificationItem>? items,
    bool? unreadOnly,
    NotificationChannelPreferences? preferences,
    String? registeredDeviceToken,
    bool clearDeviceToken = false,
    int? serverUnreadCount,
    bool clearServerUnreadCount = false,
    RenterNotificationItem? incomingBanner,
    bool clearBanner = false,
    int? bannerSeq,
    bool? isLoading,
    bool? isOffline,
    AppFailure? error,
    bool clearError = false,
  }) {
    return NotificationsState(
      items: items ?? this.items,
      unreadOnly: unreadOnly ?? this.unreadOnly,
      preferences: preferences ?? this.preferences,
      registeredDeviceToken: clearDeviceToken
          ? null
          : (registeredDeviceToken ?? this.registeredDeviceToken),
      serverUnreadCount: clearServerUnreadCount
          ? null
          : (serverUnreadCount ?? this.serverUnreadCount),
      incomingBanner:
          clearBanner ? null : (incomingBanner ?? this.incomingBanner),
      bannerSeq: bannerSeq ?? this.bannerSeq,
      isLoading: isLoading ?? this.isLoading,
      isOffline: isOffline ?? this.isOffline,
      error: clearError ? null : (error ?? this.error),
    );
  }
}
