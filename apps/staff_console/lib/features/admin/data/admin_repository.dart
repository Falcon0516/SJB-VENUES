import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:dynamic_forms/dynamic_forms.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';
import 'package:staff_console/features/shell/presentation/staff_ui_helpers.dart';

abstract interface class AdminRepository {
  Future<Result<List<AdminVenueItem>, AppFailure>> listVenues();
  Future<Result<AdminVenueItem, AppFailure>> createVenue({
    required AdminVenueItem draft,
    int? hourlyPaise,
    int? halfDayPaise,
    int? fullDayPaise,
    bool publishImmediately = true,
  });
  Future<Result<AdminVenueItem, AppFailure>> updateVenueDraft(
    AdminVenueItem venue,
  );
  Future<Result<AdminVenueItem, AppFailure>> publishVenue(
    String venueId, {
    required String changeNote,
    AdminVenueItem? draft,
  });
  Future<Result<List<VersionHistoryEntry>, AppFailure>> listVenueVersions(
    String venueId,
  );
  Future<Result<AdminVenueItem, AppFailure>> restoreVenueVersion(
    String venueId,
    int version,
  );
  Future<Result<String, AppFailure>> deleteOrArchiveVenue(String venueId);
  Future<Result<AdminVenueItem, AppFailure>> updateVenueBookingMode({
    required String venueId,
    required BookingMode mode,
    String? approvalPolicyId,
  });
  Future<Result<List<ApprovalPolicySummary>, AppFailure>>
      listApprovalPolicies();
  Future<Result<ApprovalPolicySummary, AppFailure>> createApprovalPolicy(
    ApprovalPolicySummary policy,
  );

  Future<Result<List<AdminFacilityItem>, AppFailure>> listFacilities();
  Future<Result<AdminFacilityItem, AppFailure>> saveFacility(
    AdminFacilityItem facility,
  );
  Future<Result<String, AppFailure>> deleteOrArchiveFacility(
    String facilityId,
  );
  Future<Result<List<AdminAddonItem>, AppFailure>> listAddons();
  Future<Result<AdminAddonItem, AppFailure>> saveAddon(AdminAddonItem addon);
  Future<Result<String, AppFailure>> deleteOrArchiveAddon(String addonId);

  Future<Result<List<AdminRateCardItem>, AppFailure>> listRateCards();
  Future<Result<List<AdminRateCardItem>, AppFailure>> saveRateCards(
    List<AdminRateCardItem> cards,
  );
  Future<Result<List<AdminPricingRuleItem>, AppFailure>> listPricingRules();
  Future<Result<AdminPricingRuleItem, AppFailure>> savePricingRule(
    AdminPricingRuleItem rule,
  );
  Future<Result<SimulatedPriceQuote, AppFailure>> simulateQuote({
    required String venueId,
    required RenterCategory renterCategory,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required Map<String, int> addonQuantities,
  });
  Future<Result<BookingRulesConfig, AppFailure>> getBookingRules();
  Future<Result<BookingRulesConfig, AppFailure>> saveBookingRules(
    BookingRulesConfig rules,
  );
  Future<Result<List<BlackoutItem>, AppFailure>> listBlackouts();
  Future<Result<BlackoutItem, AppFailure>> createBlackout(BlackoutItem item);
  Future<Result<void, AppFailure>> deleteBlackout(String id);

  Future<Result<DynamicFormSchema, AppFailure>> getFormDraft(FormKey key);
  Future<Result<DynamicFormSchema, AppFailure>> saveFormDraft(
    FormKey key,
    DynamicFormSchema schema,
  );
  Future<Result<void, AppFailure>> publishForm(FormKey key);

  Future<Result<List<AdminCmsBlockItem>, AppFailure>> listCmsBlocks();
  Future<Result<AdminCmsBlockItem, AppFailure>> saveCmsDraft(
    AdminCmsBlockItem block,
  );
  Future<Result<AdminCmsBlockItem, AppFailure>> publishCmsBlock(
    String key, {
    AdminCmsBlockItem? draft,
  });
  Future<Result<List<VersionHistoryEntry>, AppFailure>> listCmsVersions(
    String key,
  );
  Future<Result<AdminCmsBlockItem, AppFailure>> restoreCmsVersion(
    String key,
    int version,
  );

  Future<Result<AdminContactConfig, AppFailure>> getContactConfig();
  Future<Result<AdminContactConfig, AppFailure>> saveContactConfig(
    AdminContactConfig config,
  );
  Future<Result<CallbackRequestItem, AppFailure>> markCallbackCalled(
    String callbackId,
    String note,
  );

  Future<Result<List<AdminNotificationTemplateItem>, AppFailure>>
      listNotificationTemplates();
  Future<Result<AdminNotificationTemplateItem, AppFailure>>
      saveNotificationTemplate(AdminNotificationTemplateItem template);
  Future<Result<String, AppFailure>> sendTestNotification({
    required String templateId,
    required String recipientEmail,
  });

  Future<Result<List<AdminUserAccount>, AppFailure>> listUsers();
  Future<Result<AdminUserAccount, AppFailure>> updateUser(
    AdminUserAccount user,
  );
  Future<Result<AdminUserAccount, AppFailure>> inviteStaffMember({
    required String name,
    required String email,
    required StaffRoleName role,
    String? designation,
    String? phone,
    String? departmentCode,
    List<String> smsRoutingRoles = const [],
    List<String> assignedVenueIds = const [],
    String? password,
  });
  Future<Result<String, AppFailure>> revokeUserSessions(String userId);

  Future<Result<AdminBrandingConfig, AppFailure>> getBranding();
  Future<Result<AdminBrandingConfig, AppFailure>> saveBranding(
    AdminBrandingConfig branding,
  );

  Future<Result<AdminVenueMediaItem, AppFailure>> uploadVenueMedia({
    required String venueId,
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
    required MediaKind kind,
    required String caption,
    required String altText,
    required int sortOrder,
    required bool isCover,
  });

  Future<Result<AdminVenueMediaItem, AppFailure>> addVenueExternalMedia({
    required String venueId,
    required String externalUrl,
    required MediaKind kind,
    String? caption,
    String? altText,
    int? sortOrder,
  });

  Future<Result<AdminVenueMediaItem, AppFailure>> updateVenueMediaMeta({
    required String venueId,
    required String mediaId,
    String? caption,
    String? altText,
    MediaKind? kind,
  });

  Future<Result<String, AppFailure>> completeGenericMedia({
    required String storageKey,
    required String purpose,
    String? altText,
  });

  Future<Result<void, AppFailure>> reorderVenueMedia({
    required String venueId,
    required List<String> mediaIds,
  });

  Future<Result<void, AppFailure>> setVenueCoverMedia({
    required String venueId,
    required String mediaId,
  });

  Future<Result<void, AppFailure>> deleteVenueMedia({
    required String venueId,
    required String mediaId,
  });

  Future<Result<String, AppFailure>> uploadAddonPhoto({
    required String addonId,
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
    String? altText,
  });

  Future<Result<String, AppFailure>> uploadGenericMedia({
    required String purpose,
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
    String? altText,
  });

  Future<Result<void, AppFailure>> verifyUserDocument({
    required String documentId,
    required bool verified,
    String? note,
  });

  Future<Result<SmsPreviewDto, AppFailure>> previewBroadcastSms({
    required String title,
    required String message,
    bool optimizeWithAi = true,
  });

  Future<Result<BroadcastRecord, AppFailure>> sendBroadcast({
    required String title,
    required String message,
    required BroadcastAudience audience,
    String? venueId,
    List<String> customPhones = const [],
    bool sendInApp = true,
    bool sendSms = true,
    bool optimizeSmsWithAi = true,
  });

  Future<Result<List<BroadcastRecord>, AppFailure>> listBroadcasts();

  Future<Result<SmsQueueStatusDto, AppFailure>> getSmsQueueStatus();

  Future<Result<HodDirectoryDto, AppFailure>> getHodDirectory();

  Future<Result<HodDirectoryDto, AppFailure>> updateHodDirectory({
    required List<HodVenueEntryDto> venues,
    String? principalPhone,
    String? adminOfficePhone,
    List<String>? principalPhones,
    List<String>? managementPhones,
    List<DepartmentHodContactDto>? departmentHods,
  });
}

class AdminApiRepository implements AdminRepository {
  AdminApiRepository({
    required Ref ref,
    required bool useFakeApi,
  })  : _ref = ref,
        _useFakeApi = useFakeApi;

  final Ref _ref;
  final bool _useFakeApi;
  final _FakeAdminStore _fake = _FakeAdminStore();

  String _v1(Dio client, String path) {
    final base = client.options.baseUrl.replaceFirst(RegExp(r'/+$'), '');
    final clean = path.startsWith('/') ? path : '/$path';
    if (base.endsWith('/api/v1')) return clean;
    return '/api/v1$clean';
  }

  Future<Result<T, AppFailure>> _guard<T>(Future<T> Function() action) async {
    try {
      return Result.ok(await action());
    } on AppFailure catch (err) {
      return Result.err(err);
    } on DioException catch (err) {
      return Result.err(DioFactory.mapDioError(err));
    } on Exception catch (err) {
      return Result.err(
        UnexpectedFailure(message: _friendlyError(err)),
      );
    }
  }

  String _friendlyError(Exception err) {
    final text = err.toString();
    if (text.contains('403')) {
      return 'You do not have permission to perform this action.';
    }
    if (text.contains('404')) {
      return 'The requested record was not found.';
    }
    if (text.contains('409')) {
      return 'This action conflicts with current bookings or state.';
    }
    return 'Unable to save changes right now. Please try again.';
  }

