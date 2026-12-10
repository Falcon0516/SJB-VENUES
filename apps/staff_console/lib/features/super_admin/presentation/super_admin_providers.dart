import 'package:api_client/api_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';
import 'package:staff_console/features/super_admin/data/super_admin_repository.dart';
import 'package:staff_console/features/super_admin/domain/super_admin_models.dart';

final superAdminRepositoryProvider = Provider<SuperAdminRepository>((ref) {
  final env = ref.watch(appEnvProvider);
  return SuperAdminApiRepository(ref: ref, useFakeApi: env.useFakeApi);
});

final escalationRulesProvider =
    FutureProvider<List<EscalationRuleItem>>((ref) async {
  final res =
      await ref.watch(superAdminRepositoryProvider).listEscalationRules();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final superAdminPoliciesProvider =
    FutureProvider<List<ApprovalPolicySummary>>((ref) async {
  final res =
      await ref.watch(superAdminRepositoryProvider).listApprovalPolicies();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final cancellationPolicyProvider =
    FutureProvider<CancellationPolicyConfig>((ref) async {
  final res =
      await ref.watch(superAdminRepositoryProvider).getCancellationPolicy();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final depositPolicyProvider = FutureProvider<DepositPolicyConfig>((ref) async {
  final res = await ref.watch(superAdminRepositoryProvider).getDepositPolicy();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final taxSettingsProvider = FutureProvider<TaxSettingsConfig>((ref) async {
  final res = await ref.watch(superAdminRepositoryProvider).getTaxSettings();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final invoiceTemplatesProvider =
    FutureProvider<List<InvoiceTemplateDefinitionModel>>((ref) async {
  final res =
      await ref.watch(superAdminRepositoryProvider).listInvoiceTemplates();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final rolesMatrixProvider =
    FutureProvider<List<RolePermissionRow>>((ref) async {
  final res = await ref.watch(superAdminRepositoryProvider).listRolesMatrix();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final integrationsStatusProvider =
    FutureProvider<List<IntegrationHealthItem>>((ref) async {
  final res =
      await ref.watch(superAdminRepositoryProvider).listIntegrationsStatus();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final aiWeightsConfigProvider = FutureProvider<AiWeightsConfig>((ref) async {
  final res = await ref.watch(superAdminRepositoryProvider).getAiConfig();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final featureFlagsProvider =
    FutureProvider<List<FeatureFlagItem>>((ref) async {
  final res = await ref.watch(superAdminRepositoryProvider).listFeatureFlags();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final auditLogsProvider =
    FutureProvider.family<List<AuditLogItem>, ({String? entity, String? action})>(
  (ref, filter) async {
    final res = await ref
        .watch(superAdminRepositoryProvider)
        .listAuditLogs(entity: filter.entity, action: filter.action);
    return res.fold(ok: (v) => v, err: (e) => throw e);
  },
);

final systemStatusProvider = FutureProvider<SystemStatusSnapshot>((ref) async {
  final res = await ref.watch(superAdminRepositoryProvider).getSystemStatus();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});
