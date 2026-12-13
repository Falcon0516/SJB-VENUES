import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/notifications/data/notifications_service.dart';
import 'package:venue_booking_app/features/notifications/models/notification_models.dart';

final notificationsControllerProvider =
    NotifierProvider<NotificationsController, NotificationsState>(
  NotificationsController.new,
);

/// Reactive unread badge count for the Explore/Home notification bell icon.
final unreadNotificationsCountProvider = Provider<int>((ref) {
  return ref.watch(notificationsControllerProvider).unreadCount;
});

class NotificationsController extends Notifier<NotificationsState> {
  NotificationsService get _service => ref.read(notificationsServiceProvider);
  bool get _useFake => ref.read(apiConfigProvider).useFakeApi;

  final Set<String> _knownIds = <String>{};
  bool _hasInitializedKnownIds = false;
  bool _disposed = false;
  bool _isForeground = true;
  bool _realtimeActive = false;
  bool _sseInFlight = false;
  String? _lastSseEventId;
  SseStreamCancelToken? _sseCancelToken;
  Timer? _sseReconnectTimer;
  Timer? _pollTimer;
  VoidCallback? _onRemoteChange;

  @override
  NotificationsState build() {
    _disposed = false;
    _knownIds.clear();
    _hasInitializedKnownIds = false;
    _lastSseEventId = null;

    ref.onDispose(() {
      _disposed = true;
      stopRealtimeSync();
    });

    final auth = ref.watch(authControllerProvider);
    if (!_useFake && !auth.isSignedIn) {
      stopRealtimeSync();
      return const NotificationsState();
    }

    Future.microtask(loadAll);
    return NotificationsState(
      isLoading: true,
      registeredDeviceToken: _service.getSavedDeviceToken(),
    );
  }

  Future<void> loadAll() async {
    if (_disposed) return;
    if (!_useFake && !ref.read(authControllerProvider).isSignedIn) {
      state = const NotificationsState();
      return;
    }

    state = state.copyWith(isLoading: true, clearError: true);
    final listRes = await _service.listNotifications();
    if (_disposed) return;
    final prefsRes = await _service.getPreferences();
    if (_disposed) return;
    final serverCount = _useFake ? null : await _service.fetchUnreadCount();

    if (_disposed) return;

    listRes.fold(
      ok: (items) {
        final newBanner = _detectIncomingNotification(items);
        state = state.copyWith(
          items: items,
          preferences: prefsRes.getOrNull ?? state.preferences,
          serverUnreadCount: serverCount,
          clearServerUnreadCount: _useFake,
          incomingBanner: newBanner,
          bannerSeq: newBanner != null ? state.bannerSeq + 1 : state.bannerSeq,
          isLoading: false,
          isOffline: false,
        );
      },
      err: (f) => state = state.copyWith(
        isLoading: false,
        isOffline: f is NetworkFailure || f is OfflineFailure,
        error: f,
      ),
    );
  }

  /// Refreshes notifications in the background without showing loading skeletons,
  /// surfacing a non-intrusive banner when new unread items arrive.
  Future<void> refreshSilently() async {
    if (_disposed) return;
    if (!_useFake && !ref.read(authControllerProvider).isSignedIn) return;

    final listRes = await _service.listNotifications();
    if (_disposed) return;
    final serverCount = _useFake ? null : await _service.fetchUnreadCount();
    if (_disposed) return;

    listRes.fold(
      ok: (items) {
        final newBanner = _detectIncomingNotification(items);
        state = state.copyWith(
          items: items,
          serverUnreadCount: serverCount,
          clearServerUnreadCount: _useFake,
          incomingBanner: newBanner,
          bannerSeq: newBanner != null ? state.bannerSeq + 1 : state.bannerSeq,
          isLoading: false,
          isOffline: false,
          clearError: true,
        );
      },
      err: (_) {},
    );
  }

  RenterNotificationItem? _detectIncomingNotification(
    List<RenterNotificationItem> items,
  ) {
    if (!_hasInitializedKnownIds) {
      _knownIds.addAll(items.map((e) => e.id));
      _hasInitializedKnownIds = true;
      return null;
    }

    RenterNotificationItem? newest;
    for (final item in items) {
      if (!item.isRead && !_knownIds.contains(item.id)) {
        newest ??= item;
      }
    }
    _knownIds.addAll(items.map((e) => e.id));
    return newest;
  }

  /// Starts live SSE (`/api/v1/me/stream`) and 15-second foreground polling
  /// when authenticated against the live backend.
  void startRealtimeSync({VoidCallback? onRemoteChange}) {
    _onRemoteChange = onRemoteChange;
    if (_useFake || !ref.read(authControllerProvider).isSignedIn) {
      stopRealtimeSync();
      return;
    }
    if (_realtimeActive) return;
    _realtimeActive = true;
    _schedulePollTimer();
    unawaited(_connectSse());
  }

  void stopRealtimeSync() {
    _realtimeActive = false;
    _onRemoteChange = null;
    _pollTimer?.cancel();
    _pollTimer = null;
    _sseReconnectTimer?.cancel();
    _sseReconnectTimer = null;
    _sseCancelToken?.cancel('Stopped realtime notification listener');
    _sseCancelToken = null;
    _sseInFlight = false;
  }