  @override
  Future<Result<List<AdminVenueItem>, AppFailure>> listVenues() async {
    if (_useFakeApi) return Result.ok(_fake.venues);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/venues');
      final list = (resp.data as List?) ?? const [];
      return [
        for (final item in list)
          if (item is Map)
            AdminVenueItem.fromJson(item.cast<String, dynamic>()),
      ];
    });
  }

  @override
  Future<Result<AdminVenueItem, AppFailure>> createVenue({
    required AdminVenueItem draft,
    int? hourlyPaise,
    int? halfDayPaise,
    int? fullDayPaise,
    bool publishImmediately = true,
  }) async {
    final trimmedName = draft.name.trim();
    final trimmedLoc = draft.locationText.trim();
    final desc = draft.description.trim().isNotEmpty
        ? draft.description.trim()
        : '$trimmedName at $trimmedLoc.';
    final effHourly = hourlyPaise ?? draft.hourlyRatePaise;
    final effHalf = halfDayPaise ?? draft.halfDayRatePaise;
    final effFull = fullDayPaise ?? draft.fullDayRatePaise;

    final request = AdminVenueCreateDto(
      name: trimmedName,
      slug: draft.slug.trim().isEmpty ? null : draft.slug.trim(),
      category: draft.category,
      description: desc,
      capacity: draft.capacity,
      locationText: trimmedLoc,
      bookingMode: draft.bookingMode,
      approvalPolicyId: draft.bookingMode == BookingMode.request
          ? draft.approvalPolicyId
          : null,
      status: draft.status,
      bufferMinutes: draft.bufferMinutes,
      minLeadHours: draft.minLeadHours,
      maxAdvanceDays: draft.maxAdvanceDays,
      maxDurationHours: draft.maxDurationHours,
      hours: draft.hoursToJson(),
      tags: draft.tags,
      rulesText: draft.rulesText.trim().isEmpty ? null : draft.rulesText.trim(),
      cleaningFeePaise: draft.cleaningFeePaise,
      sortOrder: draft.sortOrder > 0 ? draft.sortOrder : null,
      seatingLayouts: draft.seatingLayoutsMap,
      videoUrl: draft.videoUrl,
      tour360Url: draft.tour360Url,
      departmentCode: draft.departmentCode,
      hodName: draft.hodName,
      hodPhone: draft.hodPhone,
      hodEmail: draft.hodEmail,
      facilityIds: draft.facilityIds,
      addonIds: [
        for (final offer in draft.addonOffers)
          if (offer.enabled) offer.addonId,
      ],
      hourlyPaise: effHourly,
      halfDayPaise: effHalf,
      fullDayPaise: effFull,
      publishImmediately: publishImmediately,
    );

    if (_useFakeApi) {
      final res = await _ref.read(adminApiProvider).createVenue(request);
      return res.map((record) {
        final item = AdminVenueItem.fromJson(record.rawJson).copyWith(
          addonOffers: draft.addonOffers,
          seatingLayoutsSummary: draft.seatingLayoutsSummary,
          hourlyRatePaise: effHourly,
          halfDayRatePaise: effHalf,
          fullDayRatePaise: effFull,
        );
        _fake.insertCreatedVenue(
          item,
          hourlyPaise: effHourly,
          halfDayPaise: effHalf,
          fullDayPaise: effFull,
        );
        return item;
      });
    }

    final res = await _ref.read(adminApiProvider).createVenue(request);
    if (res.isErr) return Result.err(res.errorOrNull!);

    final record = res.getOrNull!;
    var created = AdminVenueItem.fromJson(record.rawJson);
    final hasAddonOverrides = draft.addonOffers.any(
      (o) => o.enabled && o.overridePricePaise != null,
    );
    if (hasAddonOverrides) {
      final syncRes = await _guard<AdminVenueItem>(() async {
        final client = _ref.read(dioProvider);
        await client.put<dynamic>(
          '/admin/venues/${created.id}/addons',
          data: <String, dynamic>{
            'items': [
              for (final offer in draft.addonOffers)
                if (offer.enabled)
                  <String, dynamic>{
                    'addon_id': offer.addonId,
                    if (offer.overridePricePaise != null)
                      'price_override_paise': offer.overridePricePaise,
                    'is_included': false,
                  },
            ],
          },
        );
        final refreshed = await client.get<dynamic>('/admin/venues/${created.id}');
        return AdminVenueItem.fromJson(
          (refreshed.data as Map).cast<String, dynamic>(),
        );
      });
      if (syncRes.isOk) {
        created = syncRes.getOrNull!;
      }
    }
    return Result.ok(created);
  }

  @override
  Future<Result<AdminVenueItem, AppFailure>> updateVenueDraft(
    AdminVenueItem venue,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.saveVenueDraft(venue));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await _persistVenueDraftAndRelations(client, venue);
      return venue.copyWith(hasPendingDraft: true);
    });
  }

  Future<void> _persistVenueDraftAndRelations(
    Dio client,
    AdminVenueItem venue,
  ) async {
    final payload = <String, dynamic>{
      'name': venue.name,
      'slug': venue.slug,
      'category': venue.category,
      'capacity': venue.capacity,
      'location_text': venue.locationText,
      'description': venue.description,
      'rules_text': venue.rulesText,
      'status': venue.status.wireValue,
      'buffer_minutes': venue.bufferMinutes,
      'min_lead_hours': venue.minLeadHours,
      'max_advance_days': venue.maxAdvanceDays,
      'max_duration_hours': venue.maxDurationHours,
      'cleaning_fee_paise': venue.cleaningFeePaise,
      'hours': venue.hoursToJson(),
      'seating_layouts': venue.seatingLayoutsMap,
      'tags': venue.tags,
      'sort_order': venue.sortOrder,
      if (venue.videoUrl != null && venue.videoUrl!.isNotEmpty)
        'video_url': venue.videoUrl,
      if (venue.tour360Url != null && venue.tour360Url!.isNotEmpty)
        'tour_360_url': venue.tour360Url,
      'department_code': (venue.departmentCode ?? '').trim().isEmpty
          ? null
          : venue.departmentCode!.trim(),
      'hod_name': (venue.hodName ?? '').trim().isEmpty
          ? null
          : venue.hodName!.trim(),
      'hod_phone': (venue.hodPhone ?? '').trim().isEmpty
          ? null
          : venue.hodPhone!.trim(),
      'hod_email': (venue.hodEmail ?? '').trim().isEmpty
          ? null
          : venue.hodEmail!.trim(),
    };
    await client.put<dynamic>(
      '/admin/venues/${venue.id}/draft',
      data: payload,
    );
    await client.put<dynamic>(
      '/admin/venues/${venue.id}/facilities',
      data: <String, dynamic>{
        'items': [
          for (final fid in venue.facilityIds) {'facility_id': fid},
        ],
      },
    );
    await client.put<dynamic>(
      '/admin/venues/${venue.id}/addons',
      data: <String, dynamic>{
        'items': [
          for (final offer in venue.addonOffers)
            if (offer.enabled)
              <String, dynamic>{
                'addon_id': offer.addonId,
                if (offer.overridePricePaise != null)
                  'price_override_paise': offer.overridePricePaise,
                'is_included': false,
              },
        ],
      },
    );
  }

  @override
  Future<Result<AdminVenueItem, AppFailure>> publishVenue(
    String venueId, {
    required String changeNote,
    AdminVenueItem? draft,
  }) async {
    if (_useFakeApi) {
      if (draft != null) _fake.saveVenueDraft(draft);
      return Result.ok(_fake.publishVenue(venueId, changeNote: changeNote));
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      if (draft != null) {
        await _persistVenueDraftAndRelations(client, draft);
      }
      final preview =
          await client.get<dynamic>('/admin/venues/$venueId/preview');
      final previewMap =
          (preview.data as Map?)?.cast<String, dynamic>() ?? const {};
      final token = (previewMap['confirmation_token'] as String?) ?? '';
      await client.post<dynamic>(
        '/admin/venues/$venueId/publish',
        data: <String, dynamic>{
          'confirmation_token': token,
          'change_note': changeNote,
        },
      );
      final updated = await client.get<dynamic>('/admin/venues/$venueId');
      return AdminVenueItem.fromJson(
        (updated.data as Map).cast<String, dynamic>(),
      );
    });
  }

  @override
  Future<Result<List<VersionHistoryEntry>, AppFailure>> listVenueVersions(
    String venueId,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.venueVersions(venueId));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/venues/$venueId/versions');
      final list = (resp.data as List?) ?? const [];
      return [
        for (final row in list)
          if (row is Map)
            VersionHistoryEntry(
              version: (row['version'] as num?)?.toInt() ?? 1,
              status: VersionedDocStatus.fromWire(
                (row['status'] as String?) ?? 'published',
              ),
              actorName: (row['created_by_name'] as String?) ?? 'Staff',
              createdAtLabel: (row['created_at'] as String?) ?? 'Recently',
              note: row['change_note'] as String?,
            ),
      ];
    });
  }

  @override
  Future<Result<AdminVenueItem, AppFailure>> restoreVenueVersion(
    String venueId,
    int version,
  ) async {
    if (_useFakeApi) {
      return Result.ok(_fake.restoreVenueVersion(venueId, version));
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client
          .post<dynamic>('/admin/venues/$venueId/versions/$version/restore');
      final updated = await client.get<dynamic>('/admin/venues/$venueId');
      return AdminVenueItem.fromJson(
        (updated.data as Map).cast<String, dynamic>(),
      );
    });
  }

  @override
  Future<Result<String, AppFailure>> deleteOrArchiveVenue(
    String venueId,
  ) async {
    if (_useFakeApi) {
      return Result.ok(_fake.deleteOrArchiveVenue(venueId));
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.delete<dynamic>('/admin/venues/$venueId');
      final data = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      final status = (data['status'] as String?)?.toUpperCase();
      final refs = (data['reference_count'] as num?)?.toInt() ?? 0;
      if (status == 'ARCHIVED') {
        return 'This venue has $refs booking(s), so it has been archived and hidden from Venue Hub.';
      }
      return 'Venue deleted permanently.';
    });
  }

  @override
  Future<Result<AdminVenueItem, AppFailure>> updateVenueBookingMode({
    required String venueId,
    required BookingMode mode,
    String? approvalPolicyId,
  }) async {
    if (_useFakeApi) {
      return Result.ok(
        _fake.updateBookingMode(
          venueId: venueId,
          mode: mode,
          approvalPolicyId: approvalPolicyId,
        ),
      );
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.patch<dynamic>(
        '/admin/venues/$venueId/booking-mode',
        data: <String, dynamic>{
          'mode': mode.wireValue,
          if (approvalPolicyId != null) 'approval_policy_id': approvalPolicyId,
        },
      );
      final updated = await client.get<dynamic>('/admin/venues/$venueId');
      return AdminVenueItem.fromJson(
        (updated.data as Map).cast<String, dynamic>(),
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
  Future<Result<ApprovalPolicySummary, AppFailure>> createApprovalPolicy(
    ApprovalPolicySummary policy,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.addPolicy(policy));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        '/admin/approval-policies',
        data: <String, dynamic>{
          'name': policy.name,
          'description': policy.description,
          'mode': policy.mode.wireValue,
          'steps': policy.steps.map((s) => s.toJson()).toList(),
          'reject_by_any': policy.rejectByAny,
          'sla_hours': policy.slaHours,
          'auto_expire_hours': policy.autoExpireHours,
          'payment_deadline_hours': policy.paymentDeadlineHours,
          'is_default': policy.isDefault,
          'is_active': policy.isActive,
        },
      );
      return ApprovalPolicySummary.fromJson(
        (resp.data as Map).cast<String, dynamic>(),
      );
    });
  }

  @override
  Future<Result<List<AdminFacilityItem>, AppFailure>> listFacilities() async {
    if (_useFakeApi) return Result.ok(_fake.facilities);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/facilities');
      final list = (resp.data as List?) ?? const [];
      return [
        for (final row in list)
          if (row is Map)
            AdminFacilityItem.fromJson(row.cast<String, dynamic>()),
      ];
    });
  }

  @override
  Future<Result<AdminFacilityItem, AppFailure>> saveFacility(
    AdminFacilityItem facility,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.saveFacility(facility));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final isNew = facility.id.startsWith('new-');
      final payload = <String, dynamic>{
        'name': facility.name,
        'icon': facility.iconKey,
        'description': facility.description,
        'sort_order': facility.sortOrder,
      };
      final resp = isNew
          ? await client.post<dynamic>('/admin/facilities', data: payload)
          : await client.patch<dynamic>(
              '/admin/facilities/${facility.id}',
              data: payload,
            );
      final saved = AdminFacilityItem.fromJson(
        (resp.data as Map).cast<String, dynamic>(),
      );
      if (facility.assignedVenueIds.isNotEmpty) {
        await client.post<dynamic>(
          '/admin/facilities/${saved.id}/assign',
          data: <String, dynamic>{
            'venue_ids': facility.assignedVenueIds,
          },
        );
      }
      return saved.copyWith(assignedVenueIds: facility.assignedVenueIds);
    });
  }

  @override
  Future<Result<String, AppFailure>> deleteOrArchiveFacility(
    String facilityId,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.deleteOrArchiveFacility(facilityId));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.delete<dynamic>('/admin/facilities/$facilityId');
      final data = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      return (data['message'] as String?) ?? 'Facility updated.';
    });
  }

  @override
  Future<Result<List<AdminAddonItem>, AppFailure>> listAddons() async {
    if (_useFakeApi) return Result.ok(_fake.addons);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/addons');
      final list = (resp.data as List?) ?? const [];
      return [
        for (final row in list)
          if (row is Map) AdminAddonItem.fromJson(row.cast<String, dynamic>()),
      ];
    });
  }

  @override
  Future<Result<AdminAddonItem, AppFailure>> saveAddon(
    AdminAddonItem addon,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.saveAddon(addon));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final isNew = addon.id.startsWith('new-');
      final payload = <String, dynamic>{
        'name': addon.name,
        'description': addon.description,
        'icon': addon.iconKey,
        if (addon.imageUrl != null && addon.imageUrl!.isNotEmpty)
          'photo_url': addon.imageUrl,
        'unit': addon.unit.wireValue,
        'price_paise': addon.unitPricePaise,
        'min_qty': addon.minQuantity,
        'max_qty': addon.maxQuantity,
        'stock': addon.stock,
        'default_tags': addon.defaultTags,
        'is_active': addon.active,
      };
      final resp = isNew
          ? await client.post<dynamic>('/admin/addons', data: payload)
          : await client.patch<dynamic>('/admin/addons/${addon.id}', data: payload);
      final saved = AdminAddonItem.fromJson(
        (resp.data as Map).cast<String, dynamic>(),
      );
      if (addon.assignedVenueIds.isNotEmpty) {
        await client.post<dynamic>(
          '/admin/addons/${saved.id}/assign',
          data: <String, dynamic>{
            'assignments': [
              for (final vid in addon.assignedVenueIds)
                <String, dynamic>{
                  'venue_id': vid,
                  'is_included': false,
                },
            ],
          },
        );
      }
      return saved.copyWith(assignedVenueIds: addon.assignedVenueIds);
    });
  }

  @override
  Future<Result<String, AppFailure>> deleteOrArchiveAddon(String addonId) async {
    if (_useFakeApi) return Result.ok(_fake.deleteOrArchiveAddon(addonId));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.delete<dynamic>('/admin/addons/$addonId');
      final data = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      return (data['message'] as String?) ?? 'Add-on updated.';
    });
  }

  @override
  Future<Result<List<AdminRateCardItem>, AppFailure>> listRateCards() async {
    if (_useFakeApi) return Result.ok(_fake.rateCards);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/pricing/rate-cards');
      final list = (resp.data as List?) ?? const [];
      final raw = [
        for (final row in list)
          if (row is Map)
            AdminRateCardItem.fromJson(row.cast<String, dynamic>()),
      ];
      return _enrichRateCardVenueNames(raw);
    });
  }

  @override
  Future<Result<List<AdminRateCardItem>, AppFailure>> saveRateCards(
    List<AdminRateCardItem> cards,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.saveRateCards(cards));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.patch<dynamic>(
        '/admin/pricing/rate-cards/bulk',
        data: <String, dynamic>{
          'items': [
            for (final c in cards)
              {
                'id': c.id,
                'half_day_paise': c.halfDayPaise,
                'full_day_paise': c.fullDayPaise,
              },
          ],
        },
      );
      final list = (resp.data as List?) ?? const [];
      final saved = [
        for (final row in list)
          if (row is Map)
            AdminRateCardItem.fromJson(row.cast<String, dynamic>()),
      ];
      return _enrichRateCardVenueNames(saved, fallbackCards: cards);
    });
  }

  Future<List<AdminRateCardItem>> _enrichRateCardVenueNames(
    List<AdminRateCardItem> rows, {
    List<AdminRateCardItem> fallbackCards = const [],
  }) async {
    if (!rows.any((r) => r.venueName.trim().isEmpty)) return rows;
    final namesByVenueId = <String, String>{
      for (final card in fallbackCards)
        if (card.venueName.trim().isNotEmpty) card.venueId: card.venueName,
    };
    if (rows.any(
      (r) => r.venueName.trim().isEmpty && !namesByVenueId.containsKey(r.venueId),
    )) {
      final venuesRes = await listVenues();
      final venues = venuesRes.getOrNull ?? const <AdminVenueItem>[];
      for (final v in venues) {
        namesByVenueId[v.id] = v.name;
      }
    }
    return [
      for (final row in rows)
        if (row.venueName.trim().isNotEmpty)
          row
        else
          row.copyWith(
            venueName: namesByVenueId[row.venueId] ?? 'Campus Venue',
          ),
    ];
  }

  @override
  Future<Result<List<AdminPricingRuleItem>, AppFailure>>
      listPricingRules() async {
    if (_useFakeApi) return Result.ok(_fake.pricingRules);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/pricing/rules');
      final list = (resp.data as List?) ?? const [];
      return [
        for (final row in list)
          if (row is Map)
            AdminPricingRuleItem.fromJson(row.cast<String, dynamic>()),
      ];
    });
  }

  @override
  Future<Result<AdminPricingRuleItem, AppFailure>> savePricingRule(
    AdminPricingRuleItem rule,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.savePricingRule(rule));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final isNew = rule.id.startsWith('new-');
      final payload = <String, dynamic>{
        'name': rule.name,
        'scope': rule.scope,
        'type': rule.type,
        'percent': rule.percentage,
        'is_active': rule.isActive,
        'priority': rule.priority,
      };
      final resp = isNew
          ? await client.post<dynamic>('/admin/pricing/rules', data: payload)
          : await client.patch<dynamic>(
              '/admin/pricing/rules/${rule.id}',
              data: payload,
            );
      return AdminPricingRuleItem.fromJson(
        (resp.data as Map).cast<String, dynamic>(),
      );
    });
  }

  @override
  Future<Result<SimulatedPriceQuote, AppFailure>> simulateQuote({
    required String venueId,
    required RenterCategory renterCategory,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required Map<String, int> addonQuantities,
  }) async {
    if (_useFakeApi) {
      return Result.ok(
        _fake.simulateQuote(
          venueId: venueId,
          renterCategory: renterCategory,
          startsAtUtc: startsAtUtc,
          endsAtUtc: endsAtUtc,
          addonQuantities: addonQuantities,
        ),
      );
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        '/admin/pricing/simulate',
        data: <String, dynamic>{
          'venue_id': venueId,
          'renter_category': renterCategory.wireValue,
          'starts_at': startsAtUtc.toUtc().toIso8601String(),
          'ends_at': endsAtUtc.toUtc().toIso8601String(),
          'addons': [
            for (final entry in addonQuantities.entries)
              if (entry.value > 0)
                {'addon_id': entry.key, 'quantity': entry.value},
          ],
        },
      );
      final data = (resp.data as Map).cast<String, dynamic>();
      final linesRaw = (data['lines'] as List?) ?? const [];
      final taxLines = (data['tax_breakdown'] as List?) ?? const [];
      var cgst = 0;
      var sgst = 0;
      for (final tl in taxLines) {
        if (tl is Map) {
          cgst += (tl['cgst_paise'] as num?)?.toInt() ?? 0;
          sgst += (tl['sgst_paise'] as num?)?.toInt() ?? 0;
        }
      }
      return SimulatedPriceQuote(
        lines: [
          for (final l in linesRaw)
            if (l is Map)
              SimulatedPriceLine(
                label: (l['label'] as String?) ?? '',
                amountPaise: (l['amount_paise'] as num?)?.toInt() ?? 0,
                subtitle: l['sac'] == null ? null : 'SAC ${l['sac']}',
              ),
        ],
        taxableSubtotalPaise:
            (data['taxable_subtotal_paise'] as num?)?.toInt() ?? 0,
        gstPaise: (data['tax_total_paise'] as num?)?.toInt() ?? 0,
        cgstPaise: cgst,
        sgstPaise: sgst,
        depositPaise: (data['deposit_paise'] as num?)?.toInt() ?? 0,
        totalPayablePaise: (data['grand_total_paise'] as num?)?.toInt() ?? 0,
        taxNote: (data['tax_note'] as String?) ??
            'GST 18% computed in integer paise.',
      );
    });
  }

  @override
  Future<Result<BookingRulesConfig, AppFailure>> getBookingRules() async {
    if (_useFakeApi) return Result.ok(_fake.bookingRules);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/settings/public');
      final d = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      return BookingRulesConfig(
        advanceWindowDays:
            (d['booking.advance_window_days'] as num?)?.toInt() ?? 30,
        minLeadHours: (d['booking.min_lead_hours'] as num?)?.toInt() ?? 24,
        maxDurationHours:
            (d['booking.max_duration_hours'] as num?)?.toInt() ?? 72,
        holdMinutes: (d['booking.hold_minutes'] as num?)?.toInt() ?? 15,
        paymentDeadlineHours:
            (d['booking.payment_deadline_hours'] as num?)?.toInt() ?? 24,
        defaultBufferMinutes:
            (d['booking.default_buffer_minutes'] as num?)?.toInt() ?? 30,
        operatingStartTime: '08:00',
        operatingEndTime: '20:00',
        sundayClosed: true,
      );
    });
  }

  @override
  Future<Result<BookingRulesConfig, AppFailure>> saveBookingRules(
    BookingRulesConfig rules,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.saveBookingRules(rules));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final updates = <String, dynamic>{
        SettingKey.bookingAdvanceWindowDays: rules.advanceWindowDays,
        SettingKey.bookingMinLeadHours: rules.minLeadHours,
        SettingKey.bookingMaxDurationHours: rules.maxDurationHours,
        SettingKey.bookingHoldMinutes: rules.holdMinutes,
        SettingKey.bookingPaymentDeadlineHours: rules.paymentDeadlineHours,
        SettingKey.bookingDefaultBufferMinutes: rules.defaultBufferMinutes,
      };
      for (final e in updates.entries) {
        await client.put<dynamic>(
          '/admin/settings/${e.key}',
          data: <String, dynamic>{'value': e.value},
        );
      }
      return rules;
    });
  }

  @override
  Future<Result<List<BlackoutItem>, AppFailure>> listBlackouts() async {
    if (_useFakeApi) return Result.ok(_fake.blackouts);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/blackouts');
      final list = (resp.data as List?) ?? const [];
      return [
        for (final row in list)
          if (row is Map)
            BlackoutItem(
              id: (row['id'] ?? '').toString(),
              dateIso: (row['date'] as String?) ?? '',
              reason: BlockReason.fromWire(
                (row['reason'] as String?) ?? 'holiday',
              ),
              title: (row['title'] as String?) ?? 'Campus blackout',
              venueId: row['venue_id']?.toString(),
            ),
      ];
    });
  }

  @override
  Future<Result<BlackoutItem, AppFailure>> createBlackout(
    BlackoutItem item,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.createBlackout(item));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        '/admin/blackouts',
        data: <String, dynamic>{
          'dates': [item.dateIso],
          'reason': item.reason.wireValue,
          'title': item.title,
          if (item.venueId != null) 'venue_ids': [item.venueId],
        },
      );
      final list = (resp.data as List?) ?? const [];
      final first = list.isNotEmpty && list.first is Map
          ? list.first as Map
          : const <String, dynamic>{};
      return BlackoutItem(
        id: (first['id'] ?? item.id).toString(),
        dateIso: item.dateIso,
        reason: item.reason,
        title: item.title,
        venueId: item.venueId,
        venueName: item.venueName,
      );
    });
  }

  @override
  Future<Result<void, AppFailure>> deleteBlackout(String id) async {
    if (_useFakeApi) {
      _fake.deleteBlackout(id);
      return const Result.ok(null);
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.delete<dynamic>('/admin/blackouts/$id');
    });
  }

  @override
  Future<Result<DynamicFormSchema, AppFailure>> getFormDraft(
    FormKey key,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.getForm(key));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/forms/${key.wireValue}');
      final data = (resp.data as Map).cast<String, dynamic>();
      final schemaJson = (data['schema'] as Map?)?.cast<String, dynamic>() ??
          (data['definition'] as Map?)?.cast<String, dynamic>() ??
          const <String, dynamic>{};
      return _schemaFromJson(key, schemaJson);
    });
  }

  @override
  Future<Result<DynamicFormSchema, AppFailure>> saveFormDraft(
    FormKey key,
    DynamicFormSchema schema,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.saveFormDraft(key, schema));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.put<dynamic>(
        '/admin/forms/${key.wireValue}/draft',
        data: <String, dynamic>{
          'schema': _schemaToJson(schema),
        },
      );
      return schema;
    });
  }

  @override
  Future<Result<void, AppFailure>> publishForm(FormKey key) async {
    if (_useFakeApi) return const Result.ok(null);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final preview =
          await client.get<dynamic>('/admin/forms/${key.wireValue}/preview');
      final token =
          ((preview.data as Map?)?['confirmation_token'] as String?) ?? '';
      await client.post<dynamic>(
        '/admin/forms/${key.wireValue}/publish',
        data: <String, dynamic>{'confirmation_token': token},
      );
    });
  }

  @override
  Future<Result<List<AdminCmsBlockItem>, AppFailure>> listCmsBlocks() async {
    if (_useFakeApi) return Result.ok(_fake.cmsBlocks);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/cms');
      final list = (resp.data as List?) ?? const [];
      final blocks = <AdminCmsBlockItem>[];
      for (final row in list) {
        if (row is! Map) continue;
        final rowMap = row.cast<String, dynamic>();
        final key = (rowMap['key'] ?? '').toString();
        final hasDraft = (rowMap['has_pending_draft'] as bool?) ??
            (rowMap['has_draft'] as bool?) ??
            false;
        final draftMap = rowMap['draft_content'] as Map?;
        final contentMap = rowMap['content'] as Map?;
        final hasInline =
            (hasDraft && draftMap != null && draftMap.isNotEmpty) ||
                (contentMap != null && contentMap.isNotEmpty);
        Map<String, dynamic>? overrideContent;
        if (!hasInline && key.isNotEmpty) {
          final detailResp = await client.get<dynamic>('/admin/cms/$key');
          final detailMap =
              (detailResp.data as Map?)?.cast<String, dynamic>() ?? const {};
          final preview =
              (detailMap['preview'] as Map?)?.cast<String, dynamic>();
          final fetched = (preview?['content'] as Map?)?.cast<String, dynamic>();
          if (fetched != null) {
            overrideContent = fetched;
          }
        }
        blocks.add(
          AdminCmsBlockItem.fromApi(
            rowMap,
            overrideContent: overrideContent,
          ),
        );
      }
      return blocks;
    });
  }

  AdminCmsBlockItem _cmsFromPreviewResponse(
    dynamic data, {
    required AdminCmsBlockItem fallback,
    bool? hasDraftOverride,
  }) {
    final map = (data as Map?)?.cast<String, dynamic>() ?? const {};
    final preview = (map['preview'] as Map?)?.cast<String, dynamic>();
    final content = (preview?['content'] as Map?)?.cast<String, dynamic>();
    final publishedVersion =
        (map['published_version'] as num?)?.toInt() ?? fallback.publishedVersion;
    final hasDraft = hasDraftOverride ??
        (map['has_pending_draft'] as bool?) ??
        fallback.hasDraft;
    if (content == null || content.isEmpty) {
      return fallback.copyWith(
        publishedVersion: publishedVersion,
        hasDraft: hasDraft,
      );
    }
    return AdminCmsBlockItem.fromApi(
      <String, dynamic>{
        'key': fallback.key,
        'published_version': publishedVersion,
        'has_pending_draft': hasDraft,
      },
      overrideContent: content,
    );
  }

  @override
  Future<Result<AdminCmsBlockItem, AppFailure>> saveCmsDraft(
    AdminCmsBlockItem block,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.saveCmsDraft(block));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.put<dynamic>(
        '/admin/cms/${block.key}/draft',
        data: <String, dynamic>{
          'content': block.toContentJson(),
        },
      );
      return _cmsFromPreviewResponse(
        resp.data,
        fallback: block.copyWith(hasDraft: true),
        hasDraftOverride: true,
      );
    });
  }

  @override
  Future<Result<AdminCmsBlockItem, AppFailure>> publishCmsBlock(
    String key, {
    AdminCmsBlockItem? draft,
  }) async {
    if (_useFakeApi) {
      if (draft != null) _fake.saveCmsDraft(draft);
      return Result.ok(_fake.publishCms(key));
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      if (draft != null) {
        await client.put<dynamic>(
          '/admin/cms/$key/draft',
          data: <String, dynamic>{
            'content': draft.toContentJson(),
          },
        );
      }
      final prev = await client.get<dynamic>('/admin/cms/$key/preview');
      final prevMap = (prev.data as Map?)?.cast<String, dynamic>() ?? const {};
      final token = (prevMap['confirmation_token'] as String?) ?? '';
      await client.post<dynamic>(
        '/admin/cms/$key/publish',
        data: <String, dynamic>{'confirmation_token': token},
      );
      final refreshed = await client.get<dynamic>('/admin/cms/$key');
      final fallback = draft ??
          AdminCmsBlockItem(
            key: key,
            title: key,
            category: 'Content',
            bodyHtml: '',
            publishedVersion: 1,
            hasDraft: false,
            lastChangedBy: 'Administration',
            lastChangedRelative: 'Just now',
          );
      return _cmsFromPreviewResponse(
        refreshed.data,
        fallback: fallback.copyWith(hasDraft: false),
        hasDraftOverride: false,
      );
    });
  }

  @override
  Future<Result<List<VersionHistoryEntry>, AppFailure>> listCmsVersions(
    String key,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.cmsVersions(key));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/cms/$key/versions');
      final list = (resp.data as List?) ?? const [];
      return [
        for (final row in list)
          if (row is Map)
            VersionHistoryEntry(
              version: (row['version'] as num?)?.toInt() ?? 1,
              status: VersionedDocStatus.fromWire(
                (row['status'] as String?) ?? 'published',
              ),
              actorName: 'Administration',
              createdAtLabel: (row['created_at'] as String?) ?? '',
            ),
      ];
    });
  }

  @override
  Future<Result<AdminCmsBlockItem, AppFailure>> restoreCmsVersion(
    String key,
    int version,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.restoreCmsVersion(key, version));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.post<dynamic>('/admin/cms/$key/versions/$version/restore');
      final blocks = await listCmsBlocks();
      return blocks.getOrNull?.firstWhere((b) => b.key == key) ??
          _fake.cmsBlocks.first;
    });
  }

  @override
  Future<Result<AdminContactConfig, AppFailure>> getContactConfig() async {
    if (_useFakeApi) return Result.ok(_fake.contactConfig);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final contactResp = await client.get<dynamic>('/admin/contact');
      final slotsResp = await client.get<dynamic>('/admin/meeting-slots');
      final cbResp = await client.get<dynamic>('/admin/callback-requests');
      final c = (contactResp.data as Map?)?.cast<String, dynamic>() ?? const {};
      final slots = (slotsResp.data as List?) ?? const [];
      final cbs = (cbResp.data as List?) ?? const [];
      return AdminContactConfig(
        phones: [
          for (final p in (c['phones'] as List?) ?? const ['+91 80 2861 2445'])
            p.toString(),
        ],
        email: (c['email'] as String?) ?? 'venues@sjbit.edu.in',
        callbackHours:
            (c['callback_hours'] as String?) ?? 'Mon–Sat, 9:00 am – 5:00 pm',
        meetingLinkTemplate:
            (c['meeting_link_template'] as String?) ?? 'https://meet.sjbit.local/venue-desk',
        autoReplyText:
            (c['auto_reply'] ?? c['auto_reply_text'] ??
                    'Thank you for reaching out. Campus administration will call back within one working day.')
                .toString(),
        slots: [
          for (final s in slots)
            if (s is Map)
              MeetingSlotItem(
                id: (s['id'] ?? '').toString(),
                dayOfWeek: MeetingSlotItem.dayLabelFromValue(s['day_of_week']),
                startTime: (s['start_time'] as String?) ?? '10:00',
                endTime: (s['end_time'] as String?) ?? '12:00',
                capacity: (s['capacity'] as num?)?.toInt() ??
                    (s['slot_minutes'] as num?)?.toInt() ??
                    30,
                slotMinutes: (s['slot_minutes'] as num?)?.toInt(),
                isActive: (s['is_active'] as bool?) ?? true,
              ),
        ],
        callbacks: [
          for (final cb in cbs)
            if (cb is Map)
              CallbackRequestItem(
                id: (cb['id'] ?? '').toString(),
                renterName: (cb['name'] as String?) ?? 'Renter',
                phone: (cb['phone'] as String?) ?? '',
                preferredWindow:
                    (cb['preferred_slot'] ?? cb['preferred_time'] ?? '')
                        .toString(),
                topic: (cb['notes'] as String?) ?? '',
                status: (cb['status'] as String?) ?? 'pending',
                createdAtLabel: (cb['created_at'] as String?) ?? '',
                staffNote: (cb['staff_notes'] as String?) ?? '',
              ),
        ],
      );
    });
  }

  @override
  Future<Result<AdminContactConfig, AppFailure>> saveContactConfig(
    AdminContactConfig config,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.saveContact(config));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.put<dynamic>(
        '/admin/contact',
        data: <String, dynamic>{
          'value': <String, dynamic>{
            'phones': config.phones,
            'email': config.email,
            'callback_hours': config.callbackHours,
            'meeting_link_template': config.meetingLinkTemplate,
            'auto_reply': config.autoReplyText,
          },
        },
      );
      return config;
    });
  }

  @override
  Future<Result<CallbackRequestItem, AppFailure>> markCallbackCalled(
    String callbackId,
    String note,
  ) async {
    if (_useFakeApi) {
      return Result.ok(_fake.markCallbackCalled(callbackId, note));
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.patch<dynamic>(
        '/admin/callback-requests/$callbackId',
        data: <String, dynamic>{
          'status': 'completed',
          'notes': note,
        },
      );
      final cb = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      return CallbackRequestItem(
        id: (cb['id'] ?? callbackId).toString(),
        renterName: (cb['name'] as String?) ?? 'Renter',
        phone: (cb['phone'] as String?) ?? '',
        preferredWindow:
            (cb['preferred_slot'] ?? cb['preferred_time'] ?? '').toString(),
        topic: (cb['notes'] as String?) ?? '',
        status: (cb['status'] as String?) ?? 'completed',
        createdAtLabel: (cb['created_at'] as String?) ?? 'Just now',
        staffNote: note,
      );
    });
  }

  @override
  Future<Result<List<AdminNotificationTemplateItem>, AppFailure>>
      listNotificationTemplates() async {
    if (_useFakeApi) return Result.ok(_fake.notificationTemplates);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/notification-templates');
      final data = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      final list = (data['templates'] as List?) ??
          (data['items'] as List?) ??
          const [];
      return [
        for (final row in list)
          if (row is Map)
            AdminNotificationTemplateItem(
              id: (row['id'] ?? '').toString(),
              event: NotificationEvent.fromWire(
                (row['event'] as String?) ?? 'booking_requested',
              ),
              channel: (row['channel'] as String?) ?? 'email',
              subject: (row['subject'] as String?) ?? '',
              body: (row['body_template'] as String?) ?? '',
              isActive: (row['is_active'] as bool?) ?? true,
              dltTemplateId: (row['dlt_template_id'] as String?) ?? '',
              variables: (() {
                final parsed = [
                  for (final v in (row['variables'] as List?) ?? const [])
                    if (v.toString().isNotEmpty) v.toString(),
                ];
                return parsed.isNotEmpty
                    ? parsed
                    : const [
                        'renter_name',
                        'venue_name',
                        'reference_code',
                        'amount_inr',
                        'event_date',
                      ];
              })(),
            ),
      ];
    });
  }

  @override
  Future<Result<AdminNotificationTemplateItem, AppFailure>>
      saveNotificationTemplate(AdminNotificationTemplateItem template) async {
    if (_useFakeApi) return Result.ok(_fake.saveNotificationTemplate(template));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.put<dynamic>(
        '/admin/notification-templates/${template.id}',
        data: <String, dynamic>{
          'subject': template.subject,
          'body_template': template.body,
          'is_active': template.isActive,
          if (template.dltTemplateId.isNotEmpty)
            'dlt_template_id': template.dltTemplateId,
        },
      );
      return template;
    });
  }

  @override
  Future<Result<String, AppFailure>> sendTestNotification({
    required String templateId,
    required String recipientEmail,
  }) async {
    final trimmed = recipientEmail.trim();
    final isPhone = RegExp(r'^(\+|\d)').hasMatch(trimmed);
    if (_useFakeApi) {
      return Result.ok(
        isPhone
            ? 'Sample SMS dispatched to $trimmed (local Termux console).'
            : 'Sample notification dispatched to $trimmed (Mailpit local inbox).',
      );
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.post<dynamic>(
        '/admin/notification-templates/$templateId/test-send',
        data: <String, dynamic>{
          if (isPhone)
            'recipient_phone': trimmed
          else
            'recipient_email': trimmed,
          'variables': const <String, dynamic>{},
        },
      );
      return isPhone
          ? 'Test SMS sent to $trimmed.'
          : 'Test message sent to $trimmed. Check Mailpit at :8025.';
    });
  }

  @override
  Future<Result<List<AdminUserAccount>, AppFailure>> listUsers() async {
    if (_useFakeApi) return Result.ok(_fake.users);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>(_v1(client, '/admin/users'));
      final raw = resp.data;
      final list = raw is List
          ? raw
          : ((raw as Map?)?['items'] as List?) ?? const [];
      return [
        for (final row in list)
          if (row is Map)
            AdminUserAccount.fromJson(row.cast<String, dynamic>()),
      ];
    });
  }

  @override
  Future<Result<AdminUserAccount, AppFailure>> updateUser(
    AdminUserAccount user,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.updateUser(user));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final payload = <String, dynamic>{
        'name': user.name.trim(),
        'email': user.email.trim().isEmpty ? null : user.email.trim(),
        'phone': user.phone.trim().isEmpty ? null : user.phone.trim(),
        'designation': (user.designation ?? '').trim().isEmpty
            ? null
            : user.designation!.trim(),
        'department_code': (user.departmentCode ?? '').trim().isEmpty
            ? null
            : user.departmentCode!.trim().toUpperCase(),
        if (user.roleType == UserRoleType.staff && user.staffRole != null)
          'staff_role': user.staffRole!.wireValue,
        if (user.roleType == UserRoleType.staff)
          'sms_routing_roles': user.smsRoutingRoles,
        if (user.roleType == UserRoleType.staff)
          'assigned_venue_ids': user.assignedVenueIds,
        'is_verified': user.isVerified,
        'is_blocked': user.isBlocked,
        'block_reason': (user.blockReason ?? '').trim().isEmpty
            ? null
            : user.blockReason!.trim(),
      };
      final resp = await client.patch<dynamic>(
        _v1(client, '/admin/users/${user.id}'),
        data: payload,
      );
      return AdminUserAccount.fromJson(
        (resp.data as Map).cast<String, dynamic>(),
      );
    });
  }

  @override
  Future<Result<AdminUserAccount, AppFailure>> inviteStaffMember({
    required String name,
    required String email,
    required StaffRoleName role,
    String? designation,
    String? phone,
    String? departmentCode,
    List<String> smsRoutingRoles = const [],
    List<String> assignedVenueIds = const [],
    String? password,
  }) async {
    if (_useFakeApi) {
      return Result.ok(
        _fake.inviteStaff(
          name: name,
          email: email,
          role: role,
          designation: designation,
          phone: phone,
          departmentCode: departmentCode,
          smsRoutingRoles: smsRoutingRoles,
          assignedVenueIds: assignedVenueIds,
        ),
      );
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        _v1(client, '/admin/users'),
        data: <String, dynamic>{
          'name': name.trim(),
          if (email.trim().isNotEmpty) 'email': email.trim(),
          if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
          if (designation != null && designation.trim().isNotEmpty)
            'designation': designation.trim(),
          if (departmentCode != null && departmentCode.trim().isNotEmpty)
            'department_code': departmentCode.trim().toUpperCase(),
          'staff_role': role.wireValue,
          'sms_routing_roles': smsRoutingRoles,
          if (assignedVenueIds.isNotEmpty)
            'assigned_venue_ids': assignedVenueIds,
          if (password != null && password.trim().isNotEmpty)
            'password': password.trim(),
        },
      );
      return AdminUserAccount.fromJson(
        (resp.data as Map).cast<String, dynamic>(),
      );
    });
  }

  @override
  Future<Result<String, AppFailure>> revokeUserSessions(String userId) async {
    if (_useFakeApi) {
      return const Result.ok('Revoked all active sessions for this user.');
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp =
          await client.post<dynamic>('/admin/users/$userId/revoke-sessions');
      final data = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      return (data['message'] as String?) ?? 'Active sessions revoked.';
    });
  }

  static String _normalizeAccentKey(dynamic raw) {
    final s = (raw ?? 'brass').toString().trim();
    return switch (s.toUpperCase()) {
      'NAVY' || '#0F2238' || '#14233C' => 'navy',
      'DEEP_NAVY' || '#0A1827' || '#0D1829' => 'deep_navy',
      'BRASS' || '#B08D57' || '#B88A44' => 'brass',
      _ => s,
    };
  }

  @override
  Future<Result<AdminBrandingConfig, AppFailure>> getBranding() async {
    if (_useFakeApi) return Result.ok(_fake.branding);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>('/admin/branding');
      final v = ((resp.data as Map?)?['value'] as Map?)?.cast<String, dynamic>() ??
          (resp.data as Map?)?.cast<String, dynamic>() ??
          const {};
      return AdminBrandingConfig(
        institutionName:
            (v['institution_name'] as String?) ?? 'SJB Institute of Technology',
        shortName: (v['short_name'] as String?) ?? 'SJBIT',
        address: (v['address'] as String?) ??
            'No. 67, BGS Health & Education City, Kengeri, Bengaluru 560060',
        gstHeader: (v['gst_header'] as String?) ?? 'Tax Invoice — SJB Venue Hub',
        gstFooter: (v['invoice_footer'] ?? v['gst_footer'] ??
                'Subject to Bengaluru jurisdiction.')
            .toString(),
        invoiceHeaderText: (v['invoice_header_text'] ??
                v['gst_header'] ??
                'SJB Institute of Technology — Venue Management Office')
            .toString(),
        accentPaletteKey:
            _normalizeAccentKey(v['accent_color'] ?? v['accent_colour']),
        logoUrl: v['logo_url']?.toString(),
      );
    });
  }

  @override
  Future<Result<AdminBrandingConfig, AppFailure>> saveBranding(
    AdminBrandingConfig branding,
  ) async {
    if (_useFakeApi) return Result.ok(_fake.saveBranding(branding));
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.put<dynamic>(
        '/admin/branding',
        data: <String, dynamic>{
          'value': <String, dynamic>{
            'institution_name': branding.institutionName,
            'short_name': branding.shortName,
            'address': branding.address,
            'gst_header': branding.gstHeader,
            'invoice_footer': branding.gstFooter,
            'accent_color': branding.accentPaletteKey,
            if (branding.logoUrl != null && branding.logoUrl!.isNotEmpty)
              'logo_url': branding.logoUrl,
          },
        },
      );
      return branding;
    });
  }

  MultipartUploadFallback _multipartFallback() {
    final mediaRepo = _ref.read(mediaRepositoryProvider);
    return ({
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
        purpose: purpose ?? 'venue_photo',
        onProgress: onProgress,
      );
      return res.map(
        (dto) => UploadedMediaItem(
          id: dto.storageKey,
          fileName: fileName,
          contentType: dto.mime ?? contentType,
          publicUrl: dto.publicUrl,
          previewBytes: contentType.startsWith('image/') ? bytes : null,
        ),
      );
    };
  }

  @override
  Future<Result<AdminVenueMediaItem, AppFailure>> uploadVenueMedia({
    required String venueId,
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
    required MediaKind kind,
    required String caption,
    required String altText,
    required int sortOrder,
    required bool isCover,
  }) async {
    if (_useFakeApi) {
      final uploadedUrl =
          'http://localhost:9000/public-media/uploads/${Uri.encodeComponent(fileName)}';
      final item = AdminVenueMediaItem(
        id: 'med-upload-${DateTime.now().microsecondsSinceEpoch}',
        kind: kind,
        thumbUrl: uploadedUrl,
        cardUrl: uploadedUrl,
        heroUrl: uploadedUrl,
        fullUrl: uploadedUrl,
        caption: caption,
        altText: altText,
        sortOrder: sortOrder,
        isCover: isCover,
        variantStatus: '4 WebP variants ready (320/640/1280/2400)',
      );
      _fake.addVenueMedia(venueId, item);
      if (isCover && kind == MediaKind.photo) {
        _ref.read(fakeApiProvider).updateFakeVenueCoverMedia(
              venueId,
              coverMedia: VenueMediaDto(
                id: item.id,
                kind: item.kind,
                thumbUrl: item.thumbUrl,
                cardUrl: item.cardUrl,
                heroUrl: item.heroUrl,
                fullUrl: item.fullUrl,
                blurhash: 'L6PZfSi_.AyE_3t7t7R**0o#DgR4',
                caption: item.caption,
                sortOrder: item.sortOrder,
                isCover: true,
              ),
            );
      }
      return Result.ok(item);
    }
    return _guard(() async {
      final uploader = _ref.read(presignedUploadServiceProvider);
      final uploaded = await uploader.uploadBytes(
        fileName: fileName,
        contentType: mimeType,
        bytes: bytes,
        purpose: kind == MediaKind.floorplan
            ? 'venue_floorplan'
            : (kind == MediaKind.video ? 'venue_video' : 'venue_photo'),
        multipartFallback: _multipartFallback(),
      );
      final item = uploaded.fold(
        ok: (v) => v,
        err: (f) => throw f,
      );
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        '/admin/venues/$venueId/media',
        data: <String, dynamic>{
          'storage_key': item.id,
          'kind': kind.wireValue,
          'caption': caption,
          'alt_text': altText,
          'sort_order': sortOrder,
          'is_cover': isCover,
          'process_sync': true,
        },
      );
      final data = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      return AdminVenueMediaItem.fromJson(data);
    });
  }

  @override
  Future<Result<AdminVenueMediaItem, AppFailure>> addVenueExternalMedia({
    required String venueId,
    required String externalUrl,
    required MediaKind kind,
    String? caption,
    String? altText,
    int? sortOrder,
  }) async {
    if (_useFakeApi) {
      final item = AdminVenueMediaItem(
        id: 'med-link-${DateTime.now().microsecondsSinceEpoch}',
        kind: kind,
        thumbUrl: externalUrl,
        cardUrl: externalUrl,
        heroUrl: externalUrl,
        fullUrl: externalUrl,
        caption: caption ??
            (kind == MediaKind.tour360
                ? '360° virtual walkthrough'
                : 'Venue walkthrough video'),
        altText: altText ?? 'Venue walkthrough media link',
        sortOrder: sortOrder ?? 1,
        isCover: false,
        variantStatus: 'External link verified',
      );
      _fake.addVenueMedia(venueId, item);
      return Result.ok(item);
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        '/admin/venues/$venueId/media',
        data: <String, dynamic>{
          'external_url': externalUrl,
          'kind': kind.wireValue,
          if (caption != null && caption.isNotEmpty) 'caption': caption,
          if (altText != null && altText.isNotEmpty) 'alt_text': altText,
          if (sortOrder != null) 'sort_order': sortOrder,
          'is_cover': false,
        },
      );
      final data = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      return AdminVenueMediaItem.fromJson(data);
    });
  }

  @override
  Future<Result<AdminVenueMediaItem, AppFailure>> updateVenueMediaMeta({
    required String venueId,
    required String mediaId,
    String? caption,
    String? altText,
    MediaKind? kind,
  }) async {
    if (_useFakeApi) {
      return Result.ok(
        AdminVenueMediaItem(
          id: mediaId,
          kind: kind ?? MediaKind.photo,
          thumbUrl: '',
          cardUrl: '',
          heroUrl: '',
          fullUrl: '',
          caption: caption ?? '',
          altText: altText ?? '',
          sortOrder: 0,
          isCover: false,
        ),
      );
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.patch<dynamic>(
        '/admin/venues/$venueId/media/$mediaId',
        data: <String, dynamic>{
          if (caption != null) 'caption': caption,
          if (altText != null) 'alt_text': altText,
          if (kind != null) 'kind': kind.wireValue,
        },
      );
      final data = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      return AdminVenueMediaItem.fromJson(data);
    });
  }

  @override
  Future<Result<String, AppFailure>> completeGenericMedia({
    required String storageKey,
    required String purpose,
    String? altText,
  }) async {
    if (_useFakeApi) {
      return Result.ok('uploaded://$storageKey');
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        '/admin/media/complete',
        data: <String, dynamic>{
          'storage_key': storageKey,
          'purpose': purpose,
          if (altText != null && altText.isNotEmpty) 'alt_text': altText,
        },
      );
      final data = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      final variants =
          ((data['url_variants'] ?? data['variants']) as Map?)
                  ?.cast<String, dynamic>() ??
              const {};
      return (variants['card'] ??
              variants['hero'] ??
              variants['thumb'] ??
              data['public_url'] ??
              '')
          .toString();
    });
  }

  @override
  Future<Result<void, AppFailure>> reorderVenueMedia({
    required String venueId,
    required List<String> mediaIds,
  }) async {
    if (_useFakeApi) return const Result.ok(null);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.put<dynamic>(
        '/admin/venues/$venueId/media/reorder',
        data: <String, dynamic>{'media_ids': mediaIds},
      );
    });
  }

  @override
  Future<Result<void, AppFailure>> setVenueCoverMedia({
    required String venueId,
    required String mediaId,
  }) async {
    if (_useFakeApi) {
      final cover = _fake.setVenueCoverMedia(venueId, mediaId);
      if (cover != null) {
        _ref.read(fakeApiProvider).updateFakeVenueCoverMedia(
              venueId,
              coverMedia: VenueMediaDto(
                id: cover.id,
                kind: cover.kind,
                thumbUrl: cover.thumbUrl,
                cardUrl: cover.cardUrl,
                heroUrl: cover.heroUrl,
                fullUrl: cover.fullUrl,
                blurhash: 'L6PZfSi_.AyE_3t7t7R**0o#DgR4',
                caption: cover.caption,
                sortOrder: cover.sortOrder,
                isCover: true,
              ),
            );
      }
      return const Result.ok(null);
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.post<dynamic>('/admin/venues/$venueId/media/$mediaId/cover');
    });
  }

  @override
  Future<Result<void, AppFailure>> deleteVenueMedia({
    required String venueId,
    required String mediaId,
  }) async {
    if (_useFakeApi) return const Result.ok(null);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.delete<dynamic>('/admin/venues/$venueId/media/$mediaId');
    });
  }

  @override
  Future<Result<String, AppFailure>> uploadAddonPhoto({
    required String addonId,
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
    String? altText,
  }) async {
    if (_useFakeApi) {
      return Result.ok('asset://${staffAddonCardAsset(addonId, addonName: fileName)}');
    }
    return _guard(() async {
      final uploader = _ref.read(presignedUploadServiceProvider);
      final uploaded = await uploader.uploadBytes(
        fileName: fileName,
        contentType: mimeType,
        bytes: bytes,
        purpose: 'addon_photo',
        multipartFallback: _multipartFallback(),
      );
      final item = uploaded.fold(ok: (v) => v, err: (f) => throw f);
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        '/admin/addons/$addonId/photo',
        data: <String, dynamic>{
          'storage_key': item.id,
          'purpose': 'addon_photo',
          if (altText != null && altText.isNotEmpty) 'alt_text': altText,
        },
      );
      final data = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      final variants =
          (data['url_variants'] as Map?)?.cast<String, dynamic>() ?? const {};
      return (variants['card'] ??
              variants['hero'] ??
              data['public_url'] ??
              item.publicUrl)
          .toString();
    });
  }

  @override
  Future<Result<String, AppFailure>> uploadGenericMedia({
    required String purpose,
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
    String? altText,
  }) async {
    if (_useFakeApi) {
      return Result.ok('uploaded://$fileName');
    }
    return _guard(() async {
      final uploader = _ref.read(presignedUploadServiceProvider);
      final uploaded = await uploader.uploadBytes(
        fileName: fileName,
        contentType: mimeType,
        bytes: bytes,
        purpose: purpose,
        multipartFallback: _multipartFallback(),
      );
      final item = uploaded.fold(ok: (v) => v, err: (f) => throw f);
      final completed = await completeGenericMedia(
        storageKey: item.id,
        purpose: purpose,
        altText: altText,
      );
      return completed.fold(
        ok: (url) => url.isNotEmpty ? url : item.publicUrl,
        err: (f) => throw f,
      );
    });
  }

  @override
  Future<Result<void, AppFailure>> verifyUserDocument({
    required String documentId,
    required bool verified,
    String? note,
  }) async {
    if (_useFakeApi) return const Result.ok(null);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      await client.patch<dynamic>(
        '/staff/documents/$documentId',
        data: <String, dynamic>{
          'verified': verified,
          if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        },
      );
    });
  }

  @override
  Future<Result<SmsPreviewDto, AppFailure>> previewBroadcastSms({
    required String title,
    required String message,
    bool optimizeWithAi = true,
  }) async {
    if (_useFakeApi) {
      return Result.ok(
        _fake.previewBroadcastSms(
          title: title,
          message: message,
          optimizeWithAi: optimizeWithAi,
        ),
      );
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        _v1(client, '/staff/notifications/sms-preview'),
        data: <String, dynamic>{
          'title': title.trim(),
          'message': message.trim(),
          'use_ai_condense': optimizeWithAi,
        },
      );
      final data = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      return SmsPreviewDto.fromJson(data);
    });
  }

  @override
  Future<Result<BroadcastRecord, AppFailure>> sendBroadcast({
    required String title,
    required String message,
    required BroadcastAudience audience,
    String? venueId,
    List<String> customPhones = const [],
    bool sendInApp = true,
    bool sendSms = true,
    bool optimizeSmsWithAi = true,
  }) async {
    if (_useFakeApi) {
      return Result.ok(
        _fake.sendBroadcast(
          title: title,
          message: message,
          audience: audience,
          venueId: venueId,
          customPhones: customPhones,
          sendInApp: sendInApp,
          sendSms: sendSms,
          optimizeSmsWithAi: optimizeSmsWithAi,
        ),
      );
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.post<dynamic>(
        _v1(client, '/staff/notifications/broadcast'),
        data: <String, dynamic>{
          'title': title.trim(),
          'message': message.trim(),
          'audience': audience.wireValue,
          if (venueId != null && venueId.isNotEmpty) 'venue_id': venueId,
          if (customPhones.isNotEmpty) 'custom_phones': customPhones,
          'send_in_app': sendInApp,
          'send_sms': sendSms,
          'use_ai_condense': optimizeSmsWithAi,
        },
      );
      final data = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      return BroadcastRecord.fromJson(data);
    });
  }

  @override
  Future<Result<List<BroadcastRecord>, AppFailure>> listBroadcasts() async {
    if (_useFakeApi) return Result.ok(_fake.broadcasts);
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>(
        _v1(client, '/staff/notifications/broadcasts'),
      );
      final raw = resp.data;
      final rawMap = raw is Map ? raw.cast<String, dynamic>() : null;
      final list = raw is List
          ? raw
          : (rawMap?['items'] as List?) ??
              (rawMap?['broadcasts'] as List?) ??
              const [];
      return [
        for (final row in list)
          if (row is Map)
            BroadcastRecord.fromJson(row.cast<String, dynamic>()),
      ];
    });
  }

  @override
  Future<Result<SmsQueueStatusDto, AppFailure>> getSmsQueueStatus() async {
    if (_useFakeApi) return Result.ok(_fake.getSmsQueueStatus());
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>(
        _v1(client, '/staff/notifications/sms-queue'),
      );
      final data = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      return SmsQueueStatusDto.fromJson(data);
    });
  }

  @override
  Future<Result<HodDirectoryDto, AppFailure>> getHodDirectory() async {
    if (_useFakeApi) return Result.ok(_fake.getHodDirectory());
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final resp = await client.get<dynamic>(
        _v1(client, '/staff/notifications/hod-directory'),
      );
      final data = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      return HodDirectoryDto.fromJson(data);
    });
  }

  @override
  Future<Result<HodDirectoryDto, AppFailure>> updateHodDirectory({
    required List<HodVenueEntryDto> venues,
    String? principalPhone,
    String? adminOfficePhone,
    List<String>? principalPhones,
    List<String>? managementPhones,
    List<DepartmentHodContactDto>? departmentHods,
  }) async {
    final effectivePrincipalPhones = principalPhones ??
        (principalPhone != null && principalPhone.trim().isNotEmpty
            ? <String>[principalPhone.trim()]
            : const <String>[]);
    final effectiveManagementPhones = managementPhones ??
        (adminOfficePhone != null && adminOfficePhone.trim().isNotEmpty
            ? <String>[adminOfficePhone.trim()]
            : const <String>[]);
    final effectivePrincipal = principalPhone ??
        (effectivePrincipalPhones.isNotEmpty
            ? effectivePrincipalPhones.first
            : null);
    final effectiveAdminOffice = adminOfficePhone ??
        (effectiveManagementPhones.isNotEmpty
            ? effectiveManagementPhones.first
            : null);

    if (_useFakeApi) {
      return Result.ok(
        _fake.updateHodDirectory(
          venues: venues,
          principalPhone: effectivePrincipal,
          adminOfficePhone: effectiveAdminOffice,
          principalPhones: effectivePrincipalPhones,
          managementPhones: effectiveManagementPhones,
          departmentHods: departmentHods,
        ),
      );
    }
    return _guard(() async {
      final client = _ref.read(dioProvider);
      final payload = HodDirectoryDto(
        venues: venues,
        principalPhone: effectivePrincipal,
        adminOfficePhone: effectiveAdminOffice,
        principalPhones: effectivePrincipalPhones,
        managementPhones: effectiveManagementPhones,
        departmentHods: departmentHods ?? const <DepartmentHodContactDto>[],
      ).toJson();
      final resp = await client.put<dynamic>(
        _v1(client, '/staff/notifications/hod-directory'),
        data: payload,
      );
      final data = (resp.data as Map?)?.cast<String, dynamic>() ?? const {};
      return HodDirectoryDto.fromJson(data);
    });
  }

  DynamicFormSchema _schemaFromJson(FormKey key, Map<String, dynamic> json) {
    final sectionsRaw = (json['sections'] as List?) ?? const [];
    return DynamicFormSchema(
      key: key,
      version: (json['version'] as num?)?.toInt() ?? 1,
      title: (json['title'] as String?) ?? 'Dynamic Form',
      sections: [
        for (final s in sectionsRaw)
          if (s is Map)
            DynamicFormSectionSchema(
              id: (s['id'] as String?) ?? 'sec-1',
              title: (s['title'] as String?) ?? 'Section',
              fields: [
                for (final f in (s['fields'] as List?) ?? const [])
                  if (f is Map)
                    DynamicFieldSchema(
                      key: (f['key'] as String?) ?? 'field',
                      type: DynamicFieldType.fromWire(
                        (f['type'] as String?) ?? 'text',
                      ),
                      label: (f['label'] as String?) ?? 'Field',
                      required: (f['required'] as bool?) ?? false,
                      helpText: f['help_text'] as String?,
                      mapsTo: f['maps_to'] as String?,
                    ),
              ],
            ),
      ],
    );
  }

  Map<String, dynamic> _schemaToJson(DynamicFormSchema schema) => {
        'version': schema.version,
        'title': schema.title,
        'sections': [
          for (final s in schema.sections)
            {
              'id': s.id,
              'title': s.title,
              'fields': [
                for (final f in s.fields)
                  {
                    'key': f.key,
                    'type': f.type.wireValue,
                    'label': f.label,
                    'required': f.required,
                    if (f.helpText != null) 'help_text': f.helpText,
                    if (f.mapsTo != null) 'maps_to': f.mapsTo,
                  },
              ],
            },
        ],
      };
}

