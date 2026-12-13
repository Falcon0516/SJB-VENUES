import 'dart:async';

import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';
import 'package:staff_console/features/admin/presentation/admin_providers.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';

/// Admin Panel — CMS Content, Banners, FAQs & Policies (prompt 14 §2.5).
class ContentAdminScreen extends ConsumerWidget {
  const ContentAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AdminPermissionGate(
      viewPermission: PermissionCode.contentEdit,
      editPermission: PermissionCode.contentEdit,
      builder: (context, {required canEdit}) {
        final asyncBlocks = ref.watch(adminCmsBlocksProvider);
        return StaffAsyncView<List<AdminCmsBlockItem>>(
          value: asyncBlocks,
          onRetry: () => ref.invalidate(adminCmsBlocksProvider),
          data: (blocks) => _ContentAdminBody(blocks: blocks, canEdit: canEdit),
        );
      },
    );
  }
}

class _ContentAdminBody extends ConsumerStatefulWidget {
  const _ContentAdminBody({required this.blocks, required this.canEdit});

  final List<AdminCmsBlockItem> blocks;
  final bool canEdit;

  @override
  ConsumerState<_ContentAdminBody> createState() => _ContentAdminBodyState();
}

class _ContentAdminBodyState extends ConsumerState<_ContentAdminBody> {
  AdminCmsBlockItem? _published;
  AdminCmsBlockItem? _draft;
  bool _saving = false;
  bool _hasUnsavedLocalEdits = false;
  final TextEditingController _bodyCtrl = TextEditingController();
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _noteCtrl = TextEditingController();
  final Map<String, TextEditingController> _emptyStateCtrls = {};

  @override
  void initState() {
    super.initState();
    if (widget.blocks.isNotEmpty) {
      _select(widget.blocks.first);
    }
  }

  @override
  void didUpdateWidget(covariant _ContentAdminBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    final currentKey = _draft?.key;
    if (currentKey != null) {
      final refreshed =
          widget.blocks.where((b) => b.key == currentKey).firstOrNull;
      if (refreshed != null && refreshed != _published) {
        _published = refreshed;
        if (!_hasUnsavedLocalEdits && !_saving) {
          _select(refreshed);
        }
      }
    } else if (widget.blocks.isNotEmpty) {
      _select(widget.blocks.first);
    }
  }

