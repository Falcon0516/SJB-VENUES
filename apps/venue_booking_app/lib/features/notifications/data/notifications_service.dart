import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/notifications/models/notification_models.dart';

const String kNotificationsCacheKey = 'sjb.notifications_cache.v1';
const String kNotificationPrefsKey = 'sjb.notification_prefs.v1';
const String kDeviceTokenKey = 'sjb.device_push_token.v1';

final notificationsServiceProvider = Provider<NotificationsService>((ref) {
  return NotificationsService(ref);
});

/// Service for renter notifications, preferences, and FCM/local push device registration.
class NotificationsService {
  NotificationsService(this._ref);

  final Ref _ref;

  bool get _useFake => _ref.read(apiConfigProvider).useFakeApi;

  SharedPreferences? _tryPrefs() {
    try {
      return _ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null;
    }
  }

  List<RenterNotificationItem> _seededDemoNotifications() {
    final now = DateTime.now().toUtc();
    return [
      RenterNotificationItem(
        id: 'notif-001',
        event: NotificationEvent.approvedPayNow,
        title: 'Request approved — pay within 24 hours',
        body:
            'CSC Seminar Hall (VH-2026-0414) has been approved by Campus Administration. Complete payment to receive your QR pass.',
        isRead: false,
        createdAtUtc: now.subtract(const Duration(hours: 2)),
        bookingId: 'bk-003',
        bookingReference: 'VH-2026-0414',
      ),
      RenterNotificationItem(
        id: 'notif-002',
        event: NotificationEvent.needsChanges,
        title: 'Changes requested for Indoor Stadium',
        body:
            'Please confirm non-marking sports footwear compliance and upload an updated organiser letter for VH-2026-0408.',
        isRead: false,
        createdAtUtc: now.subtract(const Duration(hours: 5)),
        bookingId: 'bk-006',
        bookingReference: 'VH-2026-0408',
      ),
      RenterNotificationItem(
        id: 'notif-003',
        event: NotificationEvent.reminder24h,
        title: '24-hour reminder: IEEE Architecture Expo',
        body:
            'Your confirmed booking at SJBIT Gallery (VH-2026-0413) begins soon. Your offline QR pass is ready.',
        isRead: true,
        createdAtUtc: now.subtract(const Duration(days: 1, hours: 3)),
        bookingId: 'bk-002',
        bookingReference: 'VH-2026-0413',
      ),
      RenterNotificationItem(
        id: 'notif-004',
        event: NotificationEvent.paymentReceived,
        title: 'Payment received & GST invoice issued',
        body:
            'Payment of ₹18,400 captured for VH-2026-0413. Your tax invoice PDF is available for download.',
        isRead: true,
        createdAtUtc: now.subtract(const Duration(days: 2)),
        bookingId: 'bk-002',
        bookingReference: 'VH-2026-0413',
      ),
      RenterNotificationItem(
        id: 'notif-005',
        event: NotificationEvent.postEventReview,
        title: 'Share feedback on Executive Board Room',
        body:
            'Thank you for hosting Quarterly Advisory Board Review (VH-2026-0401). Let us know how the space worked for you.',
        isRead: true,
        createdAtUtc: now.subtract(const Duration(days: 4)),
        bookingId: 'bk-005',
        bookingReference: 'VH-2026-0401',
      ),
    ];
  }

