import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';

/// In-page document preview modal for PDFs & images using signed URLs (`13_APP_B` §5).
class DocumentPreviewDialog extends StatelessWidget {
  const DocumentPreviewDialog({
    required this.document,
    required this.referenceCode,
    required this.organiserName,
    super.key,
  });

  final StaffBookingDocument document;
  final String referenceCode;
  final String organiserName;

  static Future<void> show(
    BuildContext context, {
    required StaffBookingDocument document,
    required String referenceCode,
    required String organiserName,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => DocumentPreviewDialog(
        document: document,
        referenceCode: referenceCode,
        organiserName: organiserName,
      ),
    );
  }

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

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final isImage = document.mime.startsWith('image/');

    return Dialog(
      backgroundColor: c.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: r.lgBorder,
        side: BorderSide(color: c.line),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 620),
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
                    color: c.brass500,
                  ),
                  SizedBox(width: s.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          document.filename,
                          style: t.h3,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${_kindLabel(document.kind)} · ${_formatSize(document.sizeBytes)}',
                          style: t.caption,
                        ),
                      ],
                    ),
                  ),
                  StatusPill(
                    label: document.status == DocumentStatus.verified
                        ? 'Verified'
                        : (document.status == DocumentStatus.rejected
                            ? 'Rejected'
                            : 'Pending check'),
                    tone: document.status == DocumentStatus.verified
                        ? StatusTone.success
                        : (document.status == DocumentStatus.rejected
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
                    ? ClipRRect(
                        borderRadius: r.mdBorder,
                        child: AspectRatio(
                          aspectRatio: 16 / 10,
                          child: SjbNetworkImage(
                            url: document.previewUrl,
                            semanticLabel: document.filename,
                          ),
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
                                    'Signed PDF Document Preview',
                                    style: t.h3,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: s.md),
                            Divider(color: c.line, height: 1),
                            SizedBox(height: s.md),
                            Text(
                              'Organiser: $organiserName',
                              style: t.bodyLarge.semibold,
                            ),
                            SizedBox(height: s.xs),
                            Text(
                              'Booking Reference: $referenceCode',
                              style: t.body.tabular,
                            ),
                            SizedBox(height: s.md),
                            Text(
                              document.summaryNote ??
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
                                    color: c.brass500,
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
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AppSecondaryButton(
                    label: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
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
