import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:dynamic_forms/dynamic_forms.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/customise/models/customise_models.dart';

const String kCustomiserFormCacheKey = 'sjb.customiser_form_cache.v1';

final customiserServiceProvider = Provider<CustomiserService>((ref) {
  return CustomiserService(ref);
});

/// Handles cached dynamic form definition loading, free-text description parsing,
/// ranked recommendations, and optional customiser history clearing.
class CustomiserService {
  CustomiserService(this._ref);

  final Ref _ref;

  bool get _useFake => _ref.read(apiConfigProvider).useFakeApi;

  SharedPreferences? _tryPrefs() {
    try {
      return _ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null;
    }
  }

  Future<Result<(DynamicFormSchema schema, bool fromCache), AppFailure>>
      loadGuidedSchema() async {
    final res = await _ref
        .read(formsRepositoryProvider)
        .getPublishedForm(FormKey.customiser);

    return res.fold(
      ok: (dto) {
        final schema = _ensureFiveSections(dynamicFormSchemaFromDto(dto));
        _saveSchemaCache(dto);
        return Result.ok((schema, false));
      },
      err: (failure) {
        final cached = _loadSchemaCache();
        if (cached != null) {
          return Result.ok((_ensureFiveSections(cached), true));
        }
        return Result.err(failure);
      },
    );
  }

  DynamicFormSchema _ensureFiveSections(DynamicFormSchema base) {
    final existingIds = base.sections.map((s) => s.id).toSet();
    final sections = List<DynamicFormSectionSchema>.from(base.sections);

    if (!existingIds.any((id) => id.contains('comfort'))) {
      sections.add(
        const DynamicFormSectionSchema(
          id: 'sec-comfort',
          title: 'Comfort',
          description: 'Accessibility and guest comfort essentials.',
          fields: [
            DynamicFieldSchema(
              key: 'wheelchair_access',
              type: DynamicFieldType.toggle,
              label: 'Step-free wheelchair access required',
              helpText: 'Prioritise ground-floor halls and ramp access.',
            ),
            DynamicFieldSchema(
              key: 'green_room',
              type: DynamicFieldType.toggle,
              label: 'Backstage green room / VIP lounge',
              helpText: 'Helpful for speakers, performers, or chief guests.',
            ),
          ],
        ),
      );
    }

    if (!existingIds.any((id) => id.contains('budget'))) {
      sections.add(
        const DynamicFormSectionSchema(
          id: 'sec-budget',
          title: 'Budget & time',
          description: 'Estimated budget ceiling and preferred booking format.',
          fields: [
            DynamicFieldSchema(
              key: 'budget_paise',
              type: DynamicFieldType.slider,
              label: 'Approximate budget (in ₹)',
              min: 500000,
              max: 8000000,
              step: 250000,
              unitLabel: 'paise',
            ),
            DynamicFieldSchema(
              key: 'duration_mode',
              type: DynamicFieldType.singleChoice,
              label: 'Duration format',
              options: [
                DynamicFieldOption(
                  value: 'hourly',
                  label: 'Half-day or Hourly',
                  iconKey: 'clock',
                  description: '2 to 6 hours inside operating hours',
                ),
                DynamicFieldOption(
                  value: 'daily',
                  label: 'Full-day or Multi-day',
                  iconKey: 'calendar',
                  description: 'Full campus operating window',
                ),
              ],
            ),
          ],
        ),
      );
    }

    return base.copyWith(sections: sections);
  }

  Future<Result<List<ParsedRequirementChip>, AppFailure>> parseDescription(
    String description,
  ) async {
    final res = await _ref
        .read(customiserRepositoryProvider)
        .parseDescription(description);
    return res.fold(
      err: Result.err,
      ok: (raw) {
        if (_useFake) {
          return Result.ok(_smartLocalParse(description, raw));
        }
        return Result.ok(chipsFromParsedMap(raw));
      },
    );
  }