class _FakeAdminStore {
  _FakeAdminStore() {
    _seed();
  }

  late List<ApprovalPolicySummary> _policies;
  late List<AdminVenueItem> _venues;
  late List<AdminFacilityItem> _facilities;
  late List<AdminAddonItem> _addons;
  late List<AdminRateCardItem> _rateCards;
  late List<AdminPricingRuleItem> _pricingRules;
  late BookingRulesConfig _bookingRules;
  late List<BlackoutItem> _blackouts;
  late Map<FormKey, DynamicFormSchema> _forms;
  late List<AdminCmsBlockItem> _cmsBlocks;
  late AdminContactConfig _contactConfig;
  late List<AdminNotificationTemplateItem> _notificationTemplates;
  late List<AdminUserAccount> _users;
  late AdminBrandingConfig _branding;
  late List<BroadcastRecord> _broadcasts;
  late List<SmsQueueItemDto> _smsQueue;
  int _sentTodayCount = 4;
  String? _principalPhone = '+919845011100';
  String? _adminOfficePhone = '+918028612445';
  List<String> _principalPhones = <String>['+919845011100'];
  List<String> _managementPhones = <String>['+918028612445'];
  List<DepartmentHodContactDto> _departmentHods = <DepartmentHodContactDto>[
    const DepartmentHodContactDto(
      departmentCode: 'CSE',
      label: 'CSE / CSC',
      hodName: 'Dr. Kavitha S.',
      hodPhone: '+919845011102',
      hodEmail: 'hod.cse@sjbit.edu.in',
    ),
    const DepartmentHodContactDto(
      departmentCode: 'ISE',
      label: 'ISE',
      hodName: 'Dr. Raghavendra M.',
      hodPhone: '+919845011103',
      hodEmail: 'hod.ise@sjbit.edu.in',
    ),
    const DepartmentHodContactDto(
      departmentCode: 'DEPT_SEMINAR',
      label: 'Dept Seminar',
      hodName: 'Dr. Suma Rao',
      hodPhone: '+919845011104',
      hodEmail: 'hod.dept@sjbit.edu.in',
    ),
    const DepartmentHodContactDto(
      departmentCode: 'MECH',
      label: 'Mechanical',
      hodName: 'Dr. Venkatesh N.',
      hodPhone: '+919845011105',
      hodEmail: 'hod.mech@sjbit.edu.in',
    ),
  ];
  static const List<SmsRoutingSummaryDto> _defaultRoutingSummary =
      <SmsRoutingSummaryDto>[
    SmsRoutingSummaryDto(
      ruleKey: 'all_venues',
      scopeLabel: 'All Venues (Bookings/Approvals)',
      recipientsLabel: 'Principal + College Management',
    ),
    SmsRoutingSummaryDto(
      ruleKey: 'dept_seminars',
      scopeLabel: 'CSC / ISE / Department Seminar Halls',
      recipientsLabel: 'Dept HOD + Principal + College Management',
      includesHod: true,
    ),
    SmsRoutingSummaryDto(
      ruleKey: 'major_venues',
      scopeLabel:
          'Main Auditorium / SJBIT Gallery / Open Ground / Indoor Stadium',
      recipientsLabel: 'Principal + College Management (No HOD)',
      excludesHodReason: 'Major campus venues bypass HODs',
    ),
    SmsRoutingSummaryDto(
      ruleKey: 'payment_refund',
      scopeLabel: 'Detailed Payment & Refund SMS',
      recipientsLabel: 'Principal + College Management ONLY',
      excludesHodReason: 'Strictly excludes HODs!',
    ),
  ];

