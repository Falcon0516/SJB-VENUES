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
    this.onPickImageAsync,
    super.key,
  });

  final DynamicFormSchema schema;
  final Map<String, dynamic> answers;
  final ValueChanged<Map<String, dynamic>> onChanged;
  final FormPresentationMode mode;
  final VoidCallback? onSubmit;
  final String submitLabel;
  final Future<String?> Function(String fieldKey)? onPickImage;
  final Future<String?> Function(DynamicFormField field)? onPickImageAsync;

  @override
  State<DynamicFormRenderer> createState() => _DynamicFormRendererState();
}

class _DynamicFormRendererState extends State<DynamicFormRenderer> {
  int _sectionIndex = 0;
  final Map<String, String?> _errors = {};
  final Map<String, TextEditingController> _textControllers = {};
  final Map<String, String> _lastSyncedAnswers = {};

  @override
  void didUpdateWidget(covariant DynamicFormRenderer oldWidget) {
    super.didUpdateWidget(oldWidget);
    for (final entry in _textControllers.entries) {
      final key = entry.key;
      final ctrl = entry.value;
      final nextText = widget.answers[key]?.toString() ?? '';
      final prevSynced = _lastSyncedAnswers[key];
      if (nextText != prevSynced) {
        _lastSyncedAnswers[key] = nextText;
        if (ctrl.text != nextText) {
          ctrl.value = ctrl.value.copyWith(
            text: nextText,
            selection: TextSelection.collapsed(offset: nextText.length),
            composing: TextRange.empty,
          );
        }
      }
    }
  }

