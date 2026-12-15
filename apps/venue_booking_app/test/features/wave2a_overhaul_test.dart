import 'dart:convert';
import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
// ignore: depend_on_referenced_packages
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/auth/domain/auth_models.dart';
import 'package:venue_booking_app/features/auth/presentation/login_page.dart';
import 'package:venue_booking_app/features/auth/presentation/otp_page.dart';
import 'package:venue_booking_app/features/booking_flow/controllers/booking_draft_controller.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/addon_detail_sheet.dart';
import 'package:venue_booking_app/features/bookings/data/booking_file_actions.dart';
import 'package:venue_booking_app/features/bookings/data/renter_bookings_service.dart';
import 'package:venue_booking_app/features/bookings/presentation/widgets/invoice_preview_dialog.dart';
import 'package:venue_booking_app/features/customise/presentation/widgets/customise_results_view.dart';
import 'package:venue_booking_app/features/intro/presentation/intro_page.dart';
import 'package:venue_booking_app/features/payments/presentation/widgets/payment_result_views.dart';
import 'package:venue_booking_app/features/profile/controllers/profile_controller.dart';
import 'package:venue_booking_app/features/splash/presentation/splash_page.dart';
import 'package:venue_booking_app/features/venues/presentation/venue_detail_page.dart';

import '../test_helpers.dart';

class _SpyFakeApi extends FakeApi {
  List<String>? capturedDocumentIds;
  String? capturedLayout;
  String? capturedEventType;
  String? capturedBillingName;
  String? capturedBillingGstin;
  String? capturedBillingStateCode;
  String? capturedOrganiserNotes;
  String? lastUploadedAvatarPurpose;
  String? lastUpdatedPhotoUrl;
  String? lastPdfBookingId;

  @override
  Future<Result<BookingDetailDto, AppFailure>> createBooking({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required String eventName,
    required int attendees,
    required String purpose,
    required Map<String, int> addonQuantities,
    required String idempotencyKey,
    List<String>? documentIds,
    String? layout,
    String? eventType,
    String? billingName,
    String? billingGstin,
    String? billingStateCode,
    String? organiserNotes,
  }) {
    capturedDocumentIds = documentIds;
    capturedLayout = layout;
    capturedEventType = eventType;
    capturedBillingName = billingName;
    capturedBillingGstin = billingGstin;
    capturedBillingStateCode = billingStateCode;
    capturedOrganiserNotes = organiserNotes;
    return super.createBooking(
      venueId: venueId,
      startsAtUtc: startsAtUtc,
      endsAtUtc: endsAtUtc,
      eventName: eventName,
      attendees: attendees,
      purpose: purpose,
      addonQuantities: addonQuantities,
      idempotencyKey: idempotencyKey,
      documentIds: documentIds,
      layout: layout,
      eventType: eventType,
      billingName: billingName,
      billingGstin: billingGstin,
      billingStateCode: billingStateCode,
      organiserNotes: organiserNotes,
    );
  }

  @override
  Future<Result<UploadedUserMediaDto, AppFailure>> uploadProfileMedia({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    String purpose = 'profile_photo',
    void Function(double progress)? onProgress,
  }) {
    lastUploadedAvatarPurpose = purpose;
    return super.uploadProfileMedia(
      bytes: bytes,
      fileName: fileName,
      contentType: contentType,
      purpose: purpose,
      onProgress: onProgress,
    );
  }

  @override
  Future<Result<UserProfileDto, AppFailure>> updateProfile({
    String? name,
    String? email,
    String? phone,
    RenterType? renterType,
    String? organisationName,
    String? profession,
    String? organisationDescription,
    String? gstin,
    String? billingStateCode,
    String? billingStateName,
    String? billingAddress,
    String? photoUrl,
    String? bannerUrl,
    String? locale,
    Map<String, dynamic>? extra,
  }) {
    lastUpdatedPhotoUrl = photoUrl;
    return super.updateProfile(
      name: name,
      email: email,
      phone: phone,
      renterType: renterType,
      organisationName: organisationName,
      profession: profession,
      organisationDescription: organisationDescription,
      gstin: gstin,
      billingStateCode: billingStateCode,
      billingStateName: billingStateName,
      billingAddress: billingAddress,
      photoUrl: photoUrl,
      bannerUrl: bannerUrl,
      locale: locale,
      extra: extra,
    );
  }