  List<ApprovalPolicySummary> get policies => List.unmodifiable(_policies);
  List<AdminVenueItem> get venues => List.unmodifiable(_venues);
  List<AdminFacilityItem> get facilities => List.unmodifiable(_facilities);
  List<AdminAddonItem> get addons => List.unmodifiable(_addons);
  List<AdminRateCardItem> get rateCards => List.unmodifiable(_rateCards);
  List<AdminPricingRuleItem> get pricingRules =>
      List.unmodifiable(_pricingRules);
  BookingRulesConfig get bookingRules => _bookingRules;
  List<BlackoutItem> get blackouts => List.unmodifiable(_blackouts);
  List<AdminCmsBlockItem> get cmsBlocks => List.unmodifiable(_cmsBlocks);
  AdminContactConfig get contactConfig => _contactConfig;
  List<AdminNotificationTemplateItem> get notificationTemplates =>
      List.unmodifiable(_notificationTemplates);
  List<AdminUserAccount> get users => List.unmodifiable(_users);
  AdminBrandingConfig get branding => _branding;
  List<BroadcastRecord> get broadcasts => List.unmodifiable(_broadcasts);

  void _seed() {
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
            'Administration reviews documents and dates first, then forwards to the Principal for final approval.',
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
        description: 'Sent straight to the Principal for approval.',
        mode: ApprovalPolicyMode.anyOne,
        steps: [
          ApprovalPolicyStep(order: 1, role: 'principal'),
        ],
        rejectByAny: true,
        slaHours: 48,
        autoExpireHours: 120,
        paymentDeadlineHours: 24,
        usedByVenueCount: 1,
      ),
    ];

    const defaultDays = [
      VenueOperatingDayConfig(
        dayKey: 'mon',
        dayLabel: 'Monday',
        isOpen: true,
        openTime: '08:00',
        closeTime: '20:00',
      ),
      VenueOperatingDayConfig(
        dayKey: 'tue',
        dayLabel: 'Tuesday',
        isOpen: true,
        openTime: '08:00',
        closeTime: '20:00',
      ),
      VenueOperatingDayConfig(
        dayKey: 'wed',
        dayLabel: 'Wednesday',
        isOpen: true,
        openTime: '08:00',
        closeTime: '20:00',
      ),
      VenueOperatingDayConfig(
        dayKey: 'thu',
        dayLabel: 'Thursday',
        isOpen: true,
        openTime: '08:00',
        closeTime: '20:00',
      ),
      VenueOperatingDayConfig(
        dayKey: 'fri',
        dayLabel: 'Friday',
        isOpen: true,
        openTime: '08:00',
        closeTime: '20:00',
      ),
      VenueOperatingDayConfig(
        dayKey: 'sat',
        dayLabel: 'Saturday',
        isOpen: true,
        openTime: '08:00',
        closeTime: '20:00',
      ),
      VenueOperatingDayConfig(
        dayKey: 'sun',
        dayLabel: 'Sunday',
        isOpen: false,
        openTime: '09:00',
        closeTime: '17:00',
      ),
    ];

    const defaultOffers = [
      VenueAddonOffer(
        addonId: 'addon-chairs',
        name: 'Extra banquet chairs',
        unit: AddonUnit.piece,
        defaultPricePaise: 2500,
        enabled: true,
      ),
      VenueAddonOffer(
        addonId: 'addon-mic',
        name: 'Wireless handheld microphone',
        unit: AddonUnit.event,
        defaultPricePaise: 50000,
        enabled: true,
      ),
      VenueAddonOffer(
        addonId: 'addon-projector',
        name: 'HD LCD projector & screen',
        unit: AddonUnit.event,
        defaultPricePaise: 120000,
        enabled: true,
      ),
      VenueAddonOffer(
        addonId: 'addon-stream',
        name: 'Live streaming crew & switcher',
        unit: AddonUnit.event,
        defaultPricePaise: 450000,
        enabled: true,
      ),
    ];

    _venues = [
      const AdminVenueItem(
        id: 'ven-main-auditorium',
        slug: 'main-auditorium',
        name: 'Main Auditorium',
        category: 'auditorium',
        capacity: 1000,
        locationText: 'Academic Block A, Ground Floor',
        description:
            'Flagship 1,000-seat tiered auditorium with acoustic timber panelling, dual 4K projection, and backstage green rooms.',
        rulesText:
            'No food or beverages inside the tiered seating area. External sound engineers must coordinate 2 hours prior.',
        bookingMode: BookingMode.request,
        approvalPolicyId: 'pol-admin-then-principal',
        status: VenueStatus.active,
        bufferMinutes: 30,
        minLeadHours: 24,
        maxAdvanceDays: 30,
        maxDurationHours: 72,
        cleaningFeePaise: 200000,
        operatingDays: defaultDays,
        facilityIds: ['fac-ac', 'fac-stage', 'fac-mic', 'fac-wifi', 'fac-access'],
        media: [
          AdminVenueMediaItem(
            id: 'med-aud-1',
            kind: MediaKind.photo,
            thumbUrl: 'asset://assets/venues/main_auditorium@card.webp',
            cardUrl: 'asset://assets/venues/main_auditorium@card.webp',
            heroUrl: 'asset://assets/venues/main_auditorium@card.webp',
            fullUrl: 'asset://assets/venues/main_auditorium@card.webp',
            caption: 'Main Auditorium tiered seating from balcony view',
            altText: 'Main Auditorium interior with warm timber lighting',
            sortOrder: 1,
            isCover: true,
          ),
          AdminVenueMediaItem(
            id: 'med-aud-2',
            kind: MediaKind.floorplan,
            thumbUrl: 'asset://assets/venues/boardroom@card.webp',
            cardUrl: 'asset://assets/venues/boardroom@card.webp',
            heroUrl: 'asset://assets/venues/boardroom@card.webp',
            fullUrl: 'asset://assets/venues/boardroom@card.webp',
            caption: 'Seating plan & backstage green rooms',
            altText: 'Architectural floor plan of Main Auditorium',
            sortOrder: 2,
            isCover: false,
          ),
        ],
        addonOffers: defaultOffers,
        seatingLayoutsSummary: 'Theatre: 1,000 · VIP Front Row: 60',
        inFlightRequestsCount: 3,
        hourlyRatePaise: 650000,
        fullDayRatePaise: 5200000,
        publishedVersion: 4,
        departmentCode: 'ADMIN',
        hodName: 'Dr. Ramesh Rao',
        hodPhone: '+919845011101',
        hodEmail: 'dean.admin@sjbit.edu.in',
      ),
      const AdminVenueItem(
        id: 'ven-sjbit-gallery',
        slug: 'sjbit-gallery',
        name: 'SJBIT Gallery',
        category: 'gallery',
        capacity: 150,
        locationText: 'Central Atrium, First Floor',
        description:
            'Daylit exhibition gallery ideal for design showcases, press briefings, and academic receptions.',
        rulesText: 'Display easels only; no adhesives on stone walls.',
        bookingMode: BookingMode.request,
        approvalPolicyId: 'pol-standard',
        status: VenueStatus.active,
        bufferMinutes: 30,
        minLeadHours: 24,
        maxAdvanceDays: 30,
        maxDurationHours: 48,
        cleaningFeePaise: 100000,
        operatingDays: defaultDays,
        facilityIds: ['fac-ac', 'fac-wifi', 'fac-access'],
        media: [
          AdminVenueMediaItem(
            id: 'med-gal-1',
            kind: MediaKind.photo,
            thumbUrl: 'asset://assets/venues/gallery@card.webp',
            cardUrl: 'asset://assets/venues/gallery@card.webp',
            heroUrl: 'asset://assets/venues/gallery@card.webp',
            fullUrl: 'asset://assets/venues/gallery@card.webp',
            caption: 'North-lit exhibition hall',
            altText: 'SJBIT Gallery natural daylight interior',
            sortOrder: 1,
            isCover: true,
          ),
        ],
        addonOffers: defaultOffers,
        seatingLayoutsSummary: 'Exhibition: 150 · Reception: 120',
        inFlightRequestsCount: 1,
        hourlyRatePaise: 300000,
        halfDayRatePaise: 1400000,
        fullDayRatePaise: 2400000,
        publishedVersion: 2,
      ),
      const AdminVenueItem(
        id: 'ven-csc-seminar',
        slug: 'csc-seminar-hall',
        name: 'CSC Seminar Hall',
        category: 'seminar_hall',
        capacity: 120,
        locationText: 'Computer Science Block, Second Floor',
        description:
            'Tiered seminar room equipped for technical workshops, hackathons, and guest lectures.',
        rulesText: 'Restore lectern microphones to charging dock after event.',
        bookingMode: BookingMode.request,
        approvalPolicyId: 'pol-standard',
        status: VenueStatus.active,
        bufferMinutes: 30,
        minLeadHours: 24,
        maxAdvanceDays: 30,
        maxDurationHours: 24,
        cleaningFeePaise: 75000,
        operatingDays: defaultDays,
        facilityIds: ['fac-ac', 'fac-mic', 'fac-wifi'],
        media: [],
        addonOffers: defaultOffers,
        seatingLayoutsSummary: 'Classroom: 120',
        inFlightRequestsCount: 1,
        hourlyRatePaise: 220000,
        halfDayRatePaise: 1000000,
        fullDayRatePaise: 1800000,
        publishedVersion: 2,
        departmentCode: 'CSE',
        hodName: 'Dr. Kavitha S.',
        hodPhone: '+919845011102',
        hodEmail: 'hod.cse@sjbit.edu.in',
      ),
      const AdminVenueItem(
        id: 'ven-dept-seminar',
        slug: 'department-seminar-hall',
        name: 'Department Seminar Hall',
        category: 'seminar_hall',
        capacity: 60,
        locationText: 'Admin Wing, First Floor',
        description:
            'Compact seminar hall suited for training workshops and external guest briefings.',
        rulesText: 'Leave hall tidy after session.',
        bookingMode: BookingMode.instant,
        status: VenueStatus.active,
        bufferMinutes: 30,
        minLeadHours: 24,
        maxAdvanceDays: 30,
        maxDurationHours: 24,
        cleaningFeePaise: 50000,
        operatingDays: defaultDays,
        facilityIds: ['fac-ac', 'fac-wifi'],
        media: [],
        addonOffers: defaultOffers,
        seatingLayoutsSummary: 'Seminar: 60',
        hourlyRatePaise: 150000,
        halfDayRatePaise: 650000,
        fullDayRatePaise: 1100000,
      ),
      const AdminVenueItem(
        id: 'ven-indoor-stadium',
        slug: 'indoor-stadium',
        name: 'Indoor Stadium',
        category: 'sports',
        capacity: 800,
        locationText: 'Sports Complex, East Campus',
        description:
            'Maple-floored multi-sport arena suitable for inter-collegiate tournaments and convocations.',
        rulesText: 'Non-marking athletic footwear required on court surface.',
        bookingMode: BookingMode.request,
        approvalPolicyId: 'pol-principal-only',
        status: VenueStatus.active,
        bufferMinutes: 45,
        minLeadHours: 48,
        maxAdvanceDays: 30,
        maxDurationHours: 72,
        cleaningFeePaise: 250000,
        operatingDays: defaultDays,
        facilityIds: ['fac-stage', 'fac-access'],
        media: [],
        addonOffers: defaultOffers,
        seatingLayoutsSummary: 'Court + Stands: 800',
        inFlightRequestsCount: 2,
        hourlyRatePaise: 450000,
        halfDayRatePaise: 2200000,
        fullDayRatePaise: 3800000,
        publishedVersion: 3,
      ),
      const AdminVenueItem(
        id: 'ven-board-room',
        slug: 'board-room',
        name: 'Board Room',
        category: 'conference',
        capacity: 24,
        locationText: 'Executive Suite, Main Building',
        description:
            'Walnut-table executive conference room with 4K video conferencing bar.',
        rulesText: 'No external catering without prior desk approval.',
        bookingMode: BookingMode.instant,
        status: VenueStatus.active,
        bufferMinutes: 30,
        minLeadHours: 24,
        maxAdvanceDays: 30,
        maxDurationHours: 12,
        cleaningFeePaise: 30000,
        operatingDays: defaultDays,
        facilityIds: ['fac-ac', 'fac-wifi', 'fac-mic'],
        media: [],
        addonOffers: defaultOffers,
        seatingLayoutsSummary: 'Boardroom: 24',
        hourlyRatePaise: 120000,
        halfDayRatePaise: 500000,
        fullDayRatePaise: 850000,
      ),
    ];

    _facilities = const [
      AdminFacilityItem(
        id: 'fac-ac',
        name: 'Central air conditioning',
        iconKey: 'air_conditioning',
        description: 'Climate-controlled auditorium & hall HVAC.',
        sortOrder: 1,
        assignedVenueIds: [
          'ven-main-auditorium',
          'ven-sjbit-gallery',
          'ven-csc-seminar',
          'ven-dept-seminar',
          'ven-board-room',
        ],
        bookingUsageCount: 18,
      ),
      AdminFacilityItem(
        id: 'fac-stage',
        name: 'Raised stage & green rooms',
        iconKey: 'stage',
        description: 'Dedicated performance stage with side wings.',
        sortOrder: 2,
        assignedVenueIds: ['ven-main-auditorium', 'ven-indoor-stadium'],
        bookingUsageCount: 12,
      ),
      AdminFacilityItem(
        id: 'fac-mic',
        name: 'PA sound & lectern mic',
        iconKey: 'microphone',
        description: 'Built-in auditorium audio desk and wired podium mic.',
        sortOrder: 3,
        assignedVenueIds: ['ven-main-auditorium', 'ven-csc-seminar', 'ven-board-room'],
        bookingUsageCount: 14,
      ),
      AdminFacilityItem(
        id: 'fac-wifi',
        name: 'Campus gigabit Wi-Fi',
        iconKey: 'wifi',
        description: 'Dedicated guest SSID provisioned for event organisers.',
        sortOrder: 4,
        assignedVenueIds: [
          'ven-main-auditorium',
          'ven-sjbit-gallery',
          'ven-csc-seminar',
          'ven-dept-seminar',
          'ven-board-room',
        ],
        bookingUsageCount: 22,
      ),
      AdminFacilityItem(
        id: 'fac-access',
        name: 'Wheelchair step-free access',
        iconKey: 'wheelchair_access',
        description: 'Ramp, lift, and reserved accessible seating bays.',
        sortOrder: 5,
        assignedVenueIds: [
          'ven-main-auditorium',
          'ven-sjbit-gallery',
          'ven-indoor-stadium',
        ],
        bookingUsageCount: 9,
      ),
    ];

    _addons = const [
      AdminAddonItem(
        id: 'addon-chairs',
        name: 'Extra banquet chairs',
        description: 'Cushioned stacking chairs arranged per floorplan.',
        unit: AddonUnit.piece,
        unitPricePaise: 2500,
        minQuantity: 5,
        maxQuantity: 400,
        stock: 400,
        active: true,
        iconKey: 'chair',
        defaultTags: ['seating', 'auditorium'],
        assignedVenueIds: ['ven-main-auditorium', 'ven-sjbit-gallery'],
        bookingUsageCount: 15,
      ),
      AdminAddonItem(
        id: 'addon-tables',
        name: 'Registration & banquet tables',
        description: '6-foot covered tables for registration desks or catering.',
        unit: AddonUnit.piece,
        unitPricePaise: 15000,
        minQuantity: 1,
        maxQuantity: 60,
        stock: 60,
        active: true,
        iconKey: 'table',
        defaultTags: ['registration'],
        assignedVenueIds: ['ven-main-auditorium', 'ven-sjbit-gallery'],
        bookingUsageCount: 11,
      ),
      AdminAddonItem(
        id: 'addon-mic',
        name: 'Wireless handheld microphone',
        description: 'UHF diversity cordless mic with fresh batteries.',
        unit: AddonUnit.event,
        unitPricePaise: 50000,
        minQuantity: 1,
        maxQuantity: 8,
        stock: 8,
        active: true,
        iconKey: 'wireless_mic',
        defaultTags: ['audio'],
        assignedVenueIds: ['ven-main-auditorium', 'ven-csc-seminar'],
        bookingUsageCount: 19,
      ),
      AdminAddonItem(
        id: 'addon-projector',
        name: 'HD LCD projector & screen',
        description: 'Portable high-lumen projector with HDMI switcher.',
        unit: AddonUnit.event,
        unitPricePaise: 120000,
        minQuantity: 1,
        maxQuantity: 4,
        stock: 4,
        active: true,
        iconKey: 'projector',
        defaultTags: ['av'],
        assignedVenueIds: ['ven-csc-seminar', 'ven-dept-seminar'],
        bookingUsageCount: 8,
      ),
      AdminAddonItem(
        id: 'addon-stream',
        name: 'Live streaming crew & switcher',
        description: 'Dual-camera 1080p YouTube/Zoom broadcast operator team.',
        unit: AddonUnit.event,
        unitPricePaise: 450000,
        minQuantity: 1,
        maxQuantity: 2,
        stock: 2,
        active: true,
        iconKey: 'live_streaming',
        defaultTags: ['av', 'broadcast'],
        assignedVenueIds: ['ven-main-auditorium'],
        bookingUsageCount: 5,
      ),
    ];

    _rateCards = [
      for (final v in _venues) ...[
        AdminRateCardItem(
          id: 'rc-${v.id}-org',
          venueId: v.id,
          venueName: v.name,
          renterCategory: RenterCategory.externalOrganisation,
          hourlyPaise: v.hourlyRatePaise,
          halfDayPaise: v.halfDayRatePaise,
          fullDayPaise: v.fullDayRatePaise,
          cleaningFeePaise: 0,
        ),
        AdminRateCardItem(
          id: 'rc-${v.id}-ind',
          venueId: v.id,
          venueName: v.name,
          renterCategory: RenterCategory.externalIndividual,
          hourlyPaise: v.hourlyRatePaise,
          halfDayPaise: v.halfDayRatePaise,
          fullDayPaise: v.fullDayRatePaise,
          cleaningFeePaise: 0,
        ),
      ],
    ];

    _pricingRules = const [
      AdminPricingRuleItem(
        id: 'pr-weekend',
        name: 'Weekend surcharge',
        scope: 'global',
        type: 'surcharge',
        percentage: 15,
        plainSummary: 'Weekends (Saturday & Sunday): +15% on venue rental',
        isActive: true,
        priority: 10,
        weekendOnly: true,
      ),
      AdminPricingRuleItem(
        id: 'pr-multiday',
        name: 'Multi-day discount',
        scope: 'global',
        type: 'discount',
        percentage: 10,
        plainSummary: '10% off venue rental for bookings over 3 days',
        isActive: true,
        priority: 20,
        minDurationDays: 4,
      ),
    ];

    _bookingRules = const BookingRulesConfig(
      advanceWindowDays: 30,
      minLeadHours: 24,
      maxDurationHours: 72,
      holdMinutes: 15,
      paymentDeadlineHours: 24,
      defaultBufferMinutes: 30,
      operatingStartTime: '08:00',
      operatingEndTime: '20:00',
      sundayClosed: true,
    );

    _blackouts = const [
      BlackoutItem(
        id: 'blk-1',
        dateIso: '2026-01-26',
        reason: BlockReason.holiday,
        title: 'Republic Day — Campus Closed',
      ),
      BlackoutItem(
        id: 'blk-2',
        dateIso: '2026-05-15',
        reason: BlockReason.exam,
        title: 'VTU End-Semester Examinations',
        venueId: 'ven-main-auditorium',
        venueName: 'Main Auditorium',
      ),
    ];

    _forms = {
      FormKey.customiser: const DynamicFormSchema(
        key: FormKey.customiser,
        version: 3,
        title: 'Event Customiser Questions',
        sections: [
          DynamicFormSectionSchema(
            id: 'basics',
            title: 'Event needs',
            fields: [
              DynamicFieldSchema(
                key: 'attendees',
                type: DynamicFieldType.number,
                label: 'Expected guests',
                required: true,
                helpText: 'Helps match hall seating capacity.',
                mapsTo: 'attendees',
              ),
              DynamicFieldSchema(
                key: 'event_type',
                type: DynamicFieldType.singleChoice,
                label: 'Type of gathering',
                required: true,
                mapsTo: 'event_type',
                options: [
                  DynamicFieldOption(value: 'conference', label: 'Conference'),
                  DynamicFieldOption(value: 'cultural', label: 'Cultural'),
                  DynamicFieldOption(value: 'sports', label: 'Sports'),
                ],
              ),
              DynamicFieldSchema(
                key: 'needs_stage',
                type: DynamicFieldType.toggle,
                label: 'Need stage and audio team',
              ),
            ],
          ),
        ],
      ),
      FormKey.profile: const DynamicFormSchema(
        key: FormKey.profile,
        version: 2,
        title: 'Renter Profile Fields',
        sections: [
          DynamicFormSectionSchema(
            id: 'org',
            title: 'Organisation details',
            fields: [
              DynamicFieldSchema(
                key: 'organisation_name',
                type: DynamicFieldType.text,
                label: 'Organisation or club name',
                required: true,
                mapsTo: 'organisation_name',
              ),
              DynamicFieldSchema(
                key: 'gstin',
                type: DynamicFieldType.text,
                label: 'GSTIN (optional for tax invoice)',
                mapsTo: 'gstin',
              ),
            ],
          ),
        ],
      ),
    };

    _cmsBlocks = const [
      AdminCmsBlockItem(
        key: 'cancellation_policy',
        title: 'Cancellation & Refund Policy',
        category: 'Policies',
        bodyHtml:
            'Cancellations made at least 7 days prior receive a 100% refund of rental and add-on charges. Cancellations between 48 hours and 7 days receive 50%.',
        note: 'Placeholder institutional defaults — adjustable anytime in Super Admin.',
        publishedVersion: 3,
        hasDraft: false,
        lastChangedBy: 'Priya Nair',
        lastChangedRelative: '2 days ago',
      ),
      AdminCmsBlockItem(
        key: 'terms',
        title: 'Terms of Venue Use',
        category: 'Policies',
        bodyHtml:
            'All external events must conclude by 8:00 pm IST and adhere to campus safety, noise, and fire-exit guidelines.',
        publishedVersion: 2,
        hasDraft: false,
        lastChangedBy: 'Priya Nair',
        lastChangedRelative: '5 days ago',
      ),
      AdminCmsBlockItem(
        key: 'privacy',
        title: 'Privacy Notice',
        category: 'Policies',
        bodyHtml:
            'SJB Institute of Technology collects contact and GST billing details solely to process venue requests and tax invoices.',
        publishedVersion: 1,
        hasDraft: false,
        lastChangedBy: 'Super Admin',
        lastChangedRelative: '1 week ago',
      ),
      AdminCmsBlockItem(
        key: 'faqs',
        title: 'Frequently Asked Questions',
        category: 'Help',
        bodyHtml: 'Answers to common external renter questions.',
        publishedVersion: 4,
        hasDraft: false,
        lastChangedBy: 'Priya Nair',
        lastChangedRelative: 'Yesterday',
        faqs: [
          (
            group: 'Bookings',
            question: 'How far in advance can I book a hall?',
            answer:
                'External bookings open 30 days ahead and require at least 24 hours notice.',
          ),
          (
            group: 'Payments',
            question: 'When is the security deposit refunded?',
            answer:
                'Deposits are eligible for release 72 hours after event completion.',
          ),
        ],
      ),
      AdminCmsBlockItem(
        key: 'banners',
        title: 'Explore Hero Banners',
        category: 'Discovery',
        bodyHtml: 'Seasonal campus venue highlights shown on App A Explore.',
        publishedVersion: 2,
        hasDraft: false,
        lastChangedBy: 'Priya Nair',
        lastChangedRelative: '3 days ago',
        banners: [
          (
            id: 'banner-main-auditorium',
            title: 'Host at the SJB Auditorium',
            subtitle: '1,000 seats, acoustic stage, full broadcast support',
            linkUrl: '/venues/main-auditorium',
            imageUrl: null,
            active: true,
          ),
        ],
      ),
      AdminCmsBlockItem(
        key: 'onboarding',
        title: 'Renter Onboarding Steps',
        category: 'Help',
        bodyHtml: '',
        publishedVersion: 1,
        hasDraft: false,
        lastChangedBy: 'Priya Nair',
        lastChangedRelative: '1 week ago',
        onboardingSteps: [
          (
            numeral: '01',
            title: 'Explore',
            line: 'Browse verified campus halls with live pricing and availability.',
          ),
          (
            numeral: '02',
            title: 'Customise',
            line: 'Describe your event or pick facilities and add-ons tailored to your guest count.',
          ),
          (
            numeral: '03',
            title: 'Book',
            line: 'Request approval or confirm instantly, pay securely, and receive your QR pass.',
          ),
        ],
      ),
      AdminCmsBlockItem(
        key: 'empty_states',
        title: 'Empty State Messages',
        category: 'Help',
        bodyHtml: '',
        publishedVersion: 1,
        hasDraft: false,
        lastChangedBy: 'Priya Nair',
        lastChangedRelative: '1 week ago',
        emptyStates: {
          'bookings_upcoming':
              'No upcoming events scheduled yet. Explore our campus venues to begin a reservation.',
          'bookings_pending':
              'All booking requests have been processed. Your new requests will appear here.',
          'favourites':
              'Save venues you revisit often so they stay one tap away.',
          'search_results':
              'No venues matched those filters. Try widening the capacity or date window.',
          'reviews': 'No published reviews for this venue yet.',
        },
      ),
    ];

    _contactConfig = const AdminContactConfig(
      phones: ['+91 80 2861 2445', '+91 98450 22334'],
      email: 'venues@sjbit.edu.in',
      callbackHours: 'Monday to Saturday, 9:00 am – 5:00 pm IST',
      meetingLinkTemplate: 'https://meet.sjbit.local/venue-desk',
      autoReplyText:
          'Thank you for contacting SJB Venue Hub. Our administration office will call you back during working hours.',
      slots: [
        MeetingSlotItem(
          id: 'slot-mon',
          dayOfWeek: 'Monday',
          startTime: '10:30',
          endTime: '12:30',
          capacity: 4,
          isActive: true,
        ),
        MeetingSlotItem(
          id: 'slot-thu',
          dayOfWeek: 'Thursday',
          startTime: '14:30',
          endTime: '16:30',
          capacity: 4,
          isActive: true,
        ),
      ],
      callbacks: [
        CallbackRequestItem(
          id: 'cb-1',
          renterName: 'Meera Kulkarni (Rotary Club)',
          phone: '+91 98450 12345',
          preferredWindow: '11:00 am – 1:00 pm IST',
          topic: 'Stage lighting & VIP parking for 600 guests',
          status: 'pending',
          createdAtLabel: '2 hours ago',
        ),
      ],
    );

    _notificationTemplates = [
      for (final ev in NotificationEvent.values) ...[
        AdminNotificationTemplateItem(
          id: 'nt-${ev.wireValue}-email',
          event: ev,
          channel: 'email',
          subject: _defaultSubject(ev),
          body:
              'Dear {{renter_name}}, update regarding {{venue_name}} ({{reference_code}}): status is now ${_prettyEvent(ev)}. Amount: {{amount_inr}}.',
          isActive: true,
          variables: const [
            'renter_name',
            'venue_name',
            'reference_code',
            'event_date',
            'amount_inr',
          ],
        ),
        AdminNotificationTemplateItem(
          id: 'nt-${ev.wireValue}-sms',
          event: ev,
          channel: 'sms',
          subject: 'SMS',
          body:
              'SJBIT Venue Hub: {{reference_code}} for {{venue_name}} - ${_prettyEvent(ev)}. Amt {{amount_inr}}.',
          isActive: ev == NotificationEvent.approvedPayNow ||
              ev == NotificationEvent.paymentReceived ||
              ev == NotificationEvent.reminder24h,
          dltTemplateId: '11071690000000${ev.index.toString().padLeft(2, '0')}',
          variables: const [
            'venue_name',
            'reference_code',
            'amount_inr',
          ],
        ),
      ],
    ];

    _users = const [
      AdminUserAccount(
        id: 'usr-renter-001',
        name: 'Meera Kulkarni',
        email: 'renter.org@example.com',
        phone: '+919845012345',
        roleType: UserRoleType.renter,
        isVerified: true,
        isBlocked: false,
        organisationName: 'Rotary Club of Kengeri',
        bookingsCount: 4,
        documents: [
          UserDocumentItem(
            id: 'doc-1',
            kind: DocumentKind.orgLetter,
            fileName: 'rotary_authorisation_letter.pdf',
            status: DocumentStatus.verified,
          ),
          UserDocumentItem(
            id: 'doc-2',
            kind: DocumentKind.gstCertificate,
            fileName: 'rotary_gstin_29.pdf',
            status: DocumentStatus.pending,
          ),
        ],
      ),
      AdminUserAccount(
        id: 'usr-renter-002',
        name: 'Karthik Gowda',
        email: 'renter.person@example.com',
        phone: '+919900112233',
        roleType: UserRoleType.renter,
        isVerified: true,
        isBlocked: false,
        bookingsCount: 2,
      ),
      AdminUserAccount(
        id: 'usr-staff-principal',
        name: 'Dr. Mahendra Prashanth',
        email: 'principal@sjbit.edu.in',
        phone: '+919845011100',
        roleType: UserRoleType.staff,
        isVerified: true,
        isBlocked: false,
        designation: 'Principal',
        departmentCode: 'ADMIN',
        staffRole: StaffRoleName.principal,
        smsRoutingRoles: ['principal'],
      ),
      AdminUserAccount(
        id: 'usr-staff-mgmt',
        name: 'College Management Office',
        email: 'management@sjbit.edu.in',
        phone: '+918028612445',
        roleType: UserRoleType.staff,
        isVerified: true,
        isBlocked: false,
        designation: 'College Management',
        departmentCode: 'ADMIN',
        staffRole: StaffRoleName.administration,
        smsRoutingRoles: ['management'],
      ),
      AdminUserAccount(
        id: 'usr-staff-hod-cse',
        name: 'Dr. Kavitha S.',
        email: 'hod.cse@sjbit.edu.in',
        phone: '+919845011102',
        roleType: UserRoleType.staff,
        isVerified: true,
        isBlocked: false,
        designation: 'CSE HOD',
        departmentCode: 'CSE',
        staffRole: StaffRoleName.venueCoordinator,
        smsRoutingRoles: ['hod'],
      ),
      AdminUserAccount(
        id: 'usr-staff-hod-ise',
        name: 'Dr. Raghavendra M.',
        email: 'hod.ise@sjbit.edu.in',
        phone: '+919845011103',
        roleType: UserRoleType.staff,
        isVerified: true,
        isBlocked: false,
        designation: 'ISE HOD',
        departmentCode: 'ISE',
        staffRole: StaffRoleName.venueCoordinator,
        smsRoutingRoles: ['hod'],
      ),
      AdminUserAccount(
        id: 'usr-staff-hod-mech',
        name: 'Dr. Venkatesh N.',
        email: 'hod.mech@sjbit.edu.in',
        phone: '+919845011105',
        roleType: UserRoleType.staff,
        isVerified: true,
        isBlocked: false,
        designation: 'Mechanical HOD',
        departmentCode: 'MECH',
        staffRole: StaffRoleName.venueCoordinator,
        smsRoutingRoles: ['hod'],
      ),
      AdminUserAccount(
        id: 'usr-staff-finance',
        name: 'Ramesh Bhat',
        email: 'finance@sjbit.edu.in',
        phone: '+918028612447',
        roleType: UserRoleType.staff,
        isVerified: true,
        isBlocked: false,
        designation: 'Finance Officer',
        departmentCode: 'ADMIN',
        staffRole: StaffRoleName.finance,
      ),
      AdminUserAccount(
        id: 'usr-staff-coord',
        name: 'Ananya Rao',
        email: 'coordinator@sjbit.edu.in',
        phone: '+918028612448',
        roleType: UserRoleType.staff,
        isVerified: true,
        isBlocked: false,
        designation: 'Venue Coordinator',
        staffRole: StaffRoleName.venueCoordinator,
        assignedVenueIds: ['ven-csc-seminar'],
      ),
    ];

    _branding = const AdminBrandingConfig(
      institutionName: 'SJB Institute of Technology',
      shortName: 'SJBIT',
      address:
          'No. 67, BGS Health & Education City, Uttarahalli Road, Kengeri, Bengaluru 560060',
      gstHeader: 'GST Tax Invoice — SJB Venue Hub',
      gstFooter:
          'Default tax details pending confirmation with the college accounts office.',
      invoiceHeaderText:
          'SJB Institute of Technology · Campus Venue Office',
      accentPaletteKey: 'brass',
    );

    final now = DateTime.now().toUtc();
    _broadcasts = [
      BroadcastRecord(
        id: 'bc-001',
        title: 'Convocation Week Hall Readiness',
        message:
            'All department HODs are requested to keep seminar halls clear from 8:00 AM on Saturday for NAAC inspection.',
        audience: BroadcastAudience.allHods.wireValue,
        audienceLabel: 'All Department HODs',
        smsBody:
            'SJBIT Principal: Keep seminar halls clear from 8 AM Sat for NAAC inspection.',
        inAppSentCount: 12,
        smsQueuedCount: 4,
        createdByName: 'Dr. Mahendra Prashanth (Principal)',
        createdAtUtc: now.subtract(const Duration(hours: 3)),
      ),
    ];

    _smsQueue = [
      SmsQueueItemDto(
        id: 'sms-q-1',
        recipientLabel: 'CSE HOD',
        phone: '+919845011102',
        message:
            'SJBIT Principal: Keep seminar halls clear from 8 AM Sat for NAAC inspection.',
        charCount: 77,
        status: 'sent',
        createdAtUtc: now.subtract(const Duration(hours: 3)),
        sentAtUtc: now.subtract(const Duration(hours: 2, minutes: 59)),
      ),
      SmsQueueItemDto(
        id: 'sms-q-2',
        recipientLabel: 'ADMIN HOD',
        phone: '+919845011101',
        message:
            'SJBIT Principal: Keep seminar halls clear from 8 AM Sat for NAAC inspection.',
        charCount: 77,
        status: 'sent',
        createdAtUtc: now.subtract(const Duration(hours: 3)),
        sentAtUtc: now.subtract(const Duration(hours: 2, minutes: 58)),
      ),
    ];
  }

  static String _prettyEvent(NotificationEvent ev) =>
      ev.wireValue.replaceAll('_', ' ');

  static String _defaultSubject(NotificationEvent ev) => switch (ev) {
        NotificationEvent.bookingRequested =>
          'Request received: {{venue_name}} ({{reference_code}})',
        NotificationEvent.approvedPayNow =>
          'Approved — please complete payment for {{venue_name}}',
        NotificationEvent.paymentReceived =>
          'Confirmed & Tax Invoice ready ({{reference_code}})',
        _ => 'SJB Venue Hub: ${_prettyEvent(ev)} ({{reference_code}})',
      };

  void insertCreatedVenue(
    AdminVenueItem venue, {
    required int hourlyPaise,
    required int halfDayPaise,
    required int fullDayPaise,
  }) {
    _venues = [..._venues, venue];
    int scaleIndividual(int value) =>
        value <= 0 ? 0 : ((value * 9) ~/ 10);
    _rateCards = [
      ..._rateCards,
      AdminRateCardItem(
        id: 'rc-${venue.id}-org',
        venueId: venue.id,
        venueName: venue.name,
        renterCategory: RenterCategory.externalOrganisation,
        hourlyPaise: hourlyPaise,
        halfDayPaise: halfDayPaise,
        fullDayPaise: fullDayPaise,
        cleaningFeePaise: venue.cleaningFeePaise,
      ),
      AdminRateCardItem(
        id: 'rc-${venue.id}-ind',
        venueId: venue.id,
        venueName: venue.name,
        renterCategory: RenterCategory.externalIndividual,
        hourlyPaise: scaleIndividual(hourlyPaise),
        halfDayPaise: scaleIndividual(halfDayPaise),
        fullDayPaise: scaleIndividual(fullDayPaise),
        cleaningFeePaise: venue.cleaningFeePaise,
      ),
    ];
  }

  void addVenueMedia(String venueId, AdminVenueMediaItem item) {
    _venues = [
      for (final v in _venues)
        if (v.id == venueId)
          v.copyWith(
            media: [
              if (item.isCover)
                for (final existing in v.media)
                  existing.copyWith(isCover: false)
              else
                ...v.media,
              item,
            ],
          )
        else
          v,
    ];
  }

  AdminVenueMediaItem? setVenueCoverMedia(String venueId, String mediaId) {
    AdminVenueMediaItem? chosen;
    _venues = [
      for (final v in _venues)
        if (v.id == venueId)
          v.copyWith(
            media: [
              for (final existing in v.media)
                if (existing.id == mediaId)
                  (chosen = existing.copyWith(isCover: true))
                else
                  existing.copyWith(isCover: false),
            ],
          )
        else
          v,
    ];
    return chosen;
  }

  AdminVenueItem saveVenueDraft(AdminVenueItem venue) {
    final updated = venue.copyWith(
      hasPendingDraft: true,
      lastChangedBy: 'You',
      lastChangedRelative: 'Just now',
    );
    _venues = [
      for (final v in _venues)
        if (v.id == venue.id) updated else v,
    ];
    return updated;
  }

  AdminVenueItem publishVenue(String venueId, {required String changeNote}) {
    late AdminVenueItem result;
    _venues = [
      for (final v in _venues)
        if (v.id == venueId)
          result = v.copyWith(
            publishedVersion: v.publishedVersion + 1,
            hasPendingDraft: false,
            lastChangedBy: 'You',
            lastChangedRelative: 'Just now',
          )
        else
          v,
    ];
    return result;
  }

  List<VersionHistoryEntry> venueVersions(String venueId) {
    final v = _venues.firstWhere((e) => e.id == venueId);
    return [
      VersionHistoryEntry(
        version: v.publishedVersion,
        status: VersionedDocStatus.published,
        actorName: v.lastChangedBy,
        createdAtLabel: v.lastChangedRelative,
        note: 'Current published configuration',
      ),
      if (v.publishedVersion > 1)
        VersionHistoryEntry(
          version: v.publishedVersion - 1,
          status: VersionedDocStatus.archived,
          actorName: 'Priya Nair',
          createdAtLabel: '5 days ago',
          note: 'Updated operating hours and cleaning fee',
        ),
    ];
  }

  String deleteOrArchiveVenue(String venueId) {
    final target = _venues.where((v) => v.id == venueId).firstOrNull;
    if (target == null) return 'Venue removed.';
    _venues = _venues.where((v) => v.id != venueId).toList();
    _rateCards = _rateCards.where((rc) => rc.venueId != venueId).toList();
    return '${target.name} deleted.';
  }

  AdminVenueItem restoreVenueVersion(String venueId, int version) {
    return publishVenue(venueId, changeNote: 'Restored version $version');
  }

  AdminVenueItem updateBookingMode({
    required String venueId,
    required BookingMode mode,
    String? approvalPolicyId,
  }) {
    late AdminVenueItem result;
    _venues = [
      for (final v in _venues)
        if (v.id == venueId)
          result = v.copyWith(
            bookingMode: mode,
            approvalPolicyId:
                mode == BookingMode.instant ? null : approvalPolicyId,
            clearApprovalPolicy: mode == BookingMode.instant,
            lastChangedBy: 'You',
            lastChangedRelative: 'Just now',
          )
        else
          v,
    ];
    return result;
  }

  ApprovalPolicySummary addPolicy(ApprovalPolicySummary policy) {
    final created = policy.copyWith(
      id: 'pol-${DateTime.now().millisecondsSinceEpoch}',
    );
    _policies = [..._policies, created];
    return created;
  }

  AdminFacilityItem saveFacility(AdminFacilityItem f) {
    if (f.id.startsWith('new-')) {
      final created = AdminFacilityItem(
        id: 'fac-${_facilities.length + 1}',
        name: f.name,
        iconKey: f.iconKey,
        description: f.description,
        sortOrder: _facilities.length + 1,
        assignedVenueIds: f.assignedVenueIds,
      );
      _facilities = [..._facilities, created];
      return created;
    }
    _facilities = [
      for (final item in _facilities)
        if (item.id == f.id) f else item,
    ];
    return f;
  }

  String deleteOrArchiveFacility(String id) {
    final target = _facilities.firstWhere((f) => f.id == id);
    if (target.bookingUsageCount > 0) {
      _facilities = [
        for (final f in _facilities)
          if (f.id == id) f.copyWith(isArchived: true) else f,
      ];
      return 'Used by ${target.bookingUsageCount} bookings, so it has been archived instead.';
    }
    _facilities = _facilities.where((f) => f.id != id).toList();
    return 'Facility deleted.';
  }

  AdminAddonItem saveAddon(AdminAddonItem addon) {
    if (addon.id.startsWith('new-')) {
      final created = AdminAddonItem(
        id: 'addon-${_addons.length + 1}',
        name: addon.name,
        description: addon.description,
        unit: addon.unit,
        unitPricePaise: addon.unitPricePaise,
        minQuantity: addon.minQuantity,
        maxQuantity: addon.maxQuantity,
        stock: addon.stock,
        active: addon.active,
        iconKey: addon.iconKey,
        defaultTags: addon.defaultTags,
        assignedVenueIds: addon.assignedVenueIds,
      );
      _addons = [..._addons, created];
      return created;
    }
    _addons = [
      for (final item in _addons)
        if (item.id == addon.id) addon else item,
    ];
    return addon;
  }

  String deleteOrArchiveAddon(String id) {
    final target = _addons.firstWhere((a) => a.id == id);
    if (target.bookingUsageCount > 0) {
      _addons = [
        for (final a in _addons)
          if (a.id == id) a.copyWith(active: false) else a,
      ];
      return 'Used by ${target.bookingUsageCount} bookings, so it has been archived instead.';
    }
    _addons = _addons.where((a) => a.id != id).toList();
    return 'Add-on deleted.';
  }

  List<AdminRateCardItem> saveRateCards(List<AdminRateCardItem> cards) {
    final prevById = {for (final c in _rateCards) c.id: c};
    final mirroredByVenue = <String, ({int half, int full})>{};
    for (final c in cards) {
      final prev = prevById[c.id];
      if (prev != null &&
          (prev.halfDayPaise != c.halfDayPaise ||
              prev.fullDayPaise != c.fullDayPaise)) {
        mirroredByVenue[c.venueId] = (
          half: c.halfDayPaise,
          full: c.fullDayPaise,
        );
      }
    }
    _rateCards = [
      for (final c in cards)
        if (mirroredByVenue.containsKey(c.venueId))
          c.copyWith(
            halfDayPaise: mirroredByVenue[c.venueId]!.half,
            fullDayPaise: mirroredByVenue[c.venueId]!.full,
            cleaningFeePaise: 0,
          )
        else
          c.copyWith(cleaningFeePaise: 0),
    ];
    // Also keep fake venue summaries synced so Venues & Pricing never diverge.
    _venues = [
      for (final v in _venues)
        if (mirroredByVenue.containsKey(v.id))
          v.copyWith(
            halfDayRatePaise: mirroredByVenue[v.id]!.half,
            fullDayRatePaise: mirroredByVenue[v.id]!.full,
            cleaningFeePaise: 0,
          )
        else
          v,
    ];
    return _rateCards;
  }

  AdminPricingRuleItem savePricingRule(AdminPricingRuleItem rule) {
    if (rule.id.startsWith('new-')) {
      final created = AdminPricingRuleItem(
        id: 'pr-${_pricingRules.length + 1}',
        name: rule.name,
        scope: rule.scope,
        type: rule.type,
        percentage: rule.percentage,
        plainSummary: rule.plainSummary,
        isActive: rule.isActive,
        priority: rule.priority,
      );
      _pricingRules = [..._pricingRules, created];
      return created;
    }
    _pricingRules = [
      for (final r in _pricingRules)
        if (r.id == rule.id) rule else r,
    ];
    return rule;
  }

  SimulatedPriceQuote simulateQuote({
    required String venueId,
    required RenterCategory renterCategory,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required Map<String, int> addonQuantities,
  }) {
    final card = _rateCards.firstWhere(
      (c) => c.venueId == venueId && c.renterCategory == renterCategory,
      orElse: () => _rateCards.first,
    );
    final durationHours =
        endsAtUtc.difference(startsAtUtc).inMinutes / 60.0;
    final istStart = toIstWallClock(startsAtUtc);
    final isWeekend = istStart.weekday == DateTime.saturday ||
        istStart.weekday == DateTime.sunday;

    int baseRentalPaise;
    String rateLabel;
    if (renterCategory == RenterCategory.internal) {
      baseRentalPaise = 0;
      rateLabel = 'Internal booking (waived)';
    } else if (durationHours <= 6) {
      baseRentalPaise = card.halfDayPaise;
      rateLabel = 'Half-day block (up to 6 hrs)';
    } else {
      baseRentalPaise = card.fullDayPaise;
      rateLabel = 'Full-day block';
    }

    final weekendRule = _pricingRules
        .where((r) => r.isActive && r.weekendOnly)
        .firstOrNull;
    final weekendSurchargePaise =
        isWeekend && weekendRule != null && baseRentalPaise > 0
            ? (baseRentalPaise * weekendRule.percentage) ~/ 100
            : 0;

    final lines = <SimulatedPriceLine>[
      SimulatedPriceLine(
        label: '${card.venueName} — $rateLabel',
        amountPaise: baseRentalPaise,
        subtitle: 'SAC 997212',
      ),
      if (weekendSurchargePaise > 0)
        SimulatedPriceLine(
          label: 'Weekend surcharge (+${weekendRule!.percentage}%)',
          amountPaise: weekendSurchargePaise,
          subtitle: 'Saturday/Sunday campus rate',
        ),
    ];

    var addonsPaise = 0;
    for (final entry in addonQuantities.entries) {
      if (entry.value <= 0) continue;
      final addon = _addons.where((a) => a.id == entry.key).firstOrNull;
      if (addon == null) continue;
      final amt = addon.unitPricePaise * entry.value;
      addonsPaise += amt;
      lines.add(
        SimulatedPriceLine(
          label: '${addon.name} × ${entry.value}',
          amountPaise: amt,
          subtitle: 'SAC 997319',
        ),
      );
    }

    const cleaning = 0;
    final taxableSubtotal =
        baseRentalPaise + weekendSurchargePaise + addonsPaise + cleaning;
    // Exact 18% GST rounded to nearest rupee on total per contract §8
    final rawGstPaise = (taxableSubtotal * 18) ~/ 100;
    final roundedGstPaise = ((rawGstPaise + 50) ~/ 100) * 100;
    final cgst = roundedGstPaise ~/ 2;
    final sgst = roundedGstPaise - cgst;
    final deposit = renterCategory == RenterCategory.internal ? 0 : 500000;
    final total = taxableSubtotal + roundedGstPaise + deposit;

    lines.add(
      SimulatedPriceLine(
        label: 'GST (9% CGST + 9% SGST)',
        amountPaise: roundedGstPaise,
        subtitle: 'Karnataka intra-state (29)',
      ),
    );

    return SimulatedPriceQuote(
      lines: lines,
      taxableSubtotalPaise: taxableSubtotal,
      gstPaise: roundedGstPaise,
      cgstPaise: cgst,
      sgstPaise: sgst,
      depositPaise: deposit,
      totalPayablePaise: total,
      taxNote: 'Taxable subtotal ${formatInrFromPaise(taxableSubtotal)} + 18% GST '
          '(rounded to nearest rupee). Security deposit is untaxed & refundable.',
    );
  }

  BookingRulesConfig saveBookingRules(BookingRulesConfig rules) {
    return _bookingRules = rules;
  }

  BlackoutItem createBlackout(BlackoutItem item) {
    final created = BlackoutItem(
      id: 'blk-${_blackouts.length + 1}',
      dateIso: item.dateIso,
      reason: item.reason,
      title: item.title,
      venueId: item.venueId,
      venueName: item.venueName,
    );
    _blackouts = [..._blackouts, created];
    return created;
  }

  void deleteBlackout(String id) {
    _blackouts = _blackouts.where((b) => b.id != id).toList();
  }

  DynamicFormSchema getForm(FormKey key) => _forms[key]!;

  DynamicFormSchema saveFormDraft(FormKey key, DynamicFormSchema schema) {
    _forms[key] = schema;
    return schema;
  }

  AdminCmsBlockItem saveCmsDraft(AdminCmsBlockItem block) {
    final updated = block.copyWith(
      hasDraft: true,
      lastChangedBy: 'You',
      lastChangedRelative: 'Just now',
    );
    _cmsBlocks = [
      for (final b in _cmsBlocks)
        if (b.key == block.key) updated else b,
    ];
    return updated;
  }

  AdminCmsBlockItem publishCms(String key) {
    late AdminCmsBlockItem result;
    _cmsBlocks = [
      for (final b in _cmsBlocks)
        if (b.key == key)
          result = b.copyWith(
            publishedVersion: b.publishedVersion + 1,
            hasDraft: false,
            lastChangedBy: 'You',
            lastChangedRelative: 'Just now',
          )
        else
          b,
    ];
    return result;
  }

  List<VersionHistoryEntry> cmsVersions(String key) {
    final b = _cmsBlocks.firstWhere((e) => e.key == key);
    return [
      VersionHistoryEntry(
        version: b.publishedVersion,
        status: VersionedDocStatus.published,
        actorName: b.lastChangedBy,
        createdAtLabel: b.lastChangedRelative,
        note: 'Published version',
      ),
      if (b.publishedVersion > 1)
        VersionHistoryEntry(
          version: b.publishedVersion - 1,
          status: VersionedDocStatus.archived,
          actorName: 'Priya Nair',
          createdAtLabel: '1 week ago',
          note: 'Previous revision',
        ),
    ];
  }

  AdminCmsBlockItem restoreCmsVersion(String key, int version) =>
      publishCms(key);

  AdminContactConfig saveContact(AdminContactConfig config) {
    return _contactConfig = config;
  }

  CallbackRequestItem markCallbackCalled(String callbackId, String note) {
    late CallbackRequestItem updated;
    _contactConfig = _contactConfig.copyWith(
      callbacks: [
        for (final cb in _contactConfig.callbacks)
          if (cb.id == callbackId)
            updated = cb.copyWith(status: 'completed', staffNote: note)
          else
            cb,
      ],
    );
    return updated;
  }

  AdminNotificationTemplateItem saveNotificationTemplate(
    AdminNotificationTemplateItem template,
  ) {
    _notificationTemplates = [
      for (final t in _notificationTemplates)
        if (t.id == template.id) template else t,
    ];
    return template;
  }

  void _syncFakeStaffSmsRouting({
    required AdminUserAccount? previous,
    required AdminUserAccount current,
  }) {
    if (current.roleType != UserRoleType.staff) return;
    final oldPhone = (previous?.phone ?? '').trim();
    final newPhone = current.phone.trim();
    final oldRoles = previous?.smsRoutingRoles.toSet() ?? <String>{};
    final newRoles = current.isBlocked
        ? <String>{}
        : current.smsRoutingRoles.toSet();

    List<String> syncList(List<String> list, String roleKey) {
      final out = List<String>.from(list);
      if (oldRoles.contains(roleKey) &&
          oldPhone.isNotEmpty &&
          (!newRoles.contains(roleKey) || oldPhone != newPhone)) {
        out.removeWhere((p) => p == oldPhone);
      }
      if (newRoles.contains(roleKey) && newPhone.isNotEmpty) {
        out
          ..removeWhere((p) => p == newPhone)
          ..insert(0, newPhone);
      }
      return out;
    }

    if (oldRoles.contains('principal') || newRoles.contains('principal')) {
      _principalPhones = syncList(_principalPhones, 'principal');
      _principalPhone =
          _principalPhones.isNotEmpty ? _principalPhones.first : null;
    }
    if (oldRoles.contains('management') || newRoles.contains('management')) {
      _managementPhones = syncList(_managementPhones, 'management');
      _adminOfficePhone =
          _managementPhones.isNotEmpty ? _managementPhones.first : null;
    }
    final oldDept = (previous?.departmentCode ?? '').trim().toUpperCase();
    final newDept = (current.departmentCode ?? '').trim().toUpperCase();
    if (oldRoles.contains('hod') || newRoles.contains('hod')) {
      if (oldRoles.contains('hod') &&
          oldDept.isNotEmpty &&
          (!newRoles.contains('hod') || oldDept != newDept)) {
        _departmentHods = [
          for (final d in _departmentHods)
            if (d.departmentCode.toUpperCase() == oldDept &&
                d.hodPhone == oldPhone)
              d.copyWith(hodPhone: '')
            else
              d,
        ];
      }
      if (newRoles.contains('hod') && newDept.isNotEmpty) {
        final idx = _departmentHods.indexWhere(
          (d) => d.departmentCode.toUpperCase() == newDept,
        );
        final updated = DepartmentHodContactDto(
          departmentCode: newDept,
          label: idx >= 0 ? _departmentHods[idx].label : '$newDept HOD',
          hodName: current.name,
          hodPhone: newPhone,
          hodEmail: current.email,
        );
        if (idx >= 0) {
          _departmentHods = [
            for (var i = 0; i < _departmentHods.length; i++)
              if (i == idx) updated else _departmentHods[i],
          ];
        } else {
          _departmentHods = [..._departmentHods, updated];
        }
      }
    }
  }

  AdminUserAccount updateUser(AdminUserAccount user) {
    final prev = _users.where((u) => u.id == user.id).firstOrNull;
    _users = [
      for (final u in _users)
        if (u.id == user.id) user else u,
    ];
    _syncFakeStaffSmsRouting(previous: prev, current: user);
    return user;
  }

  AdminUserAccount inviteStaff({
    required String name,
    required String email,
    required StaffRoleName role,
    String? designation,
    String? phone,
    String? departmentCode,
    List<String> smsRoutingRoles = const [],
    List<String> assignedVenueIds = const [],
  }) {
    final created = AdminUserAccount(
      id: 'usr-staff-${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      email: email,
      phone: (phone ?? '').trim(),
      roleType: UserRoleType.staff,
      isVerified: true,
      isBlocked: false,
      designation: designation,
      departmentCode: departmentCode?.toUpperCase(),
      staffRole: role,
      smsRoutingRoles: smsRoutingRoles,
      assignedVenueIds: assignedVenueIds,
      totpEnabled: false,
    );
    _users = [..._users, created];
    _syncFakeStaffSmsRouting(previous: null, current: created);
    return created;
  }

  AdminBrandingConfig saveBranding(AdminBrandingConfig branding) {
    return _branding = branding;
  }

  SmsPreviewDto previewBroadcastSms({
    required String title,
    required String message,
    bool optimizeWithAi = true,
  }) {
    final cleanTitle = title.trim();
    final cleanMessage = message.trim();
    var combined = cleanTitle.isEmpty
        ? cleanMessage
        : (cleanMessage.isEmpty ? cleanTitle : 'SJBIT: $cleanTitle — $cleanMessage');
    combined = combined.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (optimizeWithAi && combined.length > 160) {
      combined = '${combined.substring(0, 157).trimRight()}...';
    }
    return SmsPreviewDto(
      smsText: combined,
      charCount: combined.length,
      aiOptimized: optimizeWithAi,
      withinLimit: combined.length <= 160,
      segments: combined.length <= 160 ? 1 : ((combined.length - 1) ~/ 153) + 1,
    );
  }

  BroadcastRecord sendBroadcast({
    required String title,
    required String message,
    required BroadcastAudience audience,
    String? venueId,
    List<String> customPhones = const [],
    bool sendInApp = true,
    bool sendSms = true,
    bool optimizeSmsWithAi = true,
  }) {
    final now = DateTime.now().toUtc();
    final preview = previewBroadcastSms(
      title: title,
      message: message,
      optimizeWithAi: optimizeSmsWithAi,
    );
    final targets = <(String label, String phone)>[];
    if (sendSms) {
      switch (audience) {
        case BroadcastAudience.allHods:
          for (final v in _venues) {
            if ((v.hodPhone ?? '').trim().isNotEmpty) {
              targets.add(
                (
                  '${(v.departmentCode ?? v.name).trim()} HOD',
                  v.hodPhone!.trim(),
                ),
              );
            }
          }
          if (targets.isEmpty) {
            targets.add(('CSE HOD', '+919845011102'));
          }
        case BroadcastAudience.specificVenueHod:
          final v = _venues.where((e) => e.id == venueId).firstOrNull;
          if (v != null && (v.hodPhone ?? '').trim().isNotEmpty) {
            targets.add(
              (
                '${(v.departmentCode ?? v.name).trim()} HOD',
                v.hodPhone!.trim(),
              ),
            );
          }
        case BroadcastAudience.customPhones:
          for (var i = 0; i < customPhones.length; i++) {
            targets.add(('Custom #${i + 1}', customPhones[i]));
          }
        case BroadcastAudience.allRenters:
          targets.addAll(const [
            ('Apex Tech Events', '+919880012345'),
            ('Bengaluru Debate Society', '+919880054321'),
          ]);
        case BroadcastAudience.allStaff:
          targets.addAll(const [
            ('Campus Administration', '+918028612445'),
            ('Venue Coordinator', '+918028612448'),
          ]);
      }
      if (audience != BroadcastAudience.customPhones && customPhones.isNotEmpty) {
        final seen = targets.map((t) => t.$2).toSet();
        for (var i = 0; i < customPhones.length; i++) {
          final phone = customPhones[i];
          if (seen.add(phone)) {
            targets.add(('Custom #${i + 1}', phone));
          }
        }
      }
      for (var i = 0; i < targets.length; i++) {
        final t = targets[i];
        _smsQueue = [
          SmsQueueItemDto(
            id: 'sms-q-${now.microsecondsSinceEpoch}-$i',
            recipientLabel: t.$1,
            phone: t.$2,
            message: preview.smsText,
            charCount: preview.charCount,
            status: 'queued',
            createdAtUtc: now,
          ),
          ..._smsQueue,
        ];
      }
    }

    final inAppCount = sendInApp
        ? switch (audience) {
            BroadcastAudience.allRenters => 24,
            BroadcastAudience.allStaff => 8,
            BroadcastAudience.allHods => 6,
            BroadcastAudience.specificVenueHod => 1,
            BroadcastAudience.customPhones => 0,
          }
        : 0;

    final record = BroadcastRecord(
      id: 'bc-${now.millisecondsSinceEpoch}',
      title: title.trim(),
      message: message.trim(),
      audience: audience.wireValue,
      audienceLabel: audience.label,
      smsBody: sendSms ? preview.smsText : null,
      inAppSentCount: inAppCount,
      smsQueuedCount: targets.length,
      createdByName: 'Principal',
      createdAtUtc: now,
    );
    _broadcasts = [record, ..._broadcasts];
    return record;
  }

  SmsQueueStatusDto getSmsQueueStatus() {
    // Advance the oldest queued item to sent on each poll to simulate 1-by-1 FIFO delivery.
    final nextQueuedIdx =
        _smsQueue.lastIndexWhere((item) => item.status == 'queued');
    if (nextQueuedIdx != -1) {
      final item = _smsQueue[nextQueuedIdx];
      _smsQueue = [
        for (var i = 0; i < _smsQueue.length; i++)
          if (i == nextQueuedIdx)
            item.copyWith(status: 'sent', sentAtUtc: DateTime.now().toUtc())
          else
            _smsQueue[i],
      ];
      _sentTodayCount += 1;
    }
    final pendingCount =
        _smsQueue.where((item) => item.status == 'queued' || item.status == 'sending').length;
    return SmsQueueStatusDto(
      gatewayStatus: 'connected',
      gatewayConnected: true,
      gatewayLabel: 'Termux Gateway (Demo)',
      sentToday: _sentTodayCount,
      dailyCap: 90,
      rateLimitSeconds: 3,
      pendingCount: pendingCount,
      items: List.unmodifiable(_smsQueue.take(20)),
    );
  }

  HodDirectoryDto getHodDirectory() {
    return HodDirectoryDto(
      venues: [
        for (final v in _venues)
          HodVenueEntryDto(
            venueId: v.id,
            slug: v.slug,
            name: v.name,
            departmentCode: v.departmentCode,
            hodName: v.hodName,
            hodPhone: v.hodPhone,
            hodEmail: v.hodEmail,
          ),
      ],
      principalPhone: _principalPhone,
      adminOfficePhone: _adminOfficePhone,
      principalPhones: List<String>.unmodifiable(_principalPhones),
      managementPhones: List<String>.unmodifiable(_managementPhones),
      departmentHods: List<DepartmentHodContactDto>.unmodifiable(_departmentHods),
      routingSummary: _defaultRoutingSummary,
    );
  }

  HodDirectoryDto updateHodDirectory({
    required List<HodVenueEntryDto> venues,
    String? principalPhone,
    String? adminOfficePhone,
    List<String>? principalPhones,
    List<String>? managementPhones,
    List<DepartmentHodContactDto>? departmentHods,
  }) {
    String? normalizeOptional(String? raw) {
      final trimmed = raw?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    }

    final cleanedPrincipalPhones = (principalPhones ?? const <String>[])
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (cleanedPrincipalPhones.isEmpty &&
        normalizeOptional(principalPhone) != null) {
      cleanedPrincipalPhones.add(normalizeOptional(principalPhone)!);
    }
    _principalPhones = cleanedPrincipalPhones;
    _principalPhone =
        cleanedPrincipalPhones.isNotEmpty ? cleanedPrincipalPhones.first : null;

    final cleanedManagementPhones = (managementPhones ?? const <String>[])
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (cleanedManagementPhones.isEmpty &&
        normalizeOptional(adminOfficePhone) != null) {
      cleanedManagementPhones.add(normalizeOptional(adminOfficePhone)!);
    }
    _managementPhones = cleanedManagementPhones;
    _adminOfficePhone = cleanedManagementPhones.isNotEmpty
        ? cleanedManagementPhones.first
        : null;

    if (departmentHods != null) {
      _departmentHods = departmentHods
          .map(
            (d) => d.copyWith(
              departmentCode: d.departmentCode.trim(),
              label: d.label.trim(),
              hodName: normalizeOptional(d.hodName),
              hodPhone: normalizeOptional(d.hodPhone),
              hodEmail: normalizeOptional(d.hodEmail),
            ),
          )
          .toList();
    }

    final byId = {for (final entry in venues) entry.venueId: entry};
    _venues = [
      for (final v in _venues)
        if (byId.containsKey(v.id))
          AdminVenueItem(
            id: v.id,
            slug: v.slug,
            name: v.name,
            category: v.category,
            capacity: v.capacity,
            locationText: v.locationText,
            description: v.description,
            rulesText: v.rulesText,
            bookingMode: v.bookingMode,
            approvalPolicyId: v.approvalPolicyId,
            status: v.status,
            bufferMinutes: v.bufferMinutes,
            minLeadHours: v.minLeadHours,
            maxAdvanceDays: v.maxAdvanceDays,
            maxDurationHours: v.maxDurationHours,
            cleaningFeePaise: v.cleaningFeePaise,
            operatingDays: v.operatingDays,
            facilityIds: v.facilityIds,
            media: v.media,
            addonOffers: v.addonOffers,
            seatingLayoutsSummary: v.seatingLayoutsSummary,
            inFlightRequestsCount: v.inFlightRequestsCount,
            hourlyRatePaise: v.hourlyRatePaise,
            halfDayRatePaise: v.halfDayRatePaise,
            fullDayRatePaise: v.fullDayRatePaise,
            publishedVersion: v.publishedVersion,
            hasPendingDraft: v.hasPendingDraft,
            lastChangedBy: v.lastChangedBy,
            lastChangedRelative: v.lastChangedRelative,
            tags: v.tags,
            videoUrl: v.videoUrl,
            tour360Url: v.tour360Url,
            sortOrder: v.sortOrder,
            departmentCode: normalizeOptional(byId[v.id]!.departmentCode),
            hodName: normalizeOptional(byId[v.id]!.hodName),
            hodPhone: normalizeOptional(byId[v.id]!.hodPhone),
            hodEmail: normalizeOptional(byId[v.id]!.hodEmail),
          )
        else
          v,
    ];
    return getHodDirectory();
  }
}
