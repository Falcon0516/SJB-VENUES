import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:media_kit/src/platform_file_io_stub.dart'
    if (dart.library.io) 'package:media_kit/src/platform_file_io.dart';
import 'package:media_kit/src/sjb_network_image.dart';

/// Resolves exact MIME type from [fileName] extension.
String detectMimeTypeFromFileName(
  String fileName, {
  String fallback = 'image/jpeg',
}) {
  final dot = fileName.lastIndexOf('.');
  if (dot < 0 || dot == fileName.length - 1) return fallback;
  final ext = fileName.substring(dot + 1).toLowerCase();
  return switch (ext) {
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    'webp' => 'image/webp',
    'pdf' => 'application/pdf',
    'doc' => 'application/msword',
    'docx' =>
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    _ => fallback,
  };
}

@immutable
class UploadedMediaItem {
  const UploadedMediaItem({
    required this.id,
    required this.fileName,
    required this.contentType,
    required this.publicUrl,
    this.isCover = false,
    this.progress = 1.0,
    this.errorMessage,
    this.previewBytes,
  });

  final String id;
  final String fileName;
  final String contentType;
  final String publicUrl;
  final bool isCover;
  final double progress;
  final String? errorMessage;
  final Uint8List? previewBytes;

  UploadedMediaItem copyWith({
    bool? isCover,
    double? progress,
    String? errorMessage,
    bool clearError = false,
  }) {
    return UploadedMediaItem(
      id: id,
      fileName: fileName,
      contentType: contentType,
      publicUrl: publicUrl,
      isCover: isCover ?? this.isCover,
      progress: progress ?? this.progress,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      previewBytes: previewBytes,
    );
  }
}

/// Presigned PUT upload coordinator against MinIO/S3 tickets from [MediaRepository].
///
/// Internally executes raw presigned PUT requests using an unauthenticated [Dio]
/// instance (sharing `dio.httpClientAdapter`) so `AuthRefreshInterceptor` and
/// `Authorization` headers never break MinIO AWSv4 signatures.
class PresignedUploadService {
  PresignedUploadService({
    required this.mediaRepository,
    required this.dio,
  });

  final MediaRepository mediaRepository;
  final Dio dio;

  Dio _buildRawPutDio() {
    return Dio(
      BaseOptions(
        connectTimeout: dio.options.connectTimeout,
        sendTimeout: dio.options.sendTimeout,
        receiveTimeout: dio.options.receiveTimeout,
      ),
    )..httpClientAdapter = dio.httpClientAdapter;
  }

  Future<Result<UploadedMediaItem, AppFailure>> uploadBytes({
    required String fileName,
    required String contentType,
    required Uint8List bytes,
    bool isPrivateDocument = false,
    String? purpose,
    void Function(double progress)? onProgress,
  }) async {
    final ticketRes = await mediaRepository.createUploadTicket(
      fileName: fileName,
      contentType: contentType,
      byteSize: bytes.length,
      isPrivateDocument: isPrivateDocument,
      purpose: purpose,
    );

    return ticketRes.fold(
      err: Result.err,
      ok: (ticket) async {
        try {
          final putHeaders = <String, dynamic>{
            for (final entry in ticket.headers.entries)
              if (entry.key.toLowerCase() != 'authorization')
                entry.key: entry.value,
            Headers.contentTypeHeader: contentType,
            Headers.contentLengthHeader: bytes.length,
          };

          final rawPutDio = _buildRawPutDio();
          await rawPutDio.put<void>(
            ticket.presignedPutUrl,
            data: Stream.fromIterable([bytes]),
            options: Options(headers: putHeaders),
            onSendProgress: (sent, total) {
              if (total > 0) {
                onProgress?.call((sent / total).clamp(0.0, 1.0));
              }
            },
          );
          return Result.ok(
            UploadedMediaItem(
              id: ticket.uploadId,
              fileName: fileName,
              contentType: contentType,
              publicUrl: ticket.publicUrl,
              previewBytes: contentType.startsWith('image/') ? bytes : null,
            ),
          );
        } on DioException catch (err) {
          return Result.err(DioFactory.mapDioError(err));
        }
      },
    );
  }
}

/// Reusable picker + progress-ring uploader for venue images or booking documents (PDF/images).
class MediaUploadPicker extends StatefulWidget {
  const MediaUploadPicker({
    required this.onFilesPicked,
    this.allowDocuments = false,
    this.label = 'Upload photo',
    this.subtitle = 'WebP, PNG, or JPEG up to 10 MB',
    super.key,
  });

  final void Function(List<({String name, String mime, Uint8List bytes})> files)
      onFilesPicked;
  final bool allowDocuments;
  final String label;
  final String subtitle;

  @override
  State<MediaUploadPicker> createState() => _MediaUploadPickerState();
}

