import 'dart:async';
import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/core/cms_text_utils.dart';
import 'package:venue_booking_app/features/notifications/models/notification_models.dart';

const String kNotificationsCacheKey = 'sjb.notifications_cache.v1';
const String kNotificationsLiveCacheKey = 'sjb.notifications_live_cache.v1';
const String kNotificationPrefsKey = 'sjb.notification_prefs.v1';
const String kDeviceTokenKey = 'sjb.device_push_token.v1';

final notificationsServiceProvider = Provider<NotificationsService>((ref) {
  return NotificationsService(ref);
});

/// Service for renter notifications, preferences, FCM/local push device registration,
/// and live `/api/v1/me/stream` SSE event subscription.
class NotificationsService {
  NotificationsService(this._ref);

  final Ref _ref;

  bool get _useFake => _ref.read(apiConfigProvider).useFakeApi;
  String? get _currentUserId => _ref.read(authControllerProvider).user?.id;
  bool get isSignedIn => _ref.read(authControllerProvider).isSignedIn;

  String _fakeCacheKey([String? userId]) =>
      renterCacheKey(kNotificationsCacheKey, userId ?? _currentUserId);
  String _liveCacheKey([String? userId]) =>
      renterCacheKey(kNotificationsLiveCacheKey, userId ?? _currentUserId);
  String _prefsKey([String? userId]) =>
      renterCacheKey(kNotificationPrefsKey, userId ?? _currentUserId);
  String _deviceKey([String? userId]) =>
      renterCacheKey(kDeviceTokenKey, userId ?? _currentUserId);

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

  /// Clears any stale demo notification cache when running against the live backend.
  Future<void> clearStaleDemoCache() async {
    final prefs = _tryPrefs();
    if (prefs == null) return;
    await prefs.remove(_fakeCacheKey());
    final liveRaw = prefs.getString(_liveCacheKey());
    if (liveRaw != null && liveRaw.isNotEmpty) {
      try {
        final list = jsonDecode(liveRaw) as List;
        final hasSeededIds = list.whereType<Map<dynamic, dynamic>>().any(
              (m) => (m['id']?.toString() ?? '').startsWith('notif-00'),
            );
        if (hasSeededIds) {
          await prefs.remove(_liveCacheKey());
        }
      } catch (_) {
        await prefs.remove(_liveCacheKey());
      }
    }
  }

  Future<Result<List<RenterNotificationItem>, AppFailure>> listNotifications({
    bool unreadOnly = false,
  }) async {
    final prefs = _tryPrefs();
    if (_useFake) {
      final raw = prefs?.getString(_fakeCacheKey());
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
        _saveNotificationsCache(items, live: false);
      }
      return Result.ok(
        unreadOnly ? items.where((i) => !i.isRead).toList() : items,
      );
    }

    await clearStaleDemoCache();
    if (!isSignedIn) {
      return const Result.ok(<RenterNotificationItem>[]);
    }

    try {
      final dio = _ref.read(dioProvider);
      final resp = await dio.get<Map<String, dynamic>>(
        resolveV1Path(dio.options.baseUrl, '/me/notifications'),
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
      _saveNotificationsCache(items, live: true);
      return Result.ok(items);
    } on AppFailure catch (f) {
      return Result.err(f);
    } catch (err) {
      return Result.err(mapHttpExceptionToFailure(err));
    }
  }

  Future<int> fetchUnreadCount() async {
    if (_useFake) {
      final cached = _loadNotificationsCache(live: false) ??
          _seededDemoNotifications();
      return cached.where((n) => !n.isRead).length;
    }
    if (!isSignedIn) return 0;

    try {
      final dio = _ref.read(dioProvider);
      final resp = await dio.get<Map<String, dynamic>>(
        resolveV1Path(dio.options.baseUrl, '/me/notifications/unread-count'),
      );
      final raw = resp.data?['unread_count'];
      if (raw is num) return raw.toInt();
      if (raw is String) return int.tryParse(raw) ?? 0;
      return 0;
    } catch (_) {
      final cached = _loadNotificationsCache(live: true);
      if (cached != null) {
        return cached.where((n) => !n.isRead).length;
      }
      return 0;
    }
  }

