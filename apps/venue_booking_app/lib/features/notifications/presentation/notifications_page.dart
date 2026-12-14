import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/booking_flow_assets.dart';
import 'package:venue_booking_app/features/notifications/controllers/notifications_controller.dart';
import 'package:venue_booking_app/features/notifications/models/notification_models.dart';
import 'package:venue_booking_app/features/splash/presentation/widgets/atrium_asset_video.dart';

/// Renter notifications inbox grouped by IST day with unread dots, deep links
/// into booking details/payments, filter chips, and Mark All Read.
class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({
    required this.onBack,
    required this.onOpenBooking,
    required this.onOpenPayment,
    required this.onOpenPreferences,
    super.key,
  });

  final VoidCallback onBack;
  final ValueChanged<String> onOpenBooking;
  final ValueChanged<String> onOpenPayment;
  final VoidCallback onOpenPreferences;

  String _dayBucketLabel(DateTime utcTime) {
    final nowIst = toIstWallClock(DateTime.now().toUtc());
    final dtIst = toIstWallClock(utcTime);
    final today = DateTime(nowIst.year, nowIst.month, nowIst.day);
    final target = DateTime(dtIst.year, dtIst.month, dtIst.day);
    final diffDays = today.difference(target).inDays;
    if (diffDays == 0) return 'Today';
    if (diffDays == 1) return 'Yesterday';
    return formatDateIst(utcTime, includeYear: true);
  }

  String _fallbackTitleForEvent(RenterNotificationItem item) {
    final wire = (item.eventWire ?? '').toLowerCase();
    if (wire.contains('broadcast') || wire.contains('announcement')) {
      return 'Campus announcement';
    }
    if (wire.contains('principal')) {
      return 'Principal review update';
    }
    return switch (item.event) {
      NotificationEvent.bookingRequested => 'Booking request submitted',
      NotificationEvent.needsChanges => 'Changes requested',
      NotificationEvent.approvedPayNow => 'Booking approved — pay now',
      NotificationEvent.rejected => 'Booking request declined',
      NotificationEvent.paymentReceived => 'Payment received',
      NotificationEvent.paymentFailed => 'Payment issue',
      NotificationEvent.holdExpiring => 'Hold expiring soon',
      NotificationEvent.reminder24h => '24-hour event reminder',
      NotificationEvent.reminder2h => '2-hour event reminder',
      NotificationEvent.postEventReview => 'Post-event review',
      NotificationEvent.cancelled => 'Booking cancelled',
      NotificationEvent.refundIssued => 'Refund issued',
      NotificationEvent.depositReleased => 'Security deposit released',
      NotificationEvent.rescheduled => 'Booking rescheduled',
      NotificationEvent.priorityReservationAffected =>
        'Priority reservation update',
      NotificationEvent.invoiceReady => 'GST invoice ready',
      NotificationEvent.requestReceivedStaff ||
      NotificationEvent.callbackRequested ||
      NotificationEvent.requestWaitingTooLong =>
        'Booking update',
    };
  }

  AppIcons _iconForEvent(NotificationEvent ev) => switch (ev) {
        NotificationEvent.bookingRequested ||
        NotificationEvent.requestReceivedStaff =>
          AppIcons.hourglass,
        NotificationEvent.needsChanges => AppIcons.requestChanges,
        NotificationEvent.approvedPayNow => AppIcons.stampApproved,
        NotificationEvent.rejected => AppIcons.stampRejected,
        NotificationEvent.paymentReceived ||
        NotificationEvent.invoiceReady =>
          AppIcons.receipt,
        NotificationEvent.paymentFailed => AppIcons.alert,
        NotificationEvent.holdExpiring ||
        NotificationEvent.reminder24h ||
        NotificationEvent.reminder2h =>
          AppIcons.clock,
        NotificationEvent.postEventReview => AppIcons.star,
        NotificationEvent.cancelled => AppIcons.calendarX,
        NotificationEvent.refundIssued ||
        NotificationEvent.depositReleased =>
          AppIcons.refund,
        NotificationEvent.rescheduled => AppIcons.calendar,
        NotificationEvent.priorityReservationAffected => AppIcons.shieldCheck,
        NotificationEvent.callbackRequested ||
        NotificationEvent.requestWaitingTooLong =>
          AppIcons.phone,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(notificationsControllerProvider);
    final controller = ref.read(notificationsControllerProvider.notifier);
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final visible = state.visibleItems;

    // Group by day label while preserving chronological order
    final grouped = <String, List<RenterNotificationItem>>{};
    for (final item in visible) {
      final bucket = _dayBucketLabel(item.createdAtUtc);
      grouped.putIfAbsent(bucket, () => <RenterNotificationItem>[]).add(item);
    }

    return Scaffold(
      backgroundColor: c.ivory50,
      body: Column(
        children: [
          if (state.isOffline) OfflineBanner(onRetry: controller.loadAll),
          Expanded(
            child: SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints:
                      BoxConstraints(maxWidth: s.renterContentMaxWidth),
                  child: AppPullToRefreshIndicator(
                    onRefresh: controller.loadAll,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(s.lg, s.md, s.lg, s.huge),
                      children: [
                        Row(
                          children: [
                            AppIconButton(
                              icon: AppIcons.back,
                              tooltip: 'Back',
                              onPressed: onBack,
                            ),
                            SizedBox(width: s.xs),
                            Expanded(
                              child: Text('Notifications', style: t.h1),
                            ),
                            AppIconButton(
                              icon: AppIcons.settings,
                              tooltip: 'Notification preferences',
                              onPressed: onOpenPreferences,
                            ),
                          ],
                        ),
                        SizedBox(height: s.md),
                        Row(
                          children: [
                            AppFilterChip(
                              label: 'All (${state.items.length})',
                              selected: !state.unreadOnly,
                              onSelected: (_) => controller.setUnreadOnly(
                                unreadOnly: false,
                              ),
                            ),
                            SizedBox(width: s.xs),
                            AppFilterChip(
                              label: 'Unread (${state.unreadCount})',
                              selected: state.unreadOnly,
                              secondaryBrass: true,
                              onSelected: (_) => controller.setUnreadOnly(
                                unreadOnly: true,
                              ),
                            ),
                            const Spacer(),
                            if (state.unreadCount > 0)
                              AppTextButton(
                                label: 'Mark all read',
                                leadingIcon: AppIcons.checkDouble,
                                onPressed: controller.markAllRead,
                              ),
                          ],
                        ),
                        SizedBox(height: s.lg),
                        if (state.isLoading && state.items.isEmpty) ...[
                          const ApprovalCardSkeleton(),
                          SizedBox(height: s.md),
                          const ApprovalCardSkeleton(),
                        ] else if (state.error != null && state.items.isEmpty)
                          ErrorStateView(
                            failure: state.error,
                            onRetry: controller.loadAll,
                          )
                        else if (visible.isEmpty)
                          EmptyStateView(
                            title: state.unreadOnly
                                ? 'All caught up'
                                : 'No notifications yet',
                            message: state.unreadOnly
                                ? 'You have read all your venue updates and reminders.'
                                : 'Approval updates, payment reminders, and QR pass alerts will appear here.',
                            icon: AppIcons.bell,
                            illustration: AtriumEmptyIllustration(
                              objectAssetPath:
                                  A08Assets.objectCard('brass_desk_bell'),
                              height: 120,
                            ),
                          )
                        else
                          for (final entry in grouped.entries) ...[
                            OpenSection(
                              title: entry.key,
                              showTopRule: entry.key != grouped.keys.first,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Align(
                                    alignment: Alignment.centerLeft,
                                    child: DrawRule(width: 64),
                                  ),
                                  SizedBox(height: s.sm),
                                  for (final item in entry.value) ...[
                                    Material(
                                      color: item.isRead
                                          ? c.surface
                                          : c.saffron100,
                                      borderRadius: r.mdBorder,
                                      child: InkWell(
                                        borderRadius: r.mdBorder,
                                        onTap: () {
                                          controller.markRead(item.id);
                                          final bookingId = item.bookingId;
                                          if (bookingId == null) return;
                                          if (item.event ==
                                              NotificationEvent
                                                  .approvedPayNow) {
                                            onOpenPayment(bookingId);
                                          } else {
                                            onOpenBooking(bookingId);
                                          }
                                        },
                                        child: Container(
                                          decoration: BoxDecoration(
                                            borderRadius: r.mdBorder,
                                            border: Border.all(
                                              color: item.isRead
                                                  ? c.line
                                                  : c.saffron400,
                                            ),
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          child: IntrinsicHeight(
                                            child: Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                if (!item.isRead)
                                                  Container(
                                                    width: 3,
                                                    color: c.saffron400,
                                                  ),
                                                Expanded(
                                                  child: Padding(
                                                    padding:
                                                        EdgeInsets.all(s.md),
                                                    child: Row(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Container(
                                                          width: 40,
                                                          height: 40,
                                                          decoration:
                                                              BoxDecoration(
                                                            color: item.isRead
                                                                ? c.ivory100
                                                                : c.navy900,
                                                            borderRadius:
                                                                r.smBorder,
                                                          ),
                                                          child: Center(
                                                            child: AppIcon(
                                                              _iconForEvent(
                                                                item.event,
                                                              ),
                                                              size: 18,
                                                              color: item.isRead
                                                                  ? (c.isDark
                                                                      ? c.saffron400
                                                                      : c.navy900)
                                                                  : c.saffron400,
                                                            ),
                                                          ),
                                                        ),
                                                        SizedBox(width: s.md),
                                                        Expanded(
                                                          child: Column(
                                                            crossAxisAlignment:
                                                                CrossAxisAlignment
                                                                    .start,
                                                            children: [
                                                              Row(
                                                                children: [
                                                                  if (!item
                                                                      .isRead) ...[
                                                                    Container(
                                                                      width: 7,
                                                                      height: 7,
                                                                      margin: EdgeInsets
                                                                          .only(
                                                                        right: s
                                                                            .xs,
                                                                      ),
                                                                      decoration:
                                                                          BoxDecoration(
                                                                        color: c
                                                                            .saffron400,
                                                                        shape: BoxShape
                                                                            .circle,
                                                                      ),
                                                                    ),
                                                                  ],
                                                                  Expanded(
                                                                    child: Text(
                                                                      item.title
                                                                              .isNotEmpty
                                                                          ? item
                                                                              .title
                                                                          : _fallbackTitleForEvent(
                                                                              item,
                                                                            ),
                                                                      style: item.isRead
                                                                          ? t.body
                                                                              .semibold
                                                                          : t.bodyLarge
                                                                              .semibold,
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                              SizedBox(
                                                                height: s.xxs,
                                                              ),
                                                              Text(
                                                                item.body,
                                                                style: t.body
                                                                    .withColor(
                                                                  c.inkMuted,
                                                                ),
                                                              ),
                                                              SizedBox(
                                                                height: s.xs,
                                                              ),
                                                              Row(
                                                                children: [
                                                                  Text(
                                                                    formatRelativeTime(
                                                                      item.createdAtUtc,
                                                                    ),
                                                                    style: t
                                                                        .caption,
                                                                  ),
                                                                  if (item.bookingReference !=
                                                                      null) ...[
                                                                    SizedBox(
                                                                      width:
                                                                          s.sm,
                                                                    ),
                                                                    Text(
                                                                      item.bookingReference!,
                                                                      style: t
                                                                          .caption
                                                                          .semibold
                                                                          .tabular
                                                                          .withColor(
                                                                        c.saffronInk,
                                                                      ),
                                                                    ),
                                                                  ],
                                                                ],
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                        if (item.bookingId !=
                                                            null)
                                                          AppIcon(
                                                            AppIcons
                                                                .chevronRight,
                                                            size: 18,
                                                            color: c.inkMuted,
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    SizedBox(height: s.sm),
                                  ],
                                ],
                              ),
                            ),
                            SizedBox(height: s.md),
                          ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
