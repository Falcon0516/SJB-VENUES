import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:media_kit/src/sjb_network_image.dart';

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
class PresignedUploadService {
  PresignedUploadService({
    required this.mediaRepository,
    required this.dio,
  });

  final MediaRepository mediaRepository;
  final Dio dio;

  Future<Result<UploadedMediaItem, AppFailure>> uploadBytes({
    required String fileName,
    required String contentType,
    required Uint8List bytes,
    bool isPrivateDocument = false,
    void Function(double progress)? onProgress,
  }) async {
    final ticketRes = await mediaRepository.createUploadTicket(
      fileName: fileName,
      contentType: contentType,
      byteSize: bytes.length,
      isPrivateDocument: isPrivateDocument,
    );

    return ticketRes.fold(
      err: Result.err,
      ok: (ticket) async {
        try {
          await dio.put<void>(
            ticket.presignedPutUrl,
            data: Stream.fromIterable([bytes]),
            options: Options(
              headers: {
                ...ticket.headers,
                Headers.contentLengthHeader: bytes.length,
              },
            ),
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
class MediaUploadPicker extends StatelessWidget {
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

  Future<void> _pickFromGallery() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    onFilesPicked([
      (name: file.name, mime: 'image/webp', bytes: bytes),
    ]);
  }

  Future<void> _pickFile() async {
    final res = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: true,
      type: FileType.custom,
      allowedExtensions: allowDocuments
          ? const ['pdf', 'png', 'jpg', 'jpeg', 'webp']
          : const ['png', 'jpg', 'jpeg', 'webp'],
    );
    if (res == null) return;
    final picked = <({String name, String mime, Uint8List bytes})>[];
    for (final f in res.files) {
      if (f.bytes == null) continue;
      final ext = (f.extension ?? 'webp').toLowerCase();
      final mime = ext == 'pdf' ? 'application/pdf' : 'image/$ext';
      picked.add((name: f.name, mime: mime, bytes: f.bytes!));
    }
    if (picked.isNotEmpty) onFilesPicked(picked);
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
            allowDocuments ? AppIcons.file : AppIcons.upload,
            size: 28,
            color: c.isDark ? c.brass500 : c.navy900,
          ),
          SizedBox(height: s.sm),
          Text(label, style: t.bodyLarge.semibold),
          SizedBox(height: s.xxs),
          Text(subtitle, style: t.caption),
          SizedBox(height: s.md),
          Wrap(
            spacing: s.sm,
            runSpacing: s.xs,
            alignment: WrapAlignment.center,
            children: [
              AppPrimaryButton(
                label: allowDocuments ? 'Choose files' : 'Browse files',
                leadingIcon: AppIcons.folder,
                onPressed: _pickFile,
              ),
              if (!allowDocuments)
                AppSecondaryButton(
                  label: 'Photo library',
                  leadingIcon: AppIcons.image,
                  onPressed: _pickFromGallery,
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
