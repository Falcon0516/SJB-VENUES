import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

enum DynamicFieldType {
  number('number'),
  singleChoice('single_choice'),
  multiChoice('multi_choice'),
  slider('slider'),
  toggle('toggle'),
  text('text'),
  longText('long_text'),
  dropdown('dropdown'),
  imageUpload('image_upload'),
  url('url');

  const DynamicFieldType(this.wireValue);
  final String wireValue;

  static DynamicFieldType fromWire(String value) => values.firstWhere(
        (t) => t.wireValue == value,
        orElse: () => DynamicFieldType.text,
      );
}

enum VisibilityOp {
  eq('eq'),
  neq('neq'),
  inList('in'),
  contains('contains'),
  gt('gt'),
  lt('lt');

  const VisibilityOp(this.wireValue);
  final String wireValue;

  static VisibilityOp fromWire(String value) => values.firstWhere(
        (o) => o.wireValue == value,
        orElse: () => VisibilityOp.eq,
      );
}

@immutable
class VisibilityRule {
  const VisibilityRule({
    required this.fieldKey,
    required this.op,
    required this.value,
  });

  final String fieldKey;
  final VisibilityOp op;
  final Object value;

  VisibilityRule copyWith({
    String? fieldKey,
    VisibilityOp? op,
    Object? value,
  }) =>
      VisibilityRule(
        fieldKey: fieldKey ?? this.fieldKey,
        op: op ?? this.op,
        value: value ?? this.value,
      );
}

@immutable
class DynamicFieldOption {
  const DynamicFieldOption({
    required this.value,
    required this.label,
    this.iconKey,
    this.description,
  });

  final String value;
  final String label;
  final String? iconKey;
  final String? description;
}

/// Alias matching dynamic field callback type signatures.
typedef DynamicFormField = DynamicFieldSchema;

@immutable
class DynamicFieldSchema {
  const DynamicFieldSchema({
    required this.key,
    required this.type,
    required this.label,
    this.required = false,
    this.helpText,
    this.placeholder,
    this.mapsTo,
    this.options = const [],
    this.min,
    this.max,
    this.step,
    this.unitLabel,
    this.visibleIf,
  });

  final String key;
  final DynamicFieldType type;
  final String label;
  final bool required;
  final String? helpText;
  final String? placeholder;
  final String? mapsTo;
  final List<DynamicFieldOption> options;
  final double? min;
  final double? max;
  final double? step;
  final String? unitLabel;
  final VisibilityRule? visibleIf;

  DynamicFieldSchema copyWith({
    String? key,
    DynamicFieldType? type,
    String? label,
    bool? required,
    String? helpText,
    String? placeholder,
    String? mapsTo,
    List<DynamicFieldOption>? options,
    double? min,
    double? max,
    double? step,
    String? unitLabel,
    VisibilityRule? visibleIf,
    bool clearVisibleIf = false,
  }) {
    return DynamicFieldSchema(
      key: key ?? this.key,
      type: type ?? this.type,
      label: label ?? this.label,
      required: required ?? this.required,
      helpText: helpText ?? this.helpText,
      placeholder: placeholder ?? this.placeholder,
      mapsTo: mapsTo ?? this.mapsTo,
      options: options ?? this.options,
      min: min ?? this.min,
      max: max ?? this.max,
      step: step ?? this.step,
      unitLabel: unitLabel ?? this.unitLabel,
      visibleIf: clearVisibleIf ? null : (visibleIf ?? this.visibleIf),
    );
  }
}

@immutable
class DynamicFormSectionSchema {
  const DynamicFormSectionSchema({
    required this.id,
    required this.title,
    required this.fields,
    this.description,
  });

  final String id;
  final String title;
  final String? description;
  final List<DynamicFieldSchema> fields;

  DynamicFormSectionSchema copyWith({
    String? id,
    String? title,
    String? description,
    List<DynamicFieldSchema>? fields,
  }) {
    return DynamicFormSectionSchema(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      fields: fields ?? this.fields,
    );
  }
}

@immutable
class DynamicFormSchema {
  const DynamicFormSchema({
    required this.key,
    required this.version,
    required this.title,
    required this.sections,
  });

  final FormKey key;
  final int version;
  final String title;
  final List<DynamicFormSectionSchema> sections;

  DynamicFormSchema copyWith({
    FormKey? key,
    int? version,
    String? title,
    List<DynamicFormSectionSchema>? sections,
  }) {
    return DynamicFormSchema(
      key: key ?? this.key,
      version: version ?? this.version,
      title: title ?? this.title,
      sections: sections ?? this.sections,
    );
  }
}
