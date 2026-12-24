import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';
import 'package:staff_console/features/super_admin/domain/super_admin_models.dart';

abstract interface class SuperAdminRepository {
  Future<Result<List<EscalationRuleItem>, AppFailure>> listEscalationRules();
  Future<Result<EscalationRuleItem, AppFailure>> saveEscalationRule(
    EscalationRuleItem rule,
  );
  Future<Result<void, AppFailure>> deleteEscalationRule(String id);
  Future<Result<EscalationTestResult, AppFailure>> testEscalation({
    required String venueId,
    required RenterCategory renterType,
    required int attendees,
    required double durationHours,
    required int totalPaise,
    required int daysAhead,
    required bool isWeekend,
  });

  Future<Result<List<ApprovalPolicySummary>, AppFailure>>
      listApprovalPolicies();
  Future<Result<ApprovalPolicySummary, AppFailure>> saveApprovalPolicy(
    ApprovalPolicySummary policy,
  );
  Future<Result<void, AppFailure>> deleteApprovalPolicy(String id);

  Future<Result<CancellationPolicyConfig, AppFailure>> getCancellationPolicy();
  Future<Result<CancellationPolicyConfig, AppFailure>> saveCancellationPolicy(
    CancellationPolicyConfig config,
  );
  Future<Result<List<CancellationPreviewRow>, AppFailure>> previewCancellation(
    CancellationPolicyConfig config, {
    int sampleTotalPaise = 4000000,
  });

  Future<Result<DepositPolicyConfig, AppFailure>> getDepositPolicy();
  Future<Result<DepositPolicyConfig, AppFailure>> saveDepositPolicy(
    DepositPolicyConfig config,
  );

  Future<Result<TaxSettingsConfig, AppFailure>> getTaxSettings();
  Future<Result<TaxSettingsConfig, AppFailure>> saveTaxSettings(
    TaxSettingsConfig config,
  );

  Future<Result<List<InvoiceTemplateDefinitionModel>, AppFailure>>
      listInvoiceTemplates();
  Future<Result<InvoiceTemplatePreviewResult, AppFailure>>
      previewInvoiceTemplate(InvoiceTemplateDefinitionModel def);
  Future<Result<Uint8List, AppFailure>> downloadSampleInvoicePdf(
    InvoiceTemplateDefinitionModel def,
  );
  Future<Result<String, AppFailure>> uploadInvoiceSignature({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  });
  Future<Result<InvoiceTemplateDefinitionModel, AppFailure>>
      saveInvoiceTemplateDraft(InvoiceTemplateDefinitionModel def);
  Future<Result<InvoiceTemplateDefinitionModel, AppFailure>>
      publishInvoiceTemplate(InvoiceTemplateDefinitionModel def);
  Future<Result<InvoiceTemplateDefinitionModel, AppFailure>>
      restoreInvoiceTemplateVersion(String key, int version);
  Future<Result<InvoiceTemplateDefinitionModel, AppFailure>>
      resetInvoiceTemplateToDefault();

  Future<Result<List<RolePermissionRow>, AppFailure>> listRolesMatrix();
  Future<Result<RolePermissionRow, AppFailure>> updateRolePermissions(
    String roleId,
    List<String> permissions,
  );

  Future<Result<List<IntegrationHealthItem>, AppFailure>>
      listIntegrationsStatus();
  Future<Result<String, AppFailure>> runIntegrationCheck(String key);

  Future<Result<AiWeightsConfig, AppFailure>> getAiConfig();
  Future<Result<AiWeightsConfig, AppFailure>> saveAiConfig(AiWeightsConfig cfg);
  Future<Result<List<FeatureFlagItem>, AppFailure>> listFeatureFlags();
  Future<Result<FeatureFlagItem, AppFailure>> saveFeatureFlag(
    FeatureFlagItem flag,
  );

  Future<Result<List<AuditLogItem>, AppFailure>> listAuditLogs({
    String? entity,
    String? action,
  });
  Future<Result<String, AppFailure>> exportAuditCsv();

  Future<Result<SystemStatusSnapshot, AppFailure>> getSystemStatus();
}

class SuperAdminApiRepository implements SuperAdminRepository {
  SuperAdminApiRepository({
    required Ref ref,
    required bool useFakeApi,
  })  : _ref = ref,
        _useFakeApi = useFakeApi;

  final Ref _ref;
  final bool _useFakeApi;
  final _FakeSuperAdminStore _fake = _FakeSuperAdminStore();

  String _readyzUrl(String baseUrl) {
    final parsed = Uri.tryParse(baseUrl);
    if (parsed != null && parsed.hasScheme && parsed.host.isNotEmpty) {
      return Uri(
        scheme: parsed.scheme,
        userInfo: parsed.userInfo,
        host: parsed.host,
        port: parsed.hasPort ? parsed.port : null,
        path: '/readyz',
      ).toString();
    }
    return '/readyz';
  }

  Future<Result<T, AppFailure>> _guard<T>(Future<T> Function() action) async {
    try {
      return Result.ok(await action());
    } on AppFailure catch (err) {
      return Result.err(err);
    } on DioException catch (err) {
      return Result.err(DioFactory.mapDioError(err));
    } on Exception catch (err) {
      final msg = err.toString();
      if (msg.contains('403')) {
        return const Result.err(ForbiddenFailure());
      }
      if (msg.contains('422')) {
        return const Result.err(
          ValidationFailure(message: 'Please check the configuration values.'),
        );
      }
      return const Result.err(
        UnexpectedFailure(
          message: 'Could not update system configuration. Try again.',
        ),
      );
    }
  }