  Future<bool> markRead(String notificationId) async {
    if (_useFake) {
      final existing = _loadNotificationsCache(live: false) ??
          _seededDemoNotifications();
      final updated = existing
          .map((n) => n.id == notificationId ? n.copyWith(isRead: true) : n)
          .toList();
      _saveNotificationsCache(updated, live: false);
      return true;
    }

    final existing = _loadNotificationsCache(live: true);
    if (existing != null) {
      final updated = existing
          .map((n) => n.id == notificationId ? n.copyWith(isRead: true) : n)
          .toList();
      _saveNotificationsCache(updated, live: true);
    }
    try {
      final dio = _ref.read(dioProvider);
      await dio.post<dynamic>(
        resolveV1Path(
          dio.options.baseUrl,
          '/me/notifications/${Uri.encodeComponent(notificationId)}/read',
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> markAllRead() async {
    if (_useFake) {
      final existing = _loadNotificationsCache(live: false) ??
          _seededDemoNotifications();
      final updated = existing.map((n) => n.copyWith(isRead: true)).toList();
      _saveNotificationsCache(updated, live: false);
      return true;
    }

    final existing = _loadNotificationsCache(live: true);
    if (existing != null) {
      final updated = existing.map((n) => n.copyWith(isRead: true)).toList();
      _saveNotificationsCache(updated, live: true);
    }
    try {
      final dio = _ref.read(dioProvider);
      await dio.post<dynamic>(
        resolveV1Path(dio.options.baseUrl, '/me/notifications/read-all'),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Result<NotificationChannelPreferences, AppFailure>>
      getPreferences() async {
    final prefs = _tryPrefs();
    final savedRaw = prefs?.getString(_prefsKey());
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
    if (!isSignedIn) {
      return const Result.ok(NotificationChannelPreferences());
    }
    try {
      final dio = _ref.read(dioProvider);
      final resp = await dio.get<Map<String, dynamic>>(
        resolveV1Path(dio.options.baseUrl, '/me/notification-preferences'),
      );
      final loaded = NotificationChannelPreferences.fromJson(
        resp.data ?? const <String, dynamic>{},
      );
      await prefs?.setString(_prefsKey(), loaded.encode());
      return Result.ok(loaded);
    } on AppFailure catch (f) {
      return Result.err(f);
    } catch (err) {
      return Result.err(mapHttpExceptionToFailure(err));
    }
  }

  Future<Result<NotificationChannelPreferences, AppFailure>> updatePreferences(
    NotificationChannelPreferences next,
  ) async {
    await _tryPrefs()?.setString(_prefsKey(), next.encode());
    if (_useFake) {
      return Result.ok(next);
    }
    try {
      final dio = _ref.read(dioProvider);
      final resp = await dio.put<Map<String, dynamic>>(
        resolveV1Path(dio.options.baseUrl, '/me/notification-preferences'),
        data: next.toJson(),
      );
      final saved =
          NotificationChannelPreferences.fromJson(resp.data ?? next.toJson());
      await _tryPrefs()?.setString(_prefsKey(), saved.encode());
      return Result.ok(saved);
    } on AppFailure catch (f) {
      return Result.err(f);
    } catch (err) {
      return Result.err(mapHttpExceptionToFailure(err));
    }
  }

  /// Connects once to `/api/v1/me/stream` (SSE via Dio response stream,
  /// mirroring `HttpStaffConsoleRepository._runSseLoop`) and yields parsed events.
  /// Returns the HTTP status code on failure (if available) or `null` when closed cleanly.
  Future<int?> consumeMeStreamOnce({
    required SseStreamCancelToken cancelToken,
    required ValueChanged<RenterSseEvent> onEvent,
    String? lastEventId,
  }) async {
    if (_useFake || !isSignedIn) return null;
    final dio = _ref.read(dioProvider);
    return consumeRenterMeSseStream(
      dio,
      cancelToken: cancelToken,
      lastEventId: lastEventId,
      onFrame: (frame) {
        onEvent(
          RenterSseEvent(
            id: frame.id,
            event: frame.event,
            rawData: frame.rawData,
            payload: frame.payload,
          ),
        );
      },
    );
  }

  /// Registers an FCM token (or deterministic local fallback device token) via `POST /me/devices`.
  Future<Result<String, AppFailure>> registerDevice({String? fcmToken}) async {
    final platform = kIsWeb
        ? 'web'
        : defaultTargetPlatform == TargetPlatform.android
            ? 'android'
            : 'ios';
    final token = fcmToken ??
        _tryPrefs()?.getString(_deviceKey()) ??
        'local_${platform}_${DateTime.now().toUtc().millisecondsSinceEpoch}';
    await _tryPrefs()?.setString(_deviceKey(), token);

    if (_useFake) {
      return Result.ok(token);
    }
    try {
      final dio = _ref.read(dioProvider);
      await dio.post<dynamic>(
        resolveV1Path(dio.options.baseUrl, '/me/devices'),
        data: {
          'token': token,
          'platform': platform,
        },
      );
      return Result.ok(token);
    } on AppFailure catch (f) {
      return Result.err(f);
    } catch (err) {
      return Result.err(mapHttpExceptionToFailure(err));
    }
  }

  Future<void> unregisterDevice(String token) async {
    await _tryPrefs()?.remove(_deviceKey());
    if (_useFake) return;
    try {
      final dio = _ref.read(dioProvider);
      await dio.delete<void>(
        resolveV1Path(
          dio.options.baseUrl,
          '/me/devices/${Uri.encodeComponent(token)}',
        ),
      );
    } catch (_) {}
  }

  String? getSavedDeviceToken() => _tryPrefs()?.getString(_deviceKey());

  Future<void> clearLocalAccountData({String? userId}) async {
    final prefs = _tryPrefs();
    await prefs?.remove(_fakeCacheKey(userId));
    await prefs?.remove(_liveCacheKey(userId));
    await prefs?.remove(_prefsKey(userId));
    await prefs?.remove(_deviceKey(userId));
  }

  void _saveNotificationsCache(
    List<RenterNotificationItem> items, {
    required bool live,
  }) {
    _tryPrefs()?.setString(
      live ? _liveCacheKey() : _fakeCacheKey(),
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  List<RenterNotificationItem>? _loadNotificationsCache({required bool live}) {
    final raw = _tryPrefs()?.getString(live ? _liveCacheKey() : _fakeCacheKey());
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
