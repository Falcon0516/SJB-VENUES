import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/booking_flow_assets.dart';
import 'package:venue_booking_app/features/notifications/controllers/notifications_controller.dart';
import 'package:venue_booking_app/features/notifications/models/notification_models.dart';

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
                  constraints: BoxConstraints(maxWidth: s.renterContentMaxWidth),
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
                            illustration: ArchFrame(
                              showBrassBorder: true,
                              child: SizedBox(
                                width: 96,
                                height: 112,
                                child: A08DecorAssetImage(
                                  assetPath:
                                      A08Assets.objectCard('brass_desk_bell'),
                                  fallbackIcon: AppIcons.bell,
                                ),
                              ),
                            ),
                          )
                        else
                          for (final entry in grouped.entries) ...[
                            OpenSection(
                              title: entry.key,
                              showTopRule: entry.key != grouped.keys.first,
                              child: Column(
                                children: [
                                  for (final item in entry.value) ...[
                                    Material(
                                      color: item.isRead
                                          ? c.surface
                                          : c.ivory100,
                                      borderRadius: r.mdBorder,
                                      child: InkWell(
                                        borderRadius: r.mdBorder,
                                        onTap: () {
                                          controller.markRead(item.id);
                                          final bookingId = item.bookingId;
                                          if (bookingId == null) return;
                                          if (item.event ==
                                              NotificationEvent.approvedPayNow) {
                                            onOpenPayment(bookingId);
                                          } else {
                                            onOpenBooking(bookingId);
                                          }
                                        },
                                        child: Container(
                                          padding: EdgeInsets.all(s.md),
                                          decoration: BoxDecoration(
                                            borderRadius: r.mdBorder,
                                            border: Border.all(
                                              color: item.isRead
                                                  ? c.line
                                                  : c.brass500,
                                            ),
                                          ),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Container(
                                                width: 40,
                                                height: 40,
                                                decoration: BoxDecoration(
                                                  color: item.isRead
                                                      ? c.ivory100
                                                      : c.navy900,
                                                  borderRadius: r.smBorder,
                                                ),
                                                child: Center(
                                                  child: AppIcon(
                                                    _iconForEvent(item.event),
                                                    size: 18,
                                                    color: item.isRead
                                                        ? c.navy900
                                                        : c.brass500,
                                                  ),
                                                ),
                                              ),
                                              SizedBox(width: s.md),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        if (!item.isRead) ...[
                                                          Container(
                                                            width: 7,
                                                            height: 7,
                                                            margin:
                                                                EdgeInsets.only(
                                                              right: s.xs,
                                                            ),
                                                            decoration:
                                                                BoxDecoration(
                                                              color: c.brass500,
                                                              shape: BoxShape
                                                                  .circle,
                                                            ),
                                                          ),
                                                        ],
                                                        Expanded(
                                                          child: Text(
                                                            item.title,
                                                            style: item.isRead
                                                                ? t.body
                                                                    .semibold
                                                                : t.bodyLarge
                                                                    .semibold,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    SizedBox(height: s.xxs),
                                                    Text(
                                                      item.body,
                                                      style: t.body.withColor(
                                                        c.inkMuted,
                                                      ),
                                                    ),
                                                    SizedBox(height: s.xs),
                                                    Row(
                                                      children: [
                                                        Text(
                                                          formatRelativeTime(
                                                            item.createdAtUtc,
                                                          ),
                                                          style: t.caption,
                                                        ),
                                                        if (item
                                                                .bookingReference !=
                                                            null) ...[
                                                          SizedBox(width: s.sm),
                                                          Text(
                                                            item.bookingReference!,
                                                            style: t.caption
                                                                .semibold
                                                                .tabular
                                                                .withColor(
                                                                  c.brass500,
                                                                ),
                                                          ),
                                                        ],
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              if (item.bookingId != null)
                                                AppIcon(
                                                  AppIcons.chevronRight,
                                                  size: 18,
                                                  color: c.inkMuted,
                                                ),
                                            ],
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