  List<ParsedRequirementChip> _smartLocalParse(
    String text,
    Map<String, dynamic> fallback,
  ) {
    final lower = text.toLowerCase();
    final chips = <ParsedRequirementChip>[];

    // Event type
    var eventType = (fallback['event_type'] as String?) ?? 'conference';
    if (lower.contains('workshop') || lower.contains('training')) {
      eventType = 'workshop';
    } else if (lower.contains('cultural') || lower.contains('music')) {
      eventType = 'cultural';
    } else if (lower.contains('sport') || lower.contains('badminton')) {
      eventType = 'sports';
    } else if (lower.contains('expo') || lower.contains('exhibition')) {
      eventType = 'exhibition';
    }
    chips.add(
      ParsedRequirementChip(
        key: 'event_type',
        label: 'Event format',
        value: eventType,
        displayText: eventType[0].toUpperCase() + eventType.substring(1),
        icon: AppIcons.conference,
      ),
    );

    // Guests count
    final guestMatch = RegExp(r'(\d{2,4})\s*(guests?|people|attendees?|participants?)')
        .firstMatch(lower);
    final occupancy = guestMatch != null
        ? (int.tryParse(guestMatch.group(1)!) ?? 120)
        : ((fallback['occupancy'] as num?)?.toInt() ?? 120);
    chips.add(
      ParsedRequirementChip(
        key: 'occupancy',
        label: 'Attendance',
        value: occupancy,
        displayText: formatGuests(occupancy),
        icon: AppIcons.users,
      ),
    );

    // Facilities
    final facilities = <String>[];
    if (lower.contains('stage')) facilities.add('stage');
    if (lower.contains('projector') || lower.contains('lcd')) {
      facilities.add('projector');
    }
    if (lower.contains('mic')) facilities.add('microphone');
    if (lower.contains('ac') || lower.contains('air')) {
      facilities.add('air_conditioning');
    }
    if (lower.contains('stream')) facilities.add('live_streaming');
    if (lower.contains('green room')) facilities.add('green_room');
    if (facilities.isEmpty && fallback['facilities'] is List) {
      for (final f in fallback['facilities'] as List) {
        facilities.add(f.toString());
      }
    }
    for (final fac in facilities) {
      chips.add(
        ParsedRequirementChip(
          key: 'facility:$fac',
          label: 'Facility',
          value: fac,
          displayText: fac.replaceAll('_', ' '),
          icon: AppIcons.sliders,
        ),
      );
    }

    // Budget
    final budgetMatch = RegExp(r'(?:rs\.?|₹)\s*([\d,]+)').firstMatch(lower);
    var budgetPaise = (fallback['budget_paise'] as num?)?.toInt() ?? 4500000;
    if (budgetMatch != null) {
      final cleanNum =
          int.tryParse(budgetMatch.group(1)!.replaceAll(',', '')) ?? 45000;
      budgetPaise = cleanNum * 100;
    }
    chips.add(
      ParsedRequirementChip(
        key: 'budget_paise',
        label: 'Budget ceiling',
        value: budgetPaise,
        displayText: 'Up to ${formatInrFromPaise(budgetPaise)}',
        icon: AppIcons.rupee,
      ),
    );

    return chips;
  }

  List<ParsedRequirementChip> chipsFromParsedMap(Map<String, dynamic> raw) {
    final chips = <ParsedRequirementChip>[];
    final fields = (raw['fields'] is Map)
        ? (raw['fields'] as Map).cast<String, dynamic>()
        : raw;

    if (fields['event_type'] != null) {
      final v = fields['event_type'].toString();
      chips.add(
        ParsedRequirementChip(
          key: 'event_type',
          label: 'Event format',
          value: v,
          displayText: v[0].toUpperCase() + v.substring(1),
          icon: AppIcons.conference,
        ),
      );
    }
    if (fields['occupancy'] != null) {
      final occ = (fields['occupancy'] as num).toInt();
      chips.add(
        ParsedRequirementChip(
          key: 'occupancy',
          label: 'Attendance',
          value: occ,
          displayText: formatGuests(occ),
          icon: AppIcons.users,
        ),
      );
    }
    if (fields['facilities'] is List) {
      for (final item in fields['facilities'] as List) {
        final fac = item.toString();
        chips.add(
          ParsedRequirementChip(
            key: 'facility:$fac',
            label: 'Facility',
            value: fac,
            displayText: fac.replaceAll('_', ' '),
            icon: AppIcons.sliders,
          ),
        );
      }
    }
    if (fields['budget_paise'] != null) {
      final b = (fields['budget_paise'] as num).toInt();
      chips.add(
        ParsedRequirementChip(
          key: 'budget_paise',
          label: 'Budget ceiling',
          value: b,
          displayText: 'Up to ${formatInrFromPaise(b)}',
          icon: AppIcons.rupee,
        ),
      );
    }
    return chips;
  }

