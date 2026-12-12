import 'dart:async';

import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';
import 'package:staff_console/features/admin/presentation/admin_providers.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';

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
  final TextEditingController _bodyCtrl = TextEditingController();
  final TextEditingController _titleCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.blocks.isNotEmpty) {
      _select(widget.blocks.first);
    }
  }

  @override
  void dispose() {
    _bodyCtrl.dispose();
    _titleCtrl.dispose();
    super.dispose();
  }

  void _select(AdminCmsBlockItem block) {
    _published = block;
    _draft = block;
    _titleCtrl.text = block.title;
    _bodyCtrl.text = block.bodyHtml;
  }

  Future<void> _saveDraft() async {
    if (_draft == null || !widget.canEdit) return;
    setState(() => _saving = true);
    final res = await ref.read(adminRepositoryProvider).saveCmsDraft(_draft!);
    if (!mounted) return;
    setState(() => _saving = false);
    res.fold(
      ok: (saved) {
        setState(() => _draft = saved);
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
                      changes: _published?.bodyHtml == _draft!.bodyHtml
                          ? const []
                          : [
                              DiffEntry(
                                field: 'Content body',
                                before: _published?.bodyHtml ?? '',
                                after: _draft!.bodyHtml,
                              ),
                            ],
                    );
                    if (!ok || !context.mounted) return;
                    final res = await ref
                        .read(adminRepositoryProvider)
                        .publishCmsBlock(_draft!.key);
                    if (!context.mounted) return;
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
                        onChanged: (v) => setState(
                          () => _draft = _draft!.copyWith(
                            title: v,
                            hasDraft: true,
                          ),
                        ),
                      ),
                      SizedBox(height: s.md),
                      SafeRichTextEditor(
                        label: 'Body copy',
                        controller: _bodyCtrl,
                        enabled: widget.canEdit,
                        onChanged: (v) => setState(
                          () => _draft = _draft!.copyWith(
                            bodyHtml: v,
                            hasDraft: true,
                          ),
                        ),
                      ),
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
                if (_draft!.faqs.isNotEmpty) ...[
                  SizedBox(height: s.md),
                  SummaryCard(
                    overline: 'FAQ entries',
                    title: 'Published questions',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < _draft!.faqs.length; i++) ...[
                          InkWell(
                            onTap: () => _openFaqModal(context, i),
                            borderRadius: context.radii.smBorder,
                            child: Container(
                              padding: EdgeInsets.all(s.sm),
                              decoration: BoxDecoration(
                                color: context.colors.surface,
                                borderRadius: context.radii.smBorder,
                                border: Border.all(color: context.colors.line),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${_draft!.faqs[i].group} — ${_draft!.faqs[i].question}',
                                          style: context.text.body.semibold,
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
                                  SizedBox(width: s.xs),
                                  AppIcon(
                                    widget.canEdit
                                        ? AppIcons.edit
                                        : AppIcons.chevronRight,
                                    size: 16,
                                    color: context.colors.inkMuted,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(height: s.xs),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  Future<void> _openFaqModal(BuildContext context, int index) async {
    final faq = _draft!.faqs[index];
    final qCtrl = TextEditingController(text: faq.question);
    final aCtrl = TextEditingController(text: faq.answer);
    final groupCtrl = TextEditingController(text: faq.group);

    final updated =
        await AppDialog.show<({String question, String answer, String group})>(
      context,
      icon: AppIcons.help,
      title: widget.canEdit ? 'Edit FAQ entry' : faq.question,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTextField(
            controller: groupCtrl,
            label: 'Category / group',
            enabled: widget.canEdit,
          ),
          SizedBox(height: context.space.sm),
          AppTextField(
            controller: qCtrl,
            label: 'Question',
            enabled: widget.canEdit,
          ),
          SizedBox(height: context.space.sm),
          AppTextArea(
            controller: aCtrl,
            label: 'Answer',
            enabled: widget.canEdit,
            maxLines: 5,
          ),
        ],
      ),
      actions: [
        AppSecondaryButton(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
        if (widget.canEdit)
          AppPrimaryButton(
            label: 'Save FAQ',
            onPressed: () => Navigator.of(context).pop((
              question: qCtrl.text.trim(),
              answer: aCtrl.text.trim(),
              group: groupCtrl.text.trim(),
            ),),
          ),
      ],
    );
    qCtrl.dispose();
    aCtrl.dispose();
    groupCtrl.dispose();
    if (updated != null && updated.question.isNotEmpty) {
      final nextFaqs = [..._draft!.faqs];
      nextFaqs[index] = updated;
      setState(
        () => _draft = _draft!.copyWith(faqs: nextFaqs, hasDraft: true),
      );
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
