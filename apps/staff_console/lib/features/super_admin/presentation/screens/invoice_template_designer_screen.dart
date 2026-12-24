import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';
import 'package:staff_console/features/super_admin/domain/super_admin_models.dart';
import 'package:staff_console/features/super_admin/presentation/super_admin_providers.dart';

/// Super Admin — Invoice Template Designer (owner's #2 stated requirement, prompt 14 §3.5).
class InvoiceTemplateDesignerScreen extends ConsumerStatefulWidget {
  const InvoiceTemplateDesignerScreen({
    required this.canEdit,
    super.key,
  });

  final bool canEdit;

  @override
  ConsumerState<InvoiceTemplateDesignerScreen> createState() =>
      _InvoiceTemplateDesignerScreenState();
}

class _InvoiceTemplateDesignerScreenState
    extends ConsumerState<InvoiceTemplateDesignerScreen> {
  final Debouncer _previewDebouncer = Debouncer();
  InvoiceTemplateDefinitionModel? _draft;
  InvoiceTemplatePreviewResult? _backendPreview;
  bool _loadingPreview = false;
  String? _expandedSectionId;
  double _zoom = 1;
  final TextEditingController _invoicePatternCtrl = TextEditingController();
  final TextEditingController _creditNotePatternCtrl = TextEditingController();
  final TextEditingController _invoiceNumberLabelCtrl = TextEditingController();
  final Map<String, TextEditingController> _sectionLabelCtrls = {};
  final Map<String, TextEditingController> _sectionTextCtrls = {};

  @override
  void dispose() {
    _previewDebouncer.dispose();
    _invoicePatternCtrl.dispose();
    _creditNotePatternCtrl.dispose();
    _invoiceNumberLabelCtrl.dispose();
    for (final ctrl in _sectionLabelCtrls.values) {
      ctrl.dispose();
    }
    for (final ctrl in _sectionTextCtrls.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  void _syncControllers(InvoiceTemplateDefinitionModel def) {
    _draft = def;
    _invoicePatternCtrl.text = def.invoicePattern;
    _creditNotePatternCtrl.text = def.creditNotePattern;
    _invoiceNumberLabelCtrl.text =
        def.labels['invoice_number'] ?? 'Invoice No.';
    for (final sec in def.sections) {
      _sectionLabelCtrls.putIfAbsent(sec.id, TextEditingController.new).text =
          sec.label ?? '';
      _sectionTextCtrls.putIfAbsent(sec.id, TextEditingController.new).text =
          sec.text ?? '';
    }
  }

  TextEditingController _labelCtrlFor(InvoiceSectionItem sec) =>
      _sectionLabelCtrls.putIfAbsent(
        sec.id,
        () => TextEditingController(text: sec.label ?? ''),
      );

  TextEditingController _textCtrlFor(InvoiceSectionItem sec) =>
      _sectionTextCtrls.putIfAbsent(
        sec.id,
        () => TextEditingController(text: sec.text ?? ''),
      );

  void _updateDraft(InvoiceTemplateDefinitionModel next) {
    setState(() => _draft = next);
    _previewDebouncer.call(_refreshPreview);
  }

  Future<void> _refreshPreview() async {
    final def = _draft;
    if (def == null) return;
    setState(() => _loadingPreview = true);
    final res = await ref
        .read(superAdminRepositoryProvider)
        .previewInvoiceTemplate(def);
    if (!mounted) return;
    setState(() {
      _loadingPreview = false;
      _backendPreview = res.getOrNull;
    });
  }

  @override
  Widget build(BuildContext context) {
    final asyncTemplates = ref.watch(invoiceTemplatesProvider);
    final s = context.space;
    final c = context.colors;

    return StaffAsyncView<List<InvoiceTemplateDefinitionModel>>(
      value: asyncTemplates,
      loading: const KpiTileSkeleton(),
      onRetry: () => ref.invalidate(invoiceTemplatesProvider),
      data: (templates) {
        if (_draft == null && templates.isNotEmpty) {
          _syncControllers(templates.first);
        }
        final def = _draft!;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: EdgeInsets.all(s.md),
              decoration: BoxDecoration(
                color: c.brass100,
                borderRadius: context.radii.mdBorder,
                border: Border.all(color: c.brass500),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      AppIcon(AppIcons.info, size: 18, color: c.ink),
                      SizedBox(width: s.sm),
                      Expanded(
                        child: Text(
                          'New invoices use the published template. Existing invoices never change.',
                          style: context.text.body.semibold,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: s.sm),
                  Wrap(
                    spacing: s.xs,
                    runSpacing: s.xs,
                    children: [
                      AppSecondaryButton(
                        label: 'Download sample PDF',
                        leadingIcon: AppIcons.download,
                        onPressed: () async {
                          final res = await ref
                              .read(superAdminRepositoryProvider)
                              .downloadSampleInvoicePdf(def);
                          if (!context.mounted) return;
                          await res.fold(
                            ok: (bytes) async {
                              final saver = ref.read(deviceFileSaverProvider);
                              await saveBytesWithFilesToast(
                                context,
                                saver,
                                bytes: bytes,
                                fileName:
                                    'SJB_sample_invoice_${def.paperSize}.pdf',
                                mimeType: 'application/pdf',
                                successLabel: 'Sample invoice PDF',
                              );
                            },
                            err: (err) async {
                              if (!context.mounted) return;
                              AppToast.show(
                                context,
                                message: err.message,
                                tone: AppToastTone.danger,
                              );
                            },
                          );
                        },
                      ),
                      if (widget.canEdit) ...[
                        AppSecondaryButton(
                          label: 'Reset to default',
                          leadingIcon: AppIcons.undo,
                          onPressed: () async {
                            final ok = await ConfirmationSheet.show(
                              context,
                              title: 'Reset invoice template to default?',
                              consequenceText:
                                  'Restores the seeded SJBIT GST tax invoice layout and section order.',
                              confirmLabel: 'Reset layout',
                            );
                            if (!ok || !context.mounted) return;
                            final res = await ref
                                .read(superAdminRepositoryProvider)
                                .resetInvoiceTemplateToDefault();
                            res.fold(
                              ok: (resetDef) {
                                _syncControllers(resetDef);
                                _updateDraft(resetDef);
                                ref.invalidate(invoiceTemplatesProvider);
                                AppToast.show(
                                  context,
                                  message: 'Reset draft to default template.',
                                );
                              },
                              err: (f) {
                                if (!context.mounted) return;
                                AppToast.show(
                                  context,
                                  message: f.message,
                                  tone: AppToastTone.danger,
                                );
                              },
                            );
                          },
                        ),
                        AppSecondaryButton(
                          label: 'Versions (${templates.length})',
                          leadingIcon: AppIcons.history,
                          onPressed: () => _showVersions(context, templates),
                        ),
                        AppSecondaryButton(
                          label: 'Save draft',
                          onPressed: () async {
                            final res = await ref
                                .read(superAdminRepositoryProvider)
                                .saveInvoiceTemplateDraft(def);
                            if (!context.mounted) return;
                            res.fold(
                              ok: (saved) {
                                setState(() => _draft = saved);
                                ref.invalidate(invoiceTemplatesProvider);
                                AppToast.show(
                                  context,
                                  message:
                                      'Saved invoice template draft v${saved.version}.',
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
                        AppPrimaryButton(
                          label: 'Publish template',
                          leadingIcon: AppIcons.check,
                          onPressed: () async {
                            final ok = await ConfirmationSheet.show(
                              context,
                              title: 'Publish invoice template?',
                              consequenceText:
                                  'New tax invoices and credit notes will immediately use this design. Past invoices keep their frozen copy.',
                              confirmLabel: 'Publish template',
                            );
                            if (!ok || !context.mounted) return;
                            final res = await ref
                                .read(superAdminRepositoryProvider)
                                .publishInvoiceTemplate(def);
                            if (!context.mounted) return;
                            res.fold(
                              ok: (pub) {
                                setState(() => _draft = pub);
                                ref.invalidate(invoiceTemplatesProvider);
                                AppToast.show(
                                  context,
                                  message:
                                      'Published invoice template v${pub.version}.',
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
                      ],
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(height: s.md),
            if (context.isCompact ||
                MediaQuery.textScalerOf(context).scale(1) >= 1.5)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildSectionsPane(context, def),
                  SizedBox(height: s.md),
                  _buildLivePreviewPane(context, def),
                  SizedBox(height: s.md),
                  _buildPageThemePane(context, def),
                ],
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: _buildSectionsPane(context, def),
                  ),
                  SizedBox(width: s.md),
                  Expanded(
                    flex: 5,
                    child: _buildLivePreviewPane(context, def),
                  ),
                  SizedBox(width: s.md),
                  Expanded(
                    flex: 3,
                    child: _buildPageThemePane(context, def),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }

  Widget _buildSectionsPane(
    BuildContext context,
    InvoiceTemplateDefinitionModel def,
  ) {
    final s = context.space;
    final c = context.colors;

    return SummaryCard(
      overline: 'Left pane · Sections',
      title: 'Reorder & toggle blocks',
      child: ReorderableListView.builder(
        shrinkWrap: true,
        buildDefaultDragHandles: false,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: def.sections.length,
        onReorderItem: (oldIdx, newIdx) {
          if (!widget.canEdit) return;
          final next = List<InvoiceSectionItem>.from(def.sections);
          final moved = next.removeAt(oldIdx);
          next.insert(newIdx, moved);
          _updateDraft(
            def.copyWith(
              sections: [
                for (var i = 0; i < next.length; i++)
                  next[i].copyWith(order: i + 1),
              ],
            ),
          );
        },
        itemBuilder: (context, idx) {
          final sec = def.sections[idx];
          final expanded = _expandedSectionId == sec.id;
          return Container(
            key: ValueKey(sec.id),
            margin: EdgeInsets.only(bottom: s.xs),
            padding: EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xs),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: context.radii.smBorder,
              border: Border.all(
                color: expanded ? c.brass500 : c.line,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (widget.canEdit) ...[
                      ReorderableDragStartListener(
                        index: idx,
                        child: Padding(
                          padding: EdgeInsets.all(s.xxs),
                          child: AppIcon(
                            AppIcons.dragHandle,
                            size: 16,
                            color: c.inkMuted,
                          ),
                        ),
                      ),
                      SizedBox(width: s.xs),
                    ],
                    Expanded(
                      child: InkWell(
                        onTap: () => setState(
                          () => _expandedSectionId = expanded ? null : sec.id,
                        ),
                        child: Text(
                          sec.displayName,
                          style: context.text.caption.semibold.withColor(
                            sec.enabled ? c.ink : c.inkMuted,
                          ),
                        ),
                      ),
                    ),
                    Switch(
                      value: sec.enabled,
                      onChanged: (!widget.canEdit || sec.isRequiredSection)
                          ? null
                          : (v) {
                              final next = [
                                for (final item in def.sections)
                                  if (item.id == sec.id)
                                    item.copyWith(enabled: v)
                                  else
                                    item,
                              ];
                              _updateDraft(def.copyWith(sections: next));
                            },
                    ),
                  ],
                ),
                if (expanded) ...[
                  Divider(color: c.line, height: s.md),
                  if (sec.label != null ||
                      sec.type == 'title' ||
                      sec.type == 'bill_to' ||
                      sec.type == 'event' ||
                      sec.type == 'signature')
                    Padding(
                      padding: EdgeInsets.only(bottom: s.xs),
                      child: AppTextField(
                        label: 'Section heading label',
                        enabled: widget.canEdit,
                        controller: _labelCtrlFor(sec),
                        onChanged: (v) => _replaceSection(
                          def,
                          sec.copyWith(label: v),
                        ),
                      ),
                    ),
                  if (sec.type == 'meta')
                    Padding(
                      padding: EdgeInsets.only(bottom: s.xs),
                      child: AppTextField(
                        label: 'Relabel "Invoice No."',
                        enabled: widget.canEdit,
                        controller: _invoiceNumberLabelCtrl,
                        onChanged: (v) {
                          final labels = Map<String, String>.from(def.labels);
                          labels['invoice_number'] = v;
                          _updateDraft(def.copyWith(labels: labels));
                        },
                      ),
                    ),
                  if (sec.type == 'line_items') ...[
                    Text(
                      'Visible columns',
                      style: context.text.caption.semibold,
                    ),
                    SizedBox(height: s.xs),
                    Wrap(
                      spacing: s.xs,
                      runSpacing: s.xs,
                      children: [
                        for (final col in const [
                          'description',
                          'sac',
                          'qty',
                          'rate',
                          'taxable',
                          'tax_rate',
                          'amount',
                        ])
                          AppFilterChip(
                            label: col.replaceAll('_', ' '),
                            selected: sec.columns.contains(col),
                            onSelected: (sel) {
                              if (!widget.canEdit) return;
                              final cols = Set<String>.from(sec.columns);
                              if (sel) {
                                cols.add(col);
                              } else if (cols.length > 2) {
                                cols.remove(col);
                              }
                              _replaceSection(
                                def,
                                sec.copyWith(columns: cols.toList()),
                              );
                            },
                          ),
                      ],
                    ),
                  ],
                  if (sec.type == 'terms' ||
                      sec.type == 'notes' ||
                      sec.type == 'footer')
                    AppTextArea(
                      label: 'Section text',
                      enabled: widget.canEdit,
                      controller: _textCtrlFor(sec),
                      onChanged: (v) => _replaceSection(
                        def,
                        sec.copyWith(text: v),
                      ),
                    ),
                  if (sec.type == 'signature' && widget.canEdit)
                    Padding(
                      padding: EdgeInsets.only(top: s.xs),
                      child: MediaUploadPicker(
                        label: 'Upload signature stamp',
                        subtitle: 'PNG with transparent background',
                        onFilesPicked: (files) async {
                          if (files.isEmpty) return;
                          final f = files.first;
                          final res = await ref
                              .read(superAdminRepositoryProvider)
                              .uploadInvoiceSignature(
                                fileName: f.name,
                                mimeType: f.mime,
                                bytes: f.bytes,
                              );
                          if (!context.mounted) return;
                          res.fold(
                            ok: (url) {
                              _replaceSection(
                                def,
                                sec.copyWith(text: url),
                              );
                              AppToast.show(
                                context,
                                message:
                                    'Signature stamp "${f.name}" uploaded.',
                                tone: AppToastTone.success,
                              );
                            },
                            err: (err) => AppToast.show(
                              context,
                              message: err.message,
                              tone: AppToastTone.danger,
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  void _replaceSection(
    InvoiceTemplateDefinitionModel def,
    InvoiceSectionItem updated,
  ) {
    final next = [
      for (final item in def.sections)
        if (item.id == updated.id) updated else item,
    ];
    _updateDraft(def.copyWith(sections: next));
  }

  Widget _buildLivePreviewPane(
    BuildContext context,
    InvoiceTemplateDefinitionModel def,
  ) {
    final s = context.space;
    final c = context.colors;

    return Container(
      padding: EdgeInsets.all(s.lg),
      decoration: BoxDecoration(
        color: c.ivory100,
        borderRadius: context.radii.mdBorder,
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: s.sm,
            runSpacing: s.xs,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'LIVE PDF PREVIEW',
                    style: context.text.overline.withColor(c.brassInk),
                  ),
                  Text(
                    '${def.paperSize} ${def.orientation} · Sample data',
                    style: context.text.h3,
                  ),
                ],
              ),
              Wrap(
                spacing: s.xxs,
                children: [
                  for (final z in const [0.75, 1.0, 1.25])
                    AppChoiceChip(
                      label: '${(z * 100).round()}%',
                      selected: _zoom == z,
                      onSelected: () => setState(() => _zoom = z),
                    ),
                ],
              ),
            ],
          ),
          SizedBox(height: s.md),
          if (_loadingPreview)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: StatusPill(
                label: 'Rendering preview...',
                tone: StatusTone.info,
                icon: AppIcons.refresh,
              ),
            ),
          Transform.scale(
            scale: _zoom,
            alignment: Alignment.topCenter,
            child: _backendPreview?.pngBytes != null
                ? Container(
                    decoration: BoxDecoration(
                      color: c.surface,
                      boxShadow: context.elevation.e2,
                    ),
                    child: Image.memory(_backendPreview!.pngBytes!),
                  )
                : _VectorInvoicePreviewSheet(definition: def),
          ),
        ],
      ),
    );
  }

  Widget _buildPageThemePane(
    BuildContext context,
    InvoiceTemplateDefinitionModel def,
  ) {
    final s = context.space;
    return SummaryCard(
      overline: 'Right pane · Page & theme',
      title: 'Layout, fonts & watermark',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppDropdown<String>(
            label: 'Paper size',
            items: const ['A4', 'Letter'],
            value: def.paperSize,
            enabled: widget.canEdit,
            itemLabel: (v) => v,
            onChanged: (v) {
              if (v != null) _updateDraft(def.copyWith(paperSize: v));
            },
          ),
          SizedBox(height: s.sm),
          AppDropdown<String>(
            label: 'Orientation',
            items: const ['portrait', 'landscape'],
            value: def.orientation,
            enabled: widget.canEdit,
            itemLabel: (v) => v == 'portrait' ? 'Portrait' : 'Landscape',
            onChanged: (v) {
              if (v != null) _updateDraft(def.copyWith(orientation: v));
            },
          ),
          SizedBox(height: s.sm),
          AppDropdown<String>(
            label: 'Margins (mm)',
            items: const ['10', '14', '18', '24'],
            value: '${def.marginsMm.first}',
            enabled: widget.canEdit,
            itemLabel: (v) => '$v mm all sides',
            onChanged: (v) {
              if (v != null) {
                final m = int.parse(v);
                _updateDraft(def.copyWith(marginsMm: [m, m, m, m]));
              }
            },
          ),
          SizedBox(height: s.sm),
          AppDropdown<String>(
            label: 'Body font (bundled)',
            items: const ['Inter', 'Fraunces', 'DejaVu Sans', 'DejaVu Serif'],
            value: def.fontFamily,
            enabled: widget.canEdit,
            itemLabel: (v) => v,
            onChanged: (v) {
              if (v != null) _updateDraft(def.copyWith(fontFamily: v));
            },
          ),
          SizedBox(height: s.sm),
          AppDropdown<String>(
            label: 'Accent colour (curated)',
            items: const ['#B08D57', '#0F2238', '#0A1827', '#14202E'],
            value: def.accentHex,
            enabled: widget.canEdit,
            itemLabel: (hex) => switch (hex) {
              '#B08D57' => 'Atrium Brass (#B08D57)',
              '#0F2238' => 'Atrium Navy (#0F2238)',
              '#0A1827' => 'Deep Navy (#0A1827)',
              _ => 'Charcoal Ink (#14202E)',
            },
            onChanged: (v) {
              if (v != null) _updateDraft(def.copyWith(accentHex: v));
            },
          ),
          SizedBox(height: s.sm),
          AppDropdown<String>(
            label: 'Table style',
            items: const ['hairline', 'striped', 'bordered', 'clean'],
            value: def.tableStyle,
            enabled: widget.canEdit,
            itemLabel: (v) => v.toUpperCase(),
            onChanged: (v) {
              if (v != null) _updateDraft(def.copyWith(tableStyle: v));
            },
          ),
          SizedBox(height: s.sm),
          ToggleWithDescription(
            title: 'Show watermark',
            description: 'Diagonal stamp across the invoice page.',
            value: def.watermarkEnabled,
            enabled: widget.canEdit,
            onChanged: (v) => _updateDraft(def.copyWith(watermarkEnabled: v)),
          ),
          if (def.watermarkEnabled) ...[
            AppDropdown<String>(
              label: 'Watermark text',
              items: const ['PAID', 'DRAFT', 'SAMPLE'],
              value: def.watermarkText,
              enabled: widget.canEdit,
              itemLabel: (v) => v,
              onChanged: (v) {
                if (v != null) _updateDraft(def.copyWith(watermarkText: v));
              },
            ),
            SizedBox(height: s.xs),
            Text(
              'Opacity: ${(def.watermarkOpacity * 100).round()}%',
              style: context.text.caption.tabular,
            ),
            Slider(
              value: def.watermarkOpacity.clamp(0.02, 0.30),
              min: 0.02,
              max: 0.30,
              onChanged: widget.canEdit
                  ? (v) => _updateDraft(def.copyWith(watermarkOpacity: v))
                  : null,
            ),
          ],
          SizedBox(height: s.sm),
          AppTextField(
            label: 'Invoice numbering pattern',
            enabled: widget.canEdit,
            controller: _invoicePatternCtrl,
            onChanged: (v) => _updateDraft(def.copyWith(invoicePattern: v)),
          ),
          SizedBox(height: s.sm),
          AppTextField(
            label: 'Credit note pattern',
            enabled: widget.canEdit,
            controller: _creditNotePatternCtrl,
            onChanged: (v) => _updateDraft(def.copyWith(creditNotePattern: v)),
          ),
        ],
      ),
    );
  }

  Future<void> _showVersions(
    BuildContext context,
    List<InvoiceTemplateDefinitionModel> templates,
  ) {
    return AppDialog.show<void>(
      context,
      title: 'Invoice template versions',
      icon: AppIcons.history,
      body: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final t in templates)
              Container(
                margin: EdgeInsets.only(bottom: context.space.xs),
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
                          Text(
                            'Version ${t.version}',
                            style: context.text.body.semibold.tabular,
                          ),
                          StatusPill(
                            label: t.status.wireValue,
                            tone: t.status == VersionedDocStatus.published
                                ? StatusTone.success
                                : StatusTone.neutral,
                          ),
                        ],
                      ),
                    ),
                    if (widget.canEdit &&
                        t.status != VersionedDocStatus.published)
                      AppSecondaryButton(
                        label: 'Restore',
                        onPressed: () async {
                          Navigator.of(context).pop();
                          final res = await ref
                              .read(superAdminRepositoryProvider)
                              .restoreInvoiceTemplateVersion(t.key, t.version);
                          res.fold(
                            ok: (restored) {
                              setState(() => _syncControllers(restored));
                              ref.invalidate(invoiceTemplatesProvider);
                            },
                            err: (_) {},
                          );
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
}

/// Faithful live vector preview of the SJBIT GST tax invoice responding instantaneously
/// to section toggles, reordering, accent selection, table style, and watermark.
class _VectorInvoicePreviewSheet extends StatelessWidget {
  const _VectorInvoicePreviewSheet({required this.definition});

  final InvoiceTemplateDefinitionModel definition;

  Color _accentFromHex(BuildContext context) {
    final c = context.colors;
    return switch (definition.accentHex.toUpperCase()) {
      '#0F2238' => c.navy900,
      '#0A1827' => c.navy950,
      '#14202E' => c.ink,
      _ => c.brass500,
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final accent = _accentFromHex(context);
    final marginPad = (definition.marginsMm.first * 0.8).clamp(8.0, 28.0);
    final enabledSections =
        definition.sections.where((sec) => sec.enabled).toList();

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border.all(color: c.line),
        boxShadow: context.elevation.e2,
      ),
      padding: EdgeInsets.all(marginPad),
      child: Stack(
        children: [
          if (definition.watermarkEnabled)
            Positioned.fill(
              child: Center(
                child: Transform.rotate(
                  angle: -0.45,
                  child: Text(
                    definition.watermarkText,
                    style: t.display.withColor(
                      accent.withValues(alpha: definition.watermarkOpacity),
                    ),
                  ),
                ),
              ),
            ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final sec in enabledSections) ...[
                _renderSection(context, sec, accent),
                SizedBox(height: s.sm),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _renderSection(
    BuildContext context,
    InvoiceSectionItem sec,
    Color accent,
  ) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final invNoLabel = definition.labels['invoice_number'] ?? 'Invoice No.';

    switch (sec.type) {
      case 'header':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: EdgeInsets.symmetric(horizontal: s.xs, vertical: s.xs),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(color: c.navy900, width: 1.5),
                  bottom: BorderSide(color: c.saffron600, width: 1.5),
                ),
              ),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      textScaler: TextScaler.noScaling,
                    ),
                    child: const HeritageBanner(
                      variant: HeritageVariant.print,
                      showAddress: false,
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(height: s.xs),
            Row(
              children: [
                const BrandMark(size: 30),
                SizedBox(width: s.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('SJB Institute of Technology', style: t.h3),
                      Text(
                        'Kengeri, Bengaluru 560060 · GSTIN: to be added',
                        style: t.caption,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      case 'title':
        return Container(
          padding: EdgeInsets.symmetric(vertical: s.xs),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: accent, width: 1.5)),
          ),
          child: Text(
            sec.label ?? 'TAX INVOICE',
            style: t.h2.withColor(accent),
          ),
        );
      case 'meta':
        return Wrap(
          spacing: s.lg,
          runSpacing: s.xs,
          children: [
            Text('$invNoLabel: SJB/2026-27/00001', style: t.caption.tabular),
            Text('Date: 10 Dec 2026', style: t.caption.tabular),
            Text('Booking Ref: VH-2026-0042', style: t.caption.tabular),
            Text('Place of Supply: 29 - Karnataka', style: t.caption),
          ],
        );
      case 'bill_to':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(sec.label ?? 'Billed to', style: t.caption.semibold),
            Text(
              'Rotary Club of Kengeri · GSTIN: 29AADCB2230M1ZP',
              style: t.caption,
            ),
          ],
        );
      case 'event':
        return Container(
          padding: EdgeInsets.all(s.xs),
          decoration: BoxDecoration(
            color: c.ivory100,
            borderRadius: context.radii.smBorder,
          ),
          child: Text(
            '${sec.label ?? 'Event details'}: Main Auditorium · Sat, 14 Feb 9:00 am – 3:00 pm IST · 600 guests',
            style: t.caption,
          ),
        );
      case 'line_items':
        final cols = sec.columns.isEmpty
            ? const ['description', 'sac', 'qty', 'amount']
            : sec.columns;
        String colHeader(String col) => switch (col) {
              'description' => 'DESCRIPTION',
              'sac' => 'SAC',
              'qty' => 'QTY',
              'rate' => 'RATE',
              'taxable' => 'TAXABLE',
              'tax_rate' => 'GST',
              'amount' => 'AMOUNT',
              _ => col.replaceAll('_', ' ').toUpperCase(),
            };
        bool isRightAligned(String col) =>
            col == 'qty' ||
            col == 'rate' ||
            col == 'taxable' ||
            col == 'tax_rate' ||
            col == 'amount';
        int colFlex(String col) => switch (col) {
              'description' => 4,
              'taxable' || 'amount' || 'rate' => 2,
              _ => 1,
            };
        Widget buildTableRow(List<String> values, {required bool isHeader}) =>
            Row(
              children: [
                for (var i = 0; i < cols.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    flex: colFlex(cols[i]),
                    child: Text(
                      values[i],
                      textAlign: isRightAligned(cols[i])
                          ? TextAlign.right
                          : TextAlign.left,
                      style: isHeader
                          ? t.overline.copyWith(fontSize: 9.5)
                          : t.caption.tabular.copyWith(fontSize: 10.5),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            );

        final minTableWidth =
            cols.length <= 4 ? 0.0 : (cols.length * 76.0).clamp(440.0, 620.0);

        final tableContent = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: EdgeInsets.symmetric(vertical: s.xs, horizontal: s.xs),
              color: definition.tableStyle == 'striped' ? c.ivory100 : null,
              decoration: definition.tableStyle == 'bordered'
                  ? BoxDecoration(border: Border.all(color: c.line))
                  : BoxDecoration(
                      border: Border(bottom: BorderSide(color: accent)),
                    ),
              child: buildTableRow(
                [for (final col in cols) colHeader(col)],
                isHeader: true,
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(vertical: s.xs, horizontal: s.xs),
              child: buildTableRow(
                [
                  for (final col in cols)
                    switch (col) {
                      'description' => 'Main Auditorium (6h + Sat)',
                      'sac' => '997212',
                      'qty' => '1',
                      'rate' => '₹34,500',
                      'taxable' => '₹34,500',
                      'tax_rate' => '18%',
                      _ => '₹40,710',
                    },
                ],
                isHeader: false,
              ),
            ),
            Divider(color: c.line, height: 1),
            Padding(
              padding: EdgeInsets.symmetric(vertical: s.xs, horizontal: s.xs),
              child: buildTableRow(
                [
                  for (final col in cols)
                    switch (col) {
                      'description' => 'Extra chairs (25) + Cleaning',
                      'sac' => '997319',
                      'qty' => '25',
                      'rate' => '₹25',
                      'taxable' => '₹2,625',
                      'tax_rate' => '18%',
                      _ => '₹3,098',
                    },
                ],
                isHeader: false,
              ),
            ),
          ],
        );

        if (minTableWidth > 0) {
          return LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= minTableWidth) {
                return tableContent;
              }
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(width: minTableWidth, child: tableContent),
              );
            },
          );
        }
        return tableContent;
      case 'tax_breakdown':
        return Text(
          'CGST (9%): ₹3,341.25 · SGST (9%): ₹3,341.25 · Round-off: +₹0.50',
          style: t.caption.tabular,
        );
      case 'deposit_note':
        return Text(
          '${sec.label ?? 'Refundable security deposit'}: ₹5,000 (not taxed)',
          style: t.caption.tabular,
        );
      case 'totals':
        return Container(
          padding: EdgeInsets.all(s.xs),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: accent, width: 1.5)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Grand total (incl. deposit)',
                  style: t.body.semibold,
                ),
              ),
              Text(
                formatInrFromPaise(4880800),
                style: t.h3.tabular.withColor(accent),
              ),
            ],
          ),
        );
      case 'bank_details':
        return Text(
          'Bank: State Bank of India, Kengeri · A/C: 00000000000000 · IFSC: SBIN0000000',
          style: t.caption,
        );
      case 'terms':
        return Text(sec.text ?? '', style: t.caption);
      case 'notes':
        return Text(
          (sec.text ?? '').isEmpty ? 'Notes block enabled' : sec.text!,
          style: t.caption.italic,
        );
      case 'signature':
        return Align(
          alignment: Alignment.centerRight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(width: 96, height: 1, color: c.line),
              SizedBox(height: s.xxs),
              Text(sec.label ?? 'Authorised signatory', style: t.caption),
            ],
          ),
        );
      case 'qr':
        return Row(
          children: [
            AppIcon(AppIcons.qrCode, size: 22, color: c.ink),
            SizedBox(width: s.xs),
            Expanded(
              child: Text(
                'Scan to verify authenticity online',
                style: t.caption,
              ),
            ),
          ],
        );
      default:
        return Text(
          sec.text ??
              'Computer-generated GST invoice — SJB Institute of Technology',
          style: t.caption.withColor(c.inkMuted),
        );
    }
  }
}
