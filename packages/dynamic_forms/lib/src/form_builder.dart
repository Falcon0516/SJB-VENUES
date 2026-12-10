import 'package:design_system/design_system.dart';
import 'package:dynamic_forms/src/form_renderer.dart';
import 'package:dynamic_forms/src/models.dart';
import 'package:dynamic_forms/src/visibility_evaluator.dart';
import 'package:flutter/material.dart';

/// Staff Console Dynamic Form Builder (palette, live reorderable canvas, inspector, schema validator).
class DynamicFormBuilder extends StatefulWidget {
  const DynamicFormBuilder({
    required this.schema,
    required this.onSchemaChanged,
    this.onSaveRequested,
    this.availableMapsTo = const [
      'organisation_name',
      'profession',
      'gstin',
      'org_description',
      'attendees',
      'event_type',
    ],
    super.key,
  });

  final DynamicFormSchema schema;
  final ValueChanged<DynamicFormSchema> onSchemaChanged;
  final ValueChanged<DynamicFormSchema>? onSaveRequested;
  final List<String> availableMapsTo;

  @override
  State<DynamicFormBuilder> createState() => _DynamicFormBuilderState();
}

class _DynamicFormBuilderState extends State<DynamicFormBuilder> {
  final int _selectedSectionIndex = 0;
  String? _selectedFieldKey;
  final Map<String, dynamic> _previewAnswers = {};

  DynamicFormSectionSchema? get _activeSection {
    if (widget.schema.sections.isEmpty) return null;
    final idx =
        _selectedSectionIndex.clamp(0, widget.schema.sections.length - 1);
    return widget.schema.sections[idx];
  }

  DynamicFieldSchema? get _selectedField {
    final sec = _activeSection;
    if (sec == null || _selectedFieldKey == null) return null;
    for (final f in sec.fields) {
      if (f.key == _selectedFieldKey) return f;
    }
    return null;
  }

  void _addField(DynamicFieldType type) {
    final sec = _activeSection;
    if (sec == null) return;
    final idx = sec.fields.length + 1;
    final key = '${type.wireValue}_$idx';
    final newField = DynamicFieldSchema(
      key: key,
      type: type,
      label: 'New ${type.name} field',
      options: (type == DynamicFieldType.singleChoice ||
              type == DynamicFieldType.multiChoice ||
              type == DynamicFieldType.dropdown)
          ? const [
              DynamicFieldOption(value: 'opt_1', label: 'Option 1'),
              DynamicFieldOption(value: 'opt_2', label: 'Option 2'),
            ]
          : const [],
    );
    _updateActiveSection(
      sec.copyWith(fields: [...sec.fields, newField]),
    );
    setState(() => _selectedFieldKey = key);
  }

  void _updateActiveSection(DynamicFormSectionSchema updated) {
    final sections = List<DynamicFormSectionSchema>.from(widget.schema.sections);
    final idx =
        _selectedSectionIndex.clamp(0, widget.schema.sections.length - 1);
    sections[idx] = updated;
    widget.onSchemaChanged(widget.schema.copyWith(sections: sections));
  }

