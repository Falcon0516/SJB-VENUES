import 'dart:convert';
import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

/// Shared [DeviceFileSaver] provider (overrideable in widget/unit tests).
final deviceFileSaverProvider = Provider<DeviceFileSaver>((ref) {
  return DeviceFileSaver();
});

/// Builds RFC 5545 UTF-8 `.ics` bytes for any campus booking event.
Uint8List buildBookingIcsBytes({
  required String referenceCode,
  required String title,
  required String venueName,
  required DateTime startsAtUtc,
  required DateTime endsAtUtc,
  String? campusLocation,
  String? description,
}) {
  String fmtUtc(DateTime dt) {
    final u = dt.toUtc();
    final y = u.year.toString().padLeft(4, '0');
    final m = u.month.toString().padLeft(2, '0');
    final d = u.day.toString().padLeft(2, '0');
    final hh = u.hour.toString().padLeft(2, '0');
    final mm = u.minute.toString().padLeft(2, '0');
    final ss = u.second.toString().padLeft(2, '0');
    return '$y$m${d}T$hh$mm${ss}Z';
  }

  String esc(String input) => input
      .replaceAll(r'\', r'\\')
      .replaceAll('\n', r'\n')
      .replaceAll(',', r'\,')
      .replaceAll(';', r'\;');

  final now = DateTime.now().toUtc();
  final locationText = [
    venueName,
    if (campusLocation != null && campusLocation.trim().isNotEmpty)
      campusLocation.trim(),
    'SJB Institute of Technology, Bengaluru',
  ].join(', ');

  final lines = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//SJB Venue Hub//Campus Booking//EN',
    'CALSCALE:GREGORIAN',
    'METHOD:PUBLISH',
    'BEGIN:VEVENT',
    'UID:${esc(referenceCode)}@venues.sjbit.edu.in',
    'DTSTAMP:${fmtUtc(now)}',
    'DTSTART:${fmtUtc(startsAtUtc)}',
    'DTEND:${fmtUtc(endsAtUtc)}',
    'SUMMARY:${esc('$title — $venueName ($referenceCode)')}',
    'LOCATION:${esc(locationText)}',
    'DESCRIPTION:${esc(description ?? 'Campus venue booking reference $referenceCode.')}',
    'END:VEVENT',
    'END:VCALENDAR',
  ];
  return Uint8List.fromList(utf8.encode('${lines.join('\r\n')}\r\n'));
}

/// Coordinates real PDF downloads, private document downloads, `.ics` exports,
/// and immediate Files-app Open / Share affordances.
abstract final class BookingFileActions {
  static Future<Result<SavedFileResult, AppFailure>> saveInvoicePdfToDevice(
    WidgetRef ref, {
    required String bookingId,
    required String invoiceNumber,
    String? fallbackPdfUrl,
    String? kind,
  }) async {
    final repo = ref.read(profileRepositoryProvider);
    final saver = ref.read(deviceFileSaverProvider);
    final safeNum = DeviceFileSaver.sanitizeFileName(invoiceNumber);
    final fileName = safeNum.toLowerCase().endsWith('.pdf')
        ? safeNum
        : '$safeNum.pdf';

    final bytesRes = await repo.downloadBookingInvoicePdf(
      bookingId,
      kind: kind,
    );
    final downloadedBytes = bytesRes.getOrNull;
    if (downloadedBytes != null && downloadedBytes.isNotEmpty) {
      return saver.saveBytes(
        bytes: downloadedBytes,
        fileName: fileName,
        mimeType: 'application/pdf',
      );
    }
    if (fallbackPdfUrl != null &&
        fallbackPdfUrl.trim().isNotEmpty &&
        !fallbackPdfUrl.contains('localhost')) {
      return saver.saveRemoteFile(
        url: fallbackPdfUrl.trim(),
        fileName: fileName,
        mimeType: 'application/pdf',
      );
    }
    return Result.err(
      bytesRes.errorOrNull ??
          const UnexpectedFailure(message: 'Could not download invoice PDF.'),
    );
  }

  static Future<SavedFileResult?> downloadAndSaveInvoicePdf(
    BuildContext context,
    WidgetRef ref, {
    required String bookingId,
    required String invoiceNumber,
    String? fallbackPdfUrl,
    String? kind,
  }) async {
    final saver = ref.read(deviceFileSaverProvider);
    final saveResult = await saveInvoicePdfToDevice(
      ref,
      bookingId: bookingId,
      invoiceNumber: invoiceNumber,
      fallbackPdfUrl: fallbackPdfUrl,
      kind: kind,
    );

    if (!context.mounted) return saveResult.getOrNull;
    return presentSavedOutcome(
      context,
      saver: saver,
      result: saveResult,
      successHeading: 'Invoice saved to Files',
      emptyFailureMessage: 'Could not save invoice PDF.',
    );
  }