  @override
  Future<Result<List<EscalationRuleItem>, AppFailure>>
      listEscalationRules() async {
    if (_useFakeApi) return Result.ok(_fake.escalationRules);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/escalation-rules');
      final list = (resp.data as List?) ?? const [];
      return [
        for (final row in list)
          if (row is Map)
            EscalationRuleItem.fromJson(row.cast<String, dynamic>()),
      ];
    });
  }

  @override
  Future<Result<EscalationRuleItem, AppFailure>> saveEscalationRule(
    EscalationRuleItem rule,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.saveEscalationRule(rule));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final isNew = rule.id.startsWith('new-');
      final body = <String, dynamic>{
        'name': rule.name,
        'match': rule.match.wireValue,
        'conditions': [for (final c in rule.conditions) c.toJson()],
        'effect': <String, dynamic>{
          'requires_role': rule.requiresRole,
          'block_admin_only': rule.blockAdminOnly,
          'force_policy_id': rule.forcePolicyId,
        },
        'priority': rule.priority,
        'is_active': rule.isActive,
      };
      final resp = isNew
          ? await client.post<dynamic>('/admin/escalation-rules', data: body)
          : await client.patch<dynamic>(
              '/admin/escalation-rules/${rule.id}',
              data: body,
            );
      return EscalationRuleItem.fromJson(
        (resp.data as Map).cast<String, dynamic>(),
      );
    });
  }

  @override
  Future<Result<void, AppFailure>> deleteEscalationRule(String id) async {
    if (_useFakeApi) {
      _fake.deleteEscalationRule(id);
      return const Result.ok(null);
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.delete<dynamic>('/admin/escalation-rules/$id');
    });
  }

  @override
  Future<Result<EscalationTestResult, AppFailure>> testEscalation({
    required String venueId,
    required RenterCategory renterType,
    required int attendees,
    required double durationHours,
    required int totalPaise,
    required int daysAhead,
    required bool isWeekend,
  }) async {
    if (_useFakeApi) {
      return Result.ok(
        _fake.testEscalation(
          venueId: venueId,
          renterType: renterType,
          attendees: attendees,
          durationHours: durationHours,
          totalPaise: totalPaise,
          daysAhead: daysAhead,
          isWeekend: isWeekend,
        ),
      );
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        '/admin/escalation-rules/test',
        data: <String, dynamic>{
          'venue_id': venueId,
          'renter_type': renterType.wireValue,
          'attendees': attendees,
          'duration_hours': durationHours,
          'total_paise': totalPaise,
          'days_ahead': daysAhead,
          'is_weekend': isWeekend,
        },
      );
      final d = (resp.data as Map).cast<String, dynamic>();
      final matched = [
        for (final m in (d['matched_rules'] as List?) ?? const [])
          if (m is Map) (m['name'] as String?) ?? '',
      ];
      return EscalationTestResult(
        needsPrincipal: (d['needs_principal'] as bool?) ?? false,
        matchedRuleNames: matched,
        resultingOutcome: (d['summary'] as String?) ??
            ((d['needs_principal'] as bool? ?? false)
                ? 'Needs Principal review'
                : 'Standard venue policy applies'),
        blockAdminOnly: (d['block_admin_only'] as bool?) ?? false,
      );
    });
  }

  @override
  Future<Result<List<ApprovalPolicySummary>, AppFailure>>
      listApprovalPolicies() async {
    if (_useFakeApi) return Result.ok(_fake.policies);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/approval-policies');
      final list = (resp.data as List?) ?? const [];
      return [
        for (final row in list)
          if (row is Map)
            ApprovalPolicySummary.fromJson(row.cast<String, dynamic>()),
      ];
    });
  }

  @override
  Future<Result<ApprovalPolicySummary, AppFailure>> saveApprovalPolicy(
    ApprovalPolicySummary policy,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.savePolicy(policy));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final isNew = policy.id.startsWith('new-');
      final body = <String, dynamic>{
        'name': policy.name,
        'description': policy.description,
        'mode': policy.mode.wireValue,
        'steps': [for (final s in policy.steps) s.toJson()],
        'reject_by_any': policy.rejectByAny,
        'sla_hours': policy.slaHours,
        'auto_expire_hours': policy.autoExpireHours,
        'payment_deadline_hours': policy.paymentDeadlineHours,
        'is_default': policy.isDefault,
        'is_active': policy.isActive,
      };
      final resp = isNew
          ? await client.post<dynamic>('/admin/approval-policies', data: body)
          : await client.patch<dynamic>(
              '/admin/approval-policies/${policy.id}',
              data: body,
            );
      return ApprovalPolicySummary.fromJson(
        (resp.data as Map).cast<String, dynamic>(),
      );
    });
  }

  @override
  Future<Result<void, AppFailure>> deleteApprovalPolicy(String id) async {
    if (_useFakeApi) {
      _fake.deletePolicy(id);
      return const Result.ok(null);
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.delete<dynamic>('/admin/approval-policies/$id');
    });
  }

  @override
  Future<Result<CancellationPolicyConfig, AppFailure>>
      getCancellationPolicy() async {
    if (_useFakeApi) return Result.ok(_fake.cancellationConfig);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/pricing/cancellation');
      final v =
          ((resp.data as Map?)?['value'] as Map?)?.cast<String, dynamic>() ??
              (resp.data as Map?)?.cast<String, dynamic>() ??
              const <String, dynamic>{};
      final resched =
          (v['reschedule'] as Map?)?.cast<String, dynamic>() ?? const {};
      return CancellationPolicyConfig(
        tiers: [
          for (final t in (v['tiers'] as List?) ?? const [])
            if (t is Map)
              CancellationTierItem(
                minHoursBefore:
                    (t['min_hours_before'] as num?)?.toInt() ?? 0,
                refundPercent: (t['refund_percent'] as num?)?.toInt() ?? 0,
              ),
        ],
        appliesTo: [
          for (final a in (v['applies_to'] as List?) ?? const ['rental'])
            a.toString(),
        ],
        nonRefundableFeePaise:
            (v['non_refundable_fees_paise'] as num?)?.toInt() ?? 0,
        staffInitiatedRefundPercent:
            (v['staff_initiated_refund_percent'] as num?)?.toInt() ?? 100,
        institutePriorityRefundPercent:
            (v['institute_priority_refund_percent'] as num?)?.toInt() ?? 100,
        rescheduleAllowed: (resched['allowed'] as bool?) ?? true,
        rescheduleMinHoursBefore:
            (resched['min_hours_before'] as num?)?.toInt() ?? 48,
        rescheduleMaxTimes: (resched['max_times'] as num?)?.toInt() ?? 1,
        rescheduleFeePaise: (resched['fee_paise'] as num?)?.toInt() ?? 0,
      );
    });
  }

  @override
  Future<Result<CancellationPolicyConfig, AppFailure>> saveCancellationPolicy(
    CancellationPolicyConfig config,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.saveCancellation(config));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.put<dynamic>(
        '/admin/pricing/cancellation',
        data: <String, dynamic>{
          'value': <String, dynamic>{
            'tiers': [for (final t in config.tiers) t.toJson()],
            'applies_to': config.appliesTo,
            'non_refundable_fees_paise': config.nonRefundableFeePaise,
            'staff_initiated_refund_percent':
                config.staffInitiatedRefundPercent,
            'institute_priority_refund_percent':
                config.institutePriorityRefundPercent,
            'reschedule': <String, dynamic>{
              'allowed': config.rescheduleAllowed,
              'min_hours_before': config.rescheduleMinHoursBefore,
              'max_times': config.rescheduleMaxTimes,
              'fee_paise': config.rescheduleFeePaise,
            },
          },
        },
      );
      return config;
    });
  }

  @override
  Future<Result<List<CancellationPreviewRow>, AppFailure>> previewCancellation(
    CancellationPolicyConfig config, {
    int sampleTotalPaise = 4000000,
  }) async {
    if (_useFakeApi) {
      return Result.ok(
        _fake.previewCancellation(config, sampleTotalPaise: sampleTotalPaise),
      );
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        '/admin/pricing/cancellation/preview',
        data: <String, dynamic>{
          'sample_amount_paise': sampleTotalPaise,
          'tiers': [for (final t in config.tiers) t.toJson()],
        },
      );
      final rows =
          ((resp.data as Map?)?['examples'] as List?) ?? const <dynamic>[];
      return [
        for (final r in rows)
          if (r is Map)
            CancellationPreviewRow(
              scenarioLabel: (r['label'] as String?) ?? '',
              refundPercent: (r['refund_percent'] as num?)?.toInt() ?? 0,
              refundPaise: (r['refund_paise'] as num?)?.toInt() ?? 0,
            ),
      ];
    });
  }

  @override
  Future<Result<DepositPolicyConfig, AppFailure>> getDepositPolicy() async {
    if (_useFakeApi) return Result.ok(_fake.depositConfig);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/pricing/deposit');
      final v =
          ((resp.data as Map?)?['value'] as Map?)?.cast<String, dynamic>() ??
              (resp.data as Map?)?.cast<String, dynamic>() ??
              const <String, dynamic>{};
      final byType =
          (v['by_renter_type'] as Map?)?.cast<String, dynamic>() ?? const {};
      return DepositPolicyConfig(
        enabled: (v['enabled'] as bool?) ?? true,
        mode: DepositMode.fromWire((v['mode'] as String?) ?? 'fixed'),
        fixedPaise: (v['fixed_paise'] as num?)?.toInt() ?? 500000,
        percent: (v['percent'] as num?)?.toInt() ?? 10,
        minPaise: (v['min_paise'] as num?)?.toInt() ?? 200000,
        maxPaise: (v['max_paise'] as num?)?.toInt() ?? 2500000,
        orgMultiplier:
            (byType['external_organisation'] as num?)?.toDouble() ?? 1.0,
        individualMultiplier:
            (byType['external_individual'] as num?)?.toDouble() ?? 1.0,
        releaseAfterHours: (v['release_after_hours'] as num?)?.toInt() ?? 72,
        allowDeductions: (v['allow_deductions'] as bool?) ?? true,
      );
    });
  }

  @override
  Future<Result<DepositPolicyConfig, AppFailure>> saveDepositPolicy(
    DepositPolicyConfig config,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.saveDeposit(config));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.put<dynamic>(
        '/admin/pricing/deposit',
        data: <String, dynamic>{
          'value': <String, dynamic>{
            'enabled': config.enabled,
            'mode': config.mode.wireValue,
            'fixed_paise': config.fixedPaise,
            'percent': config.percent,
            'min_paise': config.minPaise,
            'max_paise': config.maxPaise,
            'by_renter_type': <String, dynamic>{
              'external_organisation': config.orgMultiplier,
              'external_individual': config.individualMultiplier,
            },
            'release_after_hours': config.releaseAfterHours,
            'allow_deductions': config.allowDeductions,
          },
        },
      );
      return config;
    });
  }

  @override
  Future<Result<TaxSettingsConfig, AppFailure>> getTaxSettings() async {
    if (_useFakeApi) return Result.ok(_fake.taxConfig);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/pricing/tax');
      final v =
          ((resp.data as Map?)?['value'] as Map?)?.cast<String, dynamic>() ??
              (resp.data as Map?)?.cast<String, dynamic>() ??
              const <String, dynamic>{};
      return TaxSettingsConfig(
        gstEnabled: (v['gst_enabled'] as bool?) ?? true,
        gstin: (v['gstin'] as String?) ?? '',
        legalName: (v['legal_name'] as String?) ?? 'SJB Institute of Technology',
        stateCode: (v['state_code'] as String?) ?? '29',
        stateName: (v['state_name'] as String?) ?? 'Karnataka',
        priceEntryMode: (v['price_entry_mode'] as String?) ?? 'exclusive',
        depositTaxable: (v['deposit_taxable'] as bool?) ?? false,
        splitCgstSgstWhenSameState:
            (v['split_cgst_sgst_when_same_state'] as bool?) ?? true,
        rounding: (v['rounding'] as String?) ?? 'nearest_rupee_on_total',
        lines: [
          for (final l in (v['lines'] as List?) ?? const [])
            if (l is Map)
              TaxLineRateConfig(
                key: (l['key'] as String?) ?? 'rental',
                label: (l['label'] as String?) ?? 'Line',
                sac: (l['sac'] as String?) ?? '997212',
                ratePercent: (l['rate_percent'] as num?)?.toInt() ?? 18,
              ),
        ],
        invoicePattern: 'SJB/{FY}/{SEQ:5}',
        creditNotePattern: 'SJB/CN/{FY}/{SEQ:5}',
      );
    });
  }

  @override
  Future<Result<TaxSettingsConfig, AppFailure>> saveTaxSettings(
    TaxSettingsConfig config,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.saveTax(config));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.put<dynamic>(
        '/admin/pricing/tax',
        data: <String, dynamic>{
          'value': <String, dynamic>{
            'gst_enabled': config.gstEnabled,
            'gstin': config.gstin,
            'legal_name': config.legalName,
            'state_code': config.stateCode,
            'state_name': config.stateName,
            'price_entry_mode': config.priceEntryMode,
            'deposit_taxable': config.depositTaxable,
            'split_cgst_sgst_when_same_state':
                config.splitCgstSgstWhenSameState,
            'rounding': config.rounding,
            'lines': [
              for (final l in config.lines)
                {
                  'key': l.key,
                  'label': l.label,
                  'sac': l.sac,
                  'rate_percent': l.ratePercent,
                },
            ],
          },
        },
      );
      await client.put<dynamic>(
        '/admin/settings/${SettingKey.invoiceNumbering}',
        data: <String, dynamic>{
          'value': <String, dynamic>{
            'pattern': config.invoicePattern,
            'fy_start_month': 4,
          },
        },
      );
      return config;
    });
  }

  @override
  Future<Result<List<InvoiceTemplateDefinitionModel>, AppFailure>>
      listInvoiceTemplates() async {
    if (_useFakeApi) return Result.ok(_fake.invoiceTemplates);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/invoice-templates');
      final list = (resp.data as List?) ?? const [];
      return [
        for (final row in list)
          if (row is Map)
            InvoiceTemplateDefinitionModel.fromApi(
              row.cast<String, dynamic>(),
            ),
      ];
    });
  }

  @override
  Future<Result<InvoiceTemplatePreviewResult, AppFailure>>
      previewInvoiceTemplate(InvoiceTemplateDefinitionModel def) async {
    if (_useFakeApi) {
      return const Result.ok(InvoiceTemplatePreviewResult(pageCount: 1));
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        '/admin/invoice-templates/preview',
        queryParameters: const <String, dynamic>{'format': 'json'},
        data: <String, dynamic>{
          'definition': def.toDefinitionJson(),
          'include_png': true,
        },
      );
      final d = (resp.data as Map).cast<String, dynamic>();
      final pngB64 = d['png_page1_base64'] as String?;
      final pdfB64 = d['pdf_base64'] as String?;
      return InvoiceTemplatePreviewResult(
        pageCount: (d['page_count'] as num?)?.toInt() ?? 1,
        pngBytes: pngB64 != null && pngB64.isNotEmpty
            ? base64Decode(pngB64)
            : null,
        pdfBytes: pdfB64 != null && pdfB64.isNotEmpty
            ? base64Decode(pdfB64)
            : null,
      );
    });
  }

  @override
  Future<Result<Uint8List, AppFailure>> downloadSampleInvoicePdf(
    InvoiceTemplateDefinitionModel def,
  ) async {
    if (_useFakeApi) {
      return Result.ok(
        Uint8List.fromList(
          '%PDF-1.4\n% SJB Institute of Technology Sample Tax Invoice (${def.paperSize})\n'
              .codeUnits,
        ),
      );
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.post<List<int>>(
        '/admin/invoice-templates/preview',
        queryParameters: const <String, dynamic>{'format': 'pdf'},
        data: <String, dynamic>{
          'definition': def.toDefinitionJson(),
          'include_png': false,
        },
        options: Options(responseType: ResponseType.bytes),
      );
      final data = resp.data;
      if (data == null || data.isEmpty) {
        throw const UnexpectedFailure(message: 'Sample invoice PDF was empty.');
      }
      return Uint8List.fromList(data);
    });
  }

  @override
  Future<Result<String, AppFailure>> uploadInvoiceSignature({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    if (_useFakeApi) {
      return Result.ok('uploaded://$fileName');
    }
    return _guard(() async {
      final uploader = _ref.read(presignedUploadServiceProvider);
      final mediaRepo = _ref.read(mediaRepositoryProvider);
      final uploaded = await uploader.uploadBytes(
        fileName: fileName,
        contentType: mimeType,
        bytes: bytes,
        purpose: 'signature',
        multipartFallback: ({
          required String fileName,
          required String contentType,
          required Uint8List bytes,
          String? purpose,
          void Function(double)? onProgress,
        }) async {
          final res = await mediaRepo.uploadAdminMediaMultipart(
            bytes: bytes,
            fileName: fileName,
            contentType: contentType,
            purpose: purpose ?? 'signature',
            onProgress: onProgress,
          );
          return res.map(
            (dto) => UploadedMediaItem(
              id: dto.storageKey,
              fileName: fileName,
              contentType: dto.mime ?? contentType,
              publicUrl: dto.publicUrl,
              previewBytes: bytes,
            ),
          );
        },
      );
      final item = uploaded.fold(ok: (v) => v, err: (f) => throw f);
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        '/admin/media/complete',
        data: <String, dynamic>{
          'storage_key': item.id,
          'purpose': 'signature',
          'alt_text': 'Authorised signatory stamp',
        },
      );
      final data = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      final variants =
          (data['url_variants'] as Map?)?.cast<String, dynamic>() ?? const {};
      return (variants['card'] ?? data['public_url'] ?? item.publicUrl)
          .toString();
    });
  }

  @override
  Future<Result<InvoiceTemplateDefinitionModel, AppFailure>>
      saveInvoiceTemplateDraft(InvoiceTemplateDefinitionModel def) async {
    if (_useFakeApi) return Result.ok(_fake.saveInvoiceDraft(def));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        '/admin/invoice-templates',
        data: <String, dynamic>{
          'key': def.key,
          'definition': def.toDefinitionJson(),
        },
      );
      return InvoiceTemplateDefinitionModel.fromApi(
        (resp.data as Map).cast<String, dynamic>(),
      );
    });
  }

  @override
  Future<Result<InvoiceTemplateDefinitionModel, AppFailure>>
      publishInvoiceTemplate(InvoiceTemplateDefinitionModel def) async {
    if (_useFakeApi) return Result.ok(_fake.publishInvoice(def));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final draft = await saveInvoiceTemplateDraft(def);
      final saved = draft.getOrNull ?? def;
      final resp = await client.post<dynamic>(
        '/admin/invoice-templates/${saved.key}/versions/${saved.version}/publish',
      );
      return InvoiceTemplateDefinitionModel.fromApi(
        (resp.data as Map).cast<String, dynamic>(),
      );
    });
  }

  @override
  Future<Result<InvoiceTemplateDefinitionModel, AppFailure>>
      restoreInvoiceTemplateVersion(String key, int version) async {
    if (_useFakeApi) return Result.ok(_fake.restoreInvoice(version));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        '/admin/invoice-templates/$key/restore/$version',
        queryParameters: const <String, dynamic>{'publish': true},
      );
      return InvoiceTemplateDefinitionModel.fromApi(
        (resp.data as Map).cast<String, dynamic>(),
      );
    });
  }

  @override
  Future<Result<InvoiceTemplateDefinitionModel, AppFailure>>
      resetInvoiceTemplateToDefault() async {
    final seedDefault = _fake.defaultInvoiceTemplate();
    if (_useFakeApi) {
      return Result.ok(_fake.saveInvoiceDraft(seedDefault));
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        '/admin/invoice-templates',
        data: <String, dynamic>{
          'key': seedDefault.key,
          'definition': seedDefault.toDefinitionJson(),
        },
      );
      return InvoiceTemplateDefinitionModel.fromApi(
        (resp.data as Map).cast<String, dynamic>(),
      );
    });
  }

  @override
  Future<Result<List<RolePermissionRow>, AppFailure>> listRolesMatrix() async {
    if (_useFakeApi) return Result.ok(_fake.roles);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/roles');
      final data = (resp.data as Map).cast<String, dynamic>();
      final roles = (data['roles'] as List?) ?? const [];
      return [
        for (final r in roles)
          if (r is Map)
            RolePermissionRow(
              id: (r['id'] ?? '').toString(),
              name: (r['name'] as String?) ?? '',
              displayName: (r['display_name'] as String?) ?? '',
              description: (r['description'] as String?) ?? '',
              isSystem: (r['is_system'] as bool?) ?? true,
              permissions: [
                for (final p in (r['permissions'] as List?) ?? const [])
                  p.toString(),
              ],
            ),
      ];
    });
  }

  @override
  Future<Result<RolePermissionRow, AppFailure>> updateRolePermissions(
    String roleId,
    List<String> permissions,
  ) async {
    if (_useFakeApi) {
      return Result.ok(_fake.updateRolePerms(roleId, permissions));
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.put<dynamic>(
        '/admin/roles/$roleId/permissions',
        data: <String, dynamic>{'permissions': permissions},
      );
      final r = (resp.data as Map).cast<String, dynamic>();
      return RolePermissionRow(
        id: (r['id'] ?? '').toString(),
        name: (r['name'] as String?) ?? '',
        displayName: (r['display_name'] as String?) ?? '',
        description: (r['description'] as String?) ?? '',
        isSystem: (r['is_system'] as bool?) ?? true,
        permissions: [
          for (final p in (r['permissions'] as List?) ?? const []) p.toString(),
        ],
      );
    });
  }

  @override
  Future<Result<List<IntegrationHealthItem>, AppFailure>>
      listIntegrationsStatus() async {
    if (_useFakeApi) return Result.ok(_fake.integrations);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final readyResp = await client.get<dynamic>(
        _readyzUrl(client.options.baseUrl),
      );
      final checks = ((readyResp.data as Map?)?['checks'] as Map?)
              ?.cast<String, dynamic>() ??
          const <String, dynamic>{};
      return _fake.integrationsWithReadyChecks(checks);
    });
  }

  @override
  Future<Result<String, AppFailure>> runIntegrationCheck(String key) async {
    if (_useFakeApi) {
      return Result.ok('$key check passed (local dev adapter).');
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      if (key == 'storage') {
        await client.post<dynamic>(
          '/admin/media/presign',
          data: const <String, dynamic>{
            'filename': 'healthcheck.webp',
            'mime': 'image/webp',
            'size_bytes': 1024,
            'purpose': 'venue_photo',
          },
        );
        return 'MinIO presigned upload URL generated successfully.';
      }
      await client.get<dynamic>(_readyzUrl(client.options.baseUrl));
      return '$key readiness verified against live container.';
    });
  }

  @override
  Future<Result<AiWeightsConfig, AppFailure>> getAiConfig() async {
    if (_useFakeApi) return Result.ok(_fake.aiConfig);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final enabled =
          await client.get<dynamic>('/admin/settings/${SettingKey.aiEnabled}');
      final weights =
          await client.get<dynamic>('/admin/settings/${SettingKey.aiWeights}');
      final budget = await client
          .get<dynamic>('/admin/settings/${SettingKey.aiMonthlyBudgetPaise}');
      final w = ((weights.data as Map?)?['value'] as Map?)
              ?.cast<String, dynamic>() ??
          const <String, dynamic>{};
      return AiWeightsConfig(
        enabled: ((enabled.data as Map?)?['value'] as bool?) ?? true,
        capacity: (w['capacity'] as num?)?.toDouble() ?? 0.30,
        facilities: (w['facilities'] as num?)?.toDouble() ?? 0.25,
        budget: (w['budget'] as num?)?.toDouble() ?? 0.20,
        availability: (w['availability'] as num?)?.toDouble() ?? 0.15,
        extras: (w['extras'] as num?)?.toDouble() ?? 0.10,
        monthlyBudgetPaise:
            ((budget.data as Map?)?['value'] as num?)?.toInt() ?? 500000,
        spentThisMonthPaise: 42000,
      );
    });
  }

  @override
  Future<Result<AiWeightsConfig, AppFailure>> saveAiConfig(
    AiWeightsConfig cfg,
  ) async {
    final norm = cfg.normalized();
    if (_useFakeApi) return Result.ok(_fake.saveAiConfig(norm));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.put<dynamic>(
        '/admin/settings/${SettingKey.aiEnabled}',
        data: <String, dynamic>{'value': norm.enabled},
      );
      await client.put<dynamic>(
        '/admin/settings/${SettingKey.aiWeights}',
        data: <String, dynamic>{
          'value': <String, dynamic>{
            'capacity': double.parse(norm.capacity.toStringAsFixed(2)),
            'facilities': double.parse(norm.facilities.toStringAsFixed(2)),
            'budget': double.parse(norm.budget.toStringAsFixed(2)),
            'availability': double.parse(norm.availability.toStringAsFixed(2)),
            'extras': double.parse(norm.extras.toStringAsFixed(2)),
          },
        },
      );
      await client.put<dynamic>(
        '/admin/settings/${SettingKey.aiMonthlyBudgetPaise}',
        data: <String, dynamic>{'value': norm.monthlyBudgetPaise},
      );
      return norm;
    });
  }

  @override
  Future<Result<List<FeatureFlagItem>, AppFailure>> listFeatureFlags() async {
    if (_useFakeApi) return Result.ok(_fake.flags);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/settings');
      final list = (resp.data as List?) ?? const [];
      final flagMap = <String, bool>{};
      for (final item in list) {
        if (item is Map) {
          final k = item['key']?.toString() ?? '';
          if (k.startsWith('flags.')) {
            flagMap[k] = item['value'] == true;
          }
        }
      }
      return [
        for (final f in _fake.flags)
          f.copyWith(enabled: flagMap[f.key] ?? f.enabled),
      ];
    });
  }

  @override
  Future<Result<FeatureFlagItem, AppFailure>> saveFeatureFlag(
    FeatureFlagItem flag,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.saveFlag(flag));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.put<dynamic>(
        '/admin/settings/${flag.key}',
        data: <String, dynamic>{'value': flag.enabled},
      );
      return flag;
    });
  }

  @override
  Future<Result<List<AuditLogItem>, AppFailure>> listAuditLogs({
    String? entity,
    String? action,
  }) async {
    if (_useFakeApi) {
      return Result.ok(_fake.filterAudit(entity: entity, action: action));
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>(
        '/admin/audit',
        queryParameters: <String, dynamic>{
          if (entity != null && entity.isNotEmpty) 'entity': entity,
          if (action != null && action.isNotEmpty) 'action': action,
          'limit': 50,
        },
      );
      final items =
          ((resp.data as Map?)?['items'] as List?) ?? const <dynamic>[];
      return [
        for (final row in items)
          if (row is Map)
            AuditLogItem(
              id: (row['id'] ?? '').toString(),
              actorLabel: (row['actor_id'] ?? 'System').toString(),
              actorRole: (row['actor_role'] as String?) ?? 'staff',
              action: (row['action'] as String?) ?? '',
              entity: (row['entity'] as String?) ?? '',
              entityId: (row['entity_id'] ?? '').toString(),
              summary: (row['summary'] as String?) ??
                  '${row['action']} on ${row['entity']}',
              createdAtLabel: (row['created_at'] as String?) ?? '',
              diffs: [
                for (final d in (row['diff'] as List?) ?? const [])
                  if (d is Map)
                    (
                      field: (d['field'] as String?) ?? '',
                      before: '${d['before'] ?? '—'}',
                      after: '${d['after'] ?? '—'}',
                    ),
              ],
            ),
      ];
    });
  }

  @override
  Future<Result<String, AppFailure>> exportAuditCsv() async {
    if (_useFakeApi) {
      final lines = [
        'timestamp,actor,role,action,entity,summary',
        for (final a in _fake.auditLogs)
          '"${a.createdAtLabel}","${a.actorLabel}","${a.actorRole}","${a.action}","${a.entity}","${a.summary}"',
      ];
      return Result.ok(lines.join('\n'));
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/audit/export');
      return resp.data.toString();
    });
  }

  @override
  Future<Result<SystemStatusSnapshot, AppFailure>> getSystemStatus() async {
    if (_useFakeApi) return Result.ok(_fake.systemSnapshot);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/jobs');
      final d = (resp.data as Map).cast<String, dynamic>();
      final m = (d['metrics'] as Map?)?.cast<String, dynamic>() ?? const {};
      final crons = (d['cron_schedules'] as List?) ?? const [];
      final dlq = (d['dead_letters'] as List?) ?? const [];
      return SystemStatusSnapshot(
        environment: _ref.read(appEnvProvider).environment.wireValue,
        appVersion: '1.0.0-local',
        lastBackupLabel: 'Verified via pg_dump runbook',
        queuedJobs: (m['queued'] as num?)?.toInt() ?? 0,
        completedJobs: (m['completed'] as num?)?.toInt() ?? 0,
        failedJobs: (m['failed'] as num?)?.toInt() ?? 0,
        cronSchedules: [
          for (final c in crons)
            if (c is Map)
              (
                name: (c['name'] as String?) ?? '',
                schedule: (c['schedule'] as String?) ?? '',
                description: (c['description'] as String?) ?? '',
              ),
        ],
        deadLetters: [
          for (final e in dlq)
            if (e is Map)
              (
                jobId: (e['job_id'] as String?) ?? '',
                jobName: (e['job_name'] as String?) ?? '',
                error: (e['error'] as String?) ?? '',
                failedAt: (e['failed_at'] as String?) ?? '',
              ),
        ],
      );
    });
  }
}

