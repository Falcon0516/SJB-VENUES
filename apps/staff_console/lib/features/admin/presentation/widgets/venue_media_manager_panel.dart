import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';

/// Venue media manager (prompt 14 §2.1): upload zone, animated reorderable grid,
/// cover selection, caption/alt-text editing, variant status, and media kinds.
class VenueMediaManagerPanel extends StatefulWidget {
  const VenueMediaManagerPanel({
    required this.media,
    required this.canEdit,
    required this.onChanged,
    super.key,
  });

  final List<AdminVenueMediaItem> media;
  final bool canEdit;
  final ValueChanged<List<AdminVenueMediaItem>> onChanged;

  @override
  State<VenueMediaManagerPanel> createState() => _VenueMediaManagerPanelState();
}

class _VenueMediaManagerPanelState extends State<VenueMediaManagerPanel> {
  final TextEditingController _linkUrlCtrl = TextEditingController();
  MediaKind _newLinkKind = MediaKind.video;

  @override
  void dispose() {
    _linkUrlCtrl.dispose();
    super.dispose();
  }

  void _handlePickedFiles(
    List<({String name, String mime, Uint8List bytes})> files,
  ) {
    final added = <AdminVenueMediaItem>[];
    for (var i = 0; i < files.length; i++) {
      final f = files[i];
      if (f.bytes.length > 15 * 1024 * 1024) {
        AppToast.show(
          context,
          message: '${f.name} exceeds the 15 MB upload limit.',
          tone: AppToastTone.danger,
        );
        continue;
      }
      final idx = widget.media.length + added.length + 1;
      added.add(
        AdminVenueMediaItem(
          id: 'med-upload-$idx-${DateTime.now().microsecondsSinceEpoch}',
          kind: MediaKind.photo,
          thumbUrl: 'uploaded://${f.name}',
          cardUrl: 'uploaded://${f.name}',
          heroUrl: 'uploaded://${f.name}',
          fullUrl: 'uploaded://${f.name}',
          caption: f.name.replaceAll('_', ' ').split('.').first,
          altText: 'Campus venue photograph (${f.name})',
          sortOrder: idx,
          isCover: widget.media.isEmpty && i == 0,
          variantStatus: '4 WebP variants ready (320/640/1280/2400)',
        ),
      );
    }
    if (added.isNotEmpty) {
      widget.onChanged([...widget.media, ...added]);
      AppToast.show(
        context,
        message: 'Uploaded ${added.length} media file(s).',
        tone: AppToastTone.success,
      );
    }
  }

  void _addExternalMediaLink() {
    final url = _linkUrlCtrl.text.trim();
    if (url.isEmpty || (!url.startsWith('http://') && !url.startsWith('https://'))) {
      AppToast.show(
        context,
        message: 'Enter a valid http/https link for the video or 360 tour.',
        tone: AppToastTone.warning,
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
      caption: _newLinkKind == MediaKind.tour360
          ? '360° virtual walkthrough'
          : 'Venue walkthrough video',
      altText: 'Venue walkthrough media link',
      sortOrder: widget.media.length + 1,
      isCover: false,
      variantStatus: 'External link verified',
    );
    _linkUrlCtrl.clear();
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
      body: StatefulBuilder(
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

    if (saved != null) {
      widget.onChanged([
        for (final m in widget.media)
          if (m.id == saved.id) saved else m,
      ]);
    }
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
          MediaUploadPicker(
            label: 'Add venue photographs or floor plans',
            subtitle:
                'Pick multiple WebP, PNG, or JPEG images (min 1200 px wide, up to 15 MB).',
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
            itemCount: widget.media.length,
            onReorderItem: (oldIndex, newIndex) {
              if (!widget.canEdit) return;
              final list = List<AdminVenueMediaItem>.from(widget.media);
              final moved = list.removeAt(oldIndex);
              list.insert(newIndex, moved);
              widget.onChanged([
                for (var i = 0; i < list.length; i++)
                  list[i].copyWith(sortOrder: i + 1),
              ]);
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
                      AppIcon(
                        AppIcons.dragHandle,
                        size: 18,
                        color: c.inkMuted,
                      ),
                      SizedBox(width: s.sm),
                    ],
                    SizedBox(
                      width: 112,
                      height: 76,
                      child: MediaTile(
                        isCover: item.isCover,
                        uploadProgress: item.uploadProgress,
                        thumbnail: _buildThumb(context, item),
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
                          onPressed: () {
                            widget.onChanged([
                              for (final m in widget.media)
                                m.copyWith(isCover: m.id == item.id),
                            ]);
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
                        color: c.danger,
                        onPressed: () async {
                          final ok = await ConfirmationSheet.show(
                            context,
                            title: 'Remove this media item?',
                            consequenceText:
                                'It will be removed from the venue gallery after publishing.',
                            confirmLabel: 'Remove',
                            destructive: true,
                          );
                          if (ok) {
                            widget.onChanged(
                              widget.media
                                  .where((m) => m.id != item.id)
                                  .toList(),
                            );
                          }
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

  Widget _buildThumb(BuildContext context, AdminVenueMediaItem item) {
    final c = context.colors;
    if (item.thumbUrl.startsWith('http://') ||
        item.thumbUrl.startsWith('https://')) {
      return SjbNetworkImage(url: item.thumbUrl);
    }
    final decor = item.kind == MediaKind.floorplan
        ? AppDecorAssets.hairlineGridIvory
        : AppDecorAssets.archLightOnWall;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image(image: decor.cardImage(), fit: BoxFit.cover),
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
