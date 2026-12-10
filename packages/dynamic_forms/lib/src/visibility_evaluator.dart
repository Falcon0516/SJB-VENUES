import 'package:dynamic_forms/src/models.dart';

/// Evaluates `visible_if` conditions and validates field values + builder schemas.
abstract final class FormSchemaEngine {
  static bool isFieldVisible(
    DynamicFieldSchema field,
    Map<String, dynamic> answers,
  ) {
    final rule = field.visibleIf;
    if (rule == null) return true;
    final current = answers[rule.fieldKey];

    return switch (rule.op) {
      VisibilityOp.eq => current == rule.value,
      VisibilityOp.neq => current != rule.value,
      VisibilityOp.inList =>
        rule.value is List && (rule.value as List).contains(current),
      VisibilityOp.contains => current is List
          ? current.contains(rule.value)
          : (current is String && current.contains(rule.value.toString())),
      VisibilityOp.gt =>
        current is num && rule.value is num && current > (rule.value as num),
      VisibilityOp.lt =>
        current is num && rule.value is num && current < (rule.value as num),
    };
  }

  static String? validateFieldValue(
    DynamicFieldSchema field,
    Map<String, dynamic> answers,
  ) {
    if (!isFieldVisible(field, answers)) return null;
    final val = answers[field.key];

    if (field.required) {
      final isEmpty = switch (val) {
        null => true,
        final String s => s.trim().isEmpty,
        final List<dynamic> l => l.isEmpty,
        _ => false,
      };
      if (isEmpty) {
        return '${field.label} is required.';
      }
    }

    if (field.type == DynamicFieldType.url &&
        val is String &&
        val.trim().isNotEmpty) {
      final uri = Uri.tryParse(val.trim());
      if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
        return 'Enter a valid http(s) URL.';
      }
    }

    if (field.type == DynamicFieldType.number && val != null) {
      final numVal = val is num ? val.toDouble() : double.tryParse('$val');
      if (numVal == null) return 'Enter a valid number.';
      if (field.min != null && numVal < field.min!) {
        return 'Minimum value is ${field.min!.toStringAsFixed(0)}.';
      }
      if (field.max != null && numVal > field.max!) {
        return 'Maximum value is ${field.max!.toStringAsFixed(0)}.';
      }
    }

    return null;
  }

  /// Validates the form builder schema before saving/publishing.
  static List<String> validateSchema(DynamicFormSchema schema) {
    final errors = <String>[];
    if (schema.sections.isEmpty) {
      errors.add('Add at least one section before saving.');
      return errors;
    }
    final seenKeys = <String>{};
    for (final section in schema.sections) {
      if (section.title.trim().isEmpty) {
        errors.add('Section "${section.id}" needs a title.');
      }
      for (final field in section.fields) {
        if (field.key.trim().isEmpty) {
          errors.add('Every field must have a machine key.');
        } else if (!seenKeys.add(field.key)) {
          errors.add('Duplicate field key "${field.key}".');
        }
        if (field.label.trim().isEmpty) {
          errors.add('Field "${field.key}" requires a visible label.');
        }
        if ((field.type == DynamicFieldType.singleChoice ||
                field.type == DynamicFieldType.multiChoice ||
                field.type == DynamicFieldType.dropdown) &&
            field.options.isEmpty) {
          errors.add(
            'Field "${field.label}" must define at least one option.',
          );
        }
        if (field.visibleIf != null && field.visibleIf!.fieldKey == field.key) {
          errors.add('Field "${field.key}" cannot depend on itself.');
        }
      }
    }
    return errors;
  }
}
