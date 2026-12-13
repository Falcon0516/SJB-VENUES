import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:dynamic_forms/dynamic_forms.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/admin/data/admin_repository.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  final env = ref.watch(appEnvProvider);
  return AdminApiRepository(ref: ref, useFakeApi: env.useFakeApi);
});

final adminVenuesProvider = FutureProvider<List<AdminVenueItem>>((ref) async {
  final res = await ref.watch(adminRepositoryProvider).listVenues();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final adminApprovalPoliciesProvider =
    FutureProvider<List<ApprovalPolicySummary>>((ref) async {
  final res = await ref.watch(adminRepositoryProvider).listApprovalPolicies();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final adminFacilitiesProvider =
    FutureProvider<List<AdminFacilityItem>>((ref) async {
  final res = await ref.watch(adminRepositoryProvider).listFacilities();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final adminAddonsProvider = FutureProvider<List<AdminAddonItem>>((ref) async {
  final res = await ref.watch(adminRepositoryProvider).listAddons();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final adminRateCardsProvider =
    FutureProvider<List<AdminRateCardItem>>((ref) async {
  final res = await ref.watch(adminRepositoryProvider).listRateCards();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final adminPricingRulesProvider =
    FutureProvider<List<AdminPricingRuleItem>>((ref) async {
  final res = await ref.watch(adminRepositoryProvider).listPricingRules();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final adminBookingRulesProvider =
    FutureProvider<BookingRulesConfig>((ref) async {
  final res = await ref.watch(adminRepositoryProvider).getBookingRules();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final adminBlackoutsProvider = FutureProvider<List<BlackoutItem>>((ref) async {
  final res = await ref.watch(adminRepositoryProvider).listBlackouts();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final adminFormDraftProvider =
    FutureProvider.family<DynamicFormSchema, FormKey>((ref, key) async {
  final res = await ref.watch(adminRepositoryProvider).getFormDraft(key);
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final adminCmsBlocksProvider =
    FutureProvider<List<AdminCmsBlockItem>>((ref) async {
  final res = await ref.watch(adminRepositoryProvider).listCmsBlocks();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final adminContactConfigProvider =
    FutureProvider<AdminContactConfig>((ref) async {
  final res = await ref.watch(adminRepositoryProvider).getContactConfig();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final adminNotificationTemplatesProvider =
    FutureProvider<List<AdminNotificationTemplateItem>>((ref) async {
  final res =
      await ref.watch(adminRepositoryProvider).listNotificationTemplates();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final adminUsersProvider =
    FutureProvider<List<AdminUserAccount>>((ref) async {
  final res = await ref.watch(adminRepositoryProvider).listUsers();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final adminBrandingProvider =
    FutureProvider<AdminBrandingConfig>((ref) async {
  final res = await ref.watch(adminRepositoryProvider).getBranding();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final adminBroadcastsProvider =
    FutureProvider<List<BroadcastRecord>>((ref) async {
  final res = await ref.watch(adminRepositoryProvider).listBroadcasts();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final adminSmsQueueStatusProvider =
    FutureProvider<SmsQueueStatusDto>((ref) async {
  final res = await ref.watch(adminRepositoryProvider).getSmsQueueStatus();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});

final adminHodDirectoryProvider =
    FutureProvider.autoDispose<HodDirectoryDto>((ref) async {
  final res = await ref.watch(adminRepositoryProvider).getHodDirectory();
  return res.fold(ok: (v) => v, err: (e) => throw e);
});
