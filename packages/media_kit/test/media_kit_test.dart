import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';

class _PutSpyAdapter implements HttpClientAdapter {
  String? lastMethod;
  String? lastUrl;
  int? contentLength;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastMethod = options.method;
    lastUrl = options.uri.toString();
    contentLength = options.headers[Headers.contentLengthHeader] as int?;
    if (requestStream != null) {
      await requestStream.drain<void>();
    }
    return ResponseBody.fromString('', 200);
  }

  @override
  void close({bool force = false}) {}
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

  test('PresignedUploadService uploads bytes via PUT and returns public URL',
      () async {
    final dio = Dio();
    final spy = _PutSpyAdapter();
    dio.httpClientAdapter = spy;

    final service = PresignedUploadService(
      mediaRepository: FakeApi(),
      dio: dio,
    );
    final payload = Uint8List.fromList([1, 2, 3, 4, 5]);
    final res = await service.uploadBytes(
      fileName: 'hall.webp',
      contentType: 'image/webp',
      bytes: payload,
    );

    expect(res.isOk, isTrue);
    expect(spy.lastMethod, 'PUT');
    expect(spy.lastUrl, contains('/public-media/uploads/hall.webp'));
    expect(spy.contentLength, 5);
  });
}
