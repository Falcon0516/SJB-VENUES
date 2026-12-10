import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:dynamic_forms/dynamic_forms.dart';
import 'package:flutter/foundation.dart';

enum CustomiseInputMode { guided, describe }

@immutable
class ParsedRequirementChip {
  const ParsedRequirementChip({
    required this.key,
    required this.label,
    required this.value,
    required this.displayText,
    this.icon = AppIcons.check,
  });

  final String key;
  final String label;
  final Object value;
  final String displayText;
  final AppIcons icon;

  ParsedRequirementChip copyWith({
    Object? value,
    String? displayText,
  }) {
    return ParsedRequirementChip(
      key: key,
      label: label,
      value: value ?? this.value,
      displayText: displayText ?? this.displayText,
      icon: icon,
    );
  }
}

@immutable
class CustomiseState {
  const CustomiseState({
    this.mode = CustomiseInputMode.guided,
    this.schema,
    this.guidedAnswers = const <String, dynamic>{
      'event_type': 'conference',
      'occupancy': 120,
      'facilities': ['microphone', 'projector'],
      'needs_ac': true,
      'budget_paise': 3500000,
      'duration_mode': 'hourly',
    },
    this.describeText = '',
    this.describeCollapsed = false,
    this.isParsing = false,
    this.parsedChips = const <ParsedRequirementChip>[],
    this.isLoadingForm = false,
    this.isLoadingResults = false,
    this.results = const <CustomiserRecommendationDto>[],
    this.resultsVisible = false,
    this.missingPromptDismissed = false,
    this.isOffline = false,
    this.error,
  });

  final CustomiseInputMode mode;
  final DynamicFormSchema? schema;
  final Map<String, dynamic> guidedAnswers;
  final String describeText;
  final bool describeCollapsed;
  final bool isParsing;
  final List<ParsedRequirementChip> parsedChips;
  final bool isLoadingForm;
  final bool isLoadingResults;
  final List<CustomiserRecommendationDto> results;
  final bool resultsVisible;
  final bool missingPromptDismissed;
  final bool isOffline;
  final AppFailure? error;

  CustomiseState copyWith({
    CustomiseInputMode? mode,
    DynamicFormSchema? schema,
    Map<String, dynamic>? guidedAnswers,
    String? describeText,
    bool? describeCollapsed,
    bool? isParsing,
    List<ParsedRequirementChip>? parsedChips,
    bool? isLoadingForm,
    bool? isLoadingResults,
    List<CustomiserRecommendationDto>? results,
    bool? resultsVisible,
    bool? missingPromptDismissed,
    bool? isOffline,
    AppFailure? error,
    bool clearError = false,
  }) {
    return CustomiseState(
      mode: mode ?? this.mode,
      schema: schema ?? this.schema,
      guidedAnswers: guidedAnswers ?? this.guidedAnswers,
      describeText: describeText ?? this.describeText,
      describeCollapsed: describeCollapsed ?? this.describeCollapsed,
      isParsing: isParsing ?? this.isParsing,
      parsedChips: parsedChips ?? this.parsedChips,
      isLoadingForm: isLoadingForm ?? this.isLoadingForm,
      isLoadingResults: isLoadingResults ?? this.isLoadingResults,
      results: results ?? this.results,
      resultsVisible: resultsVisible ?? this.resultsVisible,
      missingPromptDismissed:
          missingPromptDismissed ?? this.missingPromptDismissed,
      isOffline: isOffline ?? this.isOffline,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Canonical example descriptions shown as calm text links under Describe mode.
const List<String> kCustomiserExamplePrompts = [
  'Academic symposium for 450 guests with 4K projector and microphones, budget around ₹45,000',
  'Hands-on workshop for 55 attendees on a weekday morning with AC and instant booking',
  'Annual cultural evening for 850 guests with stage lighting and green rooms',
];

/// Maps API [FormDefinitionDto] payloads into [DynamicFormSchema] for `dynamic_forms`.
DynamicFormSchema dynamicFormSchemaFromDto(
  FormDefinitionDto dto, {
  Set<String> excludeKeys = const <String>{},
}) {
  return DynamicFormSchema(
    key: dto.key,
    version: dto.version,
    title: dto.title,
    sections: [
      for (final sec in dto.sections)
        DynamicFormSectionSchema(
          id: sec.id,
          title: sec.title,
          description: sec.description,
          fields: [
            for (final f in sec.fields)
              if (!excludeKeys.contains(f.key))
                DynamicFieldSchema(
                  key: f.key,
                  type: DynamicFieldType.fromWire(f.type),
                  label: f.label,
                  required: f.required,
                  helpText: f.helpText,
                  placeholder: f.placeholder,
                  mapsTo: f.mapsTo,
                  min: f.min,
                  max: f.max,
                  step: f.step,
                  unitLabel: f.unitLabel,
                  options: [
                    for (final o in f.options)
                      DynamicFieldOption(
                        value: o.value,
                        label: o.label,
                        iconKey: o.iconKey,
                        description: o.description,
                      ),
                  ],
                  visibleIf: f.visibleIf == null
                      ? null
                      : VisibilityRule(
                          fieldKey: f.visibleIf!.fieldKey,
                          op: VisibilityOp.fromWire(f.visibleIf!.op),
                          value: f.visibleIf!.value,
                        ),
                ),
          ],
        ),
    ].where((sec) => sec.fields.isNotEmpty).toList(),
  );
}