  @override
  Future<Result<Uint8List, AppFailure>> downloadBookingInvoicePdf(
    String bookingId, {
    String? kind,
  }) {
    lastPdfBookingId = bookingId;
    return super.downloadBookingInvoicePdf(bookingId, kind: kind);
  }
}

class _MockDeviceFileSaver extends DeviceFileSaver {
  _MockDeviceFileSaver() : super(isAndroidOverride: true);

  final List<({String fileName, String mimeType, int byteCount})> savedCalls =
      [];
  final List<String> openedPaths = [];
  final List<String> sharedFileNames = [];

  @override
  Future<Result<SavedFileResult, AppFailure>> saveBytes({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) async {
    savedCalls.add(
      (fileName: fileName, mimeType: mimeType, byteCount: bytes.length),
    );
    return Result.ok(
      SavedFileResult(
        fileName: fileName,
        mimeType: mimeType,
        bytes: bytes,
        savedPathOrUri: 'content://downloads/public_downloads/$fileName',
        savedToPublicDownloads: true,
      ),
    );
  }

  @override
  Future<OpenResult> openSavedFile(String pathOrUri) async {
    openedPaths.add(pathOrUri);
    return OpenResult();
  }

  @override
  Future<ShareResult> shareSavedFile(
    Uint8List bytes,
    String fileName,
    String mimeType,
  ) async {
    sharedFileNames.add(fileName);
    return const ShareResult('shared', ShareResultStatus.success);
  }
}

class _NestedInvoiceAdapter implements HttpClientAdapter {
  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final payload = jsonEncode({
      'invoice': {
        'number': 'SJB/26-27/00777',
        'issued_at': '2026-08-01T09:00:00Z',
        'pdf_url': '/api/v1/bookings/bk-live-1/invoice/pdf',
        'verification_url': '/verify/VH-777',
        'totals': {
          'taxable_subtotal_paise': 1000000,
          'gst_paise': 180000,
          'deposit_paise': 500000,
          'total_paise': 1680000,
          'is_intra_state': true,
        },
      },
      'credit_notes': [
        {
          'number': 'SJB/CN/00777',
          'amount_paise': 200000,
          'issued_at': '2026-08-02T10:00:00Z',
          'pdf_url': '/api/v1/bookings/bk-live-1/credit/pdf',
        },
      ],
    });
    return ResponseBody.fromString(
      payload,
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }
}

void main() {
  group('Wave 2A unit tests', () {
    test('buildBookingIcsBytes outputs valid RFC 5545 calendar data', () {
      final bytes = buildBookingIcsBytes(
        referenceCode: 'VH-2026-991',
        title: 'AI Conclave',
        venueName: 'Main Auditorium',
        startsAtUtc: DateTime.utc(2026, 9, 10, 4, 30),
        endsAtUtc: DateTime.utc(2026, 9, 10, 9, 30),
        description: 'Keynote & panel, Hall A',
      );
      final text = utf8.decode(bytes);
      expect(text, contains('BEGIN:VCALENDAR'));
      expect(text, contains('UID:VH-2026-991@venues.sjbit.edu.in'));
      expect(
        text,
        contains('SUMMARY:AI Conclave — Main Auditorium (VH-2026-991)'),
      );
      expect(text, contains('END:VCALENDAR'));
    });

    test(
        'fetchInvoiceBundle parses nested invoice schema and normalizes URL against live origin',
        () async {
      final prefs = await initMockPrefs();
      final dio = Dio(BaseOptions(baseUrl: 'http://100.88.12.5:8000/api/v1'))
        ..httpClientAdapter = _NestedInvoiceAdapter();
      final api = FakeApi();
      final detail = (await api.getBookingDetail('bk-002')).getOrNull!;

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
          appEnvProvider.overrideWithValue(
            const AppEnv(
              apiBaseUrl: 'http://100.88.12.5:8000/api/v1',
              environment: AppEnvMode.staging,
              authMode: AuthMode.dev,
              useFakeApi: false,
            ),
          ),
          apiConfigProvider.overrideWithValue(
            const ApiConfig(
              baseUrl: 'http://100.88.12.5:8000/api/v1',
              useFakeApi: false,
            ),
          ),
          dioProvider.overrideWithValue(dio),
          fakeApiProvider.overrideWithValue(api),
          profileRepositoryProvider.overrideWithValue(api),
        ],
      );
      addTearDown(container.dispose);

      final res = await container
          .read(renterBookingsServiceProvider)
          .fetchInvoiceBundle(detail);
      expect(res.isOk, isTrue);
      final bundle = res.getOrNull!;
      expect(bundle.invoiceNumber, 'SJB/26-27/00777');
      expect(bundle.taxableSubtotalPaise, 1000000);
      expect(bundle.gstPaise, 180000);
      expect(bundle.depositPaise, 500000);
      expect(bundle.totalPaise, 1680000);
      expect(
        bundle.downloadUrl,
        'http://100.88.12.5:8000/api/v1/bookings/bk-live-1/invoice/pdf',
      );
      expect(bundle.verificationUrl, 'http://100.88.12.5:8000/verify/VH-777');
      expect(bundle.downloadUrl, isNot(contains('localhost')));
      expect(bundle.creditNotes.single.invoiceNumber, 'SJB/CN/00777');
    });

    test(
        'ProfileController uploads avatar bytes and BookingDraftController passes docIds & organiserNotes into createBooking',
        () async {
      final prefs = await initMockPrefs();
      final spyApi = _SpyFakeApi();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
          profileRepositoryProvider.overrideWithValue(spyApi),
          bookingsRepositoryProvider.overrideWithValue(spyApi),
          venuesRepositoryProvider.overrideWithValue(spyApi),
          settingsRepositoryProvider.overrideWithValue(spyApi),
          availabilityRepositoryProvider.overrideWithValue(spyApi),
          pricingRepositoryProvider.overrideWithValue(spyApi),
          fakeApiProvider.overrideWithValue(spyApi),
        ],
      );
      addTearDown(container.dispose);

      final profileCtrl = container.read(profileControllerProvider.notifier);
      await profileCtrl.loadAll();
      await profileCtrl.uploadAvatarBytes(
        'avatar.jpg',
        'image/jpeg',
        Uint8List.fromList([1, 2, 3, 4]),
      );
      expect(spyApi.lastUploadedAvatarPurpose, 'profile_photo');
      expect(spyApi.lastUpdatedPhotoUrl, contains('avatar.jpg'));
      expect(
        container.read(profileControllerProvider).avatarPreviewBytes,
        isNotNull,
      );

      final draftCtrl = container.read(bookingDraftControllerProvider.notifier);
      await draftCtrl.initializeForSlug('main-auditorium');
      await draftCtrl.uploadDocument(
        kind: DocumentKind.orgLetter,
        fileName: 'letterhead.pdf',
        contentType: 'application/pdf',
        bytes: Uint8List.fromList(utf8.encode('%PDF-1.4 Test')),
      );
      draftCtrl
        ..setLayout(SeatingLayout.banquet)
        ..updateDetails(
          eventName: 'Annual Engineering Summit',
          eventType: BookingEventKind.conference,
          purpose:
              'Full-day engineering keynote and industry panel discussion.',
          organiserNotes: 'Stage ramp required by 8:30 am.',
          billingName: 'Rotary Club of Kengeri',
          billingStateCode: '33',
          acceptedTerms: true,
          acceptedCancellationPolicy: true,
        );

      final submitted = await draftCtrl.submitBooking();
      expect(submitted, isNotNull);
      expect(spyApi.capturedDocumentIds, isNotEmpty);
      expect(spyApi.capturedLayout, 'banquet');
      expect(spyApi.capturedEventType, 'conference');
      expect(spyApi.capturedBillingName, 'Rotary Club of Kengeri');
      expect(spyApi.capturedBillingStateCode, '33');
      expect(spyApi.capturedOrganiserNotes, 'Stage ramp required by 8:30 am.');
    });
  });

  group('Wave 2A widget tests', () {
    testWidgets(
        'SplashPage renders procedural SplashSequence and IntroPage renders 3 archival plates',
        (tester) async {
      final prefs = await initMockPrefs();
      await tester.pumpWidget(
        buildTestMaterialWidget(
          prefs: prefs,
          reduceMotion: false,
          child: const SplashPage(),
        ),
      );
      await tester.pump();
      expect(find.byType(SplashSequence), findsOneWidget);
      expect(find.byType(HeritageBannerArtwork), findsOneWidget);
      // SplashSequence reveals the Skip button after 450 ms on first launch.
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Skip'), findsOneWidget);

      await tester.pumpWidget(
        buildTestMaterialWidget(
          prefs: prefs,
          child: const IntroPage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ArchFrame), findsOneWidget);
      expect(find.bySemanticsLabel('Slide 1 of 3'), findsOneWidget);
      expect(find.bySemanticsLabel('Slide 3 of 3'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Slide 2 of 3'));
      await tester.pumpAndSettle();
      expect(find.text('Customise'), findsWidgets);
    });

    testWidgets(
        'LoginPage and OtpVerificationPage show dev demo helpers in local dev and hide them in production',
        (tester) async {
      final prefs = await initMockPrefs();
      const liveLocalEnv = AppEnv(
        apiBaseUrl: 'http://100.88.12.5:8000/api/v1',
        environment: AppEnvMode.local,
        authMode: AuthMode.dev,
        useFakeApi: false,
      );
      const prodEnv = AppEnv(
        apiBaseUrl: 'https://sjb.example.edu/api/v1',
        environment: AppEnvMode.production,
        authMode: AuthMode.dev,
        useFakeApi: false,
      );

      await tester.pumpWidget(
        buildTestMaterialWidget(
          prefs: prefs,
          env: liveLocalEnv,
          child: const LoginPage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Use demo account'), findsOneWidget);

      await tester.pumpWidget(
        buildTestMaterialWidget(
          prefs: prefs,
          env: liveLocalEnv,
          child: const OtpVerificationPage(
            identifier: '+919900112233',
            channel: OtpChannel.phone,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Local dev mode: use 123456'), findsOneWidget);

      await tester.pumpWidget(
        buildTestMaterialWidget(
          prefs: prefs,
          env: prodEnv,
          child: const LoginPage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Use demo account'), findsNothing);

      await tester.pumpWidget(
        buildTestMaterialWidget(
          prefs: prefs,
          env: prodEnv,
          child: const OtpVerificationPage(
            identifier: '+919900112233',
            channel: OtpChannel.phone,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Local dev mode: use 123456'), findsNothing);
    });

    testWidgets(
        'AddonDetailSheet opens from chair row with top close, enlarges photo, and accepts 150+ chairs numeric input',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final prefs = await initMockPrefs({
        'sjb_splash_has_launched': true,
        'sjb_intro_seen': true,
      });

      await tester.pumpWidget(
        buildTestRouterApp(
          prefs: prefs,
          initialLocation: '/venues/main-auditorium',
        ),
      );
      await tester.pumpAndSettle();

      // Sticky bar CTA <= 42% width
      final stickyFinder = find.byType(VenueStickyPriceBar);
      expect(stickyFinder, findsOneWidget);
      final stickyBox = tester.getRect(stickyFinder);
      final ctaFinder = find.descendant(
        of: stickyFinder,
        matching: find.byType(FilledButton),
      );
      expect(
        tester.getRect(ctaFinder).width,
        lessThanOrEqualTo(stickyBox.width * 0.42 + 1),
      );

      // Initial total before chairs
      final initialTotal =
          tester.widget<VenueStickyPriceBar>(stickyFinder).totalPaise;

      // Tap Add-ons tab, center Extra banquet chairs row -> AddonDetailSheet opens
      await tester.ensureVisible(find.text('Add-ons'));
      await tester.tap(find.text('Add-ons'));
      await tester.pumpAndSettle();

      await Scrollable.ensureVisible(
        tester.element(find.text('Extra banquet chairs')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Extra banquet chairs'));
      await tester.pumpAndSettle();

      expect(find.byType(AddonDetailSheet), findsOneWidget);
      expect(find.byTooltip('Close'), findsOneWidget);

      // Enlarge photo opens FullScreenGalleryViewer with Close gallery
      await tester.tap(find.text('Tap photo to enlarge'));
      await tester.pumpAndSettle();
      expect(find.byType(FullScreenGalleryViewer), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Close gallery'));
      await tester.pumpAndSettle();
      expect(find.byType(FullScreenGalleryViewer), findsNothing);

      // Direct numeric input of 150 chairs + Apply quantity
      await tester.enterText(
        find.descendant(
          of: find.byType(AddonDetailSheet),
          matching: find.byType(TextField),
        ),
        '150',
      );
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(
        tester.element(find.text('Apply quantity')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply quantity'));
      await tester.pumpAndSettle();

      expect(find.byType(AddonDetailSheet), findsNothing);
      final updatedTotal =
          tester.widget<VenueStickyPriceBar>(stickyFinder).totalPaise;
      expect(updatedTotal, greaterThan(initialTotal));
      expect(find.text('150'), findsWidgets);
    });

    testWidgets(
        'VenueDetailPage interactive seating layouts, floorplan lightbox, and facility dialog have top close button',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final prefs = await initMockPrefs({
        'sjb_splash_has_launched': true,
        'sjb_intro_seen': true,
      });

      await tester.pumpWidget(
        buildTestRouterApp(
          prefs: prefs,
          initialLocation: '/venues/main-auditorium',
        ),
      );
      await tester.pumpAndSettle();

      // Tap first facility circle in heading block -> dialog opens with Close
      await tester.tap(find.text('Central Air Conditioning').first);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Close dialog'), findsOneWidget);
      await tester.tap(find.byTooltip('Close dialog'));
      await tester.pumpAndSettle();

      // Scroll to Theatre layout card and tap -> FullScreenGalleryViewer opens
      await Scrollable.ensureVisible(
        tester.element(find.text('Theatre')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Theatre'));
      await tester.pumpAndSettle();
      expect(find.byType(FullScreenGalleryViewer), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Close gallery'));
      await tester.pumpAndSettle();

      // Scroll to floorplan button -> FullScreenGalleryViewer opens
      await Scrollable.ensureVisible(
        tester.element(find.text('View floor plan')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('View floor plan'));
      await tester.pumpAndSettle();
      expect(find.byType(FullScreenGalleryViewer), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Close gallery'));
      await tester.pumpAndSettle();
    });

    testWidgets(
        'CustomiseResultsView renders high-contrast MatchGauge (c.onNavy on dark PlasterCard)',
        (tester) async {
      final prefs = await initMockPrefs();
      final api = FakeApi();
      final recRes = await api.recommend(const {'occupancy': 250});
      final results = recRes.getOrNull ?? const [];
      expect(results, isNotEmpty);

      await tester.pumpWidget(
        buildTestMaterialWidget(
          prefs: prefs,
          child: SingleChildScrollView(
            child: CustomiseResultsView(
              results: results,
              isLoading: false,
              answers: const {'occupancy': 250},
              missingPromptDismissed: false,
              onEditPreferences: () {},
              onViewAndBook: (_, __) {},
              onAcceptMissingPreference: (_) {},
              onDismissMissingPreference: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final bestGauge = tester.widget<CircularGauge>(
        find.byType(CircularGauge).first,
      );
      expect(bestGauge.textColor, AppColors.light.onNavy);
      expect(find.byType(MatchGauge), findsWidgets);
    });

    testWidgets(
        'InvoicePreviewDialog & PaymentSuccessView save real PDF and .ics via DeviceFileSaver and trigger Open/Share',
        (tester) async {
      final prefs = await initMockPrefs();
      final spyApi = _SpyFakeApi();
      final saver = _MockDeviceFileSaver();
      final detail = (await spyApi.getBookingDetail('bk-002')).getOrNull!;
      final pdfRes = await spyApi.downloadBookingInvoicePdf('bk-002');
      expect(pdfRes.isOk, isTrue);

      // Verify PaymentSuccessView renders confirmation & triggers real PDF + ICS save actions
      await tester.pumpWidget(
        buildTestMaterialWidget(
          prefs: prefs,
          extraOverrides: [
            profileRepositoryProvider.overrideWithValue(spyApi),
            deviceFileSaverProvider.overrideWithValue(saver),
          ],
          child: SingleChildScrollView(
            child: Consumer(
              builder: (context, ref, _) => PaymentSuccessView(
                booking: detail,
                onDownloadInvoice: () =>
                    BookingFileActions.downloadAndSaveInvoicePdf(
                  context,
                  ref,
                  bookingId: detail.summary.id,
                  invoiceNumber: 'SJB/25-26/00413',
                ),
                onAddToCalendar: () =>
                    BookingFileActions.saveAndExportBookingIcs(
                  context,
                  ref,
                  referenceCode: detail.summary.referenceCode,
                  title: detail.summary.eventName,
                  venueName: detail.summary.venueName,
                  startsAtUtc: detail.summary.startsAtUtc,
                  endsAtUtc: detail.summary.endsAtUtc,
                ),
                onViewBooking: () {},
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 16; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }

      await tester.ensureVisible(find.text('Add event to calendar (.ics)'));
      await tester.tap(find.text('Add event to calendar (.ics)'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(find.text('Calendar invite saved'), findsOneWidget);
      expect(saver.savedCalls.last.mimeType, 'text/calendar');
      expect(saver.savedCalls.last.fileName, endsWith('.ics'));
      await tester.tap(find.text('Open'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(saver.openedPaths.last, endsWith('.ics'));
      saver.savedCalls.clear();
      saver.openedPaths.clear();
      saver.sharedFileNames.clear();

      // Test InvoicePreviewDialog directly with WidgetRef cleanly
      late BuildContext hostCtx;
      await tester.pumpWidget(
        buildTestMaterialWidget(
          prefs: prefs,
          extraOverrides: [
            profileRepositoryProvider.overrideWithValue(spyApi),
            deviceFileSaverProvider.overrideWithValue(saver),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              hostCtx = context;
              return ElevatedButton(
                onPressed: () {
                  BookingFileActions.downloadAndSaveInvoicePdf(
                    context,
                    ref,
                    bookingId: detail.summary.id,
                    invoiceNumber: 'SJB/25-26/00413',
                  );
                },
                child: const Text('Trigger Save PDF'),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final bundle = (await ProviderScope.containerOf(hostCtx)
              .read(renterBookingsServiceProvider)
              .fetchInvoiceBundle(detail))
          .getOrNull!;

      // Open InvoicePreviewDialog and click Save PDF to Files
      await tester.pumpWidget(
        buildTestMaterialWidget(
          prefs: prefs,
          extraOverrides: [
            profileRepositoryProvider.overrideWithValue(spyApi),
            deviceFileSaverProvider.overrideWithValue(saver),
          ],
          child: InvoicePreviewDialog(
            booking: detail,
            bundle: bundle,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Save PDF to Files'), findsOneWidget);
      await tester.tap(find.text('Save PDF to Files'));
      await tester.pumpAndSettle();

      expect(spyApi.lastPdfBookingId, detail.summary.id);
      expect(saver.savedCalls.single.mimeType, 'application/pdf');
      expect(saver.savedCalls.single.fileName, endsWith('.pdf'));

      // Dialog with Open & Share appears
      expect(find.text('Invoice saved to Files'), findsOneWidget);
      expect(find.text('Share'), findsOneWidget);
      expect(find.text('Open'), findsOneWidget);

      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      expect(saver.sharedFileNames, hasLength(1));

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(saver.openedPaths.single, contains('.pdf'));
    });
  });
}
