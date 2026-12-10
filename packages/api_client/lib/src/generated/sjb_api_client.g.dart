// GENERATED CODE - DO NOT MODIFY BY HAND.
// ignore_for_file: lines_longer_than_80_chars, sort_constructors_first, avoid_dynamic_calls, inference_failure_on_function_invocation, inference_failure_on_collection_literal, unused_import

import 'package:dio/dio.dart';
import 'package:api_client/src/generated/models.g.dart';
export 'package:api_client/src/generated/models.g.dart';
export 'package:api_client/src/generated/openapi_meta.dart';

class SjbApiClient {
  SjbApiClient(this._dio);

  final Dio _dio;

  Future<List<AddonRead>> addonsGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/addons';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => AddonRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<List<AddonRead>> adminAddonsGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/addons';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => AddonRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<AddonRead> adminAddonsCreate({required AddonCreate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/addons';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return AddonRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<AddonRead>> adminAddonsReorderCreate({required ReorderRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/addons/reorder';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => AddonRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<ArchiveOrDeleteResult> adminAddonsAddonIdDelete({required String addonId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/addons/${addonId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'DELETE'),
      cancelToken: cancelToken,
    );
    return ArchiveOrDeleteResult.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<AddonRead> adminAddonsAddonIdPatch({required String addonId, required AddonUpdate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/addons/${addonId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PATCH'),
      cancelToken: cancelToken,
    );
    return AddonRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<AddonRead> adminAddonsAddonIdUpdate({required String addonId, required AddonUpdate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/addons/${addonId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return AddonRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<Map<String, dynamic>> adminAddonsAddonIdAssignCreate({required String addonId, required AddonAssignRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/addons/${addonId}/assign';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<AddonDraftResponse> adminAddonsAddonIdDraftUpdate({required String addonId, required AddonUpdate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/addons/${addonId}/draft';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return AddonDraftResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<GenericMediaCompleteResponse> adminAddonsAddonIdPhotoCreate({required String addonId, required GenericMediaCompleteRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/addons/${addonId}/photo';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return GenericMediaCompleteResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<AddonDraftResponse> adminAddonsAddonIdPreviewGet({required String addonId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/addons/${addonId}/preview';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return AddonDraftResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<PublishReceipt> adminAddonsAddonIdPublishCreate({required String addonId, required PublishConfirmRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/addons/${addonId}/publish';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return PublishReceipt.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<VersionHistoryItem>> adminAddonsAddonIdVersionsGet({required String addonId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/addons/${addonId}/versions';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => VersionHistoryItem.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<PublishReceipt> adminAddonsAddonIdVersionsVersionRestoreCreate({required String addonId, required int version, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/addons/${addonId}/versions/${version}/restore';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return PublishReceipt.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<ApprovalPolicyRead>> adminApprovalPoliciesGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/approval-policies';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => ApprovalPolicyRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<ApprovalPolicyRead> adminApprovalPoliciesCreate({required ApprovalPolicyCreate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/approval-policies';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return ApprovalPolicyRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<dynamic> adminApprovalPoliciesPolicyIdDelete({required String policyId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/approval-policies/${policyId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'DELETE'),
      cancelToken: cancelToken,
    );
    return response.data;
  }

  Future<ApprovalPolicyRead> adminApprovalPoliciesPolicyIdPatch({required String policyId, required ApprovalPolicyUpdate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/approval-policies/${policyId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PATCH'),
      cancelToken: cancelToken,
    );
    return ApprovalPolicyRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CursorPageAuditLogRead> adminAuditGet({String? actorId, String? actor, String? action, String? entity, String? entityId, String? fromDt, String? from, String? toDt, String? to, String? cursor, int? limit, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/audit';
    final Map<String, dynamic> query = <String, dynamic>{
      if (actorId != null) 'actor_id': actorId,
      if (actor != null) 'actor': actor,
      if (action != null) 'action': action,
      if (entity != null) 'entity': entity,
      if (entityId != null) 'entity_id': entityId,
      if (fromDt != null) 'from_dt': fromDt,
      if (from != null) 'from': from,
      if (toDt != null) 'to_dt': toDt,
      if (to != null) 'to': to,
      if (cursor != null) 'cursor': cursor,
      if (limit != null) 'limit': limit,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return CursorPageAuditLogRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<dynamic> adminAuditExportGet({String? actorId, String? actor, String? action, String? entity, String? entityId, String? fromDt, String? from, String? toDt, String? to, int? limit, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/audit/export';
    final Map<String, dynamic> query = <String, dynamic>{
      if (actorId != null) 'actor_id': actorId,
      if (actor != null) 'actor': actor,
      if (action != null) 'action': action,
      if (entity != null) 'entity': entity,
      if (entityId != null) 'entity_id': entityId,
      if (fromDt != null) 'from_dt': fromDt,
      if (from != null) 'from': from,
      if (toDt != null) 'to_dt': toDt,
      if (to != null) 'to': to,
      if (limit != null) 'limit': limit,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return response.data;
  }

  Future<List<BlackoutRead>> adminBlackoutsGet({String? venueId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/blackouts';
    final Map<String, dynamic> query = <String, dynamic>{
      if (venueId != null) 'venue_id': venueId,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => BlackoutRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<List<BlackoutRead>> adminBlackoutsCreate({required BlackoutCreateRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/blackouts';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => BlackoutRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<Map<String, dynamic>> adminBlackoutsBlockIdDelete({required String blockId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/blackouts/${blockId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'DELETE'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<List<BlockRead>> adminBlocksGet({String? venueId, String? from, String? to, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/blocks';
    final Map<String, dynamic> query = <String, dynamic>{
      if (venueId != null) 'venue_id': venueId,
      if (from != null) 'from': from,
      if (to != null) 'to': to,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => BlockRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<BlockCreateResponse> adminBlocksCreate({required BlockCreateRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/blocks';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return BlockCreateResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<dynamic> adminBlocksBlockIdDelete({required String blockId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/blocks/${blockId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'DELETE'),
      cancelToken: cancelToken,
    );
    return response.data;
  }

  Future<Map<String, dynamic>> adminBrandingGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/branding';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> adminBrandingUpdate({required SettingUpdateRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/branding';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<List<AppModulesContactSchemasCallbackRequestRead>> adminCallbackRequestsGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/callback-requests';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => AppModulesContactSchemasCallbackRequestRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<AppModulesContactSchemasCallbackRequestRead> adminCallbackRequestsReqIdPatch({required String reqId, required CallbackRequestUpdate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/callback-requests/${reqId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PATCH'),
      cancelToken: cancelToken,
    );
    return AppModulesContactSchemasCallbackRequestRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<CmsBlockAdminSummary>> adminCmsGet({String? locale, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/cms';
    final Map<String, dynamic> query = <String, dynamic>{
      if (locale != null) 'locale': locale,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => CmsBlockAdminSummary.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<CmsBlockPreviewResponse> adminCmsKeyGet({required String key, String? locale, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/cms/${key}';
    final Map<String, dynamic> query = <String, dynamic>{
      if (locale != null) 'locale': locale,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return CmsBlockPreviewResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CmsBlockPreviewResponse> adminCmsKeyDraftUpdate({required String key, required CmsBlockDraftUpdate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/cms/${key}/draft';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return CmsBlockPreviewResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CmsBlockPreviewResponse> adminCmsKeyPreviewGet({required String key, String? locale, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/cms/${key}/preview';
    final Map<String, dynamic> query = <String, dynamic>{
      if (locale != null) 'locale': locale,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return CmsBlockPreviewResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<PublishReceipt> adminCmsKeyPublishCreate({required String key, required CmsPublishRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/cms/${key}/publish';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return PublishReceipt.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<CmsVersionItem>> adminCmsKeyVersionsGet({required String key, String? locale, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/cms/${key}/versions';
    final Map<String, dynamic> query = <String, dynamic>{
      if (locale != null) 'locale': locale,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => CmsVersionItem.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<PublishReceipt> adminCmsKeyVersionsVersionRestoreCreate({required String key, required int version, String? locale, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/cms/${key}/versions/${version}/restore';
    final Map<String, dynamic> query = <String, dynamic>{
      if (locale != null) 'locale': locale,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return PublishReceipt.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<Map<String, dynamic>> adminContactGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/contact';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> adminContactUpdate({required SettingUpdateRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/contact';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<List<EscalationRuleRead>> adminEscalationRulesGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/escalation-rules';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => EscalationRuleRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<EscalationRuleRead> adminEscalationRulesCreate({required EscalationRuleCreate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/escalation-rules';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return EscalationRuleRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<EscalationTestResponse> adminEscalationRulesTestCreate({required EscalationTestRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/escalation-rules/test';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return EscalationTestResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<dynamic> adminEscalationRulesRuleIdDelete({required String ruleId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/escalation-rules/${ruleId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'DELETE'),
      cancelToken: cancelToken,
    );
    return response.data;
  }

  Future<EscalationRuleRead> adminEscalationRulesRuleIdPatch({required String ruleId, required EscalationRuleUpdate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/escalation-rules/${ruleId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PATCH'),
      cancelToken: cancelToken,
    );
    return EscalationRuleRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<FacilityRead>> adminFacilitiesGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/facilities';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => FacilityRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<FacilityRead> adminFacilitiesCreate({required FacilityCreate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/facilities';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return FacilityRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<FacilityRead>> adminFacilitiesReorderCreate({required ReorderRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/facilities/reorder';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => FacilityRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<ArchiveOrDeleteResult> adminFacilitiesFacilityIdDelete({required String facilityId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/facilities/${facilityId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'DELETE'),
      cancelToken: cancelToken,
    );
    return ArchiveOrDeleteResult.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<FacilityRead> adminFacilitiesFacilityIdPatch({required String facilityId, required FacilityUpdate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/facilities/${facilityId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PATCH'),
      cancelToken: cancelToken,
    );
    return FacilityRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<FacilityRead> adminFacilitiesFacilityIdUpdate({required String facilityId, required FacilityUpdate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/facilities/${facilityId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return FacilityRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<Map<String, dynamic>> adminFacilitiesFacilityIdAssignCreate({required String facilityId, required FacilityAssignRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/facilities/${facilityId}/assign';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<FormPreviewResponse> adminFormsKeyGet({required Map<String, dynamic> key, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/forms/${key}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return FormPreviewResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<FormPreviewResponse> adminFormsKeyDraftUpdate({required Map<String, dynamic> key, required FormDraftRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/forms/${key}/draft';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return FormPreviewResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<FormPreviewResponse> adminFormsKeyPreviewGet({required Map<String, dynamic> key, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/forms/${key}/preview';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return FormPreviewResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<PublishReceipt> adminFormsKeyPublishCreate({required Map<String, dynamic> key, required FormPublishRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/forms/${key}/publish';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return PublishReceipt.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<FormVersionItem>> adminFormsKeyVersionsGet({required Map<String, dynamic> key, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/forms/${key}/versions';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => FormVersionItem.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<PublishReceipt> adminFormsKeyVersionsVersionRestoreCreate({required Map<String, dynamic> key, required int version, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/forms/${key}/versions/${version}/restore';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return PublishReceipt.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<InvoiceTemplateRead>> adminInvoiceTemplatesGet({String? key, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/invoice-templates';
    final Map<String, dynamic> query = <String, dynamic>{
      if (key != null) 'key': key,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => InvoiceTemplateRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<InvoiceTemplateRead> adminInvoiceTemplatesCreate({required InvoiceTemplateSaveDraftRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/invoice-templates';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return InvoiceTemplateRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<InvoiceTemplatePreviewResponse> adminInvoiceTemplatesPreviewCreate({required InvoiceTemplatePreviewRequest body, String? format, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/invoice-templates/preview';
    final Map<String, dynamic> query = <String, dynamic>{
      if (format != null) 'format': format,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      queryParameters: query,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return InvoiceTemplatePreviewResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<Map<String, dynamic>> adminInvoiceTemplatesSampleDataGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/invoice-templates/sample-data';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<InvoiceTemplateRead> adminInvoiceTemplatesKeyRestoreVersionCreate({required String key, required int version, bool? publish, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/invoice-templates/${key}/restore/${version}';
    final Map<String, dynamic> query = <String, dynamic>{
      if (publish != null) 'publish': publish,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return InvoiceTemplateRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<InvoiceTemplateRead> adminInvoiceTemplatesKeyVersionsVersionPublishCreate({required String key, required int version, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/invoice-templates/${key}/versions/${version}/publish';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return InvoiceTemplateRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<AdminJobsResponse> adminJobsList({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/jobs';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return AdminJobsResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<GenericMediaCompleteResponse> adminMediaCompleteCreate({required GenericMediaCompleteRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/media/complete';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return GenericMediaCompleteResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<MediaPresignResponse> adminMediaPresignCreate({required MediaPresignRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/media/presign';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return MediaPresignResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<MeetingSlotRead>> adminMeetingSlotsGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/meeting-slots';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => MeetingSlotRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<MeetingSlotRead> adminMeetingSlotsCreate({required MeetingSlotCreate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/meeting-slots';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return MeetingSlotRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<Map<String, dynamic>> adminMeetingSlotsSlotIdDelete({required String slotId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/meeting-slots/${slotId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'DELETE'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<MeetingSlotRead> adminMeetingSlotsSlotIdPatch({required String slotId, required MeetingSlotUpdate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/meeting-slots/${slotId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PATCH'),
      cancelToken: cancelToken,
    );
    return MeetingSlotRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CursorPageNotificationLogRead> adminNotificationLogsGet({String? event, String? channel, String? status, String? bookingId, String? cursor, int? limit, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/notification-logs';
    final Map<String, dynamic> query = <String, dynamic>{
      if (event != null) 'event': event,
      if (channel != null) 'channel': channel,
      if (status != null) 'status': status,
      if (bookingId != null) 'booking_id': bookingId,
      if (cursor != null) 'cursor': cursor,
      if (limit != null) 'limit': limit,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return CursorPageNotificationLogRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<NotificationTemplateListResponse> adminNotificationTemplatesGet({String? event, String? channel, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/notification-templates';
    final Map<String, dynamic> query = <String, dynamic>{
      if (event != null) 'event': event,
      if (channel != null) 'channel': channel,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return NotificationTemplateListResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<NotificationTemplateRead> adminNotificationTemplatesTemplateIdUpdate({required String templateId, required NotificationTemplateUpdateRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/notification-templates/${templateId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return NotificationTemplateRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<NotificationTemplatePreviewResponse> adminNotificationTemplatesTemplateIdPreviewCreate({required String templateId, required NotificationTemplatePreviewRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/notification-templates/${templateId}/preview';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return NotificationTemplatePreviewResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<NotificationTestSendResponse> adminNotificationTemplatesTemplateIdTestSendCreate({required String templateId, required NotificationTemplateTestSendRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/notification-templates/${templateId}/test-send';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return NotificationTestSendResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<PermissionRead>> adminPermissionsGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/permissions';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => PermissionRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<Map<String, dynamic>> adminPricingCancellationGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/cancellation';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> adminPricingCancellationUpdate({required SettingUpdateRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/cancellation';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<CancellationPreviewResponse> adminPricingCancellationPreviewCreate({required CancellationPreviewRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/cancellation/preview';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return CancellationPreviewResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<Map<String, dynamic>> adminPricingDepositGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/deposit';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> adminPricingDepositUpdate({required SettingUpdateRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/deposit';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<List<RateCardRead>> adminPricingRateCardsGet({String? venueId, String? renterCategory, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/rate-cards';
    final Map<String, dynamic> query = <String, dynamic>{
      if (venueId != null) 'venue_id': venueId,
      if (renterCategory != null) 'renter_category': renterCategory,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => RateCardRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<RateCardRead> adminPricingRateCardsCreate({required RateCardCreate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/rate-cards';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return RateCardRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<RateCardRead>> adminPricingRateCardsBulkPatch({required RateCardBulkPatchRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/rate-cards/bulk';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PATCH'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => RateCardRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<ArchiveOrDeleteResult> adminPricingRateCardsRateCardIdDelete({required String rateCardId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/rate-cards/${rateCardId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'DELETE'),
      cancelToken: cancelToken,
    );
    return ArchiveOrDeleteResult.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<RateCardRead> adminPricingRateCardsRateCardIdPatch({required String rateCardId, required RateCardUpdate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/rate-cards/${rateCardId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PATCH'),
      cancelToken: cancelToken,
    );
    return RateCardRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<RateCardRead> adminPricingRateCardsRateCardIdUpdate({required String rateCardId, required RateCardUpdate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/rate-cards/${rateCardId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return RateCardRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<PricingRuleRead>> adminPricingRulesGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/rules';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => PricingRuleRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<PricingRuleRead> adminPricingRulesCreate({required PricingRuleCreate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/rules';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return PricingRuleRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<ArchiveOrDeleteResult> adminPricingRulesRuleIdDelete({required String ruleId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/rules/${ruleId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'DELETE'),
      cancelToken: cancelToken,
    );
    return ArchiveOrDeleteResult.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<PricingRuleRead> adminPricingRulesRuleIdPatch({required String ruleId, required PricingRuleUpdate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/rules/${ruleId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PATCH'),
      cancelToken: cancelToken,
    );
    return PricingRuleRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<PricingRuleRead> adminPricingRulesRuleIdUpdate({required String ruleId, required PricingRuleUpdate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/rules/${ruleId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return PricingRuleRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<PriceQuote> adminPricingSimulateCreate({required PriceQuoteRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/simulate';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return PriceQuote.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<Map<String, dynamic>> adminPricingTaxGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/tax';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> adminPricingTaxUpdate({required SettingUpdateRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/pricing/tax';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<ReviewRead> adminReviewsReviewIdPatch({required String reviewId, required ReviewModerateRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/reviews/${reviewId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PATCH'),
      cancelToken: cancelToken,
    );
    return ReviewRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<RoleMatrixResponse> adminRolesGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/roles';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return RoleMatrixResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<RoleWithPermissionsRead> adminRolesRoleIdPermissionsUpdate({required String roleId, required UpdateRolePermissionsRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/roles/${roleId}/permissions';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return RoleWithPermissionsRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<SettingRead>> adminSettingsGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/settings';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => SettingRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<SettingRead> adminSettingsKeyGet({required String key, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/settings/${key}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return SettingRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<SettingRead> adminSettingsKeyUpdate({required String key, required SettingUpdateRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/settings/${key}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return SettingRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<SettingRead> adminSettingsKeyRestoreVersionCreate({required String key, required int version, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/settings/${key}/restore/${version}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return SettingRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<SettingVersionRead>> adminSettingsKeyVersionsGet({required String key, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/settings/${key}/versions';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => SettingVersionRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<MessageResponse> adminUsersUserIdRevokeSessionsCreate({required String userId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/users/${userId}/revoke-sessions';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return MessageResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<AdminVenueRead>> adminVenuesGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => AdminVenueRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<AdminVenueRead> adminVenuesCreate({required VenueCreate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return AdminVenueRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<ArchiveOrDeleteResult> adminVenuesVenueIdDelete({required String venueId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'DELETE'),
      cancelToken: cancelToken,
    );
    return ArchiveOrDeleteResult.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<AdminVenueRead> adminVenuesVenueIdGet({required String venueId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return AdminVenueRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<AdminVenueRead> adminVenuesVenueIdPatch({required String venueId, required VenueUpdate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PATCH'),
      cancelToken: cancelToken,
    );
    return AdminVenueRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<AdminVenueRead> adminVenuesVenueIdUpdate({required String venueId, required VenueUpdate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return AdminVenueRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<VenueAddonRead>> adminVenuesVenueIdAddonsUpdate({required String venueId, required VenueAddonsReplaceRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}/addons';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => VenueAddonRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<VenueBookingModeResponse> adminVenuesVenueIdBookingModePatch({required String venueId, required VenueBookingModePatch body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}/booking-mode';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PATCH'),
      cancelToken: cancelToken,
    );
    return VenueBookingModeResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<String>> adminVenuesVenueIdCoordinatorsUpdate({required String venueId, required VenueCoordinatorsRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}/coordinators';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).cast<String>();
  }

  Future<VenueDraftPreviewResponse> adminVenuesVenueIdDraftUpdate({required String venueId, required VenueUpdate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}/draft';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return VenueDraftPreviewResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<VenueFacilityRead>> adminVenuesVenueIdFacilitiesUpdate({required String venueId, required VenueFacilitiesReplaceRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}/facilities';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => VenueFacilityRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<VenueMediaRead> adminVenuesVenueIdMediaCreate({required String venueId, required VenueMediaCompleteRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}/media';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return VenueMediaRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<VenueMediaRead>> adminVenuesVenueIdMediaReorderUpdate({required String venueId, required VenueMediaReorderRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}/media/reorder';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => VenueMediaRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<Map<String, dynamic>> adminVenuesVenueIdMediaMediaIdDelete({required String venueId, required String mediaId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}/media/${mediaId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'DELETE'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<VenueMediaRead> adminVenuesVenueIdMediaMediaIdPatch({required String venueId, required String mediaId, required VenueMediaUpdateRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}/media/${mediaId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PATCH'),
      cancelToken: cancelToken,
    );
    return VenueMediaRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<VenueMediaRead> adminVenuesVenueIdMediaMediaIdCoverCreate({required String venueId, required String mediaId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}/media/${mediaId}/cover';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return VenueMediaRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<VenueDraftPreviewResponse> adminVenuesVenueIdPreviewGet({required String venueId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}/preview';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return VenueDraftPreviewResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<PublishReceipt> adminVenuesVenueIdPublishCreate({required String venueId, required VenuePublishRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}/publish';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return PublishReceipt.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<VersionHistoryItem>> adminVenuesVenueIdVersionsGet({required String venueId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}/versions';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => VersionHistoryItem.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<PublishReceipt> adminVenuesVenueIdVersionsVersionRestoreCreate({required String venueId, required int version, CancelToken? cancelToken}) async {
    final String path = '/api/v1/admin/venues/${venueId}/versions/${version}/restore';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return PublishReceipt.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<DevFirebaseTokenResponse> authDevFirebaseTokenCreate({required DevFirebaseTokenRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/auth/dev/firebase-token';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return DevFirebaseTokenResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<MessageResponse> authEmailRequestOtpCreate({required EmailOtpRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/auth/email/request-otp';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return MessageResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<TokenSessionResponse> authEmailVerifyOtpCreate({required EmailOtpVerifyRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/auth/email/verify-otp';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return TokenSessionResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<TokenSessionResponse> authFirebaseCreate({required FirebaseAuthRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/auth/firebase';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return TokenSessionResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<TokenSessionResponse> authLoginCreate({required RenterLoginRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/auth/login';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return TokenSessionResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<MessageResponse> authLogoutCreate({required LogoutRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/auth/logout';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return MessageResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<MessageResponse> authPasswordSetCreate({required PasswordSetRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/auth/password/set';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return MessageResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<MessageResponse> authPhoneRequestOtpCreate({required PhoneOtpRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/auth/phone/request-otp';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return MessageResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<TokenSessionResponse> authPhoneVerifyOtpCreate({required PhoneOtpVerifyRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/auth/phone/verify-otp';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return TokenSessionResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<TokenSessionResponse> authRefreshCreate({required RefreshTokenRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/auth/refresh';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return TokenSessionResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<AvailabilitySearchResponse> availabilitySearchGet({required String startsAt, required String endsAt, List<String>? venueIds, int? attendees, CancelToken? cancelToken}) async {
    final String path = '/api/v1/availability/search';
    final Map<String, dynamic> query = <String, dynamic>{
      'starts_at': startsAt,
      'ends_at': endsAt,
      if (venueIds != null) 'venue_ids': venueIds,
      if (attendees != null) 'attendees': attendees,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return AvailabilitySearchResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CursorPageRenterBookingSummaryRead> bookingsGet({String? tab, String? status, String? cursor, int? limit, CancelToken? cancelToken}) async {
    final String path = '/api/v1/bookings';
    final Map<String, dynamic> query = <String, dynamic>{
      if (tab != null) 'tab': tab,
      if (status != null) 'status': status,
      if (cursor != null) 'cursor': cursor,
      if (limit != null) 'limit': limit,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return CursorPageRenterBookingSummaryRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<RenterBookingDetailRead> bookingsCreate({required BookingCreateRequest body, String? idempotencyKey, CancelToken? cancelToken}) async {
    final String path = '/api/v1/bookings';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST', headers: idempotencyKey != null ? <String, dynamic>{'Idempotency-Key': idempotencyKey} : null),
      cancelToken: cancelToken,
    );
    return RenterBookingDetailRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<HoldRead> bookingsHoldsCreate({required HoldCreateRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/bookings/holds';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return HoldRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<dynamic> bookingsHoldsHoldIdDelete({required String holdId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/bookings/holds/${holdId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'DELETE'),
      cancelToken: cancelToken,
    );
    return response.data;
  }

  Future<RenterBookingDetailRead> bookingsBookingIdGet({required String bookingId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/bookings/${bookingId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return RenterBookingDetailRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<RenterBookingDetailRead> bookingsBookingIdPatch({required String bookingId, required BookingUpdateRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/bookings/${bookingId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PATCH'),
      cancelToken: cancelToken,
    );
    return RenterBookingDetailRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<RenterBookingDetailRead> bookingsBookingIdAcknowledgeConditionsCreate({required String bookingId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/bookings/${bookingId}/acknowledge-conditions';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return RenterBookingDetailRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<AppModulesBookingsSchemasCallbackRequestRead> bookingsBookingIdCallbackRequestCreate({required String bookingId, required AppModulesBookingsSchemasCallbackRequestCreate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/bookings/${bookingId}/callback-request';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return AppModulesBookingsSchemasCallbackRequestRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<BookingCancelResponse> bookingsBookingIdCancelCreate({required String bookingId, required BookingCancelRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/bookings/${bookingId}/cancel';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return BookingCancelResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CancelPreviewResponse> bookingsBookingIdCancelPreviewGet({required String bookingId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/bookings/${bookingId}/cancel-preview';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return CancelPreviewResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<BookingInvoiceBundleResponse> bookingsBookingIdInvoiceGet({required String bookingId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/bookings/${bookingId}/invoice';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return BookingInvoiceBundleResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<BookingPassRead> bookingsBookingIdPassGet({required String bookingId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/bookings/${bookingId}/pass';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return BookingPassRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<BookingRescheduleResponse> bookingsBookingIdRescheduleCreate({required String bookingId, required BookingRescheduleRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/bookings/${bookingId}/reschedule';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return BookingRescheduleResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<ReviewRead> bookingsBookingIdReviewCreate({required String bookingId, required ReviewCreate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/bookings/${bookingId}/review';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return ReviewRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<RenterBookingDetailRead> bookingsBookingIdSubmitCreate({required String bookingId, required BookingSubmitRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/bookings/${bookingId}/submit';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return RenterBookingDetailRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<PublicContactResponse> contactGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/contact';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return PublicContactResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<AppModulesContactSchemasCallbackRequestRead> contactCallbackRequestCreate({required AppModulesContactSchemasCallbackRequestCreate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/contact/callback-request';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return AppModulesContactSchemasCallbackRequestRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CmsBlockPublicRead> contentKeyGet({required String key, String? locale, CancelToken? cancelToken}) async {
    final String path = '/api/v1/content/${key}';
    final Map<String, dynamic> query = <String, dynamic>{
      if (locale != null) 'locale': locale,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return CmsBlockPublicRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CustomiserParseResponse> customiserParse({required CustomiserParseRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/customiser/parse';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return CustomiserParseResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CustomiserRecommendResponse> customiserRecommend({required CustomiserRecommendRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/customiser/recommend';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return CustomiserRecommendResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<dynamic> devMockCheckoutOrderIdGet({required String orderId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/dev/mock-checkout/${orderId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return response.data;
  }

  Future<MockCheckoutCompleteResponse> devMockCheckoutOrderIdCompleteCreate({required String orderId, required MockCheckoutCompleteRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/dev/mock-checkout/${orderId}/complete';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return MockCheckoutCompleteResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<FacilityRead>> facilitiesGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/facilities';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => FacilityRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<FormDefinitionRead> formsCustomiserGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/forms/customiser';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return FormDefinitionRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<FormDefinitionRead> formsProfileGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/forms/profile';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return FormDefinitionRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<InvoiceVerifyResponse> invoicesVerifyTokenGet({required String token, CancelToken? cancelToken}) async {
    final String path = '/api/v1/invoices/verify/${token}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return InvoiceVerifyResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CustomiserHistoryDeleteResponse> meDeleteCustomiserHistory({CancelToken? cancelToken}) async {
    final String path = '/api/v1/me/customiser-history';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'DELETE'),
      cancelToken: cancelToken,
    );
    return CustomiserHistoryDeleteResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<DeviceRead>> meDevicesCreate({required DeviceRegisterRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/me/devices';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => DeviceRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<dynamic> meDevicesTokenDelete({required String token, CancelToken? cancelToken}) async {
    final String path = '/api/v1/me/devices/${token}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'DELETE'),
      cancelToken: cancelToken,
    );
    return response.data;
  }

  Future<List<VenueSummaryRead>> meFavouritesGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/me/favourites';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => VenueSummaryRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<Map<String, dynamic>> meFavouritesVenueIdDelete({required String venueId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/me/favourites/${venueId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'DELETE'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> meFavouritesVenueIdCreate({required String venueId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/me/favourites/${venueId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<NotificationPreferencesPayload> meNotificationPreferencesGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/me/notification-preferences';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return NotificationPreferencesPayload.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<NotificationPreferencesPayload> meNotificationPreferencesUpdate({required NotificationPreferencesPayload body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/me/notification-preferences';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'PUT'),
      cancelToken: cancelToken,
    );
    return NotificationPreferencesPayload.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CursorPageNotificationLogRead> meNotificationsGet({bool? unreadOnly, String? cursor, int? limit, CancelToken? cancelToken}) async {
    final String path = '/api/v1/me/notifications';
    final Map<String, dynamic> query = <String, dynamic>{
      if (unreadOnly != null) 'unread_only': unreadOnly,
      if (cursor != null) 'cursor': cursor,
      if (limit != null) 'limit': limit,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return CursorPageNotificationLogRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<Map<String, dynamic>> meNotificationsReadAllCreate({CancelToken? cancelToken}) async {
    final String path = '/api/v1/me/notifications/read-all';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<NotificationUnreadCountResponse> meNotificationsUnreadCountGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/me/notifications/unread-count';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return NotificationUnreadCountResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<NotificationLogRead> meNotificationsNotificationIdReadCreate({required String notificationId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/me/notifications/${notificationId}/read';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return NotificationLogRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CursorPageMePaymentHistoryItem> mePaymentsGet({String? cursor, int? limit, CancelToken? cancelToken}) async {
    final String path = '/api/v1/me/payments';
    final Map<String, dynamic> query = <String, dynamic>{
      if (cursor != null) 'cursor': cursor,
      if (limit != null) 'limit': limit,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return CursorPageMePaymentHistoryItem.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<dynamic> notificationsAssetsFilenameGet({required String filename, CancelToken? cancelToken}) async {
    final String path = '/api/v1/notifications/assets/${filename}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return response.data;
  }

  Future<PassVerifyResponse> passVerifyTokenGet({required String token, CancelToken? cancelToken}) async {
    final String path = '/api/v1/pass/verify/${token}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return PassVerifyResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CreateOrderResponse> paymentsOrdersCreate({required CreateOrderRequest body, String? idempotencyKey, CancelToken? cancelToken}) async {
    final String path = '/api/v1/payments/orders';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST', headers: idempotencyKey != null ? <String, dynamic>{'Idempotency-Key': idempotencyKey} : null),
      cancelToken: cancelToken,
    );
    return CreateOrderResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<VerifyPaymentResponse> paymentsVerifyCreate({required VerifyPaymentRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/payments/verify';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return VerifyPaymentResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<PaymentRead> paymentsPaymentIdGet({required String paymentId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/payments/${paymentId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return PaymentRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<PriceQuote> pricingQuoteCreate({required PriceQuoteRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/pricing/quote';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return PriceQuote.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<Map<String, dynamic>> settingsPublicGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/settings/public';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<MessageResponse> staffAuth2faRequestEmailCodeCreate({required StaffTwoFactorEmailRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/auth/2fa/request-email-code';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return MessageResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<TokenSessionResponse> staffAuth2faVerifyCreate({required StaffTwoFactorVerifyRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/auth/2fa/verify';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return TokenSessionResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<StaffLoginChallengeResponse> staffAuthLoginCreate({required StaffLoginRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/auth/login';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return StaffLoginChallengeResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<MessageResponse> staffAuthPasswordResetConfirmCreate({required StaffPasswordResetConfirmRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/auth/password-reset/confirm';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return MessageResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<MessageResponse> staffAuthPasswordResetRequestCreate({required StaffPasswordResetRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/auth/password-reset/request';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return MessageResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<TotpConfirmResponse> staffAuthTotpConfirmCreate({required TotpConfirmRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/auth/totp/confirm';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return TotpConfirmResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<TotpEnrollResponse> staffAuthTotpEnrollCreate({CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/auth/totp/enroll';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return TotpEnrollResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<BlockRead>> staffBlocksGet({String? venueId, String? from, String? to, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/blocks';
    final Map<String, dynamic> query = <String, dynamic>{
      if (venueId != null) 'venue_id': venueId,
      if (from != null) 'from': from,
      if (to != null) 'to': to,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => BlockRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<BlockCreateResponse> staffBlocksCreate({required BlockCreateRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/blocks';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return BlockCreateResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<dynamic> staffBlocksBlockIdDelete({required String blockId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/blocks/${blockId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'DELETE'),
      cancelToken: cancelToken,
    );
    return response.data;
  }

  Future<CursorPageStaffBookingSummaryRead> staffBookingsGet({String? status, String? venue, String? dateFrom, String? dateTo, String? renterType, bool? needsPrincipal, int? minAmount, String? q, String? sort, String? cursor, int? limit, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/bookings';
    final Map<String, dynamic> query = <String, dynamic>{
      if (status != null) 'status': status,
      if (venue != null) 'venue': venue,
      if (dateFrom != null) 'date_from': dateFrom,
      if (dateTo != null) 'date_to': dateTo,
      if (renterType != null) 'renter_type': renterType,
      if (needsPrincipal != null) 'needs_principal': needsPrincipal,
      if (minAmount != null) 'min_amount': minAmount,
      if (q != null) 'q': q,
      if (sort != null) 'sort': sort,
      if (cursor != null) 'cursor': cursor,
      if (limit != null) 'limit': limit,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return CursorPageStaffBookingSummaryRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<BulkDecisionResponse> staffBookingsBulkDecisionCreate({required BulkDecisionRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/bookings/bulk-decision';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return BulkDecisionResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<RenterBookingDetailRead> staffBookingsInternalCreate({required InternalBookingCreateRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/bookings/internal';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return RenterBookingDetailRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<StaffBookingDetailRead> staffBookingsBookingIdGet({required String bookingId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/bookings/${bookingId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return StaffBookingDetailRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<StaffBookingEventRead> staffBookingsBookingIdCallLogCreate({required String bookingId, required BookingCallLogRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/bookings/${bookingId}/call-log';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return StaffBookingEventRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<BookingCancelResponse> staffBookingsBookingIdCancelCreate({required String bookingId, required BookingCancelRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/bookings/${bookingId}/cancel';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return BookingCancelResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<BookingDecisionResponse> staffBookingsBookingIdDecisionCreate({required String bookingId, required BookingDecisionRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/bookings/${bookingId}/decision';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return BookingDecisionResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<BookingDecisionResponse> staffBookingsBookingIdDecisionUndoCreate({required String bookingId, required UndoDecisionRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/bookings/${bookingId}/decision/undo';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return BookingDecisionResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<StaffBookingEventRead> staffBookingsBookingIdNotesCreate({required String bookingId, required BookingNoteRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/bookings/${bookingId}/notes';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return StaffBookingEventRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<RenterBookingDetailRead> staffBookingsBookingIdOverrideCreate({required String bookingId, required BookingOverrideRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/bookings/${bookingId}/override';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return RenterBookingDetailRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<BookingDecisionResponse> staffBookingsBookingIdReviewCreate({required String bookingId, int? expectedVersion, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/bookings/${bookingId}/review';
    final Map<String, dynamic> query = <String, dynamic>{
      if (expectedVersion != null) 'expected_version': expectedVersion,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return BookingDecisionResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<StaffCalendarResponse> staffCalendarGet({required String from, required String to, List<String>? venues, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/calendar';
    final Map<String, dynamic> query = <String, dynamic>{
      'from': from,
      'to': to,
      if (venues != null) 'venues': venues,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return StaffCalendarResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<DashboardResponse> staffDashboardGet({bool? refresh, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/dashboard';
    final Map<String, dynamic> query = <String, dynamic>{
      if (refresh != null) 'refresh': refresh,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return DashboardResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CursorPageDepositRead> staffDepositsDueGet({bool? includeAllHeld, String? cursor, int? limit, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/deposits/due';
    final Map<String, dynamic> query = <String, dynamic>{
      if (includeAllHeld != null) 'include_all_held': includeAllHeld,
      if (cursor != null) 'cursor': cursor,
      if (limit != null) 'limit': limit,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return CursorPageDepositRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<DepositRead> staffDepositsDepositIdForfeitCreate({required String depositId, required DepositForfeitRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/deposits/${depositId}/forfeit';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return DepositRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<DepositRead> staffDepositsDepositIdReleaseCreate({required String depositId, required DepositReleaseRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/deposits/${depositId}/release';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return DepositRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CursorPageInvoiceSummaryRead> staffInvoicesGet({String? from, String? to, String? kind, String? bookingId, String? cursor, int? limit, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/invoices';
    final Map<String, dynamic> query = <String, dynamic>{
      if (from != null) 'from': from,
      if (to != null) 'to': to,
      if (kind != null) 'kind': kind,
      if (bookingId != null) 'booking_id': bookingId,
      if (cursor != null) 'cursor': cursor,
      if (limit != null) 'limit': limit,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return CursorPageInvoiceSummaryRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<InvoiceRead> staffInvoicesInvoiceIdGet({required String invoiceId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/invoices/${invoiceId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return InvoiceRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<dynamic> staffInvoicesInvoiceIdPdfGet({required String invoiceId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/invoices/${invoiceId}/pdf';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return response.data;
  }

  Future<InvoiceRead> staffInvoicesInvoiceIdReissueCreate({required String invoiceId, required InvoiceReissueRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/invoices/${invoiceId}/reissue';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return InvoiceRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<StaffMeResponse> staffMeGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/me';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return StaffMeResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CursorPageNotificationLogRead> staffNotificationsGet({bool? unreadOnly, String? cursor, int? limit, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/notifications';
    final Map<String, dynamic> query = <String, dynamic>{
      if (unreadOnly != null) 'unread_only': unreadOnly,
      if (cursor != null) 'cursor': cursor,
      if (limit != null) 'limit': limit,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return CursorPageNotificationLogRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<Map<String, dynamic>> staffNotificationsReadAllCreate({CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/notifications/read-all';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<NotificationUnreadCountResponse> staffNotificationsUnreadCountGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/notifications/unread-count';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return NotificationUnreadCountResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<NotificationLogRead> staffNotificationsNotificationIdReadCreate({required String notificationId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/notifications/${notificationId}/read';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return NotificationLogRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CursorPagePaymentRead> staffPaymentsGet({String? status, String? from, String? to, String? bookingId, String? cursor, int? limit, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/payments';
    final Map<String, dynamic> query = <String, dynamic>{
      if (status != null) 'status': status,
      if (from != null) 'from': from,
      if (to != null) 'to': to,
      if (bookingId != null) 'booking_id': bookingId,
      if (cursor != null) 'cursor': cursor,
      if (limit != null) 'limit': limit,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return CursorPagePaymentRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<ReconciliationReportResponse> staffPaymentsReconciliationGet({required String date, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/payments/reconciliation';
    final Map<String, dynamic> query = <String, dynamic>{
      'date': date,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return ReconciliationReportResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<RefundRead> staffPaymentsPaymentIdRefundCreate({required String paymentId, required RefundCreateRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/payments/${paymentId}/refund';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return RefundRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<PriorityReservationResponse> staffPriorityReservationsCreate({required PriorityReservationCreateRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/priority-reservations';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return PriorityReservationResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<dynamic> staffPriorityReservationsBlockIdUndoCreate({required String blockId, required PriorityUndoRequest body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/priority-reservations/${blockId}/undo';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return response.data;
  }

  Future<ExportJobStatusResponse> staffReportsExportStatus({required String jobId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/reports/exports/${jobId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return ExportJobStatusResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<ReportResponse> staffReportsGet({required Map<String, dynamic> reportType, String? from, String? to, String? venue, Map<String, dynamic>? groupBy, bool? refresh, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/reports/${reportType}';
    final Map<String, dynamic> query = <String, dynamic>{
      if (from != null) 'from': from,
      if (to != null) 'to': to,
      if (venue != null) 'venue': venue,
      if (groupBy != null) 'group_by': groupBy,
      if (refresh != null) 'refresh': refresh,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return ReportResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<dynamic> staffReportsExport({required Map<String, dynamic> reportType, Map<String, dynamic>? format, String? from, String? to, String? venue, Map<String, dynamic>? groupBy, bool? asyncValue, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/reports/${reportType}/export';
    final Map<String, dynamic> query = <String, dynamic>{
      if (format != null) 'format': format,
      if (from != null) 'from': from,
      if (to != null) 'to': to,
      if (venue != null) 'venue': venue,
      if (groupBy != null) 'group_by': groupBy,
      if (asyncValue != null) 'async': asyncValue,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return response.data;
  }

  Future<List<SavedViewRead>> staffSavedViewsGet({CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/saved-views';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => SavedViewRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<SavedViewRead> staffSavedViewsCreate({required SavedViewCreate body, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/saved-views';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      data: body.toJson(),
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return SavedViewRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<dynamic> staffSavedViewsViewIdDelete({required String viewId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/saved-views/${viewId}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'DELETE'),
      cancelToken: cancelToken,
    );
    return response.data;
  }

  Future<dynamic> staffStreamSubscribe({String? token, int? lastEventId, CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/stream';
    final Map<String, dynamic> query = <String, dynamic>{
      if (token != null) 'token': token,
      if (lastEventId != null) 'last_event_id': lastEventId,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return response.data;
  }

  Future<StreamTokenResponse> staffStreamTokenCreate({CancelToken? cancelToken}) async {
    final String path = '/api/v1/staff/stream/token';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return StreamTokenResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<CursorPageVenueSummaryRead> venuesGet({int? capacity, String? date, bool? availableOnly, String? pricingMode, String? facilities, int? minPricePaise, int? maxPricePaise, String? category, String? q, String? sort, String? cursor, int? limit, CancelToken? cancelToken}) async {
    final String path = '/api/v1/venues';
    final Map<String, dynamic> query = <String, dynamic>{
      if (capacity != null) 'capacity': capacity,
      if (date != null) 'date': date,
      if (availableOnly != null) 'available_only': availableOnly,
      if (pricingMode != null) 'pricing_mode': pricingMode,
      if (facilities != null) 'facilities': facilities,
      if (minPricePaise != null) 'min_price_paise': minPricePaise,
      if (maxPricePaise != null) 'max_price_paise': maxPricePaise,
      if (category != null) 'category': category,
      if (q != null) 'q': q,
      if (sort != null) 'sort': sort,
      if (cursor != null) 'cursor': cursor,
      if (limit != null) 'limit': limit,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return CursorPageVenueSummaryRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<VenueDetailRead> venuesSlugGet({required String slug, CancelToken? cancelToken}) async {
    final String path = '/api/v1/venues/${slug}';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return VenueDetailRead.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<VenueReviewsPage> venuesSlugReviewsGet({required String slug, String? cursor, int? limit, CancelToken? cancelToken}) async {
    final String path = '/api/v1/venues/${slug}/reviews';
    final Map<String, dynamic> query = <String, dynamic>{
      if (cursor != null) 'cursor': cursor,
      if (limit != null) 'limit': limit,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return VenueReviewsPage.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<List<VenueAddonRead>> venuesVenueIdAddonsGet({required String venueId, String? startsAt, String? endsAt, CancelToken? cancelToken}) async {
    final String path = '/api/v1/venues/${venueId}/addons';
    final Map<String, dynamic> query = <String, dynamic>{
      if (startsAt != null) 'starts_at': startsAt,
      if (endsAt != null) 'ends_at': endsAt,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as List? ?? const <dynamic>[]).map((dynamic e) => VenueAddonRead.fromJson((e as Map).cast<String, dynamic>())).toList();
  }

  Future<VenueAvailabilityResponse> venuesVenueIdAvailabilityGet({required String venueId, required String from, required String to, String? granularity, CancelToken? cancelToken}) async {
    final String path = '/api/v1/venues/${venueId}/availability';
    final Map<String, dynamic> query = <String, dynamic>{
      'from': from,
      'to': to,
      if (granularity != null) 'granularity': granularity,
    };
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      queryParameters: query,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return VenueAvailabilityResponse.fromJson((response.data as Map).cast<String, dynamic>());
  }

  Future<Map<String, dynamic>> webhooksRazorpayCreate({CancelToken? cancelToken}) async {
    final String path = '/api/v1/webhooks/razorpay';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'POST'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> healthzGet({CancelToken? cancelToken}) async {
    final String path = '/healthz';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> readyzGet({CancelToken? cancelToken}) async {
    final String path = '/readyz';
    final Response<dynamic> response = await _dio.request<dynamic>(
      path,
      options: Options(method: 'GET'),
      cancelToken: cancelToken,
    );
    return (response.data as Map? ?? const <String, dynamic>{}).cast<String, dynamic>();
  }

}