class _MediaUploadPickerState extends State<MediaUploadPicker> {
  Future<void> _pickFromCamera() async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 90,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final name = file.name.isEmpty ? 'capture.jpg' : file.name;
      widget.onFilesPicked([
        (
          name: name,
          mime: detectMimeTypeFromFileName(name),
          bytes: bytes,
        ),
      ]);
    } on Exception {
      _notifyCameraUnavailable();
    }
  }

  void _notifyCameraUnavailable() {
    if (!mounted) return;
    AppToast.show(
      context,
      message: 'Camera unavailable on this device. Choose Gallery or Files.',
    );
  }

  Future<void> _pickFromGallery() async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 92,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final name = file.name.isEmpty ? 'photo.jpg' : file.name;
      widget.onFilesPicked([
        (
          name: name,
          mime: detectMimeTypeFromFileName(name),
          bytes: bytes,
        ),
      ]);
    } on PlatformException catch (err) {
      if (!mounted) return;
      AppToast.show(
        context,
        message: err.message ?? 'Could not open photo library.',
        tone: AppToastTone.warning,
      );
    } on MissingPluginException {
      if (!mounted) return;
      AppToast.show(
        context,
        message: 'Photo library unavailable here. Use Choose File instead.',
      );
    }
  }

  Future<void> _pickFile() async {
    final res = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: true,
      type: FileType.custom,
      allowedExtensions: widget.allowDocuments
          ? const ['pdf', 'png', 'jpg', 'jpeg', 'webp', 'doc', 'docx']
          : const ['png', 'jpg', 'jpeg', 'webp'],
    );
    if (res == null) return;
    final picked = <({String name, String mime, Uint8List bytes})>[];
    for (final f in res.files) {
      var bytes = f.bytes;
      if (bytes == null && f.path != null) {
        bytes = await readFileBytesAtPath(f.path!);
      }
      if (bytes == null) continue;
      final mime = detectMimeTypeFromFileName(
        f.name,
        fallback: widget.allowDocuments ? 'application/pdf' : 'image/jpeg',
      );
      picked.add((name: f.name, mime: mime, bytes: bytes));
    }
    if (picked.isNotEmpty) widget.onFilesPicked(picked);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;

    return Container(
      padding: EdgeInsets.all(s.lg),
      decoration: BoxDecoration(
        color: c.ivory100,
        borderRadius: r.mdBorder,
        border: Border.all(color: c.line),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(
            widget.allowDocuments ? AppIcons.file : AppIcons.upload,
            size: 28,
            color: c.isDark ? c.brass500 : c.navy900,
          ),
          SizedBox(height: s.sm),
          Text(widget.label, style: t.bodyLarge.semibold),
          SizedBox(height: s.xxs),
          Text(
            widget.subtitle,
            style: t.caption,
            textAlign: TextAlign.center,
          ),
          SizedBox(height: s.md),
          Wrap(
            spacing: s.sm,
            runSpacing: s.xs,
            alignment: WrapAlignment.center,
            children: [
              AppPrimaryButton(
                label: 'Camera',
                leadingIcon: AppIcons.camera,
                onPressed: _pickFromCamera,
              ),
              AppSecondaryButton(
                label: 'Gallery',
                leadingIcon: AppIcons.image,
                onPressed: _pickFromGallery,
              ),
              AppSecondaryButton(
                label: widget.allowDocuments ? 'Choose File / PDF' : 'Files',
                leadingIcon:
                    widget.allowDocuments ? AppIcons.file : AppIcons.folder,
                onPressed: _pickFile,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Reorderable staff media manager grid with cover toggle, drag handles, and upload progress rings.
class ReorderableMediaGrid extends StatelessWidget {
  const ReorderableMediaGrid({
    required this.items,
    required this.onReorder,
    required this.onSetCover,
    required this.onDelete,
    this.onRetry,
    super.key,
  });

  final List<UploadedMediaItem> items;
  final void Function(int oldIndex, int newIndex) onReorder;
  final ValueChanged<UploadedMediaItem> onSetCover;
  final ValueChanged<UploadedMediaItem> onDelete;
  final ValueChanged<UploadedMediaItem>? onRetry;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const EmptyStateView(
        title: 'No media added yet',
        message: 'Upload campus photos or floor plans to display on the venue page.',
        icon: AppIcons.image,
      );
    }

    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      onReorderItem: onReorder,
      itemBuilder: (context, index) {
        final item = items[index];
        return Padding(
          key: ValueKey(item.id),
          padding: EdgeInsets.only(bottom: context.space.sm),
          child: SizedBox(
            height: 120,
            child: MediaTile(
              isCover: item.isCover,
              showDragHandle: true,
              uploadProgress: item.progress < 1.0 ? item.progress : null,
              errorMessage: item.errorMessage,
              onSetCover: () => onSetCover(item),
              onDelete: () => onDelete(item),
              onRetry: onRetry == null ? null : () => onRetry!(item),
              thumbnail: item.previewBytes != null
                  ? Image.memory(item.previewBytes!, fit: BoxFit.cover)
                  : item.contentType == 'application/pdf'
                      ? Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppIcon(
                                AppIcons.file,
                                size: 22,
                                color: context.colors.isDark
                                    ? context.colors.brass500
                                    : context.colors.navy900,
                              ),
                              SizedBox(width: context.space.xs),
                              Flexible(
                                child: Text(
                                  item.fileName,
                                  style: context.text.body,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        )
                      : SjbNetworkImage(url: item.publicUrl),
            ),
          ),
        );
      },
    );
  }
}
