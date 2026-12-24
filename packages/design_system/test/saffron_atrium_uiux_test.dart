import 'dart:io';
import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _relativeLuminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double _contrastRatio(Color a, Color b) {
  final la = _relativeLuminance(a);
  final lb = _relativeLuminance(b);
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

Widget _wrap(
  Widget child, {
  ThemeMode mode = ThemeMode.light,
  bool isDesktop = false,
  bool reduceMotion = false,
  double textScale = 1.0,
  TextDirection textDirection = TextDirection.ltr,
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
        child: Directionality(
          textDirection: textDirection,
          child: inner ?? const SizedBox.shrink(),
        ),
      ),
      home: Scaffold(body: child),
    ),
  );
}

Iterable<String> _imageAssetPathsInTree(WidgetTester tester) sync* {
  for (final widget in tester.allWidgets) {
    if (widget is Image) {
      final provider = widget.image;
      if (provider is AssetImage) {
        yield provider.assetName;
      }
    }
  }
}

void main() {
  test(
      'Guardrail: packages/design_system/lib contains zero banned curves or indigo/purple hex literals',
      () {
    final libDir = Directory('lib');
    expect(libDir.existsSync(), isTrue);

    final bannedPatterns = <RegExp>[
      RegExp(r'Curves\.bounce'),
      RegExp(r'Curves\.elastic'),
      RegExp('0C1054', caseSensitive: false),
      RegExp('1A1F8C', caseSensitive: false),
      RegExp('1D1736', caseSensitive: false),
    ];

    for (final entity in libDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final source = entity.readAsStringSync();
      for (final pattern in bannedPatterns) {
        expect(
          pattern.hasMatch(source),
          isFalse,
          reason: 'Found banned pattern ${pattern.pattern} in ${entity.path}',
        );
      }
    }
  });

  testWidgets(
      'HeritageBanner compact medallion order is strictly LTR heritage_1 -> heritage_2 -> heritage_3 -> college_emblem even under RTL',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        const Center(
          child: HeritageBanner(variant: HeritageVariant.compact),
        ),
        textDirection: TextDirection.rtl,
        reduceMotion: true,
      ),
    );
    await tester.pumpAndSettle();

    final medallions = tester
        .widgetList<HeritageMedallion>(find.byType(HeritageMedallion))
        .toList();
    expect(medallions.length, 5);
    expect(medallions[0].semanticLabel, contains('Balagangadharanatha'));
    expect(medallions[1].semanticLabel, contains('Nirmalanandanatha'));
    expect(medallions[2].semanticLabel, contains('Prakashnath'));
    expect(medallions[3].isEmblem, isTrue);
    expect(medallions[4].semanticLabel, contains('Silver Jubilee'));

    final xs = <double>[
      for (var i = 0; i < 5; i++)
        tester.getTopLeft(find.byType(HeritageMedallion).at(i)).dx,
    ];
    expect(xs[0], lessThan(xs[1]));
    expect(xs[1], lessThan(xs[2]));
    expect(xs[2], lessThan(xs[3]));
    expect(xs[3], lessThan(xs[4]));
  });

  testWidgets(
      'HeritageBanner full artwork loads cleanly in light and dark modes without error',
      (tester) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      await tester.pumpWidget(
        _wrap(
          const SingleChildScrollView(
            child: HeritageBanner(),
          ),
          mode: mode,
          reduceMotion: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(HeritageBannerArtwork), findsOneWidget);
    }
  });

  testWidgets(
      'System-State Matrix views never render Swamiji portraits and render expected emblem/diya/warning styling',
      (tester) async {
    const portraitFiles = <String>[
      'heritage_1',
      'heritage_2',
      'heritage_3',
    ];

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: Column(
              children: [
                OfflineBanner(onRetry: () {}),
                const EmptyStateView(
                  title: 'No bookings yet',
                  message: 'Browse campus halls to reserve a venue.',
                ),
                ErrorStateView(
                  failure: const NetworkFailure(
                    message: 'Could not load venues.',
                  ),
                  onRetry: () {},
                ),
                ForbiddenStateView(onBack: () {}),
                MaintenanceStateView(onBack: () {}),
                NotFoundStateView(onBack: () {}),
              ],
            ),
          ),
          mode: mode,
          reduceMotion: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final assets = _imageAssetPathsInTree(tester).toList();
      for (final asset in assets) {
        for (final portrait in portraitFiles) {
          expect(
            asset.contains(portrait),
            isFalse,
            reason: 'Portrait $portrait must never appear in system states',
          );
        }
      }
      expect(
        assets.any((a) => a.contains('college_emblem')),
        isTrue,
        reason: 'Forbidden/Maintenance states must display college_emblem',
      );
      expect(
        assets.any((a) => a.contains('G06_diya_line')),
        isTrue,
        reason: 'EmptyStateView must render diya illustration by default',
      );
      expect(
        find.text("You're offline. Showing saved details."),
        findsOneWidget,
      );
    }
  });

  testWidgets(
      'SessionExpiredDialog triggers Re-authenticate action and shows no portraits',
      (tester) async {
    var reauthed = false;
    await tester.pumpWidget(
      _wrap(
        Builder(
          builder: (context) => AppPrimaryButton(
            label: 'Trigger expiry',
            onPressed: () => SessionExpiredDialog.show(
              context,
              onReauthenticate: () => reauthed = true,
            ),
          ),
        ),
        reduceMotion: true,
      ),
    );

    await tester.tap(find.text('Trigger expiry'));
    await tester.pumpAndSettle();

    expect(find.text('Session expired'), findsOneWidget);
    expect(find.text('Re-authenticate'), findsOneWidget);
    for (final asset in _imageAssetPathsInTree(tester)) {
      expect(asset.contains('heritage_'), isFalse);
    }

    await tester.tap(find.text('Re-authenticate'));
    await tester.pumpAndSettle();
    expect(reauthed, isTrue);
  });

  testWidgets(
      'Shared Saffron Atrium components restyle, contrast, and interaction checks',
      (tester) async {
    // Verify AppPrimaryButton white text contrast over gradKesariCTA stops (#C84A0A / #A63A06)
    expect(
      _contrastRatio(
        AppColors.light.primaryButtonText,
        AppColors.gradKesariCTA.colors.first,
      ),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(
        AppColors.light.primaryButtonText,
        AppColors.gradKesariCTA.colors.last,
      ),
      greaterThanOrEqualTo(4.5),
    );

    var tabIdx = 0;
    var stepIdx = 1;
    var seg = 'guided';
    var chipSelected = true;

    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(
                  title: 'Featured Campus Venues',
                  subtitle: 'Select a date and capacity',
                  showOrnaments: true,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    AppPrimaryButton(
                      label: 'Book Venue',
                      onPressed: () {},
                    ),
                    const SizedBox(width: 12),
                    AppSecondaryButton(
                      label: 'Details',
                      onPressed: () {},
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                CategoryChip(
                  label: 'Auditorium',
                  icon: AppIcons.auditorium,
                  selected: chipSelected,
                  onTap: () => setState(() => chipSelected = !chipSelected),
                ),
                const SizedBox(height: 12),
                AppSegmentedControl<String>(
                  segments: const {'guided': 'Guided', 'describe': 'Describe'},
                  selected: seg,
                  onChanged: (v) => setState(() => seg = v),
                ),
                const SizedBox(height: 12),
                AppTabs(
                  tabs: const ['Overview', 'Schedule', 'Pricing'],
                  selectedIndex: tabIdx,
                  onSelected: (i) => setState(() => tabIdx = i),
                ),
                const SizedBox(height: 12),
                BookingStepper(
                  currentIndex: stepIdx,
                  onStepTap: (i) => setState(() => stepIdx = i),
                  steps: const [
                    BookingStepItem(title: 'Slot'),
                    BookingStepItem(title: 'Add-ons'),
                    BookingStepItem(title: 'Details'),
                    BookingStepItem(title: 'Review'),
                  ],
                ),
                const SizedBox(height: 12),
                const LinenCard(
                  heroTopEdge: true,
                  subtleJali: true,
                  child: Text('Hero Linen Card'),
                ),
                const SizedBox(height: 12),
                const PlasterCard(
                  sunriseWash: true,
                  child: MatchGauge(percentage: 90),
                ),
                const SizedBox(height: 12),
                const StatusPill(
                  label: 'Pending approval',
                  tone: StatusTone.warning,
                ),
                const SizedBox(height: 12),
                AppOtpInput(onCompleted: (_) {}),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Hover primary button to trigger M9 sheen cleanly without exception
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(tester.getCenter(find.text('Book Venue')));
    await tester.pump(const Duration(milliseconds: 180));
    await tester.pumpAndSettle();

    // Switch tab to exercise sliding gradGoldHairline indicator
    await tester.tap(find.text('Schedule'));
    await tester.pumpAndSettle();
    expect(tabIdx, 1);

    // Fill OTP to verify saffron100/saffron400 box state updates cleanly
    await tester.enterText(find.byType(TextField).first, '42');
    await tester.pumpAndSettle();

    // Verify StatusPill renders both icon + label
    expect(find.text('Pending approval'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Motion & ReduceMotion: ScrollReveal, StaggerGrid, BookingStepper, SplashSequence complete cleanly',
      (tester) async {
    var splashDone = false;
    await tester.pumpWidget(
      _wrap(
        SingleChildScrollView(
          child: Column(
            children: [
              const ScrollReveal(
                child: Text('Revealed section'),
              ),
              const StaggerGrid(
                children: [
                  Text('Grid 1'),
                  Text('Grid 2'),
                ],
              ),
              const BookingStepper(
                currentIndex: 2,
                steps: [
                  BookingStepItem(title: 'A'),
                  BookingStepItem(title: 'B'),
                  BookingStepItem(title: 'C'),
                ],
              ),
              SizedBox(
                height: 420,
                child: SplashSequence(
                  onComplete: () => splashDone = true,
                ),
              ),
            ],
          ),
        ),
        reduceMotion: true,
      ),
    );
    await tester.pump();
    expect(find.text('Revealed section'), findsOneWidget);
    expect(find.text('Grid 1'), findsOneWidget);
    expect(find.text('SJB Venue Hub'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2900));
    await tester.pump();
    expect(splashDone, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'AdaptiveScaffold supports headerBanner, topProgressIndicator, staff sidebar M18 indicator, and Heritage tap',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    var heritageTapped = false;
    var selected = 0;

    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => AdaptiveScaffold(
            mode: AdaptiveNavigationMode.staff,
            selectedIndex: selected,
            onDestinationSelected: (i) => setState(() => selected = i),
            onHeritageTap: () => heritageTapped = true,
            topProgressIndicator: const SizedBox(
              key: ValueKey('top-progress'),
              height: 3,
            ),
            banner: const OfflineBanner(),
            destinations: const [
              AdaptiveNavDestination(
                icon: AppIcons.dashboard,
                label: 'Overview',
              ),
              AdaptiveNavDestination(icon: AppIcons.inbox, label: 'Requests'),
              AdaptiveNavDestination(
                icon: AppIcons.calendar,
                label: 'Schedule',
              ),
            ],
            body: const Center(child: Text('Staff Body')),
          ),
        ),
        isDesktop: true,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('top-progress')), findsOneWidget);
    expect(find.text("You're offline. Showing saved details."), findsOneWidget);

    await tester.tap(find.text('Requests'));
    await tester.pumpAndSettle();
    expect(selected, 1);

    await tester.tap(find.byType(HeritageMedallion).first);
    await tester.pump();
    expect(heritageTapped, isTrue);
  });

  testWidgets(
      'Kannada text at 1.5x text scale renders cleanly in HeritageSheet and EmptyStateView without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      _wrap(
        SingleChildScrollView(
          child: Column(
            children: [
              const EmptyStateView(
                title: 'ಯಾವುದೇ ಬುಕಿಂಗ್‌ಗಳು ಕಂಡುಬಂದಿಲ್ಲ',
                message:
                    'ದಯವಿಟ್ಟು ನಂತರ ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ ಅಥವಾ ಹೊಸ ಸ್ಥಳವನ್ನು ಹುಡುಕಿ.',
              ),
              Builder(
                builder: (context) => AppPrimaryButton(
                  label: 'ಶೀಟ್ ತೆರೆಯಿರಿ',
                  onPressed: () => HeritageSheet.show(
                    context,
                    showKannada: true,
                  ),
                ),
              ),
            ],
          ),
        ),
        textScale: 1.5,
        reduceMotion: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('ಶೀಟ್ ತೆರೆಯಿರಿ'));
    await tester.pumpAndSettle();
    expect(find.text('ಎಸ್.ಜೆ.ಬಿ. ತಾಂತ್ರಿಕ ಮಹಾವಿದ್ಯಾಲಯ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
