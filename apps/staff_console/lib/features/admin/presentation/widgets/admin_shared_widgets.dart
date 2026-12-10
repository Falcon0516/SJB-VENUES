import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';

/// Enforces RBAC view & edit permissions across Admin & Super Admin editors.
class AdminPermissionGate extends ConsumerWidget {
  const AdminPermissionGate({
    required this.viewPermission,
    required this.editPermission,
    required this.builder,
    this.forbiddenMessage,
    super.key,
  });

  final String viewPermission;
  final String editPermission;
  final Widget Function(BuildContext context, {required bool canEdit}) builder;
  final String? forbiddenMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final canView =
        auth.hasPermission(viewPermission) || auth.hasPermission(editPermission);
    if (!canView) {
      return Center(
        child: ForbiddenStateView(
          message: forbiddenMessage ??
              'Your role does not include access to this section. Contact the Super Admin if you need permission.',
          onBack: () => context.go('/home'),
        ),
      );
    }

    final isCompact = context.isCompact;
    final canEdit = auth.hasPermission(editPermission) && !isCompact;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isCompact)
          const _NoticeStrip(
            icon: AppIcons.desktop,
            message:
                'Open on a computer to edit configuration. Viewing in read-only mode.',
          )
        else if (!auth.hasPermission(editPermission))
          const _NoticeStrip(
            icon: AppIcons.lock,
            message:
                'Read-only access. You can inspect settings here, but editing requires higher permission.',
          ),
        Expanded(child: builder(context, canEdit: canEdit)),
      ],
    );
  }
}

class _NoticeStrip extends StatelessWidget {
  const _NoticeStrip({required this.icon, required this.message});

  final AppIcons icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.sm),
      decoration: BoxDecoration(
        color: c.brass100,
        border: Border(bottom: BorderSide(color: c.brass500)),
      ),
      child: Row(
        children: [
          AppIcon(icon, size: 16, color: c.ink),
          SizedBox(width: s.sm),
          Expanded(
            child: Text(message, style: context.text.caption.semibold),
          ),
        ],
      ),
    );
  }
}

/// Keyboard save shortcut (`Ctrl+S` / `Cmd+S`) for admin & setup editors.
class AdminKeyboardSaveScope extends StatelessWidget {
  const AdminKeyboardSaveScope({
    required this.onSave,
    required this.child,
    super.key,
  });

  final VoidCallback? onSave;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        if (onSave != null)
          const SingleActivator(LogicalKeyboardKey.keyS, meta: true): onSave!,
        if (onSave != null)
          const SingleActivator(LogicalKeyboardKey.keyS, control: true):
              onSave!,
      },
      child: Focus(child: child),
    );
  }
}

/// Draft-and-publish toolbar with autosave indicator, DeviceFrame preview,
/// version history restore, and DiffViewer publish confirmation.
class DraftPublishBar extends StatelessWidget {
  const DraftPublishBar({
    required this.hasPendingDraft,
    required this.isSavingDraft,
    required this.publishedVersion,
    required this.lastChangedBy,
    required this.lastChangedRelative,
    required this.canEdit,
    required this.onPreview,
    required this.onPublish,
    required this.onShowVersions,
    this.onSaveDraft,
    super.key,
  });

