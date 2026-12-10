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
    this.bookingId,
    this.bookingReference,
  });

  factory RenterNotificationItem.fromJson(Map<String, dynamic> json) =>
      RenterNotificationItem(
        id: (json['id'] ?? '').toString(),
        event: NotificationEvent.fromWire(
          (json['event'] as String?) ?? 'booking_requested',
        ),
        title: (json['title'] as String?) ?? '',
        body: (json['body'] as String?) ?? '',
        isRead: (json['is_read'] as bool?) ?? (json['read_at'] != null),
        createdAtUtc: DateTime.tryParse(
              (json['created_at'] as String?) ??
                  (json['created_at_utc'] as String?) ??
                  '',
            )?.toUtc() ??
            DateTime.now().toUtc(),
        bookingId: json['booking_id']?.toString(),
        bookingReference: json['booking_reference'] as String?,
      );

  final String id;
  final NotificationEvent event;
  final String title;
  final String body;
  final bool isRead;
  final DateTime createdAtUtc;
  final String? bookingId;
  final String? bookingReference;

  RenterNotificationItem copyWith({bool? isRead}) => RenterNotificationItem(
        id: id,
        event: event,
        title: title,
        body: body,
        isRead: isRead ?? this.isRead,
        createdAtUtc: createdAtUtc,
        bookingId: bookingId,
        bookingReference: bookingReference,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'event': event.wireValue,
        'title': title,
        'body': body,
        'is_read': isRead,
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
    this.quietStartIst = '22:00',
    this.quietEndIst = '07:00',
  });

  factory NotificationChannelPreferences.fromJson(Map<String, dynamic> json) =>
      NotificationChannelPreferences(
        pushEnabled: (json['push_enabled'] as bool?) ?? true,
        emailEnabled: (json['email_enabled'] as bool?) ?? true,
        inAppEnabled: (json['in_app_enabled'] as bool?) ?? true,
        smsEnabled: (json['sms_enabled'] as bool?) ?? true,
        quietHoursEnabled: (json['quiet_hours_enabled'] as bool?) ?? true,
        quietStartIst: (json['quiet_start_ist'] as String?) ?? '22:00',
        quietEndIst: (json['quiet_end_ist'] as String?) ?? '07:00',
      );

  final bool pushEnabled;
  final bool emailEnabled;
  final bool inAppEnabled;
  final bool smsEnabled;
  final bool quietHoursEnabled;
  final String quietStartIst;
  final String quietEndIst;

  NotificationChannelPreferences copyWith({
    bool? pushEnabled,
    bool? emailEnabled,
    bool? inAppEnabled,
    bool? smsEnabled,
    bool? quietHoursEnabled,
  }) =>
      NotificationChannelPreferences(
        pushEnabled: pushEnabled ?? this.pushEnabled,
        emailEnabled: emailEnabled ?? this.emailEnabled,
        inAppEnabled: inAppEnabled ?? this.inAppEnabled,
        smsEnabled: smsEnabled ?? this.smsEnabled,
        quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
        quietStartIst: quietStartIst,
        quietEndIst: quietEndIst,
      );

  Map<String, dynamic> toJson() => {
        'push_enabled': pushEnabled,
        'email_enabled': emailEnabled,
        'in_app_enabled': inAppEnabled,
        'sms_enabled': smsEnabled,
        'quiet_hours_enabled': quietHoursEnabled,
        'quiet_start_ist': quietStartIst,
        'quiet_end_ist': quietEndIst,
      };

  String encode() => jsonEncode(toJson());
}

@immutable
class NotificationsState {
  const NotificationsState({
    this.items = const <RenterNotificationItem>[],
    this.unreadOnly = false,
    this.preferences = const NotificationChannelPreferences(),
    this.registeredDeviceToken,
    this.isLoading = false,
    this.isOffline = false,
    this.error,
  });

  final List<RenterNotificationItem> items;
  final bool unreadOnly;
  final NotificationChannelPreferences preferences;
  final String? registeredDeviceToken;
  final bool isLoading;
  final bool isOffline;
  final AppFailure? error;

  int get unreadCount => items.where((n) => !n.isRead).length;

  List<RenterNotificationItem> get visibleItems => unreadOnly
      ? items.where((n) => !n.isRead).toList()
      : items;

  NotificationsState copyWith({
    List<RenterNotificationItem>? items,
    bool? unreadOnly,
    NotificationChannelPreferences? preferences,
    String? registeredDeviceToken,
    bool clearDeviceToken = false,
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
      isLoading: isLoading ?? this.isLoading,
      isOffline: isOffline ?? this.isOffline,
      error: clearError ? null : (error ?? this.error),
    );
  }
}
