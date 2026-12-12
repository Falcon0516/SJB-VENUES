import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/src/platform_file_io_stub.dart'
    if (dart.library.io) 'package:media_kit/src/platform_file_io.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

@immutable
class SavedFileResult {
  const SavedFileResult({
    required this.fileName,
    required this.mimeType,
    required this.bytes,
    this.savedPathOrUri,
    this.savedToPublicDownloads = false,
  });

  final String fileName;
  final String mimeType;
  final Uint8List bytes;
  final String? savedPathOrUri;
  final bool savedToPublicDownloads;
}

/// Cross-platform downloader and file saver:
/// - Downloads authenticated/public files via [Dio] (`ResponseType.bytes`).
/// - On Android, saves directly to `/Downloads/SJB Venue Hub/` via [MethodChannel]
///   `edu.sjbit.venuehub/downloads` (`saveToDownloads`).
/// - On desktop/iOS/web, saves to Downloads / Documents or falls back to system share.
class DeviceFileSaver {
  DeviceFileSaver({
    Dio? dio,
    bool? isAndroidOverride,
  })  : dio = dio ?? Dio(),
        _isAndroidOverride = isAndroidOverride;

  static const MethodChannel downloadsChannel =
      MethodChannel('edu.sjbit.venuehub/downloads');

  final Dio dio;
  final bool? _isAndroidOverride;

  bool get _isAndroid =>
      _isAndroidOverride ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  static String sanitizeFileName(String raw) {
    final trimmed = raw.trim();
    final cleaned = trimmed.replaceAll(RegExp(r'[/\\:*?"<>|]+'), '_');
    return cleaned.isEmpty ? 'document.bin' : cleaned;
  }

  /// Downloads remote bytes via authenticated [dio] using `ResponseType.bytes`.
  Future<Result<Uint8List, AppFailure>> downloadBytes({
    required String url,
    Map<String, dynamic>? headers,
    void Function(double progress)? onProgress,
  }) async {
    try {
      final response = await dio.get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          headers: headers,
        ),
        onReceiveProgress: (received, total) {
          if (total > 0) {
            onProgress?.call((received / total).clamp(0.0, 1.0));
          }
        },
      );
      final data = response.data;
      if (data == null || data.isEmpty) {
        return const Result.err(
          UnexpectedFailure(message: 'Downloaded file was empty.'),
        );
      }
      return Result.ok(Uint8List.fromList(data));
    } on DioException catch (err) {
      return Result.err(DioFactory.mapDioError(err));
    }
  }

  /// Downloads a remote file and saves it onto the device.
  Future<Result<SavedFileResult, AppFailure>> saveRemoteFile({
    required String url,
    required String fileName,
    required String mimeType,
    Map<String, dynamic>? headers,
    void Function(double progress)? onProgress,
  }) async {
    final downloaded = await downloadBytes(
      url: url,
      headers: headers,
      onProgress: onProgress,
    );
    return downloaded.fold(
      err: Result.err,
      ok: (bytes) => saveBytes(
        bytes: bytes,
        fileName: fileName,
        mimeType: mimeType,
      ),
    );
  }

  /// Saves raw [bytes] into Android public Downloads (via MethodChannel) or local downloads/documents.
  Future<Result<SavedFileResult, AppFailure>> saveBytes({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) async {
    final safeName = sanitizeFileName(fileName);

    if (_isAndroid) {
      try {
        final uriOrPath = await downloadsChannel.invokeMethod<String>(
          'saveToDownloads',
          <String, Object?>{
            'bytes': bytes,
            'fileName': safeName,
            'mimeType': mimeType,
          },
        );
        if (uriOrPath != null && uriOrPath.isNotEmpty) {
          return Result.ok(
            SavedFileResult(
              fileName: safeName,
              mimeType: mimeType,
              bytes: bytes,
              savedPathOrUri: uriOrPath,
              savedToPublicDownloads: true,
            ),
          );
        }
      } on PlatformException catch (err) {
        return Result.err(
          UnexpectedFailure(
            message: err.message ?? 'Could not save file to Downloads.',
          ),
        );
      } on MissingPluginException {
        // Fall through cleanly to path_provider fallback when channel is unregistered (e.g. tests).
      }
    }

    if (kIsWeb) {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, name: safeName, mimeType: mimeType),
          ],
          fileNameOverrides: [safeName],
        ),
      );
      return Result.ok(
        SavedFileResult(
          fileName: safeName,
          mimeType: mimeType,
          bytes: bytes,
        ),
      );
    }

    final dir = await getDownloadsDirectory() ??
        await getApplicationDocumentsDirectory();
    final savedPath = await writeBytesToDirectoryFile(dir.path, safeName, bytes);
    return Result.ok(
      SavedFileResult(
        fileName: safeName,
        mimeType: mimeType,
        bytes: bytes,
        savedPathOrUri: savedPath,
      ),
    );
  }

  /// Opens a saved local file path or Android `content://` URI via `open_filex`.
  Future<OpenResult> openSavedFile(String pathOrUri) {
    return OpenFilex.open(pathOrUri);
  }

  /// Shares [bytes] via system share sheet (`share_plus` + temp file on IO platforms).
  Future<ShareResult> shareSavedFile(
    Uint8List bytes,
    String fileName,
    String mimeType,
  ) async {
    final safeName = sanitizeFileName(fileName);
    if (kIsWeb) {
      return SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, name: safeName, mimeType: mimeType),
          ],
          fileNameOverrides: [safeName],
        ),
      );
    }

    final tempDir = await getTemporaryDirectory();
    final tempPath =
        await writeBytesToDirectoryFile(tempDir.path, safeName, bytes);
    if (tempPath == null) {
      return SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, name: safeName, mimeType: mimeType),
          ],
          fileNameOverrides: [safeName],
        ),
      );
    }
    return SharePlus.instance.share(
      ShareParams(
        files: [XFile(tempPath, mimeType: mimeType, name: safeName)],
      ),
    );
  }
}
