import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:dynamic_forms/dynamic_forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/presentation/admin_providers.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';

/// Admin Panel — Customiser Builder & Profile Field Builder (prompt 14 §2.4).
class FormsAdminScreen extends ConsumerStatefulWidget {
  const FormsAdminScreen({
    this.onOpenAiWeights,
    super.key,
  });

  final VoidCallback? onOpenAiWeights;

  @override
  ConsumerState<FormsAdminScreen> createState() => _FormsAdminScreenState();
}

class _FormsAdminScreenState extends ConsumerState<FormsAdminScreen> {
  FormKey _selectedKey = FormKey.customiser;
  DynamicFormSchema? _draft;
  bool _hasDraft = false;
  bool _isSaving = false;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    return AdminPermissionGate(
      viewPermission: PermissionCode.formsEdit,
      editPermission: PermissionCode.formsEdit,
      builder: (context, {required canEdit}) {
        final formAsync = ref.watch(adminFormDraftProvider(_selectedKey));
        return ListView(
          padding: EdgeInsets.all(s.lg),
          children: [
            PageHeader(
              title: 'Dynamic Forms & Customiser',
              description:
                  'Design the guided questions renters answer in Customise and Profile.',
              primaryAction: SizedBox(
                width: 300,
                child: AppSegmentedControl<FormKey>(
                  segments: const {
                    FormKey.customiser: 'Customiser form',
                    FormKey.profile: 'Profile fields',
                  },
                  selected: _selectedKey,
                  onChanged: (k) => setState(() {
                    _selectedKey = k;
                    _draft = null;
                    _hasDraft = false;
                  }),
                ),
              ),
            ),
            if (widget.onOpenAiWeights != null) ...[
              LinenCard(
                padding: EdgeInsets.all(s.md),
                child: Row(
                  children: [
                    AppIcon(
                      AppIcons.sliders,
                      size: 18,
                      color: context.colors.brass500,
                    ),
                    SizedBox(width: s.sm),
                    Expanded(
                      child: Text(
                        'AI recommendation scoring weights live under Setup → AI & feature flags.',
                        style: context.text.body,
                      ),
                    ),
                    AppSecondaryButton(
                      label: 'Open AI weights',
                      onPressed: widget.onOpenAiWeights,
                    ),
                  ],
                ),
              ),
              SizedBox(height: s.md),
            ],
            StaffAsyncView<DynamicFormSchema>(
              value: formAsync,
              onRetry: () =>
                  ref.invalidate(adminFormDraftProvider(_selectedKey)),
              data: (schema) {
                _draft ??= schema;
                final current = _draft!;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DraftPublishBar(
                      hasPendingDraft: _hasDraft,
                      isSavingDraft: _isSaving,
                      publishedVersion: current.version,
                      lastChangedBy: 'Administration',
                      lastChangedRelative: 'Today',
                      canEdit: canEdit,
                      onShowVersions: () => AppToast.show(
                        context,
                        message:
                            'Current published schema is v${current.version}.',
                      ),
                      onPreview: () => showDevicePreviewDialog(
                        context,
                        title: current.title,
                        builder: (_) => SingleChildScrollView(
                          padding: EdgeInsets.all(s.md),
                          child: DynamicFormRenderer(
                            schema: current,
                            answers: const {},
                            onChanged: (_) {},
                          ),
                        ),
                      ),
                      onSaveDraft: () async {
                        setState(() => _isSaving = true);
                        await ref
                            .read(adminRepositoryProvider)
                            .saveFormDraft(_selectedKey, current);
                        if (!context.mounted) return;
                        setState(() {
                          _isSaving = false;
                          _hasDraft = true;
                        });
                        AppToast.show(
                          context,
                          message: 'Form draft saved.',
                          tone: AppToastTone.success,
                        );
                      },
                      onPublish: () async {
                        final ok = await confirmPublishWithDiff(
                          context,
                          title: current.title,
                          changes: [
                            DiffEntry(
                              field: 'Sections & fields',
                              before: '${schema.sections.length} section(s)',
                              after: '${current.sections.length} section(s)',
                            ),
                          ],
                        );
                        if (!ok || !context.mounted) return;
                        await ref
                            .read(adminRepositoryProvider)
                            .publishForm(_selectedKey);
                        if (!context.mounted) return;
                        setState(() => _hasDraft = false);
                        ref.invalidate(adminFormDraftProvider(_selectedKey));
                        AppToast.show(
                          context,
                          message: 'Published ${current.title}.',
                          tone: AppToastTone.success,
                        );
                      },
                    ),
                    SizedBox(height: s.md),
                    if (canEdit)
                      DynamicFormBuilder(
                        schema: current,
                        onSchemaChanged: (next) => setState(() {
                          _draft = next;
                          _hasDraft = true;
                        }),
                        onSaveRequested: (next) async {
                          await ref
                              .read(adminRepositoryProvider)
                              .saveFormDraft(_selectedKey, next);
                          if (!context.mounted) return;
                          AppToast.show(
                            context,
                            message: 'Draft saved.',
                            tone: AppToastTone.success,
                          );
                        },
                      )
                    else
                      LinenCard(
                        child: DynamicFormRenderer(
                          schema: current,
                          answers: const {},
                          onChanged: (_) {},
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }
}