  void setForeground({required bool isForeground}) {
    if (_isForeground == isForeground) return;
    _isForeground = isForeground;
    if (isForeground && _realtimeActive) {
      unawaited(refreshSilently());
      _onRemoteChange?.call();
      if (!_sseInFlight && _sseReconnectTimer == null) {
        unawaited(_connectSse());
      }
    }
  }

  void _schedulePollTimer() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_disposed || !_realtimeActive || !_isForeground) return;
      _onRemoteChange?.call();
      unawaited(refreshSilently());
    });
  }

  Future<void> _connectSse() async {
    if (_disposed ||
        !_realtimeActive ||
        _sseInFlight ||
        _useFake ||
        !ref.read(authControllerProvider).isSignedIn) {
      return;
    }

    _sseInFlight = true;
    final cancelToken = SseStreamCancelToken();
    _sseCancelToken = cancelToken;

    final statusCode = await _service.consumeMeStreamOnce(
      cancelToken: cancelToken,
      lastEventId: _lastSseEventId,
      onEvent: (ev) {
        if (_disposed || !_realtimeActive) return;
        if (ev.id != null && ev.id!.isNotEmpty) {
          _lastSseEventId = ev.id;
        }
        final eventName = (ev.event ?? '').toLowerCase();
        if (eventName == 'heartbeat' || eventName == 'ping') return;

        // If SSE payload already delivers a notification object, surface banner immediately
        // while refreshing authoritative state from `/me/notifications`.
        final payload = ev.payload;
        if (payload != null &&
            (payload.containsKey('body') || payload.containsKey('subject'))) {
          final parsed = RenterNotificationItem.fromJson(payload);
          if (parsed.id.isNotEmpty &&
              !parsed.isRead &&
              !_knownIds.contains(parsed.id)) {
            _knownIds.add(parsed.id);
            state = state.copyWith(
              items: [parsed, ...state.items.where((i) => i.id != parsed.id)],
              incomingBanner: parsed,
              bannerSeq: state.bannerSeq + 1,
            );
          }
        }

        _onRemoteChange?.call();
        unawaited(refreshSilently());
      },
    );

    _sseInFlight = false;
    if (_disposed || !_realtimeActive || cancelToken.isCancelled) return;

    // Back off longer if stream endpoint returns 404/401/403; 15s polling covers updates.
    final delay = (statusCode == 404 || statusCode == 401 || statusCode == 403)
        ? const Duration(seconds: 30)
        : const Duration(seconds: 5);

    _sseReconnectTimer?.cancel();
    _sseReconnectTimer = Timer(delay, () {
      _sseReconnectTimer = null;
      if (_disposed || !_realtimeActive || !_isForeground) return;
      unawaited(_connectSse());
    });
  }

  void dismissBanner() {
    state = state.copyWith(clearBanner: true);
  }

  void setUnreadOnly({required bool unreadOnly}) {
    state = state.copyWith(unreadOnly: unreadOnly);
  }

  Future<void> markRead(String id) async {
    var decremented = false;
    final next = state.items.map((n) {
      if (n.id == id && !n.isRead) {
        decremented = true;
        return n.copyWith(isRead: true);
      }
      return n;
    }).toList();

    final currentServer = state.serverUnreadCount;
    final nextServer = (currentServer != null && decremented)
        ? (currentServer - 1).clamp(0, 99999)
        : currentServer;

    state = state.copyWith(
      items: next,
      serverUnreadCount: nextServer,
    );
    await _service.markRead(id);
    if (!_useFake && !_disposed) {
      final count = await _service.fetchUnreadCount();
      if (!_disposed) {
        state = state.copyWith(serverUnreadCount: count);
      }
    }
  }

  Future<void> markAllRead() async {
    final next = state.items.map((n) => n.copyWith(isRead: true)).toList();
    state = state.copyWith(
      items: next,
      serverUnreadCount: _useFake ? null : 0,
    );
    await _service.markAllRead();
    if (!_useFake && !_disposed) {
      final count = await _service.fetchUnreadCount();
      if (!_disposed) {
        state = state.copyWith(serverUnreadCount: count);
      }
    }
  }

  Future<void> updatePreferences(NotificationChannelPreferences prefs) async {
    state = state.copyWith(preferences: prefs, clearError: true);
    final res = await _service.updatePreferences(prefs);
    res.fold(
      ok: (saved) => state = state.copyWith(preferences: saved),
      err: (f) => state = state.copyWith(error: f),
    );
  }

  Future<bool> registerDevice({String? fcmToken}) async {
    final res = await _service.registerDevice(fcmToken: fcmToken);
    return res.fold(
      ok: (token) {
        state = state.copyWith(registeredDeviceToken: token);
        return true;
      },
      err: (f) {
        state = state.copyWith(error: f);
        return false;
      },
    );
  }

  Future<void> unregisterDevice() async {
    final token = state.registeredDeviceToken;
    if (token == null) return;
    await _service.unregisterDevice(token);
    state = state.copyWith(clearDeviceToken: true);
  }
}