  @override
  void dispose() {
    _bodyCtrl.dispose();
    _titleCtrl.dispose();
    _noteCtrl.dispose();
    for (final ctrl in _emptyStateCtrls.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  void _select(AdminCmsBlockItem block) {
    _published = block;
    _draft = block;
    _hasUnsavedLocalEdits = false;
    _titleCtrl.text = block.title;
    _bodyCtrl.text = block.bodyHtml;
    _noteCtrl.text = block.note;
    final keysToRemove = _emptyStateCtrls.keys
        .where((k) => !block.emptyStates.containsKey(k))
        .toList();
    for (final k in keysToRemove) {
      _emptyStateCtrls.remove(k)?.dispose();
    }
    for (final entry in block.emptyStates.entries) {
      _emptyStateCtrls.putIfAbsent(
        entry.key,
        TextEditingController.new,
      ).text = entry.value;
    }
  }

  void _mutateDraft(
    AdminCmsBlockItem Function(AdminCmsBlockItem current) transform,
  ) {
    final current = _draft;
    if (current == null) return;
    setState(() {
      _draft = transform(current).copyWith(hasDraft: true);
      _hasUnsavedLocalEdits = true;
    });
  }

  Future<void> _saveDraft() async {
    if (_draft == null || !widget.canEdit) return;
    setState(() => _saving = true);
    final res = await ref.read(adminRepositoryProvider).saveCmsDraft(_draft!);
    if (!mounted) return;
    setState(() => _saving = false);
    res.fold(
      ok: (saved) {
        setState(() => _select(saved));
        ref.invalidate(adminCmsBlocksProvider);
        AppToast.show(
          context,
          message: 'Saved draft for "${saved.title}".',
          tone: AppToastTone.success,
        );
      },
      err: (f) => AppToast.show(
        context,
        message: f.message,
        tone: AppToastTone.danger,
      ),
    );
  }

  List<DiffEntry> _computeDiff() {
    final pub = _published;
    final draft = _draft;
    if (pub == null || draft == null) return const [];
    final diffs = <DiffEntry>[];
    if (pub.title != draft.title) {
      diffs.add(
        DiffEntry(field: 'Title', before: pub.title, after: draft.title),
      );
    }
    if (pub.bodyHtml != draft.bodyHtml) {
      diffs.add(
        DiffEntry(
          field: 'Content body',
          before: pub.bodyHtml,
          after: draft.bodyHtml,
        ),
      );
    }
    if (pub.note != draft.note) {
      diffs.add(DiffEntry(field: 'Note', before: pub.note, after: draft.note));
    }
    if (pub.faqs.length != draft.faqs.length ||
        pub.faqs.toString() != draft.faqs.toString()) {
      diffs.add(
        DiffEntry(
          field: 'FAQs',
          before: '${pub.faqs.length} entries',
          after: '${draft.faqs.length} entries',
        ),
      );
    }
    if (pub.banners.length != draft.banners.length ||
        pub.banners.toString() != draft.banners.toString()) {
      diffs.add(
        DiffEntry(
          field: 'Banners',
          before: '${pub.banners.length} banners',
          after: '${draft.banners.length} banners',
        ),
      );
    }
    if (pub.onboardingSteps.length != draft.onboardingSteps.length ||
        pub.onboardingSteps.toString() != draft.onboardingSteps.toString()) {
      diffs.add(
        DiffEntry(
          field: 'Onboarding steps',
          before: '${pub.onboardingSteps.length} steps',
          after: '${draft.onboardingSteps.length} steps',
        ),
      );
    }
    if (pub.emptyStates.toString() != draft.emptyStates.toString()) {
      diffs.add(
        const DiffEntry(
          field: 'Empty state copy',
          before: 'Previous messages',
          after: 'Updated messages',
        ),
      );
    }
    return diffs;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;

    return MasterDetail(
      masterFlex: 3,
      detailFlex: 7,
      master: ListView(
        padding: EdgeInsets.all(s.md),
        children: [
          Text('Public content & policies', style: context.text.h2),
          SizedBox(height: s.xs),
          Text(
            'Everything renters read on App A comes from these published blocks.',
            style: context.text.caption.withColor(c.inkMuted),
          ),
          SizedBox(height: s.md),
          for (final b in widget.blocks)
            Padding(
              padding: EdgeInsets.only(bottom: s.xs),
              child: InkWell(
                onTap: () => setState(() => _select(b)),
                borderRadius: context.radii.mdBorder,
                child: Container(
                  padding: EdgeInsets.all(s.md),
                  decoration: BoxDecoration(
                    color: _draft?.key == b.key
                        ? c.brass100.withValues(alpha: 0.5)
                        : c.surface,
                    borderRadius: context.radii.mdBorder,
                    border: Border.all(
                      color: _draft?.key == b.key ? c.brass500 : c.line,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(b.title, style: context.text.body.semibold),
                      SizedBox(height: s.xxs),
                      Text(
                        '${b.category} · v${b.publishedVersion}${b.hasDraft ? ' · Draft' : ''}',
                        style: context.text.caption.withColor(c.inkMuted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      detail: _draft == null
          ? const EmptyStateView(
              title: 'Select a content block',
              message: 'Pick a page or policy on the left to edit.',
            )
          : ListView(
              padding: EdgeInsets.all(s.lg),
              children: [
                PageHeader(
                  title: _draft!.title,
                  description: 'Content key: ${_draft!.key}',
                ),
                DraftPublishBar(
                  hasPendingDraft: _draft!.hasDraft,
                  isSavingDraft: _saving,
                  publishedVersion: _draft!.publishedVersion,
                  lastChangedBy: _draft!.lastChangedBy,
                  lastChangedRelative: _draft!.lastChangedRelative,
                  canEdit: widget.canEdit,
                  onSaveDraft: _saveDraft,
                  onPreview: () => showDevicePreviewDialog(
                    context,
                    title: _draft!.title,
                    builder: (_) => SingleChildScrollView(
                      padding: EdgeInsets.all(s.md),
                      child: LinenCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_draft!.title, style: context.text.h2),
                            SizedBox(height: s.sm),
                            Text(_draft!.bodyHtml, style: context.text.body),
                            if (_draft!.key == 'cancellation_policy') ...[
                              SizedBox(height: s.md),
                              const _LiveCancellationTierPreviewTable(),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  onShowVersions: () async {
                    final res = await ref
                        .read(adminRepositoryProvider)
                        .listCmsVersions(_draft!.key);
                    if (!context.mounted) return;
                    res.fold(
                      ok: (versions) => unawaited(
                        showVersionHistoryDialog(
                          context,
                          title: _draft!.title,
                          versions: versions,
                          canRestore: widget.canEdit,
                          onRestore: (ver) async {
                            final restored = await ref
                                .read(adminRepositoryProvider)
                                .restoreCmsVersion(_draft!.key, ver);
                            if (!context.mounted) return;
                            restored.fold(
                              ok: (b) {
                                setState(() => _select(b));
                                ref.invalidate(adminCmsBlocksProvider);
                              },
                              err: (_) {},
                            );
                          },
                        ),
                      ),
                      err: (_) {},
                    );
                  },
                  onPublish: () async {
                    final ok = await confirmPublishWithDiff(
                      context,
                      title: _draft!.title,
                      changes: _computeDiff(),
                    );
                    if (!ok || !context.mounted) return;
                    setState(() => _saving = true);
                    final res = await ref
                        .read(adminRepositoryProvider)
                        .publishCmsBlock(_draft!.key, draft: _draft);
                    if (!context.mounted) return;
                    setState(() => _saving = false);
                    res.fold(
                      ok: (pub) {
                        setState(() => _select(pub));
                        ref.invalidate(adminCmsBlocksProvider);
                        AppToast.show(
                          context,
                          message: 'Published "${pub.title}".',
                          tone: AppToastTone.success,
                        );
                      },
                      err: (f) => AppToast.show(
                        context,
                        message: f.message,
                        tone: AppToastTone.danger,
                      ),
                    );
                  },
                ),
                SizedBox(height: s.lg),
                LinenCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppTextField(
                        controller: _titleCtrl,
                        label: 'Display title',
                        enabled: widget.canEdit,
                        onChanged: (v) =>
                            _mutateDraft((cur) => cur.copyWith(title: v)),
                      ),
                      if (_draft!.key != 'empty_states') ...[
                        SizedBox(height: s.md),
                        SafeRichTextEditor(
                          label: 'Body copy',
                          controller: _bodyCtrl,
                          enabled: widget.canEdit,
                          onChanged: (v) =>
                              _mutateDraft((cur) => cur.copyWith(bodyHtml: v)),
                        ),
                      ],
                      if (_draft!.key == 'cancellation_policy') ...[
                        SizedBox(height: s.md),
                        AppTextField(
                          controller: _noteCtrl,
                          label: 'Policy note',
                          enabled: widget.canEdit,
                          onChanged: (v) =>
                              _mutateDraft((cur) => cur.copyWith(note: v)),
                        ),
                      ],
                    ],
                  ),
                ),
                if (_draft!.key == 'cancellation_policy') ...[
                  SizedBox(height: s.md),
                  const SummaryCard(
                    overline: 'Auto-rendered from Setup',
                    title: 'Live cancellation tier table shown to renters',
                    child: _LiveCancellationTierPreviewTable(),
                  ),
                ],
                if (_draft!.key == 'faqs' || _draft!.faqs.isNotEmpty) ...[
                  SizedBox(height: s.md),
                  SummaryCard(
                    overline: 'FAQ entries',
                    title: 'Questions & groups (${_draft!.faqs.length})',
                    trailing: widget.canEdit
                        ? AppSecondaryButton(
                            label: 'Add FAQ',
                            leadingIcon: AppIcons.plus,
                            onPressed: () => _openFaqModal(context, null),
                          )
                        : null,
                    child: _draft!.faqs.isEmpty
                        ? const EmptyStateView(
                            title: 'No FAQ entries yet',
                            message: 'Add a question and answer to help renters.',
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < _draft!.faqs.length; i++) ...[
                                Container(
                                  padding: EdgeInsets.all(s.sm),
                                  decoration: BoxDecoration(
                                    color: context.colors.surface,
                                    borderRadius: context.radii.smBorder,
                                    border: Border.all(
                                      color: context.colors.line,
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: InkWell(
                                          onTap: () => _openFaqModal(context, i),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              StatusPill(
                                                label: _draft!.faqs[i].group,
                                                tone: StatusTone.neutral,
                                              ),
                                              SizedBox(height: s.xxs),
                                              Text(
                                                _draft!.faqs[i].question,
                                                style:
                                                    context.text.body.semibold,
                                              ),
                                              SizedBox(height: s.xxs),
                                              Text(
                                                _draft!.faqs[i].answer,
                                                style: context.text.caption,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      if (widget.canEdit) ...[
                                        AppIconButton(
                                          icon: AppIcons.edit,
                                          tooltip: 'Edit FAQ',
                                          onPressed: () =>
                                              _openFaqModal(context, i),
                                        ),
                                        AppIconButton(
                                          icon: AppIcons.trash,
                                          tooltip: 'Delete FAQ',
                                          color: context.colors.dangerInk,
                                          onPressed: () {
                                            final nextFaqs = [..._draft!.faqs]
                                              ..removeAt(i);
                                            _mutateDraft(
                                              (cur) =>
                                                  cur.copyWith(faqs: nextFaqs),
                                            );
                                          },
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                SizedBox(height: s.xs),
                              ],
                            ],
                          ),
                  ),
                ],
                if (_draft!.key == 'banners' || _draft!.banners.isNotEmpty) ...[
                  SizedBox(height: s.md),
                  SummaryCard(
                    overline: 'Explore banners',
                    title: 'Hero banner items (${_draft!.banners.length})',
                    trailing: widget.canEdit
                        ? AppSecondaryButton(
                            label: 'Add banner',
                            leadingIcon: AppIcons.plus,
                            onPressed: () => _openBannerModal(context, null),
                          )
                        : null,
                    child: _draft!.banners.isEmpty
                        ? const EmptyStateView(
                            title: 'No banners configured',
                            message:
                                'Add a hero banner to highlight featured venues.',
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < _draft!.banners.length; i++) ...[
                                Container(
                                  padding: EdgeInsets.all(s.sm),
                                  decoration: BoxDecoration(
                                    color: context.colors.surface,
                                    borderRadius: context.radii.smBorder,
                                    border: Border.all(
                                      color: _draft!.banners[i].active
                                          ? context.colors.brass500
                                          : context.colors.line,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: context.radii.smBorder,
                                        child: SizedBox(
                                          width: 84,
                                          height: 54,
                                          child: (_draft!.banners[i].imageUrl !=
                                                      null &&
                                                  (_draft!.banners[i].imageUrl!
                                                          .startsWith('http://') ||
                                                      _draft!.banners[i]
                                                          .imageUrl!
                                                          .startsWith(
                                                            'https://',
                                                          )))
                                              ? SjbNetworkImage(
                                                  url: _draft!
                                                      .banners[i].imageUrl!,
                                                )
                                              : ColoredBox(
                                                  color:
                                                      context.colors.ivory100,
                                                  child: Center(
                                                    child: AppIcon(
                                                      AppIcons.image,
                                                      color: context
                                                          .colors.inkMuted,
                                                    ),
                                                  ),
                                                ),
                                        ),
                                      ),
                                      SizedBox(width: s.sm),
                                      Expanded(
                                        child: InkWell(
                                          onTap: () =>
                                              _openBannerModal(context, i),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Wrap(
                                                spacing: s.xs,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  Text(
                                                    _draft!.banners[i].title,
                                                    style: context
                                                        .text.body.semibold,
                                                  ),
                                                  StatusPill(
                                                    label:
                                                        _draft!.banners[i].active
                                                            ? 'Active'
                                                            : 'Hidden',
                                                    tone:
                                                        _draft!.banners[i].active
                                                            ? StatusTone.success
                                                            : StatusTone.neutral,
                                                  ),
                                                ],
                                              ),
                                              SizedBox(height: s.xxs),
                                              Text(
                                                _draft!.banners[i].subtitle,
                                                style: context.text.caption,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              Text(
                                                _draft!.banners[i].linkUrl,
                                                style: context.text.caption
                                                    .withColor(
                                                      context.colors.inkMuted,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      if (widget.canEdit) ...[
                                        Switch(
                                          value: _draft!.banners[i].active,
                                          onChanged: (val) {
                                            final next = [..._draft!.banners];
                                            final b = next[i];
                                            next[i] = (
                                              id: b.id,
                                              title: b.title,
                                              subtitle: b.subtitle,
                                              linkUrl: b.linkUrl,
                                              imageUrl: b.imageUrl,
                                              active: val,
                                            );
                                            _mutateDraft(
                                              (cur) =>
                                                  cur.copyWith(banners: next),
                                            );
                                          },
                                        ),
                                        if (i > 0)
                                          AppIconButton(
                                            icon: AppIcons.chevronUp,
                                            tooltip: 'Move up',
                                            onPressed: () {
                                              final next = [..._draft!.banners];
                                              final item = next.removeAt(i);
                                              next.insert(i - 1, item);
                                              _mutateDraft(
                                                (cur) =>
                                                    cur.copyWith(banners: next),
                                              );
                                            },
                                          ),
                                        if (i < _draft!.banners.length - 1)
                                          AppIconButton(
                                            icon: AppIcons.chevronDown,
                                            tooltip: 'Move down',
                                            onPressed: () {
                                              final next = [..._draft!.banners];
                                              final item = next.removeAt(i);
                                              next.insert(i + 1, item);
                                              _mutateDraft(
                                                (cur) =>
                                                    cur.copyWith(banners: next),
                                              );
                                            },
                                          ),
                                        AppIconButton(
                                          icon: AppIcons.edit,
                                          tooltip: 'Edit banner',
                                          onPressed: () =>
                                              _openBannerModal(context, i),
                                        ),
                                        AppIconButton(
                                          icon: AppIcons.trash,
                                          tooltip: 'Delete banner',
                                          color: context.colors.dangerInk,
                                          onPressed: () {
                                            final next = [..._draft!.banners]
                                              ..removeAt(i);
                                            _mutateDraft(
                                              (cur) =>
                                                  cur.copyWith(banners: next),
                                            );
                                          },
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                SizedBox(height: s.xs),
                              ],
                            ],
                          ),
                  ),
                ],
                if (_draft!.key == 'onboarding' ||
                    _draft!.onboardingSteps.isNotEmpty) ...[
                  SizedBox(height: s.md),
                  SummaryCard(
                    overline: 'Renter onboarding',
                    title: 'Steps (${_draft!.onboardingSteps.length})',
                    trailing: widget.canEdit
                        ? AppSecondaryButton(
                            label: 'Add step',
                            leadingIcon: AppIcons.plus,
                            onPressed: () => _openOnboardingModal(context, null),
                          )
                        : null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0;
                            i < _draft!.onboardingSteps.length;
                            i++) ...[
                          Container(
                            padding: EdgeInsets.all(s.sm),
                            decoration: BoxDecoration(
                              color: context.colors.surface,
                              borderRadius: context.radii.smBorder,
                              border: Border.all(color: context.colors.line),
                            ),
                            child: Row(
                              children: [
                                StatusPill(
                                  label: _draft!.onboardingSteps[i].numeral,
                                  tone: StatusTone.brass,
                                ),
                                SizedBox(width: s.sm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _draft!.onboardingSteps[i].title,
                                        style: context.text.body.semibold,
                                      ),
                                      Text(
                                        _draft!.onboardingSteps[i].line,
                                        style: context.text.caption,
                                      ),
                                    ],
                                  ),
                                ),
                                if (widget.canEdit) ...[
                                  AppIconButton(
                                    icon: AppIcons.edit,
                                    tooltip: 'Edit step',
                                    onPressed: () =>
                                        _openOnboardingModal(context, i),
                                  ),
                                  AppIconButton(
                                    icon: AppIcons.trash,
                                    tooltip: 'Delete step',
                                    color: context.colors.dangerInk,
                                    onPressed: () {
                                      final next = [..._draft!.onboardingSteps]
                                        ..removeAt(i);
                                      _mutateDraft(
                                        (cur) =>
                                            cur.copyWith(onboardingSteps: next),
                                      );
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ),
                          SizedBox(height: s.xs),
                        ],
                      ],
                    ),
                  ),
                ],
                if (_draft!.key == 'empty_states' ||
                    _draft!.emptyStates.isNotEmpty) ...[
                  SizedBox(height: s.md),
                  SummaryCard(
                    overline: 'Empty state messages',
                    title: 'Copy shown when lists are empty',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final entry in _draft!.emptyStates.entries) ...[
                          AppTextArea(
                            controller: _emptyStateCtrls[entry.key],
                            label: entry.key.replaceAll('_', ' '),
                            enabled: widget.canEdit,
                            minLines: 2,
                            maxLines: 4,
                            onChanged: (v) {
                              final next =
                                  Map<String, String>.from(_draft!.emptyStates);
                              next[entry.key] = v;
                              _mutateDraft(
                                (cur) => cur.copyWith(emptyStates: next),
                              );
                            },
                          ),
                          SizedBox(height: s.sm),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  Future<void> _openFaqModal(BuildContext context, int? index) async {
    final existing = index == null ? null : _draft!.faqs[index];
    final qCtrl = TextEditingController(text: existing?.question ?? '');
    final aCtrl = TextEditingController(text: existing?.answer ?? '');
    final groupCtrl = TextEditingController(
      text: existing?.group ??
          (_draft!.faqs.isNotEmpty ? _draft!.faqs.first.group : 'General'),
    );
    final existingGroups = {
      for (final f in _draft!.faqs)
        if (f.group.isNotEmpty) f.group,
    }.toList();

    final updated =
        await AppDialog.show<({String question, String answer, String group})>(
      context,
      icon: AppIcons.help,
      title: index == null
          ? 'Add FAQ entry'
          : (widget.canEdit ? 'Edit FAQ entry' : existing!.question),
      body: DialogControllersScope(
        controllers: [qCtrl, aCtrl, groupCtrl],
        builder: (ctx) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTextField(
              controller: groupCtrl,
              label: 'Category / group',
              enabled: widget.canEdit,
            ),
            if (widget.canEdit && existingGroups.isNotEmpty) ...[
              SizedBox(height: ctx.space.xs),
              Wrap(
                spacing: ctx.space.xs,
                runSpacing: ctx.space.xs,
                children: [
                  for (final g in existingGroups)
                    AppChoiceChip(
                      label: g,
                      selected: groupCtrl.text.trim() == g,
                      onSelected: () => groupCtrl.text = g,
                    ),
                ],
              ),
            ],
            SizedBox(height: ctx.space.sm),
            AppTextField(
              controller: qCtrl,
              label: 'Question',
              enabled: widget.canEdit,
            ),
            SizedBox(height: ctx.space.sm),
            AppTextArea(
              controller: aCtrl,
              label: 'Answer',
              enabled: widget.canEdit,
              maxLines: 5,
            ),
          ],
        ),
      ),
      actions: [
        AppSecondaryButton(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
        if (widget.canEdit)
          AppPrimaryButton(
            label: index == null ? 'Add FAQ' : 'Save FAQ',
            onPressed: () => Navigator.of(context).pop((
              question: qCtrl.text.trim(),
              answer: aCtrl.text.trim(),
              group: groupCtrl.text.trim().isEmpty
                  ? 'General'
                  : groupCtrl.text.trim(),
            ),),
          ),
      ],
    );
    if (updated != null && updated.question.isNotEmpty) {
      final nextFaqs = [..._draft!.faqs];
      if (index == null) {
        nextFaqs.add(updated);
      } else {
        nextFaqs[index] = updated;
      }
      _mutateDraft((cur) => cur.copyWith(faqs: nextFaqs));
    }
  }

  Future<void> _openBannerModal(BuildContext context, int? index) async {
    final existing = index == null ? null : _draft!.banners[index];
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final subCtrl = TextEditingController(text: existing?.subtitle ?? '');
    final linkCtrl = TextEditingController(
      text: existing?.linkUrl ?? '/venues/main-auditorium',
    );
    var active = existing?.active ?? true;
    var imageUrl = existing?.imageUrl;
    var uploading = false;
    String? uploadError;

    final updated = await AppDialog.show<({
      String id,
      String title,
      String subtitle,
      String linkUrl,
      String? imageUrl,
      bool active,
    })>(
      context,
      icon: AppIcons.image,
      title: index == null
          ? 'Add hero banner'
          : (widget.canEdit ? 'Edit hero banner' : existing!.title),
      body: DialogControllersScope(
        controllers: [titleCtrl, subCtrl, linkCtrl],
        builder: (_) => StatefulBuilder(
          builder: (ctx, setModalState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTextField(
              controller: titleCtrl,
              label: 'Banner headline',
              enabled: widget.canEdit,
            ),
            SizedBox(height: ctx.space.sm),
            AppTextField(
              controller: subCtrl,
              label: 'Subtitle',
              enabled: widget.canEdit,
            ),
            SizedBox(height: ctx.space.sm),
            AppTextField(
              controller: linkCtrl,
              label: 'Target venue slug or path',
              hintText: '/venues/main-auditorium',
              enabled: widget.canEdit,
            ),
            SizedBox(height: ctx.space.sm),
            ToggleWithDescription(
              title: 'Active on App A Explore',
              description: 'Disable to hide banner without deleting it.',
              value: active,
              enabled: widget.canEdit,
              onChanged: (v) => setModalState(() => active = v),
            ),
            if (imageUrl != null && imageUrl!.isNotEmpty) ...[
              SizedBox(height: ctx.space.sm),
              Text(
                'Image: $imageUrl',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ctx.text.caption.withColor(ctx.colors.inkMuted),
              ),
            ],
            if (uploadError != null) ...[
              SizedBox(height: ctx.space.xs),
              Text(
                uploadError!,
                style: ctx.text.caption.withColor(ctx.colors.dangerInk),
              ),
            ],
            if (widget.canEdit) ...[
              SizedBox(height: ctx.space.sm),
              if (uploading)
                const StatusPill(
                  label: 'Uploading banner image...',
                  tone: StatusTone.info,
                )
              else
                MediaUploadPicker(
                  label: 'Upload banner image',
                  subtitle: 'Landscape WebP/PNG/JPEG (recommended >= 1200 px)',
                  onPickError: (msg) => setModalState(() => uploadError = msg),
                  onFilesPicked: (files) async {
                    if (files.isEmpty) return;
                    final f = files.first;
                    setModalState(() {
                      uploading = true;
                      uploadError = null;
                    });
                    final res = await ref
                        .read(adminRepositoryProvider)
                        .uploadGenericMedia(
                          purpose: 'banner',
                          fileName: f.name,
                          mimeType: f.mime,
                          bytes: f.bytes,
                          altText: titleCtrl.text.trim().isEmpty
                              ? 'Explore banner'
                              : titleCtrl.text.trim(),
                        );
                    if (!ctx.mounted) return;
                    setModalState(() => uploading = false);
                    res.fold(
                      ok: (url) => setModalState(() => imageUrl = url),
                      err: (err) =>
                          setModalState(() => uploadError = err.message),
                    );
                  },
                ),
            ],
          ],
        ),
      ),
      ),
      actions: [
        AppSecondaryButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        if (widget.canEdit)
          AppPrimaryButton(
            label: index == null ? 'Add banner' : 'Save banner',
            onPressed: () => Navigator.of(context).pop((
              id: existing?.id ??
                  'banner-${DateTime.now().microsecondsSinceEpoch}',
              title: titleCtrl.text.trim(),
              subtitle: subCtrl.text.trim(),
              linkUrl: linkCtrl.text.trim(),
              imageUrl: imageUrl,
              active: active,
            ),),
          ),
      ],
    );
    if (updated != null && updated.title.isNotEmpty) {
      final next = [..._draft!.banners];
      if (index == null) {
        next.add(updated);
      } else {
        next[index] = updated;
      }
      _mutateDraft((cur) => cur.copyWith(banners: next));
    }
  }

  Future<void> _openOnboardingModal(BuildContext context, int? index) async {
    final existing = index == null ? null : _draft!.onboardingSteps[index];
    final numeralCtrl = TextEditingController(
      text: existing?.numeral ??
          '${_draft!.onboardingSteps.length + 1}'.padLeft(2, '0'),
    );
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final lineCtrl = TextEditingController(text: existing?.line ?? '');

    final updated =
        await AppDialog.show<({String numeral, String title, String line})>(
      context,
      icon: AppIcons.info,
      title: index == null ? 'Add onboarding step' : 'Edit onboarding step',
      body: DialogControllersScope(
        controllers: [numeralCtrl, titleCtrl, lineCtrl],
        builder: (ctx) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppTextField(
              controller: numeralCtrl,
              label: 'Step numeral',
              enabled: widget.canEdit,
            ),
            SizedBox(height: ctx.space.sm),
            AppTextField(
              controller: titleCtrl,
              label: 'Step title',
              enabled: widget.canEdit,
            ),
            SizedBox(height: ctx.space.sm),
            AppTextArea(
              controller: lineCtrl,
              label: 'Description',
              enabled: widget.canEdit,
            ),
          ],
        ),
      ),
      actions: [
        AppSecondaryButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
        if (widget.canEdit)
          AppPrimaryButton(
            label: index == null ? 'Add step' : 'Save step',
            onPressed: () => Navigator.of(context).pop((
              numeral: numeralCtrl.text.trim(),
              title: titleCtrl.text.trim(),
              line: lineCtrl.text.trim(),
            ),),
          ),
      ],
    );
    if (updated != null && updated.title.isNotEmpty) {
      final next = [..._draft!.onboardingSteps];
      if (index == null) {
        next.add(updated);
      } else {
        next[index] = updated;
      }
      _mutateDraft((cur) => cur.copyWith(onboardingSteps: next));
    }
  }
}

class _LiveCancellationTierPreviewTable extends StatelessWidget {
  const _LiveCancellationTierPreviewTable();

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;
    const rows = [
      ('7 days (168 hours) or more before start', '100% refund'),
      ('48 hours to 7 days before start', '50% refund'),
      ('Less than 48 hours before start', '0% refund (deposit refunded)'),
    ];
    return Column(
      children: [
        for (final r in rows)
          Container(
            padding: EdgeInsets.symmetric(vertical: s.xs),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.line)),
            ),
            child: Row(
              children: [
                Expanded(child: Text(r.$1, style: context.text.body)),
                Text(
                  r.$2,
                  style: context.text.body.semibold.tabular,
                ),
              ],
            ),
          ),
      ],
    );
  }
}
