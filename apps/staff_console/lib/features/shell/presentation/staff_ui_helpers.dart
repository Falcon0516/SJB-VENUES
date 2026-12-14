import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

/// Maps a venue id, slug, or display name to its bundled crisp WebP cover.
String staffVenueCardAsset(String? venueIdOrSlug, {String? venueName}) {
  final raw = '${venueIdOrSlug ?? ''} ${venueName ?? ''}'.toLowerCase();
  if (raw.contains('boardroom')) {
    return 'assets/venues/boardroom@card.webp';
  }
  if (raw.contains('csc') || raw.contains('computer')) {
    return 'assets/venues/csc_seminar@card.webp';
  }
  if (raw.contains('dept') || raw.contains('department')) {
    return 'assets/venues/dept_seminar@card.webp';
  }
  if (raw.contains('gallery') || raw.contains('exhibition')) {
    return 'assets/venues/gallery@card.webp';
  }
  if (raw.contains('stadium') ||
      raw.contains('amphitheatre') ||
      raw.contains('ground') ||
      raw.contains('open')) {
    return 'assets/venues/stadium@card.webp';
  }
  if (raw.contains('seminar')) {
    return 'assets/venues/dept_seminar@card.webp';
  }
  return 'assets/venues/main_auditorium@card.webp';
}

/// Maps an add-on id, slug, icon token, or display name to its bundled WebP photo.
String staffAddonCardAsset(
  String? addonIdOrSlug, {
  String? addonName,
  String? iconKey,
}) {
  final raw = '${addonIdOrSlug ?? ''} ${iconKey ?? ''} ${addonName ?? ''}'
      .toLowerCase();
  if (raw.contains('wireless') || raw.contains('mic')) {
    return 'assets/addons/wireless_mic@card.webp';
  }
  if (raw.contains('speaker') ||
      raw.contains('sound') ||
      raw.contains('audio') ||
      raw.contains('pa_')) {
    return 'assets/addons/speakers@card.webp';
  }
  if (raw.contains('projector') ||
      raw.contains('led') ||
      raw.contains('wall')) {
    return 'assets/addons/projector@card.webp';
  }
  if (raw.contains('light')) {
    return 'assets/addons/lighting@card.webp';
  }
  if (raw.contains('stream') ||
      raw.contains('record') ||
      raw.contains('camera')) {
    return 'assets/addons/live_stream@card.webp';
  }
  if (raw.contains('stage')) {
    return 'assets/addons/stage_extension@card.webp';
  }
  if (raw.contains('power') ||
      raw.contains('generator') ||
      raw.contains('ups') ||
      raw.contains('backup')) {
    return 'assets/addons/power_backup@card.webp';
  }
  if (raw.contains('ac') || raw.contains('cool') || raw.contains('hvac')) {
    return 'assets/addons/ac_boost@card.webp';
  }
  if (raw.contains('chair')) {
    return 'assets/addons/chairs@card.webp';
  }
  if (raw.contains('table')) {
    return 'assets/addons/tables@card.webp';
  }
  if (raw.contains('registration') || raw.contains('desk')) {
    return 'assets/addons/registration_desk@card.webp';
  }
  return 'assets/addons/podium@card.webp';
}

/// Returns true when [fileName] or [url] refers to a raster image format.
bool isImageFileNameOrUrl(String fileName, {String? url}) {
  final candidate = '${fileName.toLowerCase()} ${(url ?? '').toLowerCase()}';
  return candidate.contains('.png') ||
      candidate.contains('.jpg') ||
      candidate.contains('.jpeg') ||
      candidate.contains('.webp') ||
      candidate.contains('.gif');
}

/// Copies [value] to clipboard and shows a calm confirmation toast.
Future<void> copyWithFeedback(
  BuildContext context,
  String value, {
  String label = 'Copied',
}) async {
  await Clipboard.setData(ClipboardData(text: value));
  if (!context.mounted) return;
  AppToast.show(
    context,
    message: '$label: $value',
    tone: AppToastTone.success,
  );
}

/// Shared Riverpod provider for saving files to device Files / Downloads.
final deviceFileSaverProvider = Provider<DeviceFileSaver>((ref) {
  return DeviceFileSaver(dio: ref.watch(dioProvider));
});