  Future<Result<List<RenterNotificationItem>, AppFailure>> listNotifications({
    bool unreadOnly = false,
  }) async {
    final prefs = _tryPrefs();
    if (_useFake) {
      final raw = prefs?.getString(kNotificationsCacheKey);
      List<RenterNotificationItem> items;
      if (raw != null && raw.isNotEmpty) {
        final decoded = (jsonDecode(raw) as List?) ?? const [];
        items = decoded
            .whereType<Map<dynamic, dynamic>>()
            .map(
              (m) => RenterNotificationItem.fromJson(
                m.map((k, v) => MapEntry(k.toString(), v)),
              ),
            )
            .toList();
      } else {
        items = _seededDemoNotifications();
        _saveNotificationsCache(items);
      }
      return Result.ok(
        unreadOnly ? items.where((i) => !i.isRead).toList() : items,
      );
    }

    try {
      final resp = await _ref.read(dioProvider).get<Map<String, dynamic>>(
        '/me/notifications',
        queryParameters: {
          'unread_only': unreadOnly,
          'limit': 50,
        },
      );
      final rawItems = (resp.data?['items'] as List?) ?? const [];
      final items = rawItems
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (m) => RenterNotificationItem.fromJson(
              m.map((k, v) => MapEntry(k.toString(), v)),
            ),
          )
          .toList();
      _saveNotificationsCache(items);
      return Result.ok(items);
    } on AppFailure catch (f) {
      final cached = _loadNotificationsCache();
      if (cached != null) return Result.ok(cached);
      return Result.err(f);
    } catch (_) {
      final cached = _loadNotificationsCache();
      if (cached != null) return Result.ok(cached);
      return const Result.err(NetworkFailure());
    }
  }

  Future<void> markRead(String notificationId) async {
    final existing = _loadNotificationsCache() ?? _seededDemoNotifications();
    final updated = existing
        .map((n) => n.id == notificationId ? n.copyWith(isRead: true) : n)
        .toList();
    _saveNotificationsCache(updated);
    if (_useFake) return;
    try {
      await _ref
          .read(dioProvider)
          .post<void>('/me/notifications/$notificationId/read');
    } catch (_) {}
  }

  Future<void> markAllRead() async {
    final existing = _loadNotificationsCache() ?? _seededDemoNotifications();
    final updated = existing.map((n) => n.copyWith(isRead: true)).toList();
    _saveNotificationsCache(updated);
    if (_useFake) return;
    try {
      await _ref.read(dioProvider).post<void>('/me/notifications/read-all');
    } catch (_) {}
  }

  Future<Result<NotificationChannelPreferences, AppFailure>>
      getPreferences() async {
    final prefs = _tryPrefs();
    final savedRaw = prefs?.getString(kNotificationPrefsKey);
    if (_useFake) {
      if (savedRaw != null && savedRaw.isNotEmpty) {
        try {
          return Result.ok(
            NotificationChannelPreferences.fromJson(
              jsonDecode(savedRaw) as Map<String, dynamic>,
            ),
          );
        } catch (_) {}
      }
      return const Result.ok(NotificationChannelPreferences());
    }
    try {
      final resp = await _ref
          .read(dioProvider)
          .get<Map<String, dynamic>>('/me/notification-preferences');
      final loaded = NotificationChannelPreferences.fromJson(
        resp.data ?? const <String, dynamic>{},
      );
      await prefs?.setString(kNotificationPrefsKey, loaded.encode());
      return Result.ok(loaded);
    } on AppFailure catch (f) {
      return Result.err(f);
    } catch (_) {
      return const Result.ok(NotificationChannelPreferences());
    }
  }

  Future<Result<NotificationChannelPreferences, AppFailure>> updatePreferences(
    NotificationChannelPreferences next,
  ) async {
    await _tryPrefs()?.setString(kNotificationPrefsKey, next.encode());
    if (_useFake) {
      return Result.ok(next);
    }
    try {
      final resp = await _ref.read(dioProvider).put<Map<String, dynamic>>(
            '/me/notification-preferences',
            data: next.toJson(),
          );
      return Result.ok(
        NotificationChannelPreferences.fromJson(resp.data ?? next.toJson()),
      );
    } on AppFailure catch (f) {
      return Result.err(f);
    } catch (_) {
      return const Result.err(NetworkFailure());
    }
  }

  /// Registers an FCM token (or deterministic local fallback device token) via `POST /me/devices`.
  Future<Result<String, AppFailure>> registerDevice({String? fcmToken}) async {
    final platform = kIsWeb
        ? 'web'
        : defaultTargetPlatform == TargetPlatform.android
            ? 'android'
            : 'ios';
    final token = fcmToken ??
        _tryPrefs()?.getString(kDeviceTokenKey) ??
        'local_${platform}_${DateTime.now().toUtc().millisecondsSinceEpoch}';
    await _tryPrefs()?.setString(kDeviceTokenKey, token);

    if (_useFake) {
      return Result.ok(token);
    }
    try {
      await _ref.read(dioProvider).post<dynamic>(
        '/me/devices',
        data: {
          'token': token,
          'platform': platform,
        },
      );
      return Result.ok(token);
    } on AppFailure catch (f) {
      return Result.err(f);
    } catch (_) {
      return const Result.err(NetworkFailure());
    }
  }

  Future<void> unregisterDevice(String token) async {
    await _tryPrefs()?.remove(kDeviceTokenKey);
    if (_useFake) return;
    try {
      await _ref.read(dioProvider).delete<void>('/me/devices/$token');
    } catch (_) {}
  }

  String? getSavedDeviceToken() => _tryPrefs()?.getString(kDeviceTokenKey);

  void _saveNotificationsCache(List<RenterNotificationItem> items) {
    _tryPrefs()?.setString(
      kNotificationsCacheKey,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  List<RenterNotificationItem>? _loadNotificationsCache() {
    final raw = _tryPrefs()?.getString(kNotificationsCacheKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (m) => RenterNotificationItem.fromJson(
              m.map((k, v) => MapEntry(k.toString(), v)),
            ),
          )
          .toList();
    } catch (_) {
      return null;
    }
  }
}
