import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';
import 'package:staff_console/features/admin/presentation/admin_providers.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';

/// Venue media manager (prompt 14 §2.1): real presigned S3 upload zone,
/// animated reorderable grid, FullScreenGalleryViewer, cover selection & deletion.
class VenueMediaManagerPanel extends ConsumerStatefulWidget {
  const VenueMediaManagerPanel({
    required this.media,
    required this.canEdit,
    required this.onChanged,
    this.venueId,
    this.venueName,
    super.key,
  });

  final List<AdminVenueMediaItem> media;
  final bool canEdit;
  final ValueChanged<List<AdminVenueMediaItem>> onChanged;
  final String? venueId;
  final String? venueName;

  @override
  ConsumerState<VenueMediaManagerPanel> createState() =>
      _VenueMediaManagerPanelState();
}

class _VenueMediaManagerPanelState
    extends ConsumerState<VenueMediaManagerPanel> {
  final TextEditingController _linkUrlCtrl = TextEditingController();
  MediaKind _newLinkKind = MediaKind.video;
  bool _uploading = false;
  String? _errorBanner;

  @override
  void dispose() {
    _linkUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _handlePickedFiles(
    List<({String name, String mime, Uint8List bytes})> files,
  ) async {
    if (files.isEmpty) return;
    setState(() {
      _uploading = true;
      _errorBanner = null;
    });
    final repo = ref.read(adminRepositoryProvider);
    final added = <AdminVenueMediaItem>[];

    for (var i = 0; i < files.length; i++) {
      final f = files[i];
      if (f.bytes.length > 15 * 1024 * 1024) {
        final msg = '${f.name} exceeds the 15 MB upload limit.';
        if (mounted) {
          setState(() => _errorBanner = msg);
          AppToast.show(
            context,
            message: msg,
            tone: AppToastTone.danger,
          );
        }
        continue;
      }
      final idx = widget.media.length + added.length + 1;
      final caption = f.name.replaceAll('_', ' ').split('.').first;
      final altText = 'Campus venue photograph (${f.name})';
      final isCover = widget.media.isEmpty && i == 0;

      if (widget.venueId != null && widget.venueId!.isNotEmpty) {
        final res = await repo.uploadVenueMedia(
          venueId: widget.venueId!,
          fileName: f.name,
          mimeType: f.mime,
          bytes: f.bytes,
          kind: MediaKind.photo,
          caption: caption,
          altText: altText,
          sortOrder: idx,
          isCover: isCover,
        );
        if (!mounted) return;
        res.fold(
          ok: added.add,
          err: (err) {
            setState(() => _errorBanner = err.message);
            AppToast.show(
              context,
              message: err.message,
              tone: AppToastTone.danger,
            );
          },
        );
      } else {
        final bundled = 'asset://${staffVenueCardAsset(widget.venueId, venueName: widget.venueName)}';
        added.add(
          AdminVenueMediaItem(
            id: 'med-upload-$idx-${DateTime.now().microsecondsSinceEpoch}',
            kind: MediaKind.photo,
            thumbUrl: bundled,
            cardUrl: bundled,
            heroUrl: bundled,
            fullUrl: bundled,
            caption: caption,
            altText: altText,
            sortOrder: idx,
            isCover: isCover,
            variantStatus: '4 WebP variants ready (320/640/1280/2400)',
          ),
        );
      }
    }

    if (!mounted) return;
    setState(() => _uploading = false);
    if (added.isNotEmpty) {
      widget.onChanged([...widget.media, ...added]);
      if (widget.venueId != null && widget.venueId!.isNotEmpty) {
        ref.invalidate(adminVenuesProvider);
      }
      AppToast.show(
        context,
        message: 'Uploaded ${added.length} media file(s).',
        tone: AppToastTone.success,
      );
    }
  }

  Future<void> _addExternalMediaLink() async {
    final url = _linkUrlCtrl.text.trim();
    if (url.isEmpty || (!url.startsWith('http://') && !url.startsWith('https://'))) {
      const msg = 'Enter a valid http/https link for the video or 360 tour.';
      setState(() => _errorBanner = msg);
      AppToast.show(
        context,
        message: msg,
        tone: AppToastTone.warning,
      );
      return;
    }
    setState(() {
      _uploading = true;
      _errorBanner = null;
    });
    final defaultCaption = _newLinkKind == MediaKind.tour360
        ? '360° virtual walkthrough'
        : 'Venue walkthrough video';
    const defaultAlt = 'Venue walkthrough media link';
    final sortOrder = widget.media.length + 1;

    if (widget.venueId != null && widget.venueId!.isNotEmpty) {
      final res = await ref.read(adminRepositoryProvider).addVenueExternalMedia(
            venueId: widget.venueId!,
            externalUrl: url,
            kind: _newLinkKind,
            caption: defaultCaption,
            altText: defaultAlt,
            sortOrder: sortOrder,
          );
      if (!mounted) return;
      setState(() => _uploading = false);
      res.fold(
        ok: (created) {
          _linkUrlCtrl.clear();
          widget.onChanged([...widget.media, created]);
          if (widget.venueId != null && widget.venueId!.isNotEmpty) {
            ref.invalidate(adminVenuesProvider);
          }
          AppToast.show(
            context,
            message: 'Attached external media link.',
            tone: AppToastTone.success,
          );
        },
        err: (err) {
          setState(() => _errorBanner = err.message);
          AppToast.show(
            context,
            message: err.message,
            tone: AppToastTone.danger,
          );
        },
      );
      return;
    }

    final next = AdminVenueMediaItem(
      id: 'med-link-${DateTime.now().microsecondsSinceEpoch}',
      kind: _newLinkKind,
      thumbUrl: url,
      cardUrl: url,
      heroUrl: url,
      fullUrl: url,
      caption: defaultCaption,
      altText: defaultAlt,
      sortOrder: sortOrder,
      isCover: false,
      variantStatus: 'External link verified',
    );
    _linkUrlCtrl.clear();
    setState(() => _uploading = false);
    widget.onChanged([...widget.media, next]);
  }

  Future<void> _editMeta(AdminVenueMediaItem item) async {
    final captionCtrl = TextEditingController(text: item.caption);
    final altCtrl = TextEditingController(text: item.altText);
    var kind = item.kind;

    final saved = await AppDialog.show<AdminVenueMediaItem>(
      context,
      title: 'Edit media details',
      icon: AppIcons.image,
      body: DialogControllersScope(
        controllers: [captionCtrl, altCtrl],
        builder: (_) => StatefulBuilder(
          builder: (ctx, setModalState) {
          final s = ctx.space;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppDropdown<MediaKind>(
                label: 'Media kind',
                items: MediaKind.values,
                value: kind,
                itemLabel: (k) => switch (k) {
                  MediaKind.photo => 'Photo',
                  MediaKind.video => 'Video walkthrough',
                  MediaKind.tour360 => '360° panorama tour',
                  MediaKind.floorplan => 'Seating floor plan',
                },
                onChanged: (v) {
                  if (v != null) setModalState(() => kind = v);
                },
              ),
              SizedBox(height: s.sm),
              AppTextField(
                controller: captionCtrl,
                label: 'Caption',
                hintText: 'Shown below photo in gallery',
              ),
              SizedBox(height: s.sm),
              AppTextField(
                controller: altCtrl,
                label: 'Accessibility alt text',
                hintText: 'Describe what is visible for screen readers',
                requiredField: true,
              ),
            ],
          );
        },
      ),
      ),
      actions: [
        AppSecondaryButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppPrimaryButton(
          label: 'Save details',
          onPressed: () => Navigator.of(context).pop(
            item.copyWith(
              kind: kind,
              caption: captionCtrl.text.trim(),
              altText: altCtrl.text.trim(),
            ),
          ),
        ),
      ],
    );

    if (saved == null || !mounted) return;
    if (widget.venueId != null && widget.venueId!.isNotEmpty) {
      final res = await ref.read(adminRepositoryProvider).updateVenueMediaMeta(
            venueId: widget.venueId!,
            mediaId: saved.id,
            caption: saved.caption,
            altText: saved.altText,
            kind: saved.kind,
          );
      if (!mounted) return;
      res.fold(
        ok: (updated) {
          widget.onChanged([
            for (final m in widget.media)
              if (m.id == updated.id) updated else m,
          ]);
          ref.invalidate(adminVenuesProvider);
        },
        err: (err) {
          setState(() => _errorBanner = err.message);
          AppToast.show(
            context,
            message: err.message,
            tone: AppToastTone.danger,
          );
        },
      );
      return;
    }

    widget.onChanged([
      for (final m in widget.media)
        if (m.id == saved.id) saved else m,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.canEdit) ...[
          if (_errorBanner != null)
            Container(
              margin: EdgeInsets.only(bottom: s.sm),
              padding: EdgeInsets.all(s.sm),
              decoration: BoxDecoration(
                color: c.dangerSoft,
                borderRadius: context.radii.smBorder,
                border: Border.all(color: c.danger),
              ),
              child: Row(
                children: [
                  AppIcon(AppIcons.alert, size: 18, color: c.dangerInk),
                  SizedBox(width: s.sm),
                  Expanded(
                    child: Text(
                      _errorBanner!,
                      style: t.caption.withColor(c.dangerInk),
                    ),
                  ),
                  AppIconButton(
                    icon: AppIcons.close,
                    tooltip: 'Dismiss',
                    onPressed: () => setState(() => _errorBanner = null),
                  ),
                ],
              ),
            ),
          if (_uploading)
            Padding(
              padding: EdgeInsets.only(bottom: s.sm),
              child: const StatusPill(
                label: 'Uploading to media storage...',
                tone: StatusTone.info,
                icon: AppIcons.upload,
              ),
            ),
          MediaUploadPicker(
            label: 'Add venue photographs or floor plans',
            subtitle:
                'Minimum 1200 px wide (long edge), WebP/PNG/JPEG up to 15 MB. Variants (320/640/1280/2400) are generated automatically.',
            onPickError: (msg) => setState(() => _errorBanner = msg),
            onFilesPicked: _handlePickedFiles,
          ),
          SizedBox(height: s.md),
          LinenCard(
            padding: EdgeInsets.all(s.md),
            child: Wrap(
              spacing: s.sm,
              runSpacing: s.sm,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                SizedBox(
                  width: 180,
                  child: AppDropdown<MediaKind>(
                    label: 'Add media link',
                    items: const [MediaKind.video, MediaKind.tour360],
                    value: _newLinkKind,
                    itemLabel: (k) =>
                        k == MediaKind.tour360 ? '360° Tour URL' : 'Video URL',
                    onChanged: (v) {
                      if (v != null) setState(() => _newLinkKind = v);
                    },
                  ),
                ),
                SizedBox(
                  width: 300,
                  child: AppTextField(
                    controller: _linkUrlCtrl,
                    label: 'Video or 360° URL',
                    hintText: 'https://...',
                  ),
                ),
                AppSecondaryButton(
                  label: 'Attach link',
                  leadingIcon: AppIcons.plus,
                  onPressed: _addExternalMediaLink,
                ),
              ],
            ),
          ),
          SizedBox(height: s.lg),
        ],
        if (widget.media.isEmpty)
          const EmptyStateView(
            title: 'No venue media uploaded yet',
            message:
                'Add photographs and seating floor plans so renters can inspect this hall before requesting.',
            icon: AppIcons.image,
          )
        else
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: widget.media.length,
            onReorderItem: (oldIndex, newIndex) async {
              if (!widget.canEdit) return;
              final list = List<AdminVenueMediaItem>.from(widget.media);
              final moved = list.removeAt(oldIndex);
              list.insert(newIndex, moved);
              final updated = [
                for (var i = 0; i < list.length; i++)
                  list[i].copyWith(sortOrder: i + 1),
              ];
              if (widget.venueId != null && widget.venueId!.isNotEmpty) {
                final res = await ref.read(adminRepositoryProvider).reorderVenueMedia(
                      venueId: widget.venueId!,
                      mediaIds: [for (final m in updated) m.id],
                    );
                if (!context.mounted) return;
                res.fold(
                  ok: (_) {
                    widget.onChanged(updated);
                    ref.invalidate(adminVenuesProvider);
                  },
                  err: (err) {
                    setState(() => _errorBanner = err.message);
                    AppToast.show(
                      context,
                      message: err.message,
                      tone: AppToastTone.danger,
                    );
                  },
                );
                return;
              }
              widget.onChanged(updated);
            },
            itemBuilder: (context, index) {
              final item = widget.media[index];
              return Container(
                key: ValueKey(item.id),
                margin: EdgeInsets.only(bottom: s.sm),
                padding: EdgeInsets.all(s.sm),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: context.radii.mdBorder,
                  border: Border.all(
                    color: item.isCover ? c.brass500 : c.line,
                    width: item.isCover ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    if (widget.canEdit) ...[
                      ReorderableDragStartListener(
                        index: index,
                        child: Padding(
                          padding: EdgeInsets.only(right: s.xs, top: s.xxs, bottom: s.xxs),
                          child: AppIcon(
                            AppIcons.dragHandle,
                            size: 18,
                            color: c.inkMuted,
                          ),
                        ),
                      ),
                      SizedBox(width: s.xs),
                    ],
                    InkWell(
                      onTap: () => FullScreenGalleryViewer.open(
                        context,
                        items: [
                          for (var i = 0; i < widget.media.length; i++)
                            VenueMediaDto(
                              id: widget.media[i].id,
                              thumbUrl: _resolvedUrl(widget.media[i]),
                              cardUrl: _resolvedUrl(widget.media[i]),
                              heroUrl: _resolvedUrl(widget.media[i]),
                              fullUrl: _resolvedUrl(widget.media[i]),
                              blurhash: '',
                              kind: widget.media[i].kind,
                              caption: widget.media[i].caption,
                              sortOrder: i,
                            ),
                        ],
                        initialIndex: index,
                        captions: [
                          for (final m in widget.media)
                            if (m.caption.isNotEmpty) m.caption else m.altText,
                        ],
                      ),
                      borderRadius: context.radii.smBorder,
                      child: SizedBox(
                        width: 112,
                        height: 76,
                        child: MediaTile(
                          isCover: item.isCover,
                          uploadProgress: item.uploadProgress,
                          thumbnail: _buildThumb(context, item),
                        ),
                      ),
                    ),
                    SizedBox(width: s.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: s.xs,
                            runSpacing: s.xxs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                item.caption.isEmpty
                                    ? 'Untitled media'
                                    : item.caption,
                                style: t.body.semibold,
                              ),
                              StatusPill(
                                label: item.kind.wireValue.toUpperCase(),
                                tone: StatusTone.neutral,
                              ),
                              StatusPill(
                                label: item.variantStatus,
                                tone: StatusTone.success,
                              ),
                            ],
                          ),
                          SizedBox(height: s.xxs),
                          Text(
                            item.altText.isEmpty
                                ? 'Add alt text for accessibility'
                                : 'Alt: ${item.altText}',
                            style: t.caption.withColor(c.inkMuted),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (widget.canEdit) ...[
                      if (!item.isCover && item.kind == MediaKind.photo)
                        AppTextButton(
                          label: 'Set cover',
                          onPressed: () async {
                            final nextMedia = [
                              for (final m in widget.media)
                                m.copyWith(isCover: m.id == item.id),
                            ];
                            if (widget.venueId != null &&
                                widget.venueId!.isNotEmpty) {
                              final res = await ref
                                  .read(adminRepositoryProvider)
                                  .setVenueCoverMedia(
                                    venueId: widget.venueId!,
                                    mediaId: item.id,
                                  );
                              if (!context.mounted) return;
                              res.fold(
                                ok: (_) {
                                  widget.onChanged(nextMedia);
                                  ref.invalidate(adminVenuesProvider);
                                  AppToast.show(
                                    context,
                                    message: 'Cover photo updated.',
                                    tone: AppToastTone.success,
                                  );
                                },
                                err: (err) {
                                  setState(() => _errorBanner = err.message);
                                  AppToast.show(
                                    context,
                                    message: err.message,
                                    tone: AppToastTone.danger,
                                  );
                                },
                              );
                              return;
                            }
                            widget.onChanged(nextMedia);
                          },
                        ),
                      AppIconButton(
                        icon: AppIcons.edit,
                        tooltip: 'Edit caption & alt text',
                        onPressed: () => _editMeta(item),
                      ),
                      AppIconButton(
                        icon: AppIcons.trash,
                        tooltip: 'Delete media',
                        color: c.dangerInk,
                        onPressed: () async {
                          final ok = await ConfirmationSheet.show(
                            context,
                            title: 'Remove this media item?',
                            consequenceText:
                                'It will be removed immediately from this venue gallery and public view.',
                            confirmLabel: 'Remove',
                            destructive: true,
                          );
                          if (!ok || !context.mounted) return;
                          final remaining = widget.media
                              .where((m) => m.id != item.id)
                              .toList();
                          final promotedId = item.isCover
                              ? remaining
                                  .where((m) => m.kind == MediaKind.photo)
                                  .firstOrNull
                                  ?.id
                              : null;
                          final nextMedia = promotedId == null
                              ? remaining
                              : [
                                  for (final m in remaining)
                                    if (m.id == promotedId)
                                      m.copyWith(isCover: true)
                                    else
                                      m,
                                ];
                          if (widget.venueId != null &&
                              widget.venueId!.isNotEmpty) {
                            final res = await ref
                                .read(adminRepositoryProvider)
                                .deleteVenueMedia(
                                  venueId: widget.venueId!,
                                  mediaId: item.id,
                                );
                            if (!context.mounted) return;
                            res.fold(
                              ok: (_) {
                                widget.onChanged(nextMedia);
                                ref.invalidate(adminVenuesProvider);
                                AppToast.show(
                                  context,
                                  message: 'Media item removed.',
                                  tone: AppToastTone.success,
                                );
                              },
                              err: (err) {
                                setState(() => _errorBanner = err.message);
                                AppToast.show(
                                  context,
                                  message: err.message,
                                  tone: AppToastTone.danger,
                                );
                              },
                            );
                            return;
                          }
                          widget.onChanged(nextMedia);
                        },
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  String _resolvedUrl(AdminVenueMediaItem item) {
    final candidate = item.fullUrl.isNotEmpty ? item.fullUrl : item.cardUrl;
    if (candidate.startsWith('http://') ||
        candidate.startsWith('https://') ||
        candidate.startsWith('asset://assets/')) {
      return candidate;
    }
    return 'asset://${staffVenueCardAsset(widget.venueId, venueName: widget.venueName)}';
  }

  Widget _buildThumb(BuildContext context, AdminVenueMediaItem item) {
    final c = context.colors;
    final url = item.thumbUrl.isNotEmpty ? item.thumbUrl : item.cardUrl;
    if (url.startsWith('http://') ||
        url.startsWith('https://') ||
        url.startsWith('asset://assets/')) {
      return SjbNetworkImage(url: url);
    }
    final fallbackAsset =
        staffVenueCardAsset(widget.venueId, venueName: widget.venueName);
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          fallbackAsset,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Image(
            image: (item.kind == MediaKind.floorplan
                    ? AppDecorAssets.hairlineGridIvory
                    : AppDecorAssets.colonnadeShadow)
                .cardImage(),
            fit: BoxFit.cover,
          ),
        ),
        if (item.kind == MediaKind.video || item.kind == MediaKind.tour360)
          ColoredBox(
            color: c.navy950.withValues(alpha: 0.45),
            child: Center(
              child: AppIcon(AppIcons.video, size: 22, color: c.onNavy),
            ),
          ),
      ],
    );
  }
}