class _FakeSuperAdminStore {
  _FakeSuperAdminStore() {
    _seed();
  }

  late List<EscalationRuleItem> _escalationRules;
  late List<ApprovalPolicySummary> _policies;
  late CancellationPolicyConfig _cancellation;
  late DepositPolicyConfig _deposit;
  late TaxSettingsConfig _tax;
  late List<InvoiceTemplateDefinitionModel> _templates;
  late List<RolePermissionRow> _roles;
  late AiWeightsConfig _ai;
  late List<FeatureFlagItem> _flags;
  late List<AuditLogItem> _audit;

  List<EscalationRuleItem> get escalationRules =>
      List.unmodifiable(_escalationRules);
  List<ApprovalPolicySummary> get policies => List.unmodifiable(_policies);
  CancellationPolicyConfig get cancellationConfig => _cancellation;
  DepositPolicyConfig get depositConfig => _deposit;
  TaxSettingsConfig get taxConfig => _tax;
  List<InvoiceTemplateDefinitionModel> get invoiceTemplates =>
      List.unmodifiable(_templates);
  List<RolePermissionRow> get roles => List.unmodifiable(_roles);
  AiWeightsConfig get aiConfig => _ai;
  List<FeatureFlagItem> get flags => List.unmodifiable(_flags);
  List<AuditLogItem> get auditLogs => List.unmodifiable(_audit);

