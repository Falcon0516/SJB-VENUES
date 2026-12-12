import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/booking_flow_assets.dart';
import 'package:venue_booking_app/features/splash/presentation/widgets/atrium_asset_video.dart';

/// Confirmation screen shown after submitting a request-mode venue booking.
class BookingSubmittedPage extends StatelessWidget {
  const BookingSubmittedPage({
    required this.booking,
    required this.onViewBooking,
    required this.onBackToExplore,
    super.key,
  });

  final BookingDetailDto booking;
  final VoidCallback onViewBooking;
  final VoidCallback onBackToExplore;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final summary = booking.summary;

    return Scaffold(
      backgroundColor: c.ivory50,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(s.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: SizedBox(
                      width: 184,
                      height: 156,
                      child: ArchFrame(
                        showBrassBorder: true,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            AtriumAssetVideoPlayer(
                              assetPath:
                                  'assets/videos/confirmation_atrium_glow.mp4',
                              poster: Image(
                                image: AppDecorAssets.navyPlaster.cardImage(),
                                fit: BoxFit.cover,
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.all(s.md),
                              child: A08DecorAssetImage(
                                assetPath:
                                    A08Assets.objectCard('wax_brass_seal'),
                                fallbackIcon: AppIcons.stampApproved,
                                darkSurface: true,
                                semanticLabel: 'Request sent confirmation seal',
                              ),
                            ),
                            Positioned(
                              right: s.xs,
                              bottom: s.xs,
                              width: 44,
                              height: 44,
                              child: A08DecorAssetImage(
                                assetPath: A08Assets.objectCard('pass_card'),
                                fallbackIcon: AppIcons.ticketPass,
                                darkSurface: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: s.lg),
                  Text(
                    'Your request has been sent to the administration office',
                    style: t.h1,
                  ),
                  SizedBox(height: s.xs),
                  const DrawRule(),
                  SizedBox(height: s.sm),
                  Text(
                    'You pay only after the office reviews availability and approves your booking.',
                    style: t.bodyLarge.withColor(c.inkMuted),
                  ),
                  SizedBox(height: s.lg),
                  LinenCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('BOOKING REFERENCE', style: t.overline),
                                  SizedBox(height: s.xxs),
                                  Text(
                                    summary.referenceCode,
                                    style: t.h2.tabular,
                                  ),
                                ],
                              ),
                            ),
                            BookingStatusPill(status: summary.status),
                          ],
                        ),
                        SizedBox(height: s.md),
                        Divider(color: c.line, height: 1),
                        SizedBox(height: s.md),
                        Text(summary.venueName, style: t.h3),
                        SizedBox(height: s.xxs),
                        Text(
                          formatDateTimeRangeIst(
                            summary.startsAtUtc,
                            summary.endsAtUtc,
                          ),
                          style: t.body.tabular.withColor(c.inkMuted),
                        ),
                        SizedBox(height: s.xs),
                        Text(
                          'Estimated total: ${formatInrFromPaise(summary.totalPayablePaise)}',
                          style: t.body.semibold.tabular
                              .withColor(c.isDark ? c.brass500 : c.navy900),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: s.lg),
                  Container(
                    padding: EdgeInsets.all(s.lg),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: r.mdBorder,
                      border: Border.all(color: c.line),
                    ),
                    child: TimelineProgress(
                      steps: [
                        TimelineStepData(
                          title: 'Request submitted',
                          subtitle:
                              'Logged for ${summary.venueName} (${summary.referenceCode}).',
                          timestamp: formatTimeIst(summary.createdAtUtc),
                          status: TimelineStepStatus.completed,
                        ),
                        TimelineStepData(
                          title: summary.needsPrincipal
                              ? 'Administration & Principal review'
                              : 'Administration review',
                          subtitle: 'Typically completed within 48 hours.',
                          status: TimelineStepStatus.active,
                        ),
                        const TimelineStepData(
                          title: 'Pay after approval',
                          subtitle:
                              'Complete payment within the approval payment window.',
                          status: TimelineStepStatus.upcoming,
                        ),
                        const TimelineStepData(
                          title: 'QR campus entry pass & GST invoice',
                          subtitle: 'Issued immediately once payment is captured.',
                          status: TimelineStepStatus.upcoming,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: s.xl),
                  AppPrimaryButton(
                    label: 'View booking',
                    leadingIcon: AppIcons.bookings,
                    expanded: true,
                    onPressed: onViewBooking,
                  ),
                  SizedBox(height: s.sm),
                  AppSecondaryButton(
                    label: 'Back to Explore',
                    leadingIcon: AppIcons.explore,
                    expanded: true,
                    onPressed: onBackToExplore,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
