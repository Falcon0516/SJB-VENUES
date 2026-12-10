import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';

@immutable
class MeetingSlotOption {
  const MeetingSlotOption({
    required this.id,
    required this.label,
    required this.windowLabel,
    this.available = true,
  });

  final String id;
  final String label;
  final String windowLabel;
  final bool available;
}

@immutable
class ContactInfoDto {
  const ContactInfoDto({
    required this.phones,
    required this.email,
    required this.callbackHours,
    required this.meetingLinkTemplate,
    required this.autoReplyNote,
    required this.meetingSlots,
  });

  final List<String> phones;
  final String email;
  final String callbackHours;
  final String meetingLinkTemplate;
  final String autoReplyNote;
  final List<MeetingSlotOption> meetingSlots;
}

@immutable
class HoldInfoDto {
  const HoldInfoDto({
    required this.holdId,
    required this.expiresAtUtc,
  });

  final String holdId;
  final DateTime expiresAtUtc;
}

@immutable
class SlotAlternativeDto {
  const SlotAlternativeDto({
    required this.label,
    required this.startsAtUtc,
    required this.endsAtUtc,
  });

  final String label;
  final DateTime startsAtUtc;
  final DateTime endsAtUtc;
}

final bookingFlowServiceProvider = Provider<BookingFlowService>((ref) {
  return BookingFlowService(ref);
});

/// Coordinates venue details, availability, quotes, instant holds, document uploads,
/// administration contact/callbacks, and idempotent booking creation/resubmission.
class BookingFlowService {
  BookingFlowService(this._ref);

  final Ref _ref;

  bool get _useFake => _ref.read(apiConfigProvider).useFakeApi;

  Future<Result<VenueDetailDto, AppFailure>> loadVenueBySlug(String slug) =>
      _ref.read(venuesRepositoryProvider).getVenueBySlug(slug);

  Future<Result<PublicSettingsDto, AppFailure>> loadPublicSettings() =>
      _ref.read(settingsRepositoryProvider).getPublicSettings();

  Future<Result<List<DayAvailabilityDto>, AppFailure>> loadMonthAvailability({
    required String venueId,
    required DateTime fromUtc,
    required DateTime toUtc,
  }) =>
      _ref.read(availabilityRepositoryProvider).getAvailability(
            venueId: venueId,
            fromUtc: fromUtc,
            toUtc: toUtc,
          );

  Future<Result<PriceQuoteDto, AppFailure>> quoteDraft(
    BookingDraft draft, {
    required RenterCategory category,
  }) =>
      _ref.read(pricingRepositoryProvider).quote(
            PriceQuoteRequestDto(
              venueId: draft.venueId,
              renterCategory: category,
              startsAtUtc: draft.startsAtUtc,
              endsAtUtc: draft.endsAtUtc,
              addonQuantities: draft.addonQuantities,
            ),
          );