  final bool hasPendingDraft;
  final bool isSavingDraft;
  final int publishedVersion;
  final String lastChangedBy;
  final String lastChangedRelative;
  final bool canEdit;
  final VoidCallback onPreview;
  final VoidCallback onPublish;
  final VoidCallback onShowVersions;
  final VoidCallback? onSaveDraft;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.sm),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: context.radii.mdBorder,
        border: Border.all(color: c.line),
      ),
      child: Wrap(
        spacing: s.md,
        runSpacing: s.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Wrap(
            spacing: s.sm,
            runSpacing: s.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AnimatedSwitcher(
                duration: context.motion.base,
                child: isSavingDraft
                    ? const StatusPill(
                        key: ValueKey('saving'),
                        label: 'Saving draft...',
                        tone: StatusTone.info,
                        icon: AppIcons.refresh,
                      )
                    : hasPendingDraft
                        ? const StatusPill(
                            key: ValueKey('draft'),
                            label: 'Draft saved',
                            tone: StatusTone.brass,
                            icon: AppIcons.check,
                          )
                        : StatusPill(
                            key: const ValueKey('published'),
                            label: 'Published v$publishedVersion',
                            tone: StatusTone.success,
                            icon: AppIcons.checkCircle,
                          ),
              ),
              Text(
                'Last changed by $lastChangedBy, $lastChangedRelative',
                style: t.caption.withColor(c.inkMuted),
              ),
            ],
          ),
          Wrap(
            spacing: s.xs,
            runSpacing: s.xs,
            children: [
              AppSecondaryButton(
                label: 'History',
                leadingIcon: AppIcons.history,
                onPressed: onShowVersions,
              ),
              AppSecondaryButton(
                label: 'Preview',
                leadingIcon: AppIcons.eye,
                onPressed: onPreview,
              ),
              if (canEdit && onSaveDraft != null)
                AppSecondaryButton(
                  label: 'Save draft',
                  leadingIcon: AppIcons.edit,
                  onPressed: onSaveDraft,
                ),
              if (canEdit)
                AppPrimaryButton(
                  label: 'Publish',
                  leadingIcon: AppIcons.check,
                  onPressed: onPublish,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shows a faithful renter-facing preview inside [DeviceFrame] with Phone/Desktop toggle.
Future<void> showDevicePreviewDialog(
  BuildContext context, {
  required String title,
  required Widget Function(DeviceFramePreset preset) builder,
}) {
  var preset = DeviceFramePreset.phone;
  return showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final s = ctx.space;
        final c = ctx.colors;
        return Dialog(
          backgroundColor: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: ctx.radii.lgBorder,
            side: BorderSide(color: c.line),
          ),
          child: SizedBox(
            width: 960,
            height: 760,
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.all(s.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Preview as renter — $title',
                          style: ctx.text.h2,
                        ),
                      ),
                      SizedBox(
                        width: 240,
                        child: AppSegmentedControl<DeviceFramePreset>(
                          segments: const {
                            DeviceFramePreset.phone: 'Phone',
                            DeviceFramePreset.desktop: 'Desktop',
                          },
                          selected: preset,
                          onChanged: (next) => setState(() => preset = next),
                        ),
                      ),
                      SizedBox(width: s.sm),
                      AppIconButton(
                        icon: AppIcons.close,
                        tooltip: 'Close preview',
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                ),
                Divider(color: c.line, height: 1),
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(s.lg),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: DeviceFrame(
                          preset: preset,
                          label: preset == DeviceFramePreset.phone
                              ? 'Renter Mobile App'
                              : 'Renter Web View',
                          child: builder(preset),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Shows a diff summary and requires explicit confirmation before publishing.
Future<bool> confirmPublishWithDiff(
  BuildContext context, {
  required String title,
  required List<DiffEntry> changes,
}) {
  return ConfirmationSheet.show(
    context,
    title: 'Publish $title?',
    consequenceText:
        'Renters will immediately see this updated content in the venue booking app.',
    confirmLabel: 'Publish changes',
    details: changes.isEmpty
        ? Text(
            'No structural field changes detected since last publish.',
            style: context.text.caption,
          )
        : DiffViewer(entries: changes),
  );
}

/// Shows version history modal with one-click Restore.
Future<void> showVersionHistoryDialog(
  BuildContext context, {
  required String title,
  required List<VersionHistoryEntry> versions,
  required bool canRestore,
  required ValueChanged<int> onRestore,
}) {
  return AppDialog.show<void>(
    context,
    title: 'Version history — $title',
    icon: AppIcons.history,
    body: SizedBox(
      width: 420,
      child: versions.isEmpty
          ? const EmptyStateView(
              title: 'No versions yet',
              message: 'Publish a draft to create the first version snapshot.',
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final v in versions)
                  Container(
                    margin: EdgeInsets.only(bottom: context.space.sm),
                    padding: EdgeInsets.all(context.space.sm),
                    decoration: BoxDecoration(
                      color: context.colors.surface,
                      borderRadius: context.radii.smBorder,
                      border: Border.all(color: context.colors.line),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    'Version ${v.version}',
                                    style: context.text.body.semibold.tabular,
                                  ),
                                  SizedBox(width: context.space.xs),
                                  StatusPill(
                                    label: v.status.wireValue,
                                    tone: v.status == VersionedDocStatus.published
                                        ? StatusTone.success
                                        : StatusTone.neutral,
                                  ),
                                ],
                              ),
                              SizedBox(height: context.space.xxs),
                              Text(
                                '${v.actorName} · ${v.createdAtLabel}',
                                style: context.text.caption,
                              ),
                              if (v.note != null && v.note!.isNotEmpty)
                                Text(
                                  v.note!,
                                  style: context.text.caption
                                      .withColor(context.colors.inkMuted),
                                ),
                            ],
                          ),
                        ),
                        if (canRestore &&
                            v.status != VersionedDocStatus.published)
                          AppSecondaryButton(
                            label: 'Restore',
                            onPressed: () {
                              Navigator.of(context).pop();
                              onRestore(v.version);
                            },
                          ),
                      ],
                    ),
                  ),
              ],
            ),
    ),
    actions: [
      AppSecondaryButton(
        label: 'Close',
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  );
}