/// Shared Riverpod provider for presigned S3 / MinIO uploads.
final presignedUploadServiceProvider = Provider<PresignedUploadService>((ref) {
  return PresignedUploadService(
    mediaRepository: ref.watch(mediaRepositoryProvider),
    dio: ref.watch(dioProvider),
  );
});

/// Saves [bytes] to Files / Downloads and shows an actionable Open / Share toast.
Future<SavedFileResult?> saveBytesWithFilesToast(
  BuildContext context,
  DeviceFileSaver saver, {
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  String? successLabel,
}) async {
  final Result<SavedFileResult, AppFailure> res;
  try {
    res = await saver.saveBytes(
      bytes: bytes,
      fileName: fileName,
      mimeType: mimeType,
    );
  } on MissingPluginException {
    if (!context.mounted) return null;
    AppToast.show(
      context,
      message: '${successLabel ?? fileName} prepared (${bytes.length} bytes).',
      tone: AppToastTone.success,
    );
    return SavedFileResult(
      fileName: fileName,
      mimeType: mimeType,
      bytes: bytes,
    );
  }
  if (!context.mounted) return null;
  return res.fold(
    ok: (saved) {
      final target = saved.savedToPublicDownloads
          ? 'Downloads / SJB Venue Hub'
          : (saved.savedPathOrUri ?? 'device files');
      AppToast.show(
        context,
        message: '${successLabel ?? fileName} saved to $target.',
        tone: AppToastTone.success,
        actionLabel: saved.savedPathOrUri != null ? 'Open' : 'Share',
        onAction: () {
          if (saved.savedPathOrUri != null) {
            unawaited(saver.openSavedFile(saved.savedPathOrUri!));
          } else {
            unawaited(saver.shareSavedFile(bytes, fileName, mimeType));
          }
        },
      );
      return saved;
    },
    err: (failure) {
      AppToast.show(
        context,
        message: failure.message,
        tone: AppToastTone.danger,
      );
      return null;
    },
  );
}

/// Calm Midnight Navy primary decision button for Staff Console approval CTAs.
///
/// Uses `c.navy900` (`#0F2238` light / `c.navy700` dark) instead of Saffron
/// gradients so high-risk Approve actions stay institutional and calm (UIUX §7.2).
class StaffCalmApproveButton extends StatelessWidget {
  const StaffCalmApproveButton({
    required this.label,
    required this.onPressed,
    this.leadingIcon = AppIcons.check,
    this.isLoading = false,
    this.expanded = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppIcons? leadingIcon;
  final bool isLoading;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final fill = c.isDark ? c.navy700 : c.navy900;
    final fg = c.onAnchor;

    return FilledButton(
      onPressed: isLoading ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: fill,
        disabledBackgroundColor:
            fill.withValues(alpha: AppColors.disabledOpacity),
        foregroundColor: fg,
        disabledForegroundColor:
            fg.withValues(alpha: AppColors.disabledOpacity),
        elevation: 0,
        minimumSize: Size(
          expanded ? double.infinity : s.minTouchTarget,
          s.buttonHeight,
        ),
        padding: EdgeInsets.symmetric(horizontal: s.lg),
        shape: RoundedRectangleBorder(borderRadius: r.mdBorder),
        textStyle: context.text.body.semibold,
      ),
      child: isLoading
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(fg),
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (leadingIcon != null) ...[
                  AppIcon(leadingIcon!, size: 18, color: fg),
                  SizedBox(width: s.xs),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
    );
  }
}

/// Disposes modal [TextEditingController]s only when the dialog route unmounts
/// after its exit animation completes, preventing used-after-dispose assertions.
class DialogControllersScope extends StatefulWidget {
  const DialogControllersScope({
    required this.controllers,
    required this.builder,
    super.key,
  });

  final List<TextEditingController> controllers;
  final WidgetBuilder builder;

  @override
  State<DialogControllersScope> createState() => _DialogControllersScopeState();
}

class _DialogControllersScopeState extends State<DialogControllersScope> {
  @override
  void dispose() {
    for (final c in widget.controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