  Future<Result<ContactInfoDto, AppFailure>> fetchContactInfo() async {
    if (_useFake) {
      return const Result.ok(
        ContactInfoDto(
          phones: ['+91 80 2861 2445', '+91 80 2861 2446'],
          email: 'venues@sjbit.edu.in',
          callbackHours: 'Mon–Sat · 9:30 am to 4:30 pm IST',
          meetingLinkTemplate: 'https://meet.sjbit.edu.in/atrium-desk/{slot_id}',
          autoReplyNote:
              'Campus Administration typically responds within 2 working hours.',
          meetingSlots: [
            MeetingSlotOption(
              id: 'slot-morning-10',
              label: 'Tomorrow · 10:30 am IST',
              windowLabel: '10:30 am – 10:45 am IST',
            ),
            MeetingSlotOption(
              id: 'slot-afternoon-15',
              label: 'Tomorrow · 3:00 pm IST',
              windowLabel: '3:00 pm – 3:15 pm IST',
            ),
            MeetingSlotOption(
              id: 'slot-fri-11',
              label: 'Friday · 11:30 am IST',
              windowLabel: '11:30 am – 11:45 am IST',
            ),
          ],
        ),
      );
    }

    try {
      final dio = _ref.read(dioProvider);
      final resp = await dio.get<Map<String, dynamic>>('/contact');
      final data = resp.data ?? const <String, dynamic>{};
      final rawPhones = (data['phones'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const ['+91 80 2861 2445'];
      final rawSlots = (data['meeting_slots'] as List?) ?? const [];
      final slots = <MeetingSlotOption>[];
      for (final item in rawSlots) {
        if (item is Map) {
          final id = (item['id'] ?? '').toString();
          final label = (item['label'] ?? item['title'] ?? 'Office slot').toString();
          final window = (item['window_label'] ?? label).toString();
          slots.add(MeetingSlotOption(id: id, label: label, windowLabel: window));
        }
      }
      return Result.ok(
        ContactInfoDto(
          phones: rawPhones,
          email: (data['email'] as String?) ?? 'venues@sjbit.edu.in',
          callbackHours: (data['callback_hours'] as String?) ??
              'Mon–Sat · 9:30 am to 4:30 pm IST',
          meetingLinkTemplate: (data['meeting_link_template'] as String?) ??
              'https://meet.sjbit.edu.in/atrium-desk/{slot_id}',
          autoReplyNote: (data['auto_reply'] as String?) ??
              'Campus Administration will reply during office hours.',
          meetingSlots: slots,
        ),
      );
    } on AppFailure catch (failure) {
      return Result.err(failure);
    } catch (_) {
      return const Result.err(NetworkFailure());
    }
  }

  Future<Result<HoldInfoDto, AppFailure>> createInstantHold({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    int holdMinutes = 15,
  }) async {
    if (_useFake) {
      final now = DateTime.now().toUtc();
      return Result.ok(
        HoldInfoDto(
          holdId: 'hold-${now.millisecondsSinceEpoch}',
          expiresAtUtc: now.add(Duration(minutes: holdMinutes)),
        ),
      );
    }

    try {
      final dio = _ref.read(dioProvider);
      final resp = await dio.post<Map<String, dynamic>>(
        '/bookings/holds',
        data: {
          'venue_id': venueId,
          'starts_at': startsAtUtc.toIso8601String(),
          'ends_at': endsAtUtc.toIso8601String(),
        },
      );
      final data = resp.data ?? const <String, dynamic>{};
      return Result.ok(
        HoldInfoDto(
          holdId: (data['id'] ?? data['hold_id'] ?? '').toString(),
          expiresAtUtc: DateTime.parse(
            (data['expires_at'] as String?) ??
                DateTime.now().toUtc().add(Duration(minutes: holdMinutes)).toIso8601String(),
          ).toUtc(),
        ),
      );
    } on AppFailure catch (failure) {
      return Result.err(failure);
    } catch (_) {
      return const Result.err(
        SlotUnavailableFailure(
          message: 'Unable to hold this slot right now. Please choose another window.',
        ),
      );
    }
  }

  Future<void> releaseHold(String? holdId) async {
    if (holdId == null || holdId.isEmpty || _useFake) return;
    try {
      final dio = _ref.read(dioProvider);
      await dio.delete<void>('/bookings/holds/$holdId');
    } catch (_) {
      // Hold releases naturally after TTL if network fails.
    }
  }

  Future<Result<void, AppFailure>> requestCallback({
    required String name,
    required String phone,
    String? preferredSlot,
    String? notes,
    String? bookingId,
  }) async {
    if (_useFake) {
      return const Result.ok(null);
    }
    try {
      final dio = _ref.read(dioProvider);
      final path = bookingId != null
          ? '/bookings/$bookingId/callback-request'
          : '/contact/callback-request';
      await dio.post<Map<String, dynamic>>(
        path,
        data: {
          'name': name,
          'phone': phone,
          if (preferredSlot != null) 'preferred_slot': preferredSlot,
          if (notes != null && notes.isNotEmpty) 'notes': notes,
        },
      );
      return const Result.ok(null);
    } on AppFailure catch (failure) {
      return Result.err(failure);
    } catch (_) {
      return const Result.err(NetworkFailure());
    }
  }

  Future<Result<DraftDocumentItem, AppFailure>> uploadPrivateDocument({
    required DocumentKind kind,
    required String fileName,
    required String contentType,
    required Uint8List bytes,
    void Function(double progress)? onProgress,
  }) async {
    if (bytes.length > 15 * 1024 * 1024) {
      return const Result.err(
        ValidationFailure(
          code: ErrorCode.uploadInvalid,
          message: 'Document must be smaller than 15 MB.',
        ),
      );
    }
    if (_useFake) {
      onProgress?.call(0.35);
      await Future<void>.delayed(AppMotion.standard.fast);
      onProgress?.call(0.8);
      await Future<void>.delayed(AppMotion.standard.fast);
      onProgress?.call(1);
      return Result.ok(
        DraftDocumentItem(
          id: 'doc-${DateTime.now().toUtc().millisecondsSinceEpoch}',
          kind: kind,
          fileName: fileName,
          contentType: contentType,
          byteSize: bytes.length,
          publicUrl: 'private-docs://uploads/$fileName',
          previewBytes: contentType.startsWith('image/') ? bytes : null,
        ),
      );
    }

    final uploader = PresignedUploadService(
      mediaRepository: _ref.read(mediaRepositoryProvider),
      dio: _ref.read(dioProvider),
    );
    final res = await uploader.uploadBytes(
      fileName: fileName,
      contentType: contentType,
      bytes: bytes,
      isPrivateDocument: true,
      onProgress: onProgress,
    );
    return res.fold(
      err: Result.err,
      ok: (uploaded) => Result.ok(
        DraftDocumentItem(
          id: uploaded.id,
          kind: kind,
          fileName: uploaded.fileName,
          contentType: uploaded.contentType,
          byteSize: bytes.length,
          publicUrl: uploaded.publicUrl,
          previewBytes: uploaded.previewBytes,
        ),
      ),
    );
  }

  Future<Result<BookingDetailDto, AppFailure>> submitBooking({
    required BookingDraft draft,
    required String idempotencyKey,
  }) async {
    if (draft.isEditingExisting && !_useFake) {
      try {
        final dio = _ref.read(dioProvider);
        final id = draft.editingBookingId!;
        await dio.patch<Map<String, dynamic>>(
          '/bookings/$id',
          data: {
            'starts_at': draft.startsAtUtc.toIso8601String(),
            'ends_at': draft.endsAtUtc.toIso8601String(),
            'attendees': draft.attendees,
            'event_details': {
              'event_name': draft.eventName,
              'event_type': draft.eventType.wireValue,
              'purpose': draft.purpose,
              'layout': draft.layout.wireValue,
              'billing_name': draft.billingName,
              'billing_gstin': draft.billingGstin,
              'billing_state_code': draft.billingStateCode,
            },
            'addons': [
              for (final entry in draft.addonQuantities.entries)
                if (entry.value > 0)
                  {'addon_id': entry.key, 'qty': entry.value},
            ],
            'document_ids': draft.documents.map((d) => d.id).toList(),
            if (draft.expectedVersion != null)
              'expected_version': draft.expectedVersion,
          },
        );
        await dio.post<Map<String, dynamic>>(
          '/bookings/$id/submit',
          data: {
            if (draft.expectedVersion != null)
              'expected_version': draft.expectedVersion,
          },
        );
        return await _ref.read(bookingsRepositoryProvider).getBookingDetail(id);
      } on AppFailure catch (failure) {
        return Result.err(failure);
      } catch (_) {
        return const Result.err(NetworkFailure());
      }
    }

    return _ref.read(bookingsRepositoryProvider).createBooking(
          venueId: draft.venueId,
          startsAtUtc: draft.startsAtUtc,
          endsAtUtc: draft.endsAtUtc,
          eventName: draft.eventName.trim(),
          attendees: draft.attendees,
          purpose: draft.purpose.trim(),
          addonQuantities: draft.addonQuantities,
          idempotencyKey: idempotencyKey,
        );
  }

  List<SlotAlternativeDto> extractAlternatives(
    AppFailure failure,
    BookingDraft draft,
  ) {
    final raw = failure.details['alternatives'];
    if (raw is List) {
      final parsed = <SlotAlternativeDto>[];
      for (final item in raw) {
        if (item is Map) {
          final startStr = item['starts_at']?.toString();
          final endStr = item['ends_at']?.toString();
          if (startStr != null && endStr != null) {
            final s = DateTime.tryParse(startStr)?.toUtc();
            final e = DateTime.tryParse(endStr)?.toUtc();
            if (s != null && e != null) {
              parsed.add(
                SlotAlternativeDto(
                  label: formatDateTimeRangeIst(s, e),
                  startsAtUtc: s,
                  endsAtUtc: e,
                ),
              );
            }
          }
        }
      }
      if (parsed.isNotEmpty) return parsed;
    }

    // Deterministic next-day / alternate-hour suggestions when server omits list.
    final duration = draft.selectedDuration;
    final alt1Start = draft.startsAtUtc.add(const Duration(days: 1));
    final alt2Start = draft.startsAtUtc.add(const Duration(days: 2));
    return [
      SlotAlternativeDto(
        label: formatDateTimeRangeIst(alt1Start, alt1Start.add(duration)),
        startsAtUtc: alt1Start,
        endsAtUtc: alt1Start.add(duration),
      ),
      SlotAlternativeDto(
        label: formatDateTimeRangeIst(alt2Start, alt2Start.add(duration)),
        startsAtUtc: alt2Start,
        endsAtUtc: alt2Start.add(duration),
      ),
    ];
  }
}