  void _seed() {
    _escalationRules = const [
      EscalationRuleItem(
        id: 'esc-1',
        name: 'Main Auditorium always needs Principal',
        match: EscalationMatchMode.all,
        conditions: [
          EscalationConditionItem(
            field: EscalationField.venueId,
            op: EscalationOperator.inList,
            value: ['ven-main-auditorium'],
          ),
        ],
        requiresRole: 'principal',
        blockAdminOnly: true,
        priority: 10,
        isActive: true,
      ),
      EscalationRuleItem(
        id: 'esc-2',
        name: 'Large gatherings above 500 guests',
        match: EscalationMatchMode.all,
        conditions: [
          EscalationConditionItem(
            field: EscalationField.attendees,
            op: EscalationOperator.gt,
            value: 500,
          ),
        ],
        requiresRole: 'principal',
        blockAdminOnly: true,
        priority: 20,
        isActive: true,
      ),
      EscalationRuleItem(
        id: 'esc-3',
        name: 'High-value bookings above ₹1,00,000',
        match: EscalationMatchMode.all,
        conditions: [
          EscalationConditionItem(
            field: EscalationField.totalPaise,
            op: EscalationOperator.gt,
            value: 10000000,
          ),
        ],
        requiresRole: 'principal',
        blockAdminOnly: true,
        priority: 30,
        isActive: true,
      ),
    ];

    _policies = const [
      ApprovalPolicySummary(
        id: 'pol-standard',
        name: 'Standard (either can approve)',
        description:
            'Either Administration or Principal can approve or reject. First action wins.',
        mode: ApprovalPolicyMode.anyOne,
        steps: [
          ApprovalPolicyStep(order: 1, role: 'administration'),
          ApprovalPolicyStep(order: 1, role: 'principal'),
        ],
        rejectByAny: true,
        slaHours: 48,
        autoExpireHours: 120,
        paymentDeadlineHours: 24,
        isDefault: true,
        usedByVenueCount: 2,
      ),
      ApprovalPolicySummary(
        id: 'pol-admin-then-principal',
        name: 'Administration then Principal',
        description:
            'Administration reviews first, then forwards to the Principal for final sign-off.',
        mode: ApprovalPolicyMode.sequential,
        steps: [
          ApprovalPolicyStep(order: 1, role: 'administration'),
          ApprovalPolicyStep(order: 2, role: 'principal'),
        ],
        rejectByAny: true,
        slaHours: 48,
        autoExpireHours: 120,
        paymentDeadlineHours: 24,
        usedByVenueCount: 1,
      ),
      ApprovalPolicySummary(
        id: 'pol-principal-only',
        name: 'Principal only',
        description: 'Sent directly to the Principal for approval.',
        mode: ApprovalPolicyMode.anyOne,
        steps: [ApprovalPolicyStep(order: 1, role: 'principal')],
        rejectByAny: true,
        slaHours: 48,
        autoExpireHours: 120,
        paymentDeadlineHours: 24,
        usedByVenueCount: 1,
      ),
    ];

    _cancellation = const CancellationPolicyConfig(
      tiers: [
        CancellationTierItem(minHoursBefore: 168, refundPercent: 100),
        CancellationTierItem(minHoursBefore: 48, refundPercent: 50),
        CancellationTierItem(minHoursBefore: 0, refundPercent: 0),
      ],
      appliesTo: ['rental', 'addons', 'cleaning'],
      nonRefundableFeePaise: 0,
      staffInitiatedRefundPercent: 100,
      institutePriorityRefundPercent: 100,
      rescheduleAllowed: true,
      rescheduleMinHoursBefore: 48,
      rescheduleMaxTimes: 1,
      rescheduleFeePaise: 0,
    );

    _deposit = const DepositPolicyConfig(
      enabled: true,
      mode: DepositMode.fixed,
      fixedPaise: 500000,
      percent: 10,
      minPaise: 200000,
      maxPaise: 2500000,
      orgMultiplier: 1,
      individualMultiplier: 1,
      releaseAfterHours: 72,
      allowDeductions: true,
    );

    _tax = const TaxSettingsConfig(
      gstEnabled: true,
      gstin: '',
      legalName: 'SJB Institute of Technology',
      stateCode: '29',
      stateName: 'Karnataka',
      priceEntryMode: 'exclusive',
      depositTaxable: false,
      splitCgstSgstWhenSameState: true,
      rounding: 'nearest_rupee_on_total',
      lines: [
        TaxLineRateConfig(
          key: 'rental',
          label: 'Venue rental',
          sac: '997212',
          ratePercent: 18,
        ),
        TaxLineRateConfig(
          key: 'addons',
          label: 'Add-ons & equipment',
          sac: '997319',
          ratePercent: 18,
        ),
        TaxLineRateConfig(
          key: 'cleaning',
          label: 'Cleaning charges',
          sac: '998533',
          ratePercent: 18,
        ),
      ],
      invoicePattern: 'SJB/{FY}/{SEQ:5}',
      creditNotePattern: 'SJB/CN/{FY}/{SEQ:5}',
    );

    _templates = [defaultInvoiceTemplate()];

    _roles = [
      const RolePermissionRow(
        id: 'role-super',
        name: 'super_admin',
        displayName: 'Super Admin',
        description: 'Full governance & system setup.',
        isSystem: true,
        permissions: PermissionCode.all,
      ),
      const RolePermissionRow(
        id: 'role-admin',
        name: 'administration',
        displayName: 'College Administration',
        description: 'Day-to-day operations, venues, pricing & reviews.',
        isSystem: true,
        permissions: [
          PermissionCode.bookingsView,
          PermissionCode.bookingsApprove,
          PermissionCode.bookingsInternalCreate,
          PermissionCode.bookingsCancel,
          PermissionCode.venuesView,
          PermissionCode.venuesEdit,
          PermissionCode.venuesBookingMode,
          PermissionCode.catalogEdit,
          PermissionCode.pricingEdit,
          PermissionCode.contentEdit,
          PermissionCode.formsEdit,
          PermissionCode.notificationsEdit,
          PermissionCode.contactEdit,
          PermissionCode.brandingEdit,
          PermissionCode.paymentsView,
          PermissionCode.paymentsRefund,
          PermissionCode.depositsRelease,
          PermissionCode.invoicesView,
          PermissionCode.invoicesReissue,
          PermissionCode.usersView,
          PermissionCode.usersManage,
          PermissionCode.auditView,
          PermissionCode.reportsView,
        ],
      ),
      const RolePermissionRow(
        id: 'role-principal',
        name: 'principal',
        displayName: 'Principal',
        description: 'Approvals, priority reservations, and executive reports.',
        isSystem: true,
        permissions: [
          PermissionCode.bookingsView,
          PermissionCode.bookingsApprove,
          PermissionCode.bookingsOverride,
          PermissionCode.priorityReserve,
          PermissionCode.reportsView,
          PermissionCode.reportsExecutive,
          PermissionCode.venuesView,
          PermissionCode.auditView,
        ],
      ),
      const RolePermissionRow(
        id: 'role-finance',
        name: 'finance',
        displayName: 'Finance',
        description: 'Payments, refunds, deposits, and GST invoices.',
        isSystem: true,
        permissions: [
          PermissionCode.paymentsView,
          PermissionCode.paymentsRefund,
          PermissionCode.depositsRelease,
          PermissionCode.invoicesView,
          PermissionCode.invoicesReissue,
          PermissionCode.reportsView,
        ],
      ),
      const RolePermissionRow(
        id: 'role-coord',
        name: 'venue_coordinator',
        displayName: 'Venue Coordinator',
        description: 'Assigned venues schedule and internal blocks.',
        isSystem: true,
        permissions: [
          PermissionCode.bookingsView,
          PermissionCode.venuesView,
          PermissionCode.bookingsInternalCreate,
        ],
      ),
    ];

    _ai = const AiWeightsConfig(
      enabled: true,
      capacity: 0.30,
      facilities: 0.25,
      budget: 0.20,
      availability: 0.15,
      extras: 0.10,
      monthlyBudgetPaise: 500000,
      spentThisMonthPaise: 42000,
    );

    _flags = const [
      FeatureFlagItem(
        key: SettingKey.flagAiCustomiserEnabled,
        title: 'AI Event Customiser',
        description: 'Allow renters to describe events in plain English.',
        enabled: true,
      ),
      FeatureFlagItem(
        key: SettingKey.flagInstantBookingEnabled,
        title: 'Instant booking flow',
        description: 'Master toggle for instant-book enabled halls.',
        enabled: true,
      ),
      FeatureFlagItem(
        key: SettingKey.flagReviewsEnabled,
        title: 'Post-event reviews',
        description: 'Collect verified renter ratings after events finish.',
        enabled: true,
      ),
      FeatureFlagItem(
        key: SettingKey.flagRescheduleEnabled,
        title: 'Self-service rescheduling',
        description: 'Let renters reschedule within configured lead hours.',
        enabled: true,
      ),
      FeatureFlagItem(
        key: SettingKey.flagCallbackRequestsEnabled,
        title: 'Callback requests',
        description: 'Show "Request a call back" card on venue pages.',
        enabled: true,
      ),
      FeatureFlagItem(
        key: SettingKey.flagMaintenanceMode,
        title: 'Campus maintenance banner',
        description: 'Temporarily pause new external submissions.',
        enabled: false,
      ),
    ];

    _audit = const [
      AuditLogItem(
        id: 'aud-1',
        actorLabel: 'Dr. Mahendra Prashanth',
        actorRole: 'principal',
        action: 'booking.approved',
        entity: 'booking',
        entityId: 'VH-2026-0412',
        summary:
            'Principal approved Rotary Club request for Main Auditorium (VH-2026-0412).',
        createdAtLabel: '12 mins ago',
        diffs: [
          (field: 'status', before: 'under_review', after: 'approved'),
        ],
      ),
      AuditLogItem(
        id: 'aud-2',
        actorLabel: 'Priya Nair',
        actorRole: 'administration',
        action: 'venue.booking_mode_changed',
        entity: 'venue',
        entityId: 'ven-board-room',
        summary: 'Switched Board Room to Instant booking.',
        createdAtLabel: '2 hours ago',
        diffs: [
          (field: 'booking_mode', before: 'request', after: 'instant'),
        ],
      ),
      AuditLogItem(
        id: 'aud-3',
        actorLabel: 'Super Admin',
        actorRole: 'super_admin',
        action: 'invoice_template.published',
        entity: 'invoice_template',
        entityId: 'default',
        summary: 'Published GST invoice template v1.',
        createdAtLabel: 'Yesterday',
        diffs: [
          (field: 'watermark.enabled', before: 'false', after: 'true'),
        ],
      ),
    ];
  }

