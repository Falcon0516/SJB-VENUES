import 'dart:io';

import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(
  Widget child, {
  ThemeMode mode = ThemeMode.light,
  bool isDesktop = false,
  bool reduceMotion = false,
  double textScale = 1,
}) {
  return MotionPreferencesScope(
    preferences: MotionPreferences(reduceMotion: reduceMotion),
    child: MaterialApp(
      theme: AppTheme.light(isDesktop: isDesktop),
      darkTheme: AppTheme.dark(isDesktop: isDesktop),
      themeMode: mode,
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: inner ?? const SizedBox.shrink(),
      ),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  test('all 155 SVG icon files exist on disk and are valid SVG XML', () {
    for (final icon in AppIcons.values) {
      final file = File(icon.assetPath);
      expect(file.existsSync(), isTrue, reason: 'Missing ${icon.assetPath}');
      final text = file.readAsStringSync();
      expect(text, contains('<svg'));
      expect(text, contains('viewBox="0 0 24 24"'));
    }
    expect(AppIcons.values.length, greaterThanOrEqualTo(150));
  });

  testWidgets('buttons and icon buttons meet 48 px minimum touch targets',
      (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      _wrap(
        Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 12,
            children: [
              AppPrimaryButton(
                label: 'Approve',
                onPressed: () => tapped++,
              ),
              AppSecondaryButton(
                label: 'Request changes',
                onPressed: () => tapped++,
              ),
              AppIconButton(
                icon: AppIcons.bell,
                tooltip: 'Notifications',
                badgeCount: 2,
                onPressed: () => tapped++,
              ),
            ],
          ),
        ),
      ),
    );

    for (final finder in [
      find.byType(AppPrimaryButton),
      find.byType(AppSecondaryButton),
      find.byType(AppIconButton),
    ]) {
      final size = tester.getSize(finder);
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
    }

    await tester.tap(find.text('Approve'));
    await tester.pump();
    expect(tapped, 1);
  });

  testWidgets('OTP six-box handles full paste and triggers onCompleted',
      (tester) async {
    String? completed;
    await tester.pumpWidget(
      _wrap(
        Padding(
          padding: const EdgeInsets.all(16),
          child: AppOtpInput(
            onCompleted: (code) => completed = code,
            onResend: () {},
          ),
        ),
      ),
    );

    final firstField = find.byType(TextField).first;
    await tester.enterText(firstField, '123456');
    await tester.pump();
    expect(completed, '123456');
  });

  testWidgets('DayTimelineSlotPicker snaps updates via accessible dropdowns',
      (tester) async {
    double start = 9;
    double end = 12;
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: DayTimelineSlotPicker(
              startHour: start,
              endHour: end,
              bookedRanges: const [
                BookedSlotRange(startHour: 15, endHour: 17),
              ],
              onRangeChanged: (s, e) => setState(() {
                start = s;
                end = e;
              }),
            ),
          ),
        ),
      ),
    );

    expect(find.text('9:00 am to 12:00 pm IST'), findsOneWidget);
    expect(find.text('3 hours'), findsWidgets);
  });

  testWidgets('MonthCalendar selects date and shows availability dots',
      (tester) async {
    var selected = DateTime(2026, 2, 14);
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: MonthCalendar(
              selectedDate: selected,
              onDateSelected: (d) => setState(() => selected = d),
              availabilityByDay: {
                DateTime(2026, 2, 15): DayAvailabilityKind.available,
                DateTime(2026, 2, 16): DayAvailabilityKind.unavailable,
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('15'));
    await tester.pump();
    expect(selected.day, 15);
  });

  testWidgets('SplashSequence supports reduce-motion and skip callback',
      (tester) async {
    var completed = false;
    await tester.pumpWidget(
      _wrap(
        SplashSequence(
          onComplete: () => completed = true,
        ),
        reduceMotion: true,
      ),
    );
    await tester.pump();
    expect(find.text('SJB Venue Hub'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pump();
    expect(completed, isTrue);
  });

  testWidgets('ApprovalCard and PriceBreakdown render cleanly at 2.0x text scale',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              ApprovalCard(
                summarySentence:
                    'Rotary Club requests Main Auditorium on Sat, 14 Feb for 600 guests.',
                dateTimeLabel: 'Sat, 14 Feb · 6 hours',
                guestsLabel: '600 guests',
                amountLabel: formatInrFromPaise(4880800),
                waitingLabel: 'Waiting 2 days',
                needsPrincipal: true,
                onApprove: () {},
                onRequestChanges: () {},
                onReject: () {},
              ),
              const SizedBox(height: 16),
              const PriceBreakdown(
                items: [
                  PriceLineItemData(
                    label: 'Rental',
                    amountPaise: 3000000,
                  ),
                ],
                depositPaise: 500000,
                totalPaise: 4880800,
                animateTotal: false,
              ),
            ],
          ),
        ),
        textScale: 2,
      ),
    );

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('KpiTile, BookingPassQrCard, ArchFrame, and StaffDataTable render in light and dark mode',
      (tester) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const KpiTile(
                  label: 'Gross revenue (MTD)',
                  value: '₹4,82,500',
                  numericValue: 48250000,
                  formatter: formatInrFromPaise,
                  deltaLabel: '+22% vs last month',
                  sparklineValues: [12, 18, 25, 31, 48],
                  icon: AppIcons.rupee,
                ),
                const SizedBox(height: 16),
                const BookingPassQrCard(
                  referenceCode: 'VH-2026-0413',
                  qrPayload: 'SJB-PASS:VH-2026-0413:bk-002',
                  venueName: 'SJBIT Gallery',
                  eventName: 'Architecture Expo',
                  dateRangeLabel: 'Sat, 14 Feb · 9:00 am to 5:00 pm IST',
                  guestsLabel: '130 guests',
                ),
                const SizedBox(height: 16),
                ArchFrame(
                  aspectRatio: 3 / 2,
                  showBrassBorder: true,
                  child: Image(
                    image: AppDecorAssets.archLightOnWall.cardImage(),
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 16),
                StaffDataTable<String>(
                  rows: const ['VH-2026-0412', 'VH-2026-0413'],
                  onRowOpen: (_) {},
                  columns: [
                    StaffTableColumn(
                      label: 'Ref',
                      cellBuilder: (_, r) => Text(r),
                    ),
                  ],
                ),
              ],
            ),
          ),
          mode: mode,
          isDesktop: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('VH-2026-0413'), findsWidgets);
    }
  });

  testWidgets('All motion primitives respect reduce-motion and dispose cleanly',
      (tester) async {
    for (final reduce in [false, true]) {
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const DrawRing(size: 56),
                const AnimatedCheck(size: 64),
                const DrawRule(width: 100),
                const FlipCounter(value: 25),
                const CountUp(value: 3712500, formatter: formatInrFromPaise),
                const Sparkline(values: [1, 3, 2, 5, 4]),
                const MatchGauge(percentage: 94),
                const KenBurns(
                  playing: false,
                  child: SizedBox(width: 120, height: 80),
                ),
                const StaggeredList(
                  children: [
                    Text('Step one'),
                    Text('Step two'),
                  ],
                ),
                const TiltCard(
                  child: SizedBox(width: 120, height: 60),
                ),
                const TimelineProgress(
                  steps: [
                    TimelineStepData(
                      title: 'Submitted',
                      status: TimelineStepStatus.completed,
                    ),
                    TimelineStepData(
                      title: 'Principal review',
                      status: TimelineStepStatus.active,
                    ),
                  ],
                ),
                SizedBox(
                  height: 240,
                  child: AdaptiveScaffold(
                    destinations: const [
                      AdaptiveNavDestination(
                        icon: AppIcons.explore,
                        label: 'Explore',
                      ),
                      AdaptiveNavDestination(
                        icon: AppIcons.bookings,
                        label: 'Bookings',
                      ),
                    ],
                    selectedIndex: 0,
                    onDestinationSelected: (_) {},
                    body: const SizedBox(height: 120),
                  ),
                ),
              ],
            ),
          ),
          reduceMotion: reduce,
        ),
      );
      await tester.pump(const Duration(milliseconds: 750));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
      'StatusPill, StickyPriceBar, ApprovalCardSkeleton, and desktop top bar never overflow at 2.0x text scale',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      _wrap(
        Column(
          children: [
            const SizedBox(
              width: 100,
              child: StatusPill(
                label: 'Awaiting Principal approval',
                tone: StatusTone.warning,
              ),
            ),
            const SizedBox(
              width: 240,
              child: ApprovalCardSkeleton(),
            ),
            StickyPriceBar(
              dateLabel: 'Sat, 14 Feb · 9:00 am to 5:00 pm IST',
              totalPaise: 4880800,
              caption: 'incl. GST + refundable deposit',
              ctaLabel: 'Continue to review',
              onCtaPressed: () {},
            ),
          ],
        ),
        textScale: 2,
        reduceMotion: true,
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1024, 768);
    await tester.pumpWidget(
      _wrap(
        AdaptiveScaffold(
          destinations: const [
            AdaptiveNavDestination(icon: AppIcons.explore, label: 'Explore Venues'),
            AdaptiveNavDestination(icon: AppIcons.bookings, label: 'My Bookings'),
            AdaptiveNavDestination(icon: AppIcons.customise, label: 'AI Customiser'),
            AdaptiveNavDestination(icon: AppIcons.help, label: 'Campus Support'),
          ],
          selectedIndex: 0,
          onDestinationSelected: (_) {},
          topActions: [
            AppPrimaryButton(label: 'Sign in', onPressed: () {}),
          ],
          body: const SizedBox.expand(),
        ),
        isDesktop: true,
        textScale: 2,
        reduceMotion: true,
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });
}
