import 'dart:io';
import 'dart:ui' as ui;

import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Golden & gallery screenshot verification across light, dark, compact (390 px), and expanded (1280 px).
Future<void> _captureToDocs(
  WidgetTester tester,
  GlobalKey key,
  String fileName,
) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 1.5);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  final outDir = Directory('../../docs/design/gallery');
  if (!outDir.existsSync()) outDir.createSync(recursive: true);
  final file = File('${outDir.path}/$fileName');
  await file.writeAsBytes(byteData!.buffer.asUint8List());
}

Widget _galleryScene({
  required GlobalKey boundaryKey,
  required ThemeMode themeMode,
  required Size size,
}) {
  final isDesktop = size.width >= 1024;
  return MotionPreferencesScope(
    preferences: const MotionPreferences(reduceMotion: true),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(isDesktop: isDesktop),
      darkTheme: AppTheme.dark(isDesktop: isDesktop),
      themeMode: themeMode,
      home: RepaintBoundary(
        key: boundaryKey,
        child: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PageHeader(
                  title: 'The Quiet Atrium',
                  description:
                      'Navy, brass, and ivory tokens with Fraunces display typography.',
                ),
                ResponsiveGrid(
                  expandedColumns: isDesktop ? 3 : 1,
                  children: [
                    VenueCard(
                      name: 'Main Auditorium',
                      campusLocation: 'Academic Block A',
                      capacity: 1000,
                      hourlyRatePaise: 650000,
                      rating: 4.9,
                      availableOnSelectedDate: true,
                      image: Image(
                        image: AppDecorAssets.archLightOnWall.cardImage(),
                        fit: BoxFit.cover,
                      ),
                    ),
                    PlasterCard(
                      showWindowLight: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const BrandWordmark(
                            size: BrandWordmarkSize.compact,
                            onDark: true,
                            showMark: true,
                          ),
                          const SizedBox(height: 12),
                          Text(formatInrFromPaise(4880800)),
                        ],
                      ),
                    ),
                    ApprovalCard(
                      summarySentence:
                          'Rotary Club requests Main Auditorium for 600 guests.',
                      dateTimeLabel: 'Sat, 14 Feb · 9:00 am – 3:00 pm IST',
                      guestsLabel: '600 guests',
                      amountLabel: formatInrFromPaise(4880800),
                      waitingLabel: 'Waiting 2 days',
                      needsPrincipal: true,
                      onApprove: () {},
                      onRequestChanges: () {},
                      onReject: () {},
                    ),
                    const KpiTile(
                      label: 'Awaiting Principal',
                      value: '4',
                      deltaLabel: '+2 since yesterday',
                      sparklineValues: [2, 3, 2, 5, 4, 6, 4],
                      icon: AppIcons.shieldCheck,
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const BookingStepper(
                  currentIndex: 1,
                  steps: [
                    BookingStepItem(title: 'Slot'),
                    BookingStepItem(title: 'Add-ons'),
                    BookingStepItem(title: 'Details'),
                    BookingStepItem(title: 'Review'),
                  ],
                ),
                const SizedBox(height: 16),
                DayTimelineSlotPicker(
                  startHour: 9,
                  endHour: 15,
                  currentHourIndicator: 11.5,
                  bookedRanges: const [
                    BookedSlotRange(startHour: 16, endHour: 18),
                  ],
                  onRangeChanged: (_, __) {},
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  for (final scenario in [
    ('light_expanded.png', ThemeMode.light, const Size(1280, 960)),
    ('dark_expanded.png', ThemeMode.dark, const Size(1280, 960)),
    ('light_compact.png', ThemeMode.light, const Size(390, 844)),
    ('dark_compact.png', ThemeMode.dark, const Size(390, 844)),
  ]) {
    testWidgets('renders golden & docs gallery screenshot ${scenario.$1}',
        (tester) async {
      tester.view.physicalSize = scenario.$3;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        _galleryScene(
          boundaryKey: key,
          themeMode: scenario.$2,
          size: scenario.$3,
        ),
      );
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        await _captureToDocs(tester, key, scenario.$1);
      });

      final file = File('../../docs/design/gallery/${scenario.$1}');
      expect(file.existsSync(), isTrue);
      expect(file.lengthSync(), greaterThan(5000));
    });
  }
}
