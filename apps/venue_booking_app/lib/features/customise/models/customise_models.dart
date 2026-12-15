import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:dynamic_forms/dynamic_forms.dart';
import 'package:flutter/foundation.dart';

@immutable
class CustomiseState {
  const CustomiseState({
    this.query = '',
    this.history = const <Map<String, String>>[],
    this.confirmedIntent,
    this.isAsking = false,
    this.response,
    this.isOffline = false,
    this.error,
  });

  final String query;
  final List<Map<String, String>> history;
  final String? confirmedIntent;
  final bool isAsking;
  final CustomiserAskResponseDto? response;
  final bool isOffline;
  final AppFailure? error;

  CustomiseState copyWith({
    String? query,
    List<Map<String, String>>? history,
    String? confirmedIntent,
    bool clearConfirmedIntent = false,
    bool? isAsking,
    CustomiserAskResponseDto? response,
    bool clearResponse = false,
    bool? isOffline,
    AppFailure? error,
    bool clearError = false,
  }) {
    return CustomiseState(
      query: query ?? this.query,
      history: history ?? this.history,
      confirmedIntent: clearConfirmedIntent
          ? null
          : (confirmedIntent ?? this.confirmedIntent),
      isAsking: isAsking ?? this.isAsking,
      response: clearResponse ? null : (response ?? this.response),
      isOffline: isOffline ?? this.isOffline,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Canonical natural-language example prompts shown directly below the AI Concierge input.
const List<String> kCustomiserExamplePrompts = [
  'Venue suitable for indoor badminton or table tennis tournament for 60 participants',
  'Indoor stadium for 60 people who will be playing',
  'CSE Seminar Hall or 120-seat AC hall with projector for a tech workshop this Friday',
  'Auditorium for 900 students with stage lighting and green rooms under Rs. 50,000',
  'What are the occupancy limits and footwear or food rules for Indoor Stadium?',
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
