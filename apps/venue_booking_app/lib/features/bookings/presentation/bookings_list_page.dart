import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/booking_flow_assets.dart';
import 'package:venue_booking_app/features/bookings/controllers/bookings_controller.dart';
import 'package:venue_booking_app/features/bookings/models/booking_extras.dart';
import 'package:venue_booking_app/features/bookings/presentation/widgets/bookings_calendar_view.dart';
import 'package:venue_booking_app/features/splash/presentation/widgets/atrium_asset_video.dart';

/// Renter bookings overview with Upcoming Event header, status tabs,
/// List | Calendar toggle, pull-to-refresh, pagination, and per-tab empty states.
class BookingsListPage extends ConsumerWidget {
  const BookingsListPage({
    required this.onOpenBooking,
    required this.onExploreVenues,
    super.key,
  });

  final ValueChanged<String> onOpenBooking;
  final VoidCallback onExploreVenues;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(bookingsListControllerProvider);
    final controller = ref.read(bookingsListControllerProvider.notifier);
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final upcoming = state.nextUpcomingEvent;
    final paged = state.pagedItems;
    final filteredTotal = state.filteredItems.length;

    return Material(
      color: c.ivory50,
      child: Column(
        children: [
          if (state.isOffline) OfflineBanner(onRetry: controller.refresh),
          Expanded(
            child: AppPullToRefreshIndicator(
              onRefresh: controller.refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(s.lg, s.lg, s.lg, s.huge),
                children: [
                  const PageHeader(
                    title: 'Your bookings',
                    description:
                        'Track approvals, complete payments, and access offline QR passes.',
                  ),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: DrawRule(width: 80),
                  ),
                  SizedBox(height: s.md),
                  if (upcoming != null) ...[
                    ClipRRect(
                      borderRadius: context.radii.mdBorder,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            height: 3,
                            decoration: const BoxDecoration(
                              gradient: AppColors.gradKesari,
                            ),
                          ),
                          UpcomingEventCard(
                            venueName: upcoming.venueName,
                            eventTitle: upcoming.eventName,
                            dateRangeLabel: formatDateTimeRangeIst(
                              upcoming.startsAtUtc,
                              upcoming.endsAtUtc,
                            ),
                            countdownLabel:
                                formatRelativeTime(upcoming.startsAtUtc),
                            status: upcoming.status,
                            thumbnail: upcoming.venueThumbUrl == null
                                ? null
                                : SjbNetworkImage(url: upcoming.venueThumbUrl!),
                            onTap: () => onOpenBooking(upcoming.id),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: s.lg),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: AppTabs(
                          tabs: BookingTab.values.map((e) => e.label).toList(),
                          selectedIndex:
                              BookingTab.values.indexOf(state.selectedTab),
                          onSelected: (idx) =>
                              controller.setTab(BookingTab.values[idx]),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: s.md),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 280),
                      child: AppSegmentedControl<BookingViewMode>(
                        segments: const {
                          BookingViewMode.list: 'List',
                          BookingViewMode.calendar: 'Calendar',
                        },
                        selected: state.viewMode,
                        onChanged: controller.setViewMode,
                      ),
                    ),
                  ),
                  SizedBox(height: s.lg),
                  if (state.isLoading && state.items.isEmpty)
                    Column(
                      children: [
                        const ApprovalCardSkeleton(),
                        SizedBox(height: s.md),
                        const ApprovalCardSkeleton(),
                      ],
                    )
                  else if (state.error != null && state.items.isEmpty)
                    if (state.error is ForbiddenFailure)
                      ForbiddenStateView(onBack: onExploreVenues)
                    else
                      ErrorStateView(
                        failure: state.error,
                        onRetry: controller.refresh,
                      )
                  else if (state.viewMode == BookingViewMode.calendar)
                    BookingsCalendarView(
                      bookings: state.items,
                      selectedDay: state.selectedCalendarDay,
                      onDaySelected: controller.selectCalendarDay,
                      onOpenBooking: onOpenBooking,
                    )
                  else if (paged.isEmpty)
                    _TabEmptyState(
                      tab: state.selectedTab,
                      onExplore: onExploreVenues,
                    )
                  else ...[
                    for (var i = 0; i < paged.length; i++) ...[
                      _BookingListCard(
                        booking: paged[i],
                        onTap: () => onOpenBooking(paged[i].id),
                      ),
                      if (i < paged.length - 1) SizedBox(height: s.sm),
                    ],
                    if (state.hasMore) ...[
                      SizedBox(height: s.md),
                      PaginationFooter(
                        showingLabel:
                            'Showing ${paged.length} of $filteredTotal bookings',
                        hasNext: true,
                        onNext: controller.loadMore,
                      ),
                    ] else if (filteredTotal > 0) ...[
                      SizedBox(height: s.sm),
                      Text(
                        'Showing all ${formatPlural(filteredTotal, 'booking')}',
                        style: t.caption.tabular.withColor(c.inkMuted),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BookingListCard extends StatelessWidget {
  const _BookingListCard({
    required this.booking,
    required this.onTap,
  });

  final BookingSummaryDto booking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final isNeedsChanges = booking.status == BookingStatus.needsChanges;
    return Material(
      color: isNeedsChanges ? c.warningSoft.withValues(alpha: 0.45) : c.surface,
      borderRadius: r.mdBorder,
      child: InkWell(
        onTap: onTap,
        borderRadius: r.mdBorder,
        child: Container(
          padding: EdgeInsets.all(s.md),
          decoration: BoxDecoration(
            borderRadius: r.mdBorder,
            border: Border.all(
              color: isNeedsChanges ? c.warning : c.line,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: c.navy900,
                  borderRadius: r.smBorder,
                ),
                clipBehavior: Clip.antiAlias,
                child: booking.venueThumbUrl != null
                    ? SjbNetworkImage(url: booking.venueThumbUrl!)
                    : Center(
                        child: AppIcon(
                          AppIcons.auditorium,
                          size: 26,
                          color: c.onNavy,
                        ),
                      ),
              ),
              SizedBox(width: s.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: s.xs,
                      runSpacing: s.xxs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          booking.referenceCode,
                          style: t.caption.semibold.tabular,
                        ),
                        BookingStatusPill(status: booking.status),
                      ],
                    ),
                    SizedBox(height: s.xxs),
                    Text(
                      booking.eventName,
                      style: t.bodyLarge.semibold,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      booking.venueName,
                      style: t.body.withColor(c.inkMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: s.xxs),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            formatDateTimeRangeIst(
                              booking.startsAtUtc,
                              booking.endsAtUtc,
                            ),
                            style: t.caption.tabular,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        SizedBox(width: s.sm),
                        Text(
                          formatInrFromPaise(booking.totalPayablePaise),
                          style: t.body.semibold.tabular
                              .withColor(c.isDark ? c.brass500 : c.navy900),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabEmptyState extends StatelessWidget {
  const _TabEmptyState({
    required this.tab,
    required this.onExplore,
  });

  final BookingTab tab;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    final (title, msg, objectName, icon) = switch (tab) {
      BookingTab.upcoming => (
          'No upcoming events',
          'Once a request is approved and paid, your confirmed entry pass appears here.',
          'calendar_block',
          AppIcons.calendarCheck,
        ),
      BookingTab.pending => (
          'No pending requests',
          'You do not have any requests awaiting administration review right now.',
          'hourglass_brass',
          AppIcons.hourglass,
        ),
      BookingTab.past => (
          'No past events yet',
          'Completed campus bookings and receipts are archived here for your records.',
          'tidy_tray',
          AppIcons.history,
        ),
      BookingTab.cancelled => (
          'No cancelled bookings',
          'Cancelled or declined requests will appear here along with refund details.',
          'folder_ribbon',
          AppIcons.calendarX,
        ),
    };

    return EmptyStateView(
      title: title,
      message: msg,
      icon: icon,
      illustration: AtriumEmptyIllustration(
        objectAssetPath: A08Assets.objectCard(objectName),
        height: 120,
      ),
      actionLabel: tab == BookingTab.upcoming ? 'Explore venues' : null,
      onAction: tab == BookingTab.upcoming ? onExplore : null,
    );
  }
}
