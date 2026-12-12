import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/features/bookings/data/booking_file_actions.dart';
import 'package:venue_booking_app/features/profile/models/profile_models.dart';

/// Enlargeable document preview modal with mandatory top `×` close button,
/// interactive image zoom / `FullScreenGalleryViewer`, and real Files-app PDF save/open.
class DocumentPreviewSheet extends ConsumerStatefulWidget {
  const DocumentPreviewSheet({
    required this.document,
    this.previewBytes,
    super.key,
  });

  final VaultDocumentRecord document;
  final Uint8List? previewBytes;

  static Future<void> show(
    BuildContext context, {
    required VaultDocumentRecord document,
    Uint8List? previewBytes,
  }) {
    final kindLabel = document.kind.wireValue.replaceAll('_', ' ').toUpperCase();
    return AppBottomSheet.show<void>(
      context,
      title: document.fileName,
      subtitle: '$kindLabel · ${formatBytesLabel(document.byteSize)}',
      child: DocumentPreviewSheet(
        document: document,
        previewBytes: previewBytes,
      ),
    );
  }

  static String formatBytesLabel(int bytes) {
    if (bytes <= 0) return 'Uploaded file';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  @override
  ConsumerState<DocumentPreviewSheet> createState() =>
      _DocumentPreviewSheetState();
}

class _DocumentPreviewSheetState extends ConsumerState<DocumentPreviewSheet> {
  Uint8List? _loadedBytes;
  bool _loading = false;
  bool _saving = false;

  bool get _isImage {
    final mime = widget.document.contentType.toLowerCase();
    final name = widget.document.fileName.toLowerCase();
    return mime.startsWith('image/') ||
        name.endsWith('.jpg') ||
        name.endsWith('.jpeg') ||
        name.endsWith('.png') ||
        name.endsWith('.webp');
  }

  bool get _hasRemoteImageUrl {
    final url = widget.document.publicUrl?.trim() ?? '';
    return url.isNotEmpty &&
        !url.contains('localhost') &&
        !url.contains('127.0.0.1');
  }

  @override
  void initState() {
    super.initState();
    _loadedBytes = widget.previewBytes;
    if (_isImage &&
        _loadedBytes == null &&
        !_hasRemoteImageUrl &&
        widget.document.id.isNotEmpty) {
      _prefetchBytes();
    }
  }

  Future<void> _prefetchBytes() async {
    setState(() => _loading = true);
    final res = await ref
        .read(profileRepositoryProvider)
        .downloadDocumentBytes(widget.document.id);
    if (!mounted) return;
    final bytes = res.getOrNull;
    setState(() {
      _loading = false;
      if (bytes != null && bytes.isNotEmpty) {
        _loadedBytes = bytes;
      }
    });
  }

  Future<void> _saveToFiles() async {
    setState(() => _saving = true);
    try {
      await BookingFileActions.downloadAndSaveDocument(
        context,
        ref,
        documentId: widget.document.id,
        fileName: widget.document.fileName,
        mimeType: widget.document.contentType,
        fallbackUrl: widget.document.publicUrl,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final doc = widget.document;

    Widget previewBody;
    if (_isImage && (_loadedBytes != null || _hasRemoteImageUrl)) {
      previewBody = ClipRRect(
        borderRadius: r.mdBorder,
        child: Container(
          height: 240,
          width: double.infinity,
          color: c.navy950,
          child: Stack(
            fit: StackFit.expand,
            children: [
              InteractiveViewer(
                minScale: 1,
                maxScale: 3.5,
                child: _loadedBytes != null
                    ? Image.memory(
                        _loadedBytes!,
                        fit: BoxFit.contain,
                      )
                    : SjbNetworkImage(
                        url: doc.publicUrl!,
                        fit: BoxFit.contain,
                      ),
              ),
              if (_hasRemoteImageUrl)
                Positioned(
                  right: s.sm,
                  bottom: s.sm,
                  child: AppSecondaryButton(
                    label: 'Enlarge',
                    leadingIcon: AppIcons.search,
                    onPressed: () {
                      FullScreenGalleryViewer.open(
                        context,
                        items: [
                          VenueMediaDto(
                            id: doc.id,
                            kind: MediaKind.photo,
                            thumbUrl: doc.publicUrl!,
                            cardUrl: doc.publicUrl!,
                            heroUrl: doc.publicUrl!,
                            fullUrl: doc.publicUrl!,
                            blurhash: '',
                            caption: doc.fileName,
                          ),
                        ],
                        captions: [doc.fileName],
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    } else if (_loading) {
      previewBody = Container(
        height: 180,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.ivory100,
          borderRadius: r.mdBorder,
          border: Border.all(color: c.line),
        ),
        child: const BrassArcIndicator(),
      );
    } else {
      previewBody = Container(
        width: double.infinity,
        padding: EdgeInsets.all(s.lg),
        decoration: BoxDecoration(
          color: c.ivory100,
          borderRadius: r.mdBorder,
          border: Border.all(color: c.line),
        ),
        child: Column(
          children: [
            AppIcon(AppIcons.file, size: 36, color: c.brassInk),
            SizedBox(height: s.sm),
            Text(doc.fileName, style: t.bodyLarge.semibold),
            SizedBox(height: s.xxs),
            Text(
              '${doc.contentType} · ${DocumentPreviewSheet.formatBytesLabel(doc.byteSize)}',
              style: t.caption.withColor(c.inkMuted),
            ),
            SizedBox(height: s.xs),
            Text(
              'Stored privately in your document vault and attached to bookings.',
              textAlign: TextAlign.center,
              style: t.caption.withColor(c.inkMuted),
            ),
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        previewBody,
        SizedBox(height: s.md),
        AppPrimaryButton(
          label: _saving ? 'Saving…' : 'Save & Open in Files',
          leadingIcon: AppIcons.download,
          isLoading: _saving,
          expanded: true,
          onPressed: _saving ? null : _saveToFiles,
        ),
      ],
    );
  }
}