  void _updateSelectedField(DynamicFieldSchema updated) {
    final sec = _activeSection;
    if (sec == null) return;
    final fields = [
      for (final f in sec.fields)
        if (f.key == _selectedFieldKey) updated else f,
    ];
    _updateActiveSection(sec.copyWith(fields: fields));
    setState(() => _selectedFieldKey = updated.key);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final errors = FormSchemaEngine.validateSchema(widget.schema);
    final sec = _activeSection;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (errors.isNotEmpty)
          Container(
            margin: EdgeInsets.only(bottom: s.md),
            padding: EdgeInsets.all(s.sm),
            decoration: BoxDecoration(
              color: c.warningSoft,
              borderRadius: context.radii.smBorder,
              border: Border.all(color: c.warning),
            ),
            child: Row(
              children: [
                AppIcon(AppIcons.alert, size: 16, color: c.warning),
                SizedBox(width: s.sm),
                Expanded(child: Text(errors.first, style: t.caption)),
              ],
            ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Palette
            SizedBox(
              width: 210,
              child: SummaryCard(
                overline: 'Field palette',
                title: 'Add control',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final type in DynamicFieldType.values)
                      Padding(
                        padding: EdgeInsets.only(bottom: s.xs),
                        child: AppSecondaryButton(
                          label: type.wireValue.replaceAll('_', ' '),
                          leadingIcon: AppIcons.plus,
                          onPressed: () => _addField(type),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(width: s.md),

            // Reorderable live canvas
            Expanded(
              flex: 3,
              child: LinenCard(
                child: sec == null
                    ? const EmptyStateView(
                        title: 'No sections',
                        message: 'Add a section to begin designing the form.',
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  sec.title,
                                  style: t.h2,
                                ),
                              ),
                              if (widget.onSaveRequested != null)
                                AppPrimaryButton(
                                  label: 'Save draft',
                                  onPressed: errors.isEmpty
                                      ? () =>
                                          widget.onSaveRequested!(widget.schema)
                                      : null,
                                ),
                            ],
                          ),
                          SizedBox(height: s.md),
                          ReorderableListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: sec.fields.length,
                            onReorderItem: (oldIdx, newIdx) {
                              final fields =
                                  List<DynamicFieldSchema>.from(sec.fields);
                              final moved = fields.removeAt(oldIdx);
                              fields.insert(newIdx, moved);
                              _updateActiveSection(sec.copyWith(fields: fields));
                            },
                            itemBuilder: (context, index) {
                              final field = sec.fields[index];
                              final selected = field.key == _selectedFieldKey;
                              return InkWell(
                                key: ValueKey(field.key),
                                onTap: () => setState(
                                  () => _selectedFieldKey = field.key,
                                ),
                                child: Container(
                                  margin: EdgeInsets.only(bottom: s.sm),
                                  padding: EdgeInsets.all(s.sm),
                                  decoration: BoxDecoration(
                                    color: c.surface,
                                    borderRadius: context.radii.smBorder,
                                    border: Border.all(
                                      color: selected ? c.brass500 : c.line,
                                      width: selected ? 1.5 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      AppIcon(
                                        AppIcons.dragHandle,
                                        size: 16,
                                        color: c.inkMuted,
                                      ),
                                      SizedBox(width: s.sm),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              field.label,
                                              style: t.body.semibold,
                                            ),
                                            Text(
                                              '${field.type.wireValue} · key: ${field.key}',
                                              style: t.caption,
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (field.required)
                                        const StatusPill(
                                          label: 'Required',
                                          tone: StatusTone.brass,
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                          SizedBox(height: s.lg),
                          OpenSection(
                            title: 'Live Renter Preview',
                            child: DynamicFormRenderer(
                              schema: widget.schema,
                              answers: _previewAnswers,
                              onChanged: (next) => setState(() {
                                _previewAnswers
                                  ..clear()
                                  ..addAll(next);
                              }),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
            SizedBox(width: s.md),

            // Inspector
            SizedBox(
              width: 280,
              child: SummaryCard(
                overline: 'Field inspector',
                title: _selectedField?.label ?? 'Select a field',
                child: _selectedField == null
                    ? Text(
                        'Tap any field on the canvas to configure label, requirement, or mapping.',
                        style: t.body.withColor(c.inkMuted),
                      )
                    : _FieldInspector(
                        field: _selectedField!,
                        availableMapsTo: widget.availableMapsTo,
                        onChanged: _updateSelectedField,
                        onDelete: () {
                          if (sec == null) return;
                          _updateActiveSection(
                            sec.copyWith(
                              fields: sec.fields
                                  .where((f) => f.key != _selectedFieldKey)
                                  .toList(),
                            ),
                          );
                          setState(() => _selectedFieldKey = null);
                        },
                      ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _FieldInspector extends StatefulWidget {
  const _FieldInspector({
    required this.field,
    required this.availableMapsTo,
    required this.onChanged,
    required this.onDelete,
  });

  final DynamicFieldSchema field;
  final List<String> availableMapsTo;
  final ValueChanged<DynamicFieldSchema> onChanged;
  final VoidCallback onDelete;

  @override
  State<_FieldInspector> createState() => _FieldInspectorState();
}

class _FieldInspectorState extends State<_FieldInspector> {
  late final TextEditingController _labelController;
  late final TextEditingController _helpController;

  @override
  void initState() {
    super.initState();
    _labelController = TextEditingController(text: widget.field.label);
    _helpController = TextEditingController(text: widget.field.helpText ?? '');
  }

  @override
  void didUpdateWidget(covariant _FieldInspector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.field.key != widget.field.key) {
      _labelController.text = widget.field.label;
      _helpController.text = widget.field.helpText ?? '';
    }
  }

  @override
  void dispose() {
    _labelController.dispose();
    _helpController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final field = widget.field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          label: 'Label',
          controller: _labelController,
          onChanged: (v) => widget.onChanged(field.copyWith(label: v)),
        ),
        SizedBox(height: s.sm),
        AppTextField(
          label: 'Help text',
          controller: _helpController,
          onChanged: (v) => widget.onChanged(field.copyWith(helpText: v)),
        ),
        SizedBox(height: s.sm),
        AppDropdown<String>(
          label: 'Maps to profile/booking field',
          items: widget.availableMapsTo,
          value: widget.availableMapsTo.contains(field.mapsTo)
              ? field.mapsTo
              : null,
          itemLabel: (v) => v,
          onChanged: (v) => widget.onChanged(field.copyWith(mapsTo: v)),
        ),
        SizedBox(height: s.sm),
        ToggleWithDescription(
          title: 'Required field',
          description: 'Must be answered before continuing.',
          value: field.required,
          onChanged: (v) => widget.onChanged(field.copyWith(required: v)),
        ),
        SizedBox(height: s.md),
        AppDestructiveButton(
          label: 'Remove field',
          leadingIcon: AppIcons.trash,
          onPressed: widget.onDelete,
        ),
      ],
    );
  }
}