  static Future<SavedFileResult?> saveAndExportBookingIcs(
    BuildContext context,
    WidgetRef ref, {
    required String referenceCode,
    required String title,
    required String venueName,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    String? campusLocation,
    String? description,
  }) async {
    final saver = ref.read(deviceFileSaverProvider);
    final bytes = buildBookingIcsBytes(
      referenceCode: referenceCode,
      title: title,
      venueName: venueName,
      startsAtUtc: startsAtUtc,
      endsAtUtc: endsAtUtc,
      campusLocation: campusLocation,
      description: description,
    );
    final safeRef = DeviceFileSaver.sanitizeFileName(referenceCode);
    final saveResult = await saver.saveBytes(
      bytes: bytes,
      fileName: 'sjb-$safeRef.ics',
      mimeType: 'text/calendar',
    );
    if (!context.mounted) return saveResult.getOrNull;
    return presentSavedOutcome(
      context,
      saver: saver,
      result: saveResult,
      successHeading: 'Calendar invite saved',
      emptyFailureMessage: 'Could not save calendar invite.',
    );
  }

  static Future<SavedFileResult?> downloadAndSaveDocument(
    BuildContext context,
    WidgetRef ref, {
    required String documentId,
    required String fileName,
    required String mimeType,
    String? fallbackUrl,
  }) async {
    final repo = ref.read(profileRepositoryProvider);
    final saver = ref.read(deviceFileSaverProvider);
    final bytesRes = await repo.downloadDocumentBytes(documentId);
    final downloadedBytes = bytesRes.getOrNull;

    Result<SavedFileResult, AppFailure> saveResult;
    if (downloadedBytes != null && downloadedBytes.isNotEmpty) {
      saveResult = await saver.saveBytes(
        bytes: downloadedBytes,
        fileName: fileName,
        mimeType: mimeType,
      );
    } else if (fallbackUrl != null &&
        fallbackUrl.trim().isNotEmpty &&
        !fallbackUrl.contains('localhost')) {
      saveResult = await saver.saveRemoteFile(
        url: fallbackUrl.trim(),
        fileName: fileName,
        mimeType: mimeType,
      );
    } else {
      saveResult = Result.err(
        bytesRes.errorOrNull ??
            const UnexpectedFailure(message: 'Could not download document.'),
      );
    }

    if (!context.mounted) return saveResult.getOrNull;
    return presentSavedOutcome(
      context,
      saver: saver,
      result: saveResult,
      successHeading: 'Document saved to Files',
      emptyFailureMessage: 'Could not save document.',
    );
  }

  static Future<SavedFileResult?> presentSavedOutcome(
    BuildContext context, {
    required DeviceFileSaver saver,
    required Result<SavedFileResult, AppFailure> result,
    required String successHeading,
    required String emptyFailureMessage,
  }) async {
    final saved = result.getOrNull;
    if (saved == null) {
      AppToast.show(
        context,
        message: result.errorOrNull?.message ?? emptyFailureMessage,
        tone: AppToastTone.danger,
      );
      return null;
    }

    await AppDialog.show<void>(
      context,
      icon: AppIcons.checkCircle,
      title: successHeading,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            saved.fileName,
            style: context.text.bodyLarge.semibold,
          ),
          SizedBox(height: context.space.xs),
          Text(
            saved.savedToPublicDownloads
                ? 'Saved to Downloads/SJB Venue Hub (${saved.savedPathOrUri ?? saved.fileName}) and visible in your Files app.'
                : saved.savedPathOrUri != null
                    ? 'Saved on device at: ${saved.savedPathOrUri}'
                    : 'Ready to open or share via your device sheet.',
            style: context.text.caption.withColor(context.colors.inkMuted),
          ),
        ],
      ),
      actions: [
        AppSecondaryButton(
          label: 'Share',
          leadingIcon: AppIcons.externalLink,
          onPressed: () {
            saver.shareSavedFile(saved.bytes, saved.fileName, saved.mimeType);
          },
        ),
        if (saved.savedPathOrUri != null && saved.savedPathOrUri!.isNotEmpty)
          AppPrimaryButton(
            label: 'Open',
            leadingIcon: AppIcons.file,
            onPressed: () {
              final uri = saved.savedPathOrUri!;
              Navigator.of(context).pop();
              saver.openSavedFile(uri);
            },
          )
        else
          AppPrimaryButton(
            label: 'Done',
            onPressed: () => Navigator.of(context).pop(),
          ),
      ],
    );
    return saved;
  }
}
