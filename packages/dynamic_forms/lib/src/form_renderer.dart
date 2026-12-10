import 'package:design_system/design_system.dart';
import 'package:dynamic_forms/src/models.dart';
import 'package:dynamic_forms/src/visibility_evaluator.dart';
import 'package:flutter/material.dart';

enum FormPresentationMode { stepperCards, plainForm }

/// Renders any [DynamicFormSchema] using design-system widgets, supporting
/// `stepperCards` (Customise guided flow) and `plainForm` (Profile editor).
class DynamicFormRenderer extends StatefulWidget {
  const DynamicFormRenderer({
    required this.schema,
    required this.answers,
    required this.onChanged,
    this.mode = FormPresentationMode.plainForm,
    this.onSubmit,
    this.submitLabel = 'Continue',
    this.onPickImage,
    super.key,
  });

  final DynamicFormSchema schema;
  final Map<String, dynamic> answers;
  final ValueChanged<Map<String, dynamic>> onChanged;
  final FormPresentationMode mode;
  final VoidCallback? onSubmit;
  final String submitLabel;
  final Future<String?> Function(String fieldKey)? onPickImage;

  @override
  State<DynamicFormRenderer> createState() => _DynamicFormRendererState();
}

class _DynamicFormRendererState extends State<DynamicFormRenderer> {
  int _sectionIndex = 0;
  final Map<String, String?> _errors = {};
  final Map<String, TextEditingController> _textControllers = {};

  TextEditingController _controllerFor(String key, Object? initialValue) {
    final text = initialValue?.toString() ?? '';
    final existing = _textControllers[key];
    if (existing != null) {
      if (existing.text != text && text.isEmpty && existing.text.isNotEmpty) {
        existing.text = text;
      }
      return existing;
    }
    return _textControllers[key] = TextEditingController(text: text);
  }

