import 'package:auth/auth.dart';
import 'package:core/core.dart';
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

  @override
  NotificationsState build() {
    ref.watch(authControllerProvider);
    Future.microtask(loadAll);
    return NotificationsState(
      isLoading: true,
      registeredDeviceToken: _service.getSavedDeviceToken(),
    );
  }

  Future<void> loadAll() async {
    state = state.copyWith(isLoading: true, clearError: true);
    final listRes = await _service.listNotifications();
    final prefsRes = await _service.getPreferences();

    listRes.fold(
      ok: (items) => state = state.copyWith(
        items: items,
        preferences: prefsRes.getOrNull ?? state.preferences,
        isLoading: false,
        isOffline: false,
      ),
      err: (f) => state = state.copyWith(
        isLoading: false,
        isOffline: f is NetworkFailure || f is OfflineFailure,
        error: f,
      ),
    );
  }

  void setUnreadOnly({required bool unreadOnly}) {
    state = state.copyWith(unreadOnly: unreadOnly);
  }

  Future<void> markRead(String id) async {
    final next = state.items
        .map((n) => n.id == id ? n.copyWith(isRead: true) : n)
        .toList();
    state = state.copyWith(items: next);
    await _service.markRead(id);
  }

  Future<void> markAllRead() async {
    final next = state.items.map((n) => n.copyWith(isRead: true)).toList();
    state = state.copyWith(items: next);
    await _service.markAllRead();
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
