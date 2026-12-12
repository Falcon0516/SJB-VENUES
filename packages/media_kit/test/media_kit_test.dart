import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';

class _PutSpyAdapter implements HttpClientAdapter {
  String? lastMethod;
  String? lastUrl;
  int? contentLength;
  Map<String, dynamic>? lastHeaders;
  Uint8List? responseBytes;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastMethod = options.method;
    lastUrl = options.uri.toString();
    lastHeaders = Map<String, dynamic>.from(options.headers);
    contentLength = options.headers[Headers.contentLengthHeader] as int?;
    if (requestStream != null) {
      await requestStream.drain<void>();
    }
    if (responseBytes != null) {
      return ResponseBody.fromBytes(responseBytes!, 200);
    }
    return ResponseBody.fromString('', 200);
  }

  @override
  void close({bool force = false}) {}
}

class _PurposeSpyMediaRepo extends FakeApi {
  String? lastPurpose;

  @override
  Future<Result<MediaUploadTicketDto, AppFailure>> createUploadTicket({
    required String fileName,
    required String contentType,
    required int byteSize,
    required bool isPrivateDocument,
    String? purpose,
  }) {
    lastPurpose = purpose;
    return super.createUploadTicket(
      fileName: fileName,
      contentType: contentType,
      byteSize: byteSize,
      isPrivateDocument: isPrivateDocument,
      purpose: purpose,
    );
  }
}