/// Safe rich-text editor with clean formatting toolbar and script/HTML sanitisation.
class SafeRichTextEditor extends StatelessWidget {
  const SafeRichTextEditor({
    required this.label,
    required this.controller,
    required this.enabled,
    required this.onChanged,
    this.helperText,
    super.key,
  });

  final String label;
  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final String? helperText;

  static String sanitize(String raw) {
    return raw
        .replaceAll(
          RegExp(
            r'<\s*(script|iframe|object|embed|style|link|meta)[^>]*>.*?<\s*/\s*\1\s*>',
            caseSensitive: false,
            dotAll: true,
          ),
          '',
        )
        .replaceAll(RegExp('javascript:', caseSensitive: false), '')
        .replaceAll(RegExp(r'on[a-z]+\s*=', caseSensitive: false), '');
  }

  void _insertSnippet(String prefix, String suffix) {
    final text = controller.text;
    final sel = controller.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final selected = text.substring(start, end);
    final insertion =
        '$prefix${selected.isEmpty ? 'text' : selected}$suffix';
    final next = text.replaceRange(start, end, insertion);
    controller.text = next;
    onChanged(sanitize(next));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label, style: context.text.caption.semibold),
            ),
            if (enabled)
              Wrap(
                spacing: s.xxs,
                children: [
                  AppTextButton(
                    label: 'Heading',
                    onPressed: () => _insertSnippet('## ', '\n'),
                  ),
                  AppTextButton(
                    label: 'Bold',
                    onPressed: () => _insertSnippet('**', '**'),
                  ),
                  AppTextButton(
                    label: 'Bullet',
                    onPressed: () => _insertSnippet('\n• ', ''),
                  ),
                  AppTextButton(
                    label: 'Clean',
                    onPressed: () {
                      final cleaned = sanitize(controller.text)
                          .replaceAll(RegExp('<[^>]+>'), '');
                      controller.text = cleaned;
                      onChanged(cleaned);
                    },
                  ),
                ],
              ),
          ],
        ),
        SizedBox(height: s.xs),
        Container(
          decoration: BoxDecoration(
            borderRadius: context.radii.smBorder,
            color: c.surface,
          ),
          child: AppTextArea(
            controller: controller,
            enabled: enabled,
            minLines: 4,
            maxLines: 8,
            helperText: helperText ??
                'Formatted text is automatically sanitised before saving.',
            onChanged: (v) => onChanged(sanitize(v)),
          ),
        ),
      ],
    );
  }
}