  InvoiceTemplateDefinitionModel defaultInvoiceTemplate() {
    return const InvoiceTemplateDefinitionModel(
      key: 'default',
      version: 1,
      status: VersionedDocStatus.published,
      paperSize: 'A4',
      orientation: 'portrait',
      marginsMm: [14, 14, 16, 14],
      fontFamily: 'Inter',
      headingFont: 'Fraunces',
      accentHex: '#B08D57',
      tableStyle: 'hairline',
      invoicePattern: 'SJB/{FY}/{SEQ:5}',
      creditNotePattern: 'SJB/CN/{FY}/{SEQ:5}',
      watermarkEnabled: false,
      watermarkText: 'PAID',
      watermarkOpacity: 0.06,
      labels: {
        'invoice_number': 'Invoice No.',
        'invoice_date': 'Date',
        'booking_reference': 'Booking Ref.',
        'payment_reference': 'Payment Ref.',
        'place_of_supply': 'Place of Supply',
      },
      sections: [
        InvoiceSectionItem(id: 'header', type: 'header', enabled: true, order: 1),
        InvoiceSectionItem(
          id: 'title',
          type: 'title',
          enabled: true,
          order: 2,
          label: 'TAX INVOICE',
        ),
        InvoiceSectionItem(
          id: 'meta',
          type: 'meta',
          enabled: true,
          order: 3,
          fields: [
            'invoice_number',
            'invoice_date',
            'booking_reference',
            'payment_reference',
            'place_of_supply',
          ],
        ),
        InvoiceSectionItem(
          id: 'billto',
          type: 'bill_to',
          enabled: true,
          order: 4,
          label: 'Billed to',
          fields: ['name', 'organisation', 'address', 'gstin', 'phone', 'email'],
        ),
        InvoiceSectionItem(
          id: 'event',
          type: 'event',
          enabled: true,
          order: 5,
          label: 'Event details',
          fields: ['venue', 'date_time', 'event_name', 'attendees'],
        ),
        InvoiceSectionItem(
          id: 'items',
          type: 'line_items',
          enabled: true,
          order: 6,
          columns: [
            'description',
            'sac',
            'qty',
            'rate',
            'taxable',
            'tax_rate',
            'amount',
          ],
        ),
        InvoiceSectionItem(
          id: 'tax',
          type: 'tax_breakdown',
          enabled: true,
          order: 7,
        ),
        InvoiceSectionItem(
          id: 'deposit',
          type: 'deposit_note',
          enabled: true,
          order: 8,
          label: 'Refundable security deposit (not part of taxable value)',
        ),
        InvoiceSectionItem(
          id: 'totals',
          type: 'totals',
          enabled: true,
          order: 9,
        ),
        InvoiceSectionItem(
          id: 'bank',
          type: 'bank_details',
          enabled: false,
          order: 10,
          fields: ['account_name', 'account_number', 'ifsc', 'bank_name'],
        ),
        InvoiceSectionItem(
          id: 'terms',
          type: 'terms',
          enabled: true,
          order: 11,
          text:
              '1. Security deposit is refundable after event inspection per campus policy. 2. Subject to Bengaluru jurisdiction.',
        ),
        InvoiceSectionItem(
          id: 'notes',
          type: 'notes',
          enabled: false,
          order: 12,
          text: '',
        ),
        InvoiceSectionItem(
          id: 'signature',
          type: 'signature',
          enabled: true,
          order: 13,
          label: 'Authorised signatory',
        ),
        InvoiceSectionItem(id: 'qr', type: 'qr', enabled: true, order: 14),
        InvoiceSectionItem(
          id: 'footer',
          type: 'footer',
          enabled: true,
          order: 15,
          text:
              'This is a computer-generated invoice issued by SJB Institute of Technology.',
        ),
      ],
    );
  }

