import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:staff_console/features/requests/presentation/requests_controller.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';

/// In-page document preview modal with pinch-zoom gallery, staff Verify/Reject
/// controls, and real Download to Phone Files App.
class DocumentPreviewDialog extends ConsumerStatefulWidget {
  const DocumentPreviewDialog({
    required this.document,
    required this.referenceCode,
    required this.organiserName,
    this.bookingId,
    super.key,
  });

  final StaffBookingDocument document;
  final String referenceCode;
  final String organiserName;
  final String? bookingId;

  static Future<void> show(
    BuildContext context, {
    required StaffBookingDocument document,
    required String referenceCode,
    required String organiserName,
    String? bookingId,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => DocumentPreviewDialog(
        document: document,
        referenceCode: referenceCode,
        organiserName: organiserName,
        bookingId: bookingId,
      ),
    );
  }

  @override
  ConsumerState<DocumentPreviewDialog> createState() =>
      _DocumentPreviewDialogState();
}

class _DocumentPreviewDialogState extends ConsumerState<DocumentPreviewDialog> {
  late DocumentStatus _status = widget.document.status;
  late String? _note = widget.document.summaryNote;
  bool _verifying = false;
  bool _downloading = false;

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = (bytes / 1024).round();
    return '$kb KB';
  }

  String _kindLabel(DocumentKind kind) => switch (kind) {
        DocumentKind.idProof => 'Coordinator ID proof',
        DocumentKind.orgLetter => 'Organisation request letter',
        DocumentKind.gstCertificate => 'GST registration certificate',
        DocumentKind.eventPermit => 'Event clearance permit',
        DocumentKind.other => 'Supporting document',
      };

  Future<void> _verify(bool verified) async {
    final bookingId = widget.bookingId;
    if (bookingId == null || bookingId.isEmpty) return;

    String? rejectionNote;
    if (!verified) {
      final ctrl = TextEditingController();
      final ok = await AppDialog.show<bool>(
        context,
        icon: AppIcons.alert,
        title: 'Reject ${widget.document.filename}?',
        body: AppTextArea(
          controller: ctrl,
          label: 'Reason shown to staff & organiser',
          hintText: 'e.g. Blurry ID number — please upload a clearer scan.',
          minLines: 2,
          maxLines: 3,
        ),
        actions: [
          AppSecondaryButton(
            label: 'Cancel',
            onPressed: () => Navigator.of(context).pop(false),
          ),
          AppDestructiveButton(
            label: 'Reject document',
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      );
      rejectionNote = ctrl.text.trim();
      ctrl.dispose();
      if (ok != true || !mounted) return;
    }

    setState(() => _verifying = true);
    final res = await ref.read(requestActionsProvider).verifyDocument(
          bookingId: bookingId,
          documentId: widget.document.id,
          verified: verified,
          note: rejectionNote,
        );
    if (!mounted) return;
    setState(() => _verifying = false);
    res.fold(
      ok: (updated) {
        setState(() {
          _status = updated.status;
          _note = updated.summaryNote ?? rejectionNote ?? _note;
        });
        AppToast.show(
          context,
          message: verified
              ? '${widget.document.filename} marked as verified.'
              : '${widget.document.filename} marked as rejected.',
          tone: verified ? AppToastTone.success : AppToastTone.warning,
        );
      },
      err: (f) => AppToast.show(
        context,
        message: f.message,
        tone: AppToastTone.danger,
      ),
    );
  }

  Future<void> _download() async {
    setState(() => _downloading = true);
    final res = await ref.read(requestActionsProvider).downloadDocumentBytes(
          documentId: widget.document.id,
          fallbackUrl: widget.document.previewUrl,
        );
    if (!mounted) return;
    setState(() => _downloading = false);
    await res.fold(
      ok: (bytes) async {
        final saver = ref.read(deviceFileSaverProvider);
        await saveBytesWithFilesToast(
          context,
          saver,
          bytes: bytes,
          fileName: widget.document.filename,
          mimeType: widget.document.mime,
          successLabel: widget.document.filename,
        );
      },
      err: (f) async {
        if (!mounted) return;
        AppToast.show(
          context,
          message: f.message,
          tone: AppToastTone.danger,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final doc = widget.document;
    final auth = ref.watch(authControllerProvider);
    final canVerify = widget.bookingId != null &&
        widget.bookingId!.isNotEmpty &&
        (auth.hasPermission(PermissionCode.bookingsApprove) ||
            auth.hasPermission(PermissionCode.usersManage));
    final isImage = doc.mime.startsWith('image/') ||
        isImageFileNameOrUrl(doc.filename, url: doc.previewUrl);

    return Dialog(
      backgroundColor: c.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: r.lgBorder,
        side: BorderSide(color: c.line),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 660),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(s.lg, s.md, s.sm, s.md),
              child: Row(
                children: [
                  AppIcon(
                    isImage ? AppIcons.image : AppIcons.file,
                    size: 20,
                    color: c.brassInk,
                  ),
                  SizedBox(width: s.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          doc.filename,
                          style: t.h3,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${_kindLabel(doc.kind)} · ${_formatSize(doc.sizeBytes)}',
                          style: t.caption,
                        ),
                      ],
                    ),
                  ),
                  StatusPill(
                    label: _status == DocumentStatus.verified
                        ? 'Verified'
                        : (_status == DocumentStatus.rejected
                            ? 'Rejected'
                            : 'Pending check'),
                    tone: _status == DocumentStatus.verified
                        ? StatusTone.success
                        : (_status == DocumentStatus.rejected
                            ? StatusTone.danger
                            : StatusTone.warning),
                  ),
                  SizedBox(width: s.xs),
                  AppIconButton(
                    icon: AppIcons.close,
                    tooltip: 'Close preview',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Divider(color: c.line, height: 1),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(s.lg),
                child: isImage
                    ? InkWell(
                        onTap: doc.previewUrl.isEmpty
                            ? null
                            : () => FullScreenGalleryViewer.open(
                                  context,
                                  items: [
                                    VenueMediaDto(
                                      id: doc.id,
                                      thumbUrl: doc.previewUrl,
                                      cardUrl: doc.previewUrl,
                                      heroUrl: doc.previewUrl,
                                      fullUrl: doc.previewUrl,
                                      blurhash: '',
                                      kind: MediaKind.photo,
                                      caption: doc.filename,
                                    ),
                                  ],
                                  captions: [doc.filename],
                                ),
                        borderRadius: r.mdBorder,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ClipRRect(
                              borderRadius: r.mdBorder,
                              child: AspectRatio(
                                aspectRatio: 16 / 10,
                                child: SjbNetworkImage(
                                  url: doc.previewUrl,
                                  semanticLabel: doc.filename,
                                ),
                              ),
                            ),
                            SizedBox(height: s.xs),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                AppIcon(
                                  AppIcons.eye,
                                  size: 14,
                                  color: c.inkMuted,
                                ),
                                SizedBox(width: s.xxs),
                                Text(
                                  'Tap image to open full-screen zoom viewer',
                                  style: t.caption.withColor(c.inkMuted),
                                ),
                              ],
                            ),
                          ],
                        ),
                      )
                    : LinenCard(
                        padding: EdgeInsets.all(s.xl),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const BrandMark(size: 28),
                                SizedBox(width: s.sm),
                                Expanded(
                                  child: Text(
                                    'Signed Document Preview',
                                    style: t.h3,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: s.md),
                            Divider(color: c.line, height: 1),
                            SizedBox(height: s.md),
                            Text(
                              'Organiser: ${widget.organiserName}',
                              style: t.bodyLarge.semibold,
                            ),
                            SizedBox(height: s.xs),
                            Text(
                              'Booking Reference: ${widget.referenceCode}',
                              style: t.body.tabular,
                            ),
                            SizedBox(height: s.md),
                            Text(
                              _note ??
                                  'Submitted authorisation document attached for institutional review.',
                              style: t.body,
                            ),
                            SizedBox(height: s.lg),
                            Container(
                              padding: EdgeInsets.all(s.md),
                              decoration: BoxDecoration(
                                color: c.surface,
                                borderRadius: r.smBorder,
                                border: Border.all(color: c.line),
                              ),
                              child: Row(
                                children: [
                                  AppIcon(
                                    AppIcons.lock,
                                    size: 16,
                                    color: c.brassInk,
                                  ),
                                  SizedBox(width: s.sm),
                                  Expanded(
                                    child: Text(
                                      'Viewed via short-lived signed storage URL. Do not redistribute outside campus administration.',
                                      style: t.caption,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
            Divider(color: c.line, height: 1),
            Padding(
              padding: EdgeInsets.all(s.md),
              child: Wrap(
                spacing: s.xs,
                runSpacing: s.xs,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppSecondaryButton(
                    label: 'Download',
                    leadingIcon: AppIcons.download,
                    isLoading: _downloading,
                    onPressed: _download,
                  ),
                  Wrap(
                    spacing: s.xs,
                    runSpacing: s.xs,
                    children: [
                      if (canVerify && _status != DocumentStatus.rejected)
                        AppDestructiveButton(
                          label: 'Reject',
                          onPressed: _verifying ? null : () => _verify(false),
                        ),
                      if (canVerify && _status != DocumentStatus.verified)
                        AppPrimaryButton(
                          label: 'Verify',
                          leadingIcon: AppIcons.shieldCheck,
                          isLoading: _verifying,
                          onPressed: () => _verify(true),
                        ),
                      AppSecondaryButton(
                        label: 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