  Future<Result<List<CustomiserRecommendationDto>, AppFailure>> recommend(
    Map<String, dynamic> answers,
  ) =>
      _ref.read(customiserRepositoryProvider).recommend(answers);

  Future<Result<void, AppFailure>> clearHistory() async {
    if (_useFake) return const Result.ok(null);
    try {
      await _ref.read(dioProvider).delete<void>('/me/customiser-history');
      return const Result.ok(null);
    } on AppFailure catch (f) {
      return Result.err(f);
    } catch (_) {
      return const Result.err(NetworkFailure());
    }
  }

  void _saveSchemaCache(FormDefinitionDto dto) {
    final prefs = _tryPrefs();
    if (prefs == null) return;
    final payload = {
      'key': dto.key.wireValue,
      'version': dto.version,
      'title': dto.title,
      'sections': [
        for (final sec in dto.sections)
          {
            'id': sec.id,
            'title': sec.title,
            'description': sec.description,
            'fields': [
              for (final f in sec.fields)
                {
                  'key': f.key,
                  'type': f.type,
                  'label': f.label,
                  'required': f.required,
                  'help_text': f.helpText,
                  'placeholder': f.placeholder,
                  'min': f.min,
                  'max': f.max,
                  'step': f.step,
                  'unit_label': f.unitLabel,
                  'options': [
                    for (final o in f.options)
                      {
                        'value': o.value,
                        'label': o.label,
                        'icon_key': o.iconKey,
                        'description': o.description,
                      },
                  ],
                },
            ],
          },
      ],
    };
    prefs.setString(kCustomiserFormCacheKey, jsonEncode(payload));
  }

  DynamicFormSchema? _loadSchemaCache() {
    final raw = _tryPrefs()?.getString(kCustomiserFormCacheKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final rawSections = (map['sections'] as List?) ?? const [];
      final dto = FormDefinitionDto(
        key: FormKey.fromWire((map['key'] as String?) ?? 'customiser'),
        version: (map['version'] as num?)?.toInt() ?? 1,
        title: (map['title'] as String?) ?? 'Plan your event',
        sections: [
          for (final sec in rawSections.whereType<Map<dynamic, dynamic>>())
            FormSectionDto(
              id: (sec['id'] ?? '').toString(),
              title: (sec['title'] ?? '').toString(),
              description: sec['description'] as String?,
              fields: [
                for (final f
                    in ((sec['fields'] as List?) ?? const [])
                        .whereType<Map<dynamic, dynamic>>())
                  FormFieldDto(
                    key: (f['key'] ?? '').toString(),
                    type: (f['type'] ?? 'text').toString(),
                    label: (f['label'] ?? '').toString(),
                    required: (f['required'] as bool?) ?? false,
                    helpText: f['help_text'] as String?,
                    placeholder: f['placeholder'] as String?,
                    min: (f['min'] as num?)?.toDouble(),
                    max: (f['max'] as num?)?.toDouble(),
                    step: (f['step'] as num?)?.toDouble(),
                    unitLabel: f['unit_label'] as String?,
                    options: [
                      for (final o
                          in ((f['options'] as List?) ?? const [])
                              .whereType<Map<dynamic, dynamic>>())
                        FormOptionDto(
                          value: (o['value'] ?? '').toString(),
                          label: (o['label'] ?? '').toString(),
                          iconKey: o['icon_key'] as String?,
                          description: o['description'] as String?,
                        ),
                    ],
                  ),
              ],
            ),
        ],
      );
      return dynamicFormSchemaFromDto(dto);
    } catch (_) {
      return null;
    }
  }
}