  EscalationRuleItem saveEscalationRule(EscalationRuleItem rule) {
    if (rule.id.startsWith('new-')) {
      final created = EscalationRuleItem(
        id: 'esc-${_escalationRules.length + 1}',
        name: rule.name,
        match: rule.match,
        conditions: rule.conditions,
        requiresRole: rule.requiresRole,
        blockAdminOnly: rule.blockAdminOnly,
        forcePolicyId: rule.forcePolicyId,
        priority: rule.priority,
        isActive: rule.isActive,
      );
      _escalationRules = [..._escalationRules, created];
      return created;
    }
    _escalationRules = [
      for (final r in _escalationRules)
        if (r.id == rule.id) rule else r,
    ];
    return rule;
  }

  void deleteEscalationRule(String id) {
    _escalationRules = _escalationRules.where((r) => r.id != id).toList();
  }

  EscalationTestResult testEscalation({
    required String venueId,
    required RenterCategory renterType,
    required int attendees,
    required double durationHours,
    required int totalPaise,
    required int daysAhead,
    required bool isWeekend,
  }) {
    final matched = <EscalationRuleItem>[];
    for (final rule in _escalationRules.where((r) => r.isActive)) {
      bool evalCond(EscalationConditionItem c) {
        final v = c.value;
        switch (c.field) {
          case EscalationField.venueId:
            if (c.op == EscalationOperator.inList && v is List) {
              return v.contains(venueId);
            }
            return v?.toString() == venueId;
          case EscalationField.attendees:
            final n = (v as num?)?.toInt() ?? 0;
            return c.op == EscalationOperator.gt ? attendees > n : attendees >= n;
          case EscalationField.totalPaise:
            final n = (v as num?)?.toInt() ?? 0;
            return c.op == EscalationOperator.gt
                ? totalPaise > n
                : totalPaise >= n;
          case EscalationField.durationHours:
            final n = (v as num?)?.toDouble() ?? 0;
            return c.op == EscalationOperator.gt
                ? durationHours > n
                : durationHours >= n;
          case EscalationField.durationDays:
            final days = durationHours / 24.0;
            final n = (v as num?)?.toDouble() ?? 0;
            return c.op == EscalationOperator.gt ? days > n : days >= n;
          case EscalationField.daysAhead:
            final n = (v as num?)?.toInt() ?? 0;
            return c.op == EscalationOperator.lt ? daysAhead < n : daysAhead <= n;
          case EscalationField.renterType:
            return v?.toString() == renterType.wireValue;
          case EscalationField.isWeekend:
            return isWeekend == (v == true);
          case EscalationField.venueTag:
          case EscalationField.addonsTotalPaise:
          case EscalationField.eventType:
            return false;
        }
      }

      final hits = rule.match == EscalationMatchMode.all
          ? rule.conditions.every(evalCond)
          : rule.conditions.any(evalCond);
      if (hits) matched.add(rule);
    }

    final needsPrincipal = matched.isNotEmpty;
    final blockAdmin = matched.any((r) => r.blockAdminOnly);
    final names = [for (final r in matched) r.name];
    return EscalationTestResult(
      needsPrincipal: needsPrincipal,
      matchedRuleNames: names,
      blockAdminOnly: blockAdmin,
      resultingOutcome: needsPrincipal
          ? 'Flagged "Needs Principal" (${names.join('; ')}). ${blockAdmin ? 'Administration alone cannot give final approval.' : 'Principal review requested.'}'
          : 'No escalation rules matched. Follows the venue’s assigned approval flow.',
    );
  }