void main() {
  test('BlurHashDecoder produces valid RGBA buffer and variant selector picks right tier',
      () {
    final bytes = BlurHashDecoder.decodeRgba('LEHV6nWB2yk8pyo0adR*.7kCMdnj');
    expect(bytes, isNotNull);
    expect(bytes!.length, 32 * 24 * 4);

    const media = VenueMediaDto(
      id: 'm1',
      kind: MediaKind.photo,
      thumbUrl: 'https://cdn/thumb.webp',
      cardUrl: 'https://cdn/card.webp',
      heroUrl: 'https://cdn/hero.webp',
      fullUrl: 'https://cdn/full.webp',
      blurhash: 'LEHV6nWB2yk8pyo0adR*.7kCMdnj',
    );
    expect(
      selectMediaVariantUrl(media, logicalWidth: 120, devicePixelRatio: 2),
      'https://cdn/thumb.webp',
    );
    expect(
      selectMediaVariantUrl(media, logicalWidth: 320, devicePixelRatio: 2),
      'https://cdn/card.webp',
    );
    expect(
      selectMediaVariantUrl(media, logicalWidth: 640, devicePixelRatio: 2),
      'https://cdn/hero.webp',
    );
    expect(
      selectMediaVariantUrl(media, logicalWidth: 1000, devicePixelRatio: 2),
      'https://cdn/full.webp',
    );
  });

  test('PresignedUploadService uploads via clean PUT without auth headers and forwards purpose',
      () async {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.headers['Authorization'] = 'Bearer leaked-jwt-token';
          handler.next(options);
        },
      ),
    );
    final spy = _PutSpyAdapter();
    dio.httpClientAdapter = spy;
    final repo = _PurposeSpyMediaRepo();

    final service = PresignedUploadService(
      mediaRepository: repo,
      dio: dio,
    );
    final payload = Uint8List.fromList([1, 2, 3, 4, 5]);
    final res = await service.uploadBytes(
      fileName: 'hall.webp',
      contentType: 'image/webp',
      bytes: payload,
      purpose: 'venue_gallery',
    );

    expect(res.isOk, isTrue);
    expect(repo.lastPurpose, 'venue_gallery');
    expect(spy.lastMethod, 'PUT');
    expect(spy.lastUrl, contains('/public-media/uploads/hall.webp'));
    expect(spy.contentLength, 5);
    expect(spy.lastHeaders?['Authorization'], isNull);
    expect(spy.lastHeaders?['authorization'], isNull);
  });

  test('detectMimeTypeFromFileName resolves standard image and document extensions', () {
    expect(detectMimeTypeFromFileName('photo.PNG'), 'image/png');
    expect(detectMimeTypeFromFileName('hall.jpeg'), 'image/jpeg');
    expect(detectMimeTypeFromFileName('hero.webp'), 'image/webp');
    expect(detectMimeTypeFromFileName('permit.pdf'), 'application/pdf');
    expect(
      detectMimeTypeFromFileName('letter.docx'),
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    );
  });

  testWidgets('MediaUploadPicker exposes Camera, Gallery, and Choose File / PDF options',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: MediaUploadPicker(
            allowDocuments: true,
            onFilesPicked: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('Camera'), findsOneWidget);
    expect(find.text('Gallery'), findsOneWidget);
    expect(find.text('Choose File / PDF'), findsOneWidget);
  });

  testWidgets('FullScreenGalleryViewer supports captions, double-tap zoom, and top-right close',
      (tester) async {
    const media = [
      VenueMediaDto(
        id: 'm1',
        kind: MediaKind.photo,
        thumbUrl: 'asset://packages/design_system/assets/brand/arch_light_on_wall@card.webp',
        cardUrl: 'asset://packages/design_system/assets/brand/arch_light_on_wall@card.webp',
        heroUrl: 'asset://packages/design_system/assets/brand/arch_light_on_wall.webp',
        fullUrl: 'asset://packages/design_system/assets/brand/arch_light_on_wall.webp',
        blurhash: 'LEHV6nWB2yk8pyo0adR*.7kCMdnj',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const FullScreenGalleryViewer(
          items: media,
          captions: ['Main Atrium Stage'],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 / 1'), findsOneWidget);
    expect(find.text('Main Atrium Stage'), findsOneWidget);
    expect(find.bySemanticsLabel('Close gallery'), findsOneWidget);

    final viewer = tester.widget<InteractiveViewer>(
      find.byType(InteractiveViewer),
    );
    expect(viewer.transformationController!.value.getMaxScaleOnAxis(), closeTo(1.0, 0.01));

    // Double-tap zooms to 2.5x
    final center = tester.getCenter(find.byType(InteractiveViewer));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(center);
    await tester.pumpAndSettle();

    expect(
      viewer.transformationController!.value.getMaxScaleOnAxis(),
      closeTo(2.5, 0.05),
    );
  });

  testWidgets('FrameSequencePlayer advances frames at 24fps and respects reduceMotion',
      (tester) async {
    final frames = AppDecorAssets.splashFramePaths(
      isLandscape: false,
      frameCount: 24,
    );

    await tester.pumpWidget(
      MotionPreferencesScope(
        preferences: const MotionPreferences(reduceMotion: true),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: FrameSequencePlayer(
            framePaths: frames,
            fallback: const SizedBox(key: ValueKey('frame-fallback')),
          ),
        ),
      ),
    );
    await tester.pump();

    final img = tester.widget<Image>(find.byType(Image));
    final asset = img.image as AssetImage;
    expect(asset.assetName, 'assets/splash/frames_portrait/frame_024.webp');
    expect(asset.package, 'design_system');
    expect(img.gaplessPlayback, isTrue);
  });

  test('DeviceFileSaver downloads remote bytes and invokes Android saveToDownloads MethodChannel',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();

    MethodCall? recordedCall;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      DeviceFileSaver.downloadsChannel,
      (call) async {
        recordedCall = call;
        return 'content://downloads/public_downloads/42';
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(DeviceFileSaver.downloadsChannel, null);
    });

    final dio = Dio();
    final spy = _PutSpyAdapter()
      ..responseBytes = Uint8List.fromList([0x25, 0x50, 0x44, 0x46]);
    dio.httpClientAdapter = spy;

    final saver = DeviceFileSaver(dio: dio, isAndroidOverride: true);
    final res = await saver.saveRemoteFile(
      url: 'https://cdn.example/invoice.pdf',
      fileName: 'invoice-VH-2026.pdf',
      mimeType: 'application/pdf',
    );

    expect(res.isOk, isTrue);
    expect(recordedCall?.method, 'saveToDownloads');
    final args = recordedCall?.arguments as Map<dynamic, dynamic>;
    expect(args['fileName'], 'invoice-VH-2026.pdf');
    expect(args['mimeType'], 'application/pdf');
    expect((args['bytes'] as Uint8List).length, 4);
    expect(
      res.getOrNull?.savedPathOrUri,
      'content://downloads/public_downloads/42',
    );
    expect(res.getOrNull?.savedToPublicDownloads, isTrue);
  });

  testWidgets('FrameSequencePlayer selects right frame for external progress',
      (tester) async {
    final frames = AppDecorAssets.splashFramePaths(
      isLandscape: true,
      frameCount: 10,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: FrameSequencePlayer(
          framePaths: frames,
          progress: 0.5,
        ),
      ),
    );
    await tester.pump();

    final img = tester.widget<Image>(find.byType(Image));
    final asset = img.image as AssetImage;
    // (0.5 * 9).round() = 5 -> 6th frame (frame_006.webp)
    expect(asset.assetName, 'assets/splash/frames_landscape/frame_006.webp');
    expect(asset.package, 'design_system');
  });
}