  @override
  void dispose() {
    for (final c in _textControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _updateAnswer(String key, Object? value) {
    final next = Map<String, dynamic>.from(widget.answers);
    if (value == null) {
      next.remove(key);
    } else {
      next[key] = value;
    }
    _errors.remove(key);
    widget.onChanged(next);
  }

  bool _validateSections(Iterable<DynamicFormSectionSchema> sections) {
    final nextErrors = <String, String?>{};
    var valid = true;
    for (final section in sections) {
      for (final field in section.fields) {
        final err = FormSchemaEngine.validateFieldValue(field, widget.answers);
        if (err != null) {
          nextErrors[field.key] = err;
          valid = false;
        }
      }
    }
    setState(() {
      _errors
        ..clear()
        ..addAll(nextErrors);
    });
    return valid;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.schema.sections.isEmpty) {
      return const EmptyStateView(
        title: 'No fields configured',
        message: 'This form has no published sections yet.',
      );
    }

    if (widget.mode == FormPresentationMode.plainForm) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < widget.schema.sections.length; i++) ...[
            OpenSection(
              title: widget.schema.sections[i].title,
              subtitle: widget.schema.sections[i].description,
              showTopRule: i > 0,
              child: _buildSectionFields(widget.schema.sections[i]),
            ),
            SizedBox(height: context.space.lg),
          ],
          if (widget.onSubmit != null)
            Align(
              alignment: Alignment.centerRight,
              child: AppPrimaryButton(
                label: widget.submitLabel,
                onPressed: () {
                  if (_validateSections(widget.schema.sections)) {
                    widget.onSubmit!();
                  }
                },
              ),
            ),
        ],
      );
    }

    // Guided stepperCards mode
    final safeIdx = _sectionIndex.clamp(0, widget.schema.sections.length - 1);
    final activeSection = widget.schema.sections[safeIdx];
    final isLast = safeIdx == widget.schema.sections.length - 1;
    final s = context.space;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BookingStepper(
          currentIndex: safeIdx,
          onStepTap: (i) => setState(() => _sectionIndex = i),
          steps: [
            for (final sec in widget.schema.sections)
              BookingStepItem(title: sec.title),
          ],
        ),
        SizedBox(height: s.lg),
        LinenCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(activeSection.title, style: context.text.h2),
              if (activeSection.description != null) ...[
                SizedBox(height: s.xs),
                Text(
                  activeSection.description!,
                  style: context.text.body.withColor(context.colors.inkMuted),
                ),
              ],
              SizedBox(height: s.lg),
              _buildSectionFields(activeSection),
            ],
          ),
        ),
        SizedBox(height: s.lg),
        Row(
          children: [
            if (safeIdx > 0)
              AppSecondaryButton(
                label: 'Back',
                leadingIcon: AppIcons.back,
                onPressed: () => setState(() => _sectionIndex = safeIdx - 1),
              ),
            const Spacer(),
            AppPrimaryButton(
              label: isLast ? widget.submitLabel : 'Continue',
              trailingIcon: AppIcons.forward,
              onPressed: () {
                if (!_validateSections([activeSection])) return;
                if (isLast) {
                  widget.onSubmit?.call();
                } else {
                  setState(() => _sectionIndex = safeIdx + 1);
                }
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSectionFields(DynamicFormSectionSchema section) {
    final s = context.space;
    final visibleFields = section.fields
        .where((f) => FormSchemaEngine.isFieldVisible(f, widget.answers))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < visibleFields.length; i++) ...[
          _buildField(visibleFields[i]),
          if (i < visibleFields.length - 1) SizedBox(height: s.md),
        ],
      ],
    );
  }

  Widget _buildField(DynamicFieldSchema field) {
    final value = widget.answers[field.key];
    final error = _errors[field.key];
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return switch (field.type) {
      DynamicFieldType.text => AppTextField(
          label: field.label,
          hintText: field.placeholder,
          helperText: field.helpText,
          errorText: error,
          requiredField: field.required,
          controller: _controllerFor(field.key, value),
          onChanged: (v) => _updateAnswer(field.key, v),
        ),
      DynamicFieldType.longText => AppTextArea(
          label: field.label,
          hintText: field.placeholder,
          helperText: field.helpText,
          errorText: error,
          requiredField: field.required,
          controller: _controllerFor(field.key, value),
          onChanged: (v) => _updateAnswer(field.key, v),
        ),
      DynamicFieldType.url => AppTextField(
          label: field.label,
          hintText: field.placeholder ?? 'https://',
          helperText: field.helpText,
          errorText: error,
          requiredField: field.required,
          prefixIcon: AppIcons.externalLink,
          keyboardType: TextInputType.url,
          controller: _controllerFor(field.key, value),
          onChanged: (v) => _updateAnswer(field.key, v),
        ),
      DynamicFieldType.number => AppTextField(
          label: field.label,
          hintText: field.placeholder,
          helperText: field.helpText,
          errorText: error,
          requiredField: field.required,
          keyboardType: TextInputType.number,
          controller: _controllerFor(field.key, value),
          onChanged: (v) => _updateAnswer(field.key, num.tryParse(v) ?? v),
        ),
      DynamicFieldType.toggle => ToggleWithDescription(
          title: field.label,
          description: field.helpText ?? '',
          value: value == true,
          onChanged: (v) => _updateAnswer(field.key, v),
        ),
      DynamicFieldType.dropdown => AppDropdown<String>(
          label: field.label,
          helperText: field.helpText,
          errorText: error,
          requiredField: field.required,
          items: field.options.map((o) => o.value).toList(),
          value: value is String &&
                  field.options.any((o) => o.value == value)
              ? value
              : null,
          itemLabel: (v) => field.options
              .firstWhere((o) => o.value == v)
              .label,
          onChanged: (v) => _updateAnswer(field.key, v),
        ),
      DynamicFieldType.singleChoice => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(field.label, style: t.caption.semibold.withColor(c.ink)),
            if (field.helpText != null) ...[
              SizedBox(height: s.xxs),
              Text(field.helpText!, style: t.caption),
            ],
            SizedBox(height: s.sm),
            ResponsiveGrid(
              expandedColumns: 2,
              children: [
                for (final opt in field.options)
                  _OptionChoiceCard(
                    option: opt,
                    selected: value == opt.value,
                    onTap: () => _updateAnswer(field.key, opt.value),
                  ),
              ],
            ),
            if (error != null) ...[
              SizedBox(height: s.xs),
              Text(error, style: t.caption.withColor(c.danger)),
            ],
          ],
        ),
      DynamicFieldType.multiChoice => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(field.label, style: t.caption.semibold.withColor(c.ink)),
            if (field.helpText != null) ...[
              SizedBox(height: s.xxs),
              Text(field.helpText!, style: t.caption),
            ],
            SizedBox(height: s.sm),
            Wrap(
              spacing: s.xs,
              runSpacing: s.xs,
              children: [
                for (final opt in field.options)
                  AppFilterChip(
                    label: opt.label,
                    leadingIcon: _resolveIcon(opt.iconKey),
                    selected: value is List && value.contains(opt.value),
                    onSelected: (selected) {
                      final list = List<String>.from(
                        (value as List?)?.map((e) => e.toString()) ?? const [],
                      );
                      if (selected) {
                        if (!list.contains(opt.value)) list.add(opt.value);
                      } else {
                        list.remove(opt.value);
                      }
                      _updateAnswer(field.key, list);
                    },
                  ),
              ],
            ),
            if (error != null) ...[
              SizedBox(height: s.xs),
              Text(error, style: t.caption.withColor(c.danger)),
            ],
          ],
        ),
      DynamicFieldType.slider => _SliderField(
          field: field,
          value: value is num ? value.toDouble() : (field.min ?? 0),
          errorText: error,
          onChanged: (v) => _updateAnswer(field.key, v.round()),
        ),
      DynamicFieldType.imageUpload => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(field.label, style: t.caption.semibold.withColor(c.ink)),
            SizedBox(height: s.xs),
            Row(
              children: [
                AppSecondaryButton(
                  label: value == null ? 'Upload image' : 'Replace image',
                  leadingIcon: AppIcons.upload,
                  onPressed: () async {
                    if (widget.onPickImage != null) {
                      final url = await widget.onPickImage!(field.key);
                      if (url != null) _updateAnswer(field.key, url);
                    } else {
                      _updateAnswer(field.key, 'uploaded://${field.key}.webp');
                    }
                  },
                ),
                if (value != null) ...[
                  SizedBox(width: s.sm),
                  Expanded(
                    child: Text(
                      value.toString(),
                      style: t.caption,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
    };
  }

  AppIcons? _resolveIcon(String? key) {
    if (key == null) return null;
    for (final icon in AppIcons.values) {
      if (icon.name == key) return icon;
    }
    return AppIcons.check;
  }
}

class _OptionChoiceCard extends StatelessWidget {
  const _OptionChoiceCard({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final DynamicFieldOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;

    AppIcons? icon;
    if (option.iconKey != null) {
      for (final candidate in AppIcons.values) {
        if (candidate.name == option.iconKey) {
          icon = candidate;
          break;
        }
      }
    }

    return AnimatedContainer(
      duration: context.motion.fast,
      decoration: BoxDecoration(
        color: selected ? c.navy900 : c.surface,
        borderRadius: r.mdBorder,
        border: Border.all(
          color: selected ? c.brass500 : c.line,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: r.mdBorder,
        child: Padding(
          padding: EdgeInsets.all(s.md),
          child: Row(
            children: [
              if (icon != null) ...[
                AppIcon(
                  icon,
                  size: 20,
                  color: selected ? c.brass500 : c.inkMuted,
                ),
                SizedBox(width: s.sm),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.label,
                      style: context.text.body.semibold.withColor(
                        selected ? c.onNavy : c.ink,
                      ),
                    ),
                    if (option.description != null)
                      Text(
                        option.description!,
                        style: context.text.caption.withColor(
                          selected ? c.onNavyMuted : c.inkMuted,
                        ),
                      ),
                  ],
                ),
              ),
              if (selected) AppIcon(AppIcons.check, size: 16, color: c.brass500),
            ],
          ),
        ),
      ),
    );
  }
}

class _SliderField extends StatelessWidget {
  const _SliderField({
    required this.field,
    required this.value,
    required this.onChanged,
    this.errorText,
  });

  final DynamicFieldSchema field;
  final double value;
  final ValueChanged<double> onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final min = field.min ?? 0;
    final max = field.max ?? 1000;
    final clamped = value.clamp(min, max);
    final unit = field.unitLabel ?? '';
    final divisions = field.step != null && field.step! > 0
        ? ((max - min) / field.step!).round()
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                field.label,
                style: context.text.caption.semibold,
              ),
            ),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: context.space.sm,
                vertical: context.space.xxs,
              ),
              decoration: BoxDecoration(
                color: context.colors.navy900,
                borderRadius: context.radii.fullBorder,
              ),
              child: Text(
                '${clamped.round()}${unit.isEmpty ? '' : ' $unit'}',
                style: context.text.caption.semibold.tabular
                    .withColor(context.colors.brass500),
              ),
            ),
          ],
        ),
        Slider(
          value: clamped,
          min: min,
          max: max,
          divisions: divisions,
          label: '${clamped.round()} $unit',
          onChanged: onChanged,
        ),
        if (errorText != null)
          Text(
            errorText!,
            style: context.text.caption.withColor(context.colors.danger),
          ),
      ],
    );
  }
}