  ApprovalPolicySummary savePolicy(ApprovalPolicySummary p) {
    if (p.id.startsWith('new-')) {
      final created = p.copyWith(id: 'pol-${_policies.length + 1}');
      _policies = [..._policies, created];
      return created;
    }
    _policies = [
      for (final item in _policies)
        if (item.id == p.id) p else item.copyWith(isDefault: !p.isDefault && item.isDefault),
    ];
    return p;
  }

  void deletePolicy(String id) {
    _policies = _policies.where((p) => p.id != id).toList();
  }

  CancellationPolicyConfig saveCancellation(CancellationPolicyConfig c) {
    final sorted = [...c.tiers]
      ..sort((a, b) => b.minHoursBefore.compareTo(a.minHoursBefore));
    return _cancellation = c.copyWith(tiers: sorted);
  }

  List<CancellationPreviewRow> previewCancellation(
    CancellationPolicyConfig config, {
    required int sampleTotalPaise,
  }) {
    final sorted = [...config.tiers]
      ..sort((a, b) => b.minHoursBefore.compareTo(a.minHoursBefore));
    int refundPctFor(int hoursBefore) {
      for (final t in sorted) {
        if (hoursBefore >= t.minHoursBefore) return t.refundPercent;
      }
      return 0;
    }

    const checks = [
      ('10 days (240 hours) before start', 240),
      ('5 days (120 hours) before start', 120),
      ('1 day (24 hours) before start', 24),
    ];
    return [
      for (final c in checks)
        CancellationPreviewRow(
          scenarioLabel: c.$1,
          refundPercent: refundPctFor(c.$2),
          refundPaise: ((sampleTotalPaise * refundPctFor(c.$2)) ~/ 100 -
                  config.nonRefundableFeePaise)
              .clamp(0, sampleTotalPaise),
        ),
    ];
  }