  TextEditingController _controllerFor(String key, Object? initialValue) {
    final text = initialValue?.toString() ?? '';
    final existing = _textControllers[key];
    if (existing != null) {
      final prevSynced = _lastSyncedAnswers[key];
      if (text != prevSynced) {
        _lastSyncedAnswers[key] = text;
        if (existing.text != text) {
          existing.value = existing.value.copyWith(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
            composing: TextRange.empty,
          );
        }
      }
      return existing;
    }
    _lastSyncedAnswers[key] = text;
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
            LayoutBuilder(
              builder: (context, constraints) {
                final availableWidth = constraints.maxWidth.isFinite
                    ? constraints.maxWidth
                    : MediaQuery.sizeOf(context).width;
                if (availableWidth < 540) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < field.options.length; i++) ...[
                        _OptionChoiceCard(
                          option: field.options[i],
                          selected: value == field.options[i].value,
                          onTap: () => _updateAnswer(
                            field.key,
                            field.options[i].value,
                          ),
                        ),
                        if (i < field.options.length - 1)
                          SizedBox(height: s.sm),
                      ],
                    ],
                  );
                }

                final rows = <List<DynamicFieldOption>>[];
                for (var i = 0; i < field.options.length; i += 2) {
                  rows.add(
                    field.options.sublist(
                      i,
                      (i + 2) > field.options.length
                          ? field.options.length
                          : i + 2,
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var r = 0; r < rows.length; r++) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var col = 0; col < 2; col++) ...[
                            Expanded(
                              child: col < rows[r].length
                                  ? _OptionChoiceCard(
                                      option: rows[r][col],
                                      selected: value == rows[r][col].value,
                                      onTap: () => _updateAnswer(
                                        field.key,
                                        rows[r][col].value,
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                            if (col == 0) SizedBox(width: s.md),
                          ],
                        ],
                      ),
                      if (r < rows.length - 1) SizedBox(height: s.md),
                    ],
                  ],
                );
              },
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
      DynamicFieldType.imageUpload => _ImageUploadField(
          field: field,
          value: value?.toString(),
          errorText: error,
          onPick: widget.onPickImageAsync != null
              ? () => widget.onPickImageAsync!(field)
              : widget.onPickImage != null
                  ? () => widget.onPickImage!(field.key)
                  : null,
          onChanged: (nextUrl) => _updateAnswer(field.key, nextUrl),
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
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: s.minTouchTarget),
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
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        option.label,
                        softWrap: true,
                        style: context.text.body.semibold.withColor(
                          selected ? c.onNavy : c.ink,
                        ),
                      ),
                      if (option.description != null) ...[
                        SizedBox(height: s.xxs),
                        Text(
                          option.description!,
                          softWrap: true,
                          style: context.text.caption.withColor(
                            selected ? c.onNavyMuted : c.inkMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (selected) ...[
                  SizedBox(width: s.xs),
                  AppIcon(AppIcons.check, size: 16, color: c.brass500),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ImageUploadField extends StatefulWidget {
  const _ImageUploadField({
    required this.field,
    required this.value,
    required this.onPick,
    required this.onChanged,
    this.errorText,
  });

  final DynamicFieldSchema field;
  final String? value;
  final Future<String?> Function()? onPick;
  final ValueChanged<String?> onChanged;
  final String? errorText;

  @override
  State<_ImageUploadField> createState() => _ImageUploadFieldState();
}

class _ImageUploadFieldState extends State<_ImageUploadField> {
  bool _isUploading = false;
  String? _pickerMessage;

  String? get _effectiveUrl {
    final trimmed = widget.value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  Future<void> _handlePick() async {
    if (_isUploading) return;
    final pick = widget.onPick;
    if (pick == null) {
      setState(() {
        _pickerMessage = 'Image upload is not wired for this field.';
      });
      return;
    }

    setState(() {
      _isUploading = true;
      _pickerMessage = null;
    });
    try {
      final url = await pick();
      if (!mounted) return;
      final clean = url?.trim();
      if (clean != null && clean.isNotEmpty) {
        widget.onChanged(clean);
      }
    } finally {
      if (mounted) {
        setState(() => _isUploading = false);
      }
    }
  }

  String _displayName(String url) {
    final parsed = Uri.tryParse(url);
    if (parsed != null && parsed.pathSegments.isNotEmpty) {
      final last = parsed.pathSegments.last.trim();
      if (last.isNotEmpty) return last;
    }
    return url;
  }

  Widget _thumbFallback(BuildContext context) {
    final c = context.colors;
    return ColoredBox(
      color: c.ivory100,
      child: Center(
        child: AppIcon(AppIcons.image, size: 22, color: c.inkMuted),
      ),
    );
  }

  Widget _buildThumbnail(BuildContext context, String url) {
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return Image.network(
        url,
        fit: BoxFit.cover,
        loadingBuilder: (_, child, progress) {
          if (progress == null) return child;
          return ColoredBox(
            color: context.colors.ivory100,
            child: const Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        },
        errorBuilder: (_, __, ___) => _thumbFallback(context),
      );
    }
    if (url.startsWith('asset://')) {
      final raw = url.substring('asset://'.length);
      if (raw.startsWith('packages/design_system/')) {
        return Image.asset(
          raw.substring('packages/design_system/'.length),
          package: 'design_system',
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _thumbFallback(context),
        );
      }
      return Image.asset(
        raw,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _thumbFallback(context),
      );
    }
    if (url.startsWith('data:image/')) {
      final data = Uri.tryParse(url)?.data;
      if (data != null) {
        return Image.memory(
          data.contentAsBytes(),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _thumbFallback(context),
        );
      }
    }
    return _thumbFallback(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final url = _effectiveUrl;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                widget.field.label,
                style: t.caption.semibold.withColor(c.ink),
              ),
            ),
            if (widget.field.required)
              Text(' *', style: t.caption.semibold.withColor(c.brass500)),
          ],
        ),
        SizedBox(height: s.xs),
        if (url == null)
          Container(
            padding: EdgeInsets.all(s.md),
            decoration: BoxDecoration(
              color: c.ivory100,
              borderRadius: r.mdBorder,
              border: Border.all(
                color: widget.errorText != null ? c.danger : c.line,
              ),
            ),
            child: Wrap(
              spacing: s.md,
              runSpacing: s.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: r.smBorder,
                        border: Border.all(color: c.line),
                      ),
                      child: Center(
                        child: AppIcon(
                          AppIcons.image,
                          size: 20,
                          color: c.inkMuted,
                        ),
                      ),
                    ),
                    SizedBox(width: s.sm),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'No image selected',
                            style: t.body.medium.withColor(c.ink),
                          ),
                          if (widget.field.helpText != null &&
                              widget.field.helpText!.isNotEmpty)
                            Text(
                              widget.field.helpText!,
                              style: t.caption.withColor(c.inkMuted),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                AppSecondaryButton(
                  label: _isUploading ? 'Uploading...' : 'Upload image',
                  leadingIcon: AppIcons.upload,
                  isLoading: _isUploading,
                  onPressed: _handlePick,
                ),
              ],
            ),
          )
        else
          Container(
            padding: EdgeInsets.all(s.sm),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: r.mdBorder,
              border: Border.all(
                color: widget.errorText != null ? c.danger : c.line,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: r.smBorder,
                      child: SizedBox(
                        width: 56,
                        height: 56,
                        child: _buildThumbnail(context, url),
                      ),
                    ),
                    SizedBox(width: s.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Image attached',
                            style: t.body.semibold.withColor(c.ink),
                          ),
                          SizedBox(height: s.xxs),
                          Text(
                            _displayName(url),
                            style: t.caption.withColor(c.inkMuted),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    AppIconButton(
                      icon: AppIcons.trash,
                      tooltip: 'Remove image',
                      color: c.danger,
                      onPressed:
                          _isUploading ? null : () => widget.onChanged(''),
                    ),
                  ],
                ),
                SizedBox(height: s.xs),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AppSecondaryButton(
                    label: _isUploading ? 'Uploading...' : 'Replace image',
                    leadingIcon: AppIcons.upload,
                    isLoading: _isUploading,
                    onPressed: _handlePick,
                  ),
                ),
              ],
            ),
          ),
        if (widget.errorText != null && widget.errorText!.isNotEmpty) ...[
          SizedBox(height: s.xxs),
          Text(widget.errorText!, style: t.caption.withColor(c.danger)),
        ] else if (_pickerMessage != null) ...[
          SizedBox(height: s.xxs),
          Text(_pickerMessage!, style: t.caption.withColor(c.warning)),
        ],
      ],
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