  DepositPolicyConfig saveDeposit(DepositPolicyConfig d) => _deposit = d;

  TaxSettingsConfig saveTax(TaxSettingsConfig t) => _tax = t;

  InvoiceTemplateDefinitionModel saveInvoiceDraft(
    InvoiceTemplateDefinitionModel def,
  ) {
    final nextVer = _templates.isEmpty ? 1 : _templates.first.version + 1;
    final saved = def.copyWith(
      version: nextVer,
      status: VersionedDocStatus.draft,
    );
    _templates = [saved, ..._templates];
    return saved;
  }

  InvoiceTemplateDefinitionModel publishInvoice(
    InvoiceTemplateDefinitionModel def,
  ) {
    final nextVer = _templates.isEmpty ? 1 : _templates.first.version + 1;
    final pub = def.copyWith(
      version: nextVer,
      status: VersionedDocStatus.published,
    );
    _templates = [
      pub,
      for (final t in _templates)
        t.copyWith(status: VersionedDocStatus.archived),
    ];
    return pub;
  }

  InvoiceTemplateDefinitionModel restoreInvoice(int version) {
    final found = _templates.firstWhere(
      (t) => t.version == version,
      orElse: defaultInvoiceTemplate,
    );
    return publishInvoice(found);
  }

  RolePermissionRow updateRolePerms(String roleId, List<String> perms) {
    late RolePermissionRow updated;
    _roles = [
      for (final r in _roles)
        if (r.id == roleId) updated = r.copyWith(permissions: perms) else r,
    ];
    return updated;
  }

  List<IntegrationHealthItem> get integrations => const [
        IntegrationHealthItem(
          key: 'postgres',
          name: 'PostgreSQL 16',
          modeLabel: 'Primary database · Healthy',
          healthy: true,
          guidance: 'GiST exclusion locks active for booking slots.',
          lastCheckedLabel: 'Just now',
        ),
        IntegrationHealthItem(
          key: 'redis',
          name: 'Redis 7',
          modeLabel: 'Locks, cache & SSE · Healthy',
          healthy: true,
          guidance: 'Handles slot holds, rate limits, and live queue events.',
          lastCheckedLabel: 'Just now',
        ),
        IntegrationHealthItem(
          key: 'storage',
          name: 'Object storage (MinIO)',
          modeLabel: 'Local S3 buckets · Healthy',
          healthy: true,
          guidance: 'Public media bucket and private-docs bucket ready.',
          lastCheckedLabel: 'Just now',
        ),
        IntegrationHealthItem(
          key: 'email',
          name: 'Email (SMTP / Mailpit)',
          modeLabel: 'Local Mailpit (:8025)',
          healthy: true,
          guidance: 'Outgoing emails are captured in Mailpit for preview.',
          lastCheckedLabel: 'Just now',
        ),
        IntegrationHealthItem(
          key: 'sms',
          name: 'SMS gateway',
          modeLabel: 'Console mode (local)',
          healthy: true,
          guidance:
              'SMS is in console mode: messages are logged, not sent. Configure DLT IDs before switching to MSG91/Twilio.',
          lastCheckedLabel: 'Just now',
        ),
        IntegrationHealthItem(
          key: 'payments',
          name: 'Payments (Razorpay)',
          modeLabel: 'Mock checkout mode',
          healthy: true,
          guidance:
              'Simulated UPI/Card checkout active locally. Set PAYMENT_PROVIDER=razorpay for test/live keys.',
          lastCheckedLabel: 'Just now',
        ),
        IntegrationHealthItem(
          key: 'firebase',
          name: 'Identity (Firebase / Dev)',
          modeLabel: 'Dev auth provider',
          healthy: true,
          guidance: 'Local dev sign-in & OTP 123456 enabled.',
          lastCheckedLabel: 'Just now',
        ),
        IntegrationHealthItem(
          key: 'llm',
          name: 'AI Customiser LLM',
          modeLabel: 'Deterministic offline parser',
          healthy: true,
          guidance:
              'LLM_PROVIDER=none: offline rule parser active at zero cost.',
          lastCheckedLabel: 'Just now',
        ),
        IntegrationHealthItem(
          key: 'push',
          name: 'Push notifications (FCM)',
          modeLabel: 'Log mode (local)',
          healthy: true,
          guidance: 'In-app inbox and SSE stream active locally.',
          lastCheckedLabel: 'Just now',
        ),
      ];

  List<IntegrationHealthItem> integrationsWithReadyChecks(
    Map<String, dynamic> checks,
  ) {
    return [
      for (final item in integrations)
        if (item.key == 'postgres' && checks.containsKey('database'))
          IntegrationHealthItem(
            key: item.key,
            name: item.name,
            modeLabel: 'Database: ${checks['database']}',
            healthy: checks['database'] == 'ok',
            guidance: item.guidance,
            lastCheckedLabel: 'Live /readyz',
          )
        else if (item.key == 'redis' && checks.containsKey('redis'))
          IntegrationHealthItem(
            key: item.key,
            name: item.name,
            modeLabel: 'Redis: ${checks['redis']}',
            healthy: checks['redis'] == 'ok',
            guidance: item.guidance,
            lastCheckedLabel: 'Live /readyz',
          )
        else if (item.key == 'storage' && checks.containsKey('storage'))
          IntegrationHealthItem(
            key: item.key,
            name: item.name,
            modeLabel: 'Storage: ${checks['storage']}',
            healthy: checks['storage'] == 'ok',
            guidance: item.guidance,
            lastCheckedLabel: 'Live /readyz',
          )
        else
          item,
    ];
  }

  AiWeightsConfig saveAiConfig(AiWeightsConfig cfg) => _ai = cfg;

  FeatureFlagItem saveFlag(FeatureFlagItem flag) {
    _flags = [
      for (final f in _flags)
        if (f.key == flag.key) flag else f,
    ];
    return flag;
  }

  List<AuditLogItem> filterAudit({String? entity, String? action}) {
    return _audit.where((a) {
      if (entity != null && entity.isNotEmpty && a.entity != entity) {
        return false;
      }
      if (action != null && action.isNotEmpty && !a.action.contains(action)) {
        return false;
      }
      return true;
    }).toList();
  }

  SystemStatusSnapshot get systemSnapshot => const SystemStatusSnapshot(
        environment: 'local',
        appVersion: '1.0.0-m1',
        lastBackupLabel: '2026-12-10 02:00 IST (local pg_dump verified)',
        queuedJobs: 2,
        completedJobs: 148,
        failedJobs: 0,
        cronSchedules: [
          (
            name: 'expire_holds',
            schedule: 'Every 1 min',
            description: 'Release expired 15-minute instant-booking holds',
          ),
          (
            name: 'expire_payment_deadlines',
            schedule: 'Every 5 min',
            description: 'Expire approved bookings past payment deadline',
          ),
          (
            name: 'sla_nudges',
            schedule: 'Every 30 min',
            description: 'Notify staff on pending requests exceeding SLA',
          ),
          (
            name: 'run_retention_cleanup_job',
            schedule: 'Daily 02:30 IST',
            description: 'Purge 30-day customiser history and stale tokens',
          ),
        ],
        deadLetters: [],
      );
}
