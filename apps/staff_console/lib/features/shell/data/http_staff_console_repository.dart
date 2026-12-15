import 'dart:async';
import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:staff_console/features/shell/domain/staff_console_models.dart';

/// Live HTTP + SSE implementation of [StaffConsoleRepository] backed by [dioProvider].
class HttpStaffConsoleRepository implements StaffConsoleRepository {
  HttpStaffConsoleRepository(this._ref) {
    _realtimeController = StreamController<StaffRealtimeEvent>.broadcast(
      onListen: _ensureRealtimeStarted,
      onCancel: _stopRealtime,
    );
    _authSubscription = _ref.listen<AuthState>(
      authControllerProvider,
      (_, next) {
        if (_disposed) return;
        if (next.isStaff && _realtimeController.hasListener) {
          _ensureRealtimeStarted();
        } else if (!next.isStaff) {
          _stopRealtime();
        }
      },
    );
  }

  final Ref _ref;
  late final StreamController<StaffRealtimeEvent> _realtimeController;
  ProviderSubscription<AuthState>? _authSubscription;

  CancelToken? _sseCancelToken;
  bool _sseLoopActive = false;
  bool _disposed = false;
  String? _lastEventId;

  final Map<String, int> _versionCache = <String, int>{};
  final Map<String, String> _referenceCache = <String, String>{};
  final Map<String, ({String ref, String venue, String renter})> _bookingMetaCache =
      <String, ({String ref, String venue, String renter})>{};

  Dio get _dio => _ref.read(dioProvider);

  String _v1(String path) {
    final base = _dio.options.baseUrl.replaceFirst(RegExp(r'/+$'), '');
    final clean = path.startsWith('/') ? path : '/$path';
    if (base.endsWith('/api/v1')) return clean;
    return '/api/v1$clean';
  }

  Future<Result<T, AppFailure>> _guard<T>(Future<T> Function() action) async {
    try {
      return Result.ok(await action());
    } on AppFailure catch (failure) {
      return Result.err(failure);
    } on DioException catch (err) {
      return Result.err(DioFactory.mapDioError(err));
    } on FormatException catch (err) {
      return Result.err(UnexpectedFailure(message: err.message));
    } on Exception catch (err) {
      return Result.err(UnexpectedFailure(message: err.toString()));
    }
  }

  @override
  Stream<StaffRealtimeEvent> get realtimeEvents => _realtimeController.stream;

  void _ensureRealtimeStarted() {
    if (_disposed || _sseLoopActive) return;
    if (!_ref.read(authControllerProvider).isStaff) return;
    _sseLoopActive = true;
    unawaited(_runSseLoop());
  }

  void _stopRealtime() {
    _sseLoopActive = false;
    _sseCancelToken?.cancel('Stopped realtime listener');
    _sseCancelToken = null;
  }

  Future<void> _runSseLoop() async {
    while (!_disposed && _sseLoopActive && _realtimeController.hasListener) {
      if (!_ref.read(authControllerProvider).isStaff) {
        _sseLoopActive = false;
        return;
      }

      try {
        final tokenRes = await _dio.post<dynamic>(_v1('/staff/stream/token'));
        final tokenData = _asMap(tokenRes.data);
        final streamToken = tokenData['token']?.toString();
        if (streamToken == null || streamToken.isEmpty) {
          await Future<void>.delayed(const Duration(seconds: 5));
          continue;
        }

        final cancelToken = CancelToken();
        _sseCancelToken = cancelToken;

        final streamRes = await _dio.get<ResponseBody>(
          _v1('/staff/stream'),
          queryParameters: <String, dynamic>{
            'token': streamToken,
            if (_lastEventId != null) 'last_event_id': _lastEventId,
          },
          options: Options(
            responseType: ResponseType.stream,
            headers: const <String, String>{
              'Accept': 'text/event-stream',
              'Cache-Control': 'no-cache',
            },
            receiveTimeout: const Duration(minutes: 5),
          ),
          cancelToken: cancelToken,
        );

        final body = streamRes.data;
        if (body == null) {
          await Future<void>.delayed(const Duration(seconds: 4));
          continue;
        }

        String? frameId;
        String? frameEvent;
        final dataBuffer = StringBuffer();

        await for (final line in body.stream
            .map<List<int>>((chunk) => chunk)
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
          if (_disposed || !_sseLoopActive) break;

          if (line.isEmpty) {
            if (dataBuffer.isNotEmpty) {
              _dispatchSseFrame(
                frameId: frameId,
                frameEvent: frameEvent,
                rawData: dataBuffer.toString().trim(),
              );
              frameId = null;
              frameEvent = null;
              dataBuffer.clear();
            }
            continue;
          }

          if (line.startsWith(':')) continue;
          if (line.startsWith('id:')) {
            frameId = line.substring(3).trim();
          } else if (line.startsWith('event:')) {
            frameEvent = line.substring(6).trim();
          } else if (line.startsWith('data:')) {
            if (dataBuffer.isNotEmpty) dataBuffer.write('\n');
            dataBuffer.write(line.substring(5).trim());
          }
        }
      } on DioException catch (err) {
        if (err.type == DioExceptionType.cancel || _disposed || !_sseLoopActive) {
          break;
        }
      } on Exception {
        // Reconnect cleanly after delay.
      }

      if (_disposed || !_sseLoopActive) break;
      await Future<void>.delayed(const Duration(seconds: 5));
    }
    _sseLoopActive = false;
  }

  void _dispatchSseFrame({
    required String? frameId,
    required String? frameEvent,
    required String rawData,
  }) {
    if (_disposed || _realtimeController.isClosed) return;
    if (frameId != null && frameId.isNotEmpty) {
      _lastEventId = frameId;
    }

    var envelope = const <String, dynamic>{};
    try {
      final decoded = jsonDecode(rawData);
      if (decoded is Map) {
        envelope = _asMap(decoded);
      }
    } on FormatException {
      return;
    }

    final eventName =
        (envelope['event']?.toString() ?? frameEvent ?? 'notification.created')
            .toLowerCase();
    final payload = envelope['data'] is Map
        ? _asMap(envelope['data'])
        : envelope;
    final id = (envelope['id'] ?? frameId ?? DateTime.now().microsecondsSinceEpoch)
        .toString();
    if (envelope['id'] != null) {
      _lastEventId = envelope['id'].toString();
    }

    final type = _mapRealtimeEventType(eventName);
    final summary = _firstNonEmpty([
          payload['summary'],
          payload['message'],
          payload['reference'],
          envelope['summary'],
          _humanEventTitle(eventName),
        ]) ??
        'Staff workspace update';

    _realtimeController.add(
      StaffRealtimeEvent(
        id: id,
        type: type,
        summary: summary,
        occurredAtUtc: _parseUtc(
          envelope['occurred_at'] ??
              envelope['timestamp'] ??
              payload['occurred_at'],
        ),
        bookingId: payload['booking_id']?.toString(),
      ),
    );
  }

  StaffRealtimeEventType _mapRealtimeEventType(String eventName) {
    if (eventName.contains('created') && eventName.contains('request') ||
        eventName == 'booking.requested') {
      return StaffRealtimeEventType.requestCreated;
    }
    if (eventName.contains('decided') || eventName == 'booking.decided') {
      return StaffRealtimeEventType.requestDecided;
    }
    if (eventName.contains('request') || eventName.contains('booking')) {
      return StaffRealtimeEventType.requestUpdated;
    }
    if (eventName.contains('calendar') || eventName.contains('block')) {
      return StaffRealtimeEventType.calendarChanged;
    }
    if (eventName.contains('payment')) {
      return StaffRealtimeEventType.paymentCaptured;
    }
    return StaffRealtimeEventType.notificationCreated;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _authSubscription?.close();
    _authSubscription = null;
    _stopRealtime();
    unawaited(_realtimeController.close());
  }

  @override
  Future<Result<List<VenueSummaryDto>, AppFailure>> listStaffVenues({
    required StaffMeDto? staffMe,
  }) async {
    final res = await _ref.read(venuesRepositoryProvider).listVenues();
    return res.map((page) {
      final assigned = staffMe?.assignedVenueIds;
      if (assigned == null) return page.items;
      return page.items
          .where((v) => assigned.contains(v.id))
          .toList(growable: false);
    });
  }

  @override
  Future<Result<AdminVenueRecordDto, AppFailure>> createVenue(
    AdminVenueCreateDto request,
  ) async {
    final res = await _ref.read(adminApiProvider).createVenue(request);
    res.fold(
      ok: (record) {
        _emitLocalEvent(
          StaffRealtimeEventType.calendarChanged,
          'Added campus venue: ${record.detail.summary.name}',
        );
      },
      err: (_) {},
    );
    return res;
  }

  @override
  Future<Result<StaffDashboardRichData, AppFailure>> getDashboard({
    required StaffMeDto? staffMe,
    bool refresh = false,
  }) =>
      _guard(() async {
        final dashRes = await _dio.get<dynamic>(
          _v1('/staff/dashboard'),
          queryParameters: <String, dynamic>{
            if (refresh) 'refresh': true,
          },
        );
        final dashJson = _asMap(dashRes.data);

        final rawKpis = dashJson['kpis'] is Map
            ? _asMap(dashJson['kpis'])
            : const <String, dynamic>{};
        final kpis = <KpiMetricDto>[];
        KpiMetricDto? utilisationKpi;

        for (final entry in rawKpis.entries) {
          if (entry.value is! Map) continue;
          final tile = _asMap(entry.value);
          final metric = _mapKpiTile(entry.key, tile);
          if (entry.key == 'utilisation' ||
              entry.key.contains('utilis')) {
            utilisationKpi = metric;
          } else {
            kpis.add(metric);
          }
        }

        // Pending queue: prefer live pending bookings if caller holds bookings.view,
        // otherwise use waiting_longer_than_sla from dashboard payload.
        var pendingQueue = _asMapList(dashJson['waiting_longer_than_sla'])
            .map(_mapBookingSummary)
            .toList(growable: false);

        if (staffMe == null || staffMe.hasPermission(PermissionCode.bookingsView)) {
          final queueRes = await listBookings(staffMe: staffMe);
          queueRes.fold(
            ok: (items) {
              if (items.isNotEmpty) {
                pendingQueue = items.take(20).toList(growable: false);
              }
            },
            err: (_) {},
          );
        }

        final todaySchedule = _asMapList(dashJson['todays_schedule'])
            .map(_mapDashboardScheduleItem)
            .toList(growable: false);
        final upcoming7Days = _asMapList(dashJson['upcoming_7_days'])
            .map(_mapDashboardScheduleItem)
            .toList(growable: false);
        final recentActivity = _asMapList(dashJson['recent_activity'])
            .map(_mapRecentActivityItem)
            .toList(growable: false);

        var executiveParagraph =
            '${pendingQueue.length} requests awaiting review and '
            '${todaySchedule.length} campus bookings scheduled today.';
        var executiveHeadline = ExecutiveHeadlineStats(
          totalBookings: todaySchedule.length + upcoming7Days.length,
          confirmedBookings: todaySchedule
              .where((e) => e.status == BookingStatus.confirmed)
              .length,
          netRevenuePaise: 0,
          utilisationPercent: 0,
          pendingPrincipalApprovals:
              pendingQueue.where((b) => b.needsPrincipal).length,
          medianTurnaroundHours: 0,
        );
        var heatmap = <HeatmapCellData>[];
        var revenueSeries = <RevenuePointData>[];

        if (staffMe == null ||
            staffMe.hasPermission(PermissionCode.reportsExecutive)) {
          try {
            final execRes = await _dio.get<dynamic>(
              _v1('/staff/reports/executive_summary'),
              queryParameters: <String, dynamic>{if (refresh) 'refresh': true},
            );
            final execData = _asMap(_asMap(execRes.data)['data']);
            final para = execData['summary_paragraph'] as String?;
            if (para != null && para.trim().isNotEmpty) {
              executiveParagraph = para.trim();
            }
            if (execData['numbers'] is Map) {
              final nums = _asMap(execData['numbers']);
              executiveHeadline = ExecutiveHeadlineStats(
                totalBookings: (nums['total_bookings'] as num?)?.toInt() ?? 0,
                confirmedBookings:
                    (nums['confirmed_bookings'] as num?)?.toInt() ?? 0,
                netRevenuePaise:
                    (nums['net_revenue_paise'] as num?)?.toInt() ?? 0,
                utilisationPercent:
                    (nums['utilisation_percent'] as num?)?.toDouble() ?? 0,
                pendingPrincipalApprovals:
                    (nums['pending_principal_approvals'] as num?)?.toInt() ?? 0,
                medianTurnaroundHours:
                    (nums['median_turnaround_hours'] as num?)?.toDouble() ?? 0,
              );
            }
          } on DioException {
            // Reports summary is supplemental on the Home dashboard.
          }
        }

        if (staffMe == null ||
            staffMe.hasAnyPermission(const [
              PermissionCode.reportsView,
              PermissionCode.reportsExecutive,
            ])) {
          try {
            final utilRes = await _dio.get<dynamic>(
              _v1('/staff/reports/utilisation'),
              queryParameters: <String, dynamic>{if (refresh) 'refresh': true},
            );
            final utilData = _asMap(_asMap(utilRes.data)['data']);
            final rawHeatmap = _asMapList(utilData['heatmap']);
            final maxBookedMinutes = rawHeatmap.fold<int>(
              1,
              (m, row) {
                final val = (row['booked_minutes'] as num?)?.toInt() ?? 0;
                return val > m ? val : m;
              },
            );
            heatmap = rawHeatmap.map((row) {
              final minutes = (row['booked_minutes'] as num?)?.toInt() ?? 0;
              final count = (row['booking_count'] as num?)?.toInt() ?? 0;
              return HeatmapCellData(
                weekday: (row['weekday'] as num?)?.toInt() ?? 0,
                hour: (row['hour'] as num?)?.toInt() ?? 0,
                bookingCount: count,
                intensity: maxBookedMinutes == 0
                    ? 0
                    : (minutes / maxBookedMinutes).clamp(0.0, 1.0),
              );
            }).toList(growable: false);

            final utilPct =
                (utilData['overall_utilisation_percent'] as num?)?.toDouble();
            if (utilisationKpi == null && utilPct != null) {
              utilisationKpi = KpiMetricDto(
                label: 'Campus utilisation',
                valueLabel: '${utilPct.toStringAsFixed(0)}%',
                deltaLabel: 'Booked vs available hours',
                deltaPositive: true,
                sparkline: const <double>[],
              );
            }
          } on DioException {
            // Optional widget data.
          }

          try {
            final revRes = await _dio.get<dynamic>(
              _v1('/staff/reports/revenue'),
              queryParameters: <String, dynamic>{if (refresh) 'refresh': true},
            );
            final revData = _asMap(_asMap(revRes.data)['data']);
            final seriesRaw = _asMapList(revData['series']).isNotEmpty
                ? _asMapList(revData['series'])
                : _asMapList(revData['by_month']);
            revenueSeries = seriesRaw
                .map(
                  (row) => RevenuePointData(
                    label: (row['period'] as String?) ?? '',
                    grossPaise: (row['gross_paise'] as num?)?.toInt() ?? 0,
                    netPaise: (row['net_paise'] as num?)?.toInt() ?? 0,
                  ),
                )
                .toList(growable: false);
          } on DioException {
            // Optional widget data.
          }
        }

        return StaffDashboardRichData(
          kpis: kpis,
          utilisationKpi: utilisationKpi ??
              KpiMetricDto(
                label: 'Campus utilisation',
                valueLabel:
                    '${executiveHeadline.utilisationPercent.toStringAsFixed(0)}%',
                deltaLabel: 'This period',
                deltaPositive: true,
                sparkline: const <double>[],
              ),
          pendingQueue: pendingQueue,
          todaySchedule: todaySchedule,
          upcoming7Days: upcoming7Days,
          recentActivity: recentActivity,
          executiveSummaryParagraph: executiveParagraph,
          executiveHeadline: executiveHeadline,
          heatmap: heatmap,
          revenueSeries: revenueSeries,
        );
      });

  @override
  Future<Result<List<StaffConsoleBooking>, AppFailure>> listBookings({
    required StaffMeDto? staffMe,
    QueueFilterState filters = const QueueFilterState(),
  }) =>
      _guard(() async {
        final params = <String, dynamic>{
          'limit': 100,
          'sort': _mapSortOption(filters.sort),
        };

        if (filters.status != null) {
          params['status'] = filters.status!.wireValue;
        } else {
          switch (filters.triageTab) {
            case QueueTriageTab.needsDecision:
              params['status'] = 'requested,under_review';
            case QueueTriageTab.waitingRenter:
              params['status'] = 'needs_changes';
            case QueueTriageTab.awaitingPayment:
              params['status'] = 'approved,payment_pending';
            case QueueTriageTab.confirmed:
              params['status'] = 'confirmed';
            case QueueTriageTab.all:
              break;
          }
        }

        if (filters.venueId != null && filters.venueId!.isNotEmpty) {
          params['venue'] = filters.venueId;
        }
        if (filters.dateFromUtc != null) {
          params['date_from'] = filters.dateFromUtc!.toUtc().toIso8601String();
        }
        if (filters.dateToUtc != null) {
          params['date_to'] = filters.dateToUtc!.toUtc().toIso8601String();
        }
        if (filters.renterCategory != null &&
            filters.renterCategory != RenterCategory.internal) {
          params['renter_type'] = filters.renterCategory!.wireValue;
        }
        if (filters.needsPrincipalOnly) {
          params['needs_principal'] = true;
        }
        if (filters.minAmountPaise != null && filters.minAmountPaise! > 0) {
          params['min_amount'] = filters.minAmountPaise;
        }
        if (filters.searchQuery.trim().isNotEmpty) {
          params['q'] = filters.searchQuery.trim();
        }

        final res = await _dio.get<dynamic>(
          _v1('/staff/bookings'),
          queryParameters: params,
        );
        final data = _asMap(res.data);
        var items = _asMapList(data['items'])
            .map(_mapBookingSummary)
            .toList();

        if (filters.renterCategory == RenterCategory.internal) {
          items = items
              .where((b) => b.renterCategory == RenterCategory.internal)
              .toList();
        }

        if (filters.sort == QueueSortOption.waitingDesc) {
          items.sort(
            (a, b) => a.createdAtUtc.compareTo(b.createdAtUtc),
          );
        }

        return items;
      });

  @override
  Future<Result<StaffConsoleBooking, AppFailure>> getBookingDetail(
    String bookingId, {
    required StaffMeDto? staffMe,
  }) =>
      _guard(() async {
        final res = await _dio.get<dynamic>(
          _v1('/staff/bookings/${Uri.encodeComponent(bookingId)}'),
        );
        return _mapBookingDetail(_asMap(res.data));
      });

  @override
  Future<Result<StaffConsoleBooking, AppFailure>> openForReview({
    required String bookingId,
    required int expectedVersion,
    required StaffMeDto? staffMe,
  }) =>
      _guard(() async {
        await _dio.post<dynamic>(
          _v1('/staff/bookings/${Uri.encodeComponent(bookingId)}/review'),
          queryParameters: <String, dynamic>{
            'expected_version': expectedVersion,
          },
        );
        final detailRes = await _dio.get<dynamic>(
          _v1('/staff/bookings/${Uri.encodeComponent(bookingId)}'),
        );
        return _mapBookingDetail(_asMap(detailRes.data));
      });

  @override
  Future<Result<DecisionOutcome, AppFailure>> decideBooking({
    required String bookingId,
    required ApprovalDecision decision,
    required int expectedVersion,
    required StaffMeDto? staffMe,
    int? paymentDeadlineHours,
    String? note,
    List<String> conditions = const <String>[],
    String? reason,
  }) =>
      _guard(() async {
        final res = await _dio.post<dynamic>(
          _v1('/staff/bookings/${Uri.encodeComponent(bookingId)}/decision'),
          data: <String, dynamic>{
            'action': decision.wireValue,
            'expected_version': expectedVersion,
            if (reason != null && reason.trim().isNotEmpty)
              'reason': reason.trim(),
            if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
            if (conditions.isNotEmpty) 'conditions': conditions,
            if (paymentDeadlineHours != null)
              'payment_deadline_hours': paymentDeadlineHours,
          },
        );
        final decisionJson = _asMap(res.data);

        final detailRes = await _dio.get<dynamic>(
          _v1('/staff/bookings/${Uri.encodeComponent(bookingId)}'),
        );
        final detail = _mapBookingDetail(_asMap(detailRes.data));

        return DecisionOutcome(
          booking: detail,
          undoToken: decisionJson['undo_token'] as String?,
          undoExpiresAtUtc: decisionJson['undo_expires_at'] == null
              ? null
              : _parseUtc(decisionJson['undo_expires_at']),
        );
      });

  @override
  Future<Result<StaffConsoleBooking, AppFailure>> undoDecision({
    required String bookingId,
    required String undoToken,
    required StaffMeDto? staffMe,
  }) =>
      _guard(() async {
        await _dio.post<dynamic>(
          _v1('/staff/bookings/${Uri.encodeComponent(bookingId)}/decision/undo'),
          data: <String, dynamic>{'undo_token': undoToken},
        );
        final detailRes = await _dio.get<dynamic>(
          _v1('/staff/bookings/${Uri.encodeComponent(bookingId)}'),
        );
        return _mapBookingDetail(_asMap(detailRes.data));
      });

  @override
  Future<Result<BulkDecisionOutcome, AppFailure>> bulkDecide({
    required List<String> bookingIds,
    required ApprovalDecision decision,
    required StaffMeDto? staffMe,
    String? reason,
  }) =>
      _guard(() async {
        final itemsPayload = <Map<String, dynamic>>[];
        for (final id in bookingIds) {
          var version = _versionCache[id];
          if (version == null) {
            final res = await _dio.get<dynamic>(
              _v1('/staff/bookings/${Uri.encodeComponent(id)}'),
            );
            final mapped = _mapBookingDetail(_asMap(res.data));
            version = mapped.version;
          }
          itemsPayload.add(<String, dynamic>{
            'booking_id': id,
            'expected_version': version,
          });
        }

        final res = await _dio.post<dynamic>(
          _v1('/staff/bookings/bulk-decision'),
          data: <String, dynamic>{
            'items': itemsPayload,
            'action': decision == ApprovalDecision.reject ? 'reject' : 'approve',
            if (reason != null && reason.trim().isNotEmpty)
              'reason': reason.trim(),
          },
        );
        final json = _asMap(res.data);
        final results = _asMapList(json['results']).map((row) {
          final id = (row['booking_id'] ?? '').toString();
          return BulkDecisionItemStatus(
            bookingId: id,
            referenceCode: _referenceCache[id] ?? id,
            ok: row['ok'] == true,
            message: row['message'] as String?,
          );
        }).toList(growable: false);

        return BulkDecisionOutcome(
          succeeded: (json['succeeded'] as num?)?.toInt() ?? 0,
          failed: (json['failed'] as num?)?.toInt() ?? 0,
          results: results,
        );
      });

  @override
  Future<Result<StaffTimelineEntry, AppFailure>> addNote({
    required String bookingId,
    required String note,
    required StaffMeDto? staffMe,
  }) =>
      _guard(() async {
        final res = await _dio.post<dynamic>(
          _v1('/staff/bookings/${Uri.encodeComponent(bookingId)}/notes'),
          data: <String, dynamic>{'note': note.trim()},
        );
        return _mapEvent(_asMap(res.data));
      });

  @override
  Future<Result<StaffTimelineEntry, AppFailure>> logCall({
    required String bookingId,
    required String outcome,
    required StaffMeDto? staffMe,
    String? notes,
    int? durationMinutes,
    String? contactPhone,
  }) =>
      _guard(() async {
        final res = await _dio.post<dynamic>(
          _v1('/staff/bookings/${Uri.encodeComponent(bookingId)}/call-log'),
          data: <String, dynamic>{
            'outcome': outcome.trim(),
            if (notes != null && notes.trim().isNotEmpty)
              'notes': notes.trim(),
            if (durationMinutes != null) 'duration_minutes': durationMinutes,
            if (contactPhone != null && contactPhone.trim().isNotEmpty)
              'contact_phone': contactPhone.trim(),
          },
        );
        return _mapEvent(_asMap(res.data));
      });

  @override
  Future<Result<StaffConsoleBooking, AppFailure>> overrideBooking({
    required String bookingId,
    required String action,
    required String reason,
    required StaffMeDto? staffMe,
  }) =>
      _guard(() async {
        final wireAction = switch (action) {
          'approve' => 'force_approve',
          'cancel' => 'force_cancel',
          'reject' => 'force_reject',
          'confirm' => 'force_confirm',
          _ => action,
        };
        final trimmedReason = reason.trim();
        if (trimmedReason.length < 10) {
          throw const ValidationFailure(
            message: 'Audit reason must be at least 10 characters.',
          );
        }

        await _dio.post<dynamic>(
          _v1('/staff/bookings/${Uri.encodeComponent(bookingId)}/override'),
          data: <String, dynamic>{
            'action': wireAction,
            'reason': trimmedReason,
            if (_versionCache[bookingId] != null)
              'expected_version': _versionCache[bookingId],
          },
        );
        final detailRes = await _dio.get<dynamic>(
          _v1('/staff/bookings/${Uri.encodeComponent(bookingId)}'),
        );
        return _mapBookingDetail(_asMap(detailRes.data));
      });

  @override
  Future<Result<List<SavedQueueView>, AppFailure>> listSavedViews() =>
      _guard(() async {
        final res = await _dio.get<dynamic>(_v1('/staff/saved-views'));
        return _asMapList(res.data).map(_mapSavedView).toList(growable: false);
      });

  @override
  Future<Result<SavedQueueView, AppFailure>> saveQueueView({
    required String name,
    required QueueFilterState filters,
    String? existingId,
    bool isPinned = false,
  }) =>
      _guard(() async {
        final payload = <String, dynamic>{
          'name': name.trim(),
          'filters': _serializeQueueFilters(filters, isPinned: isPinned),
        };
        if (existingId != null && existingId.isNotEmpty) {
          await _dio.delete<dynamic>(
            _v1('/staff/saved-views/${Uri.encodeComponent(existingId)}'),
          );
        }
        final res = await _dio.post<dynamic>(
          _v1('/staff/saved-views'),
          data: payload,
        );
        return _mapSavedView(_asMap(res.data));
      });

  @override
  Future<Result<void, AppFailure>> deleteSavedView(String viewId) =>
      _guard(() async {
        await _dio.delete<dynamic>(
          _v1('/staff/saved-views/${Uri.encodeComponent(viewId)}'),
        );
      });

  @override
  Future<Result<List<StaffCalendarEvent>, AppFailure>> getCalendarEvents({
    required DateTime fromUtc,
    required DateTime toUtc,
    required StaffMeDto? staffMe,
    List<String>? venueIds,
  }) =>
      _guard(() async {
        final params = <String, dynamic>{
          'from': fromUtc.toUtc().toIso8601String(),
          'to': toUtc.toUtc().toIso8601String(),
          if (venueIds != null && venueIds.isNotEmpty) 'venues': venueIds,
        };
        final res = await _dio.get<dynamic>(
          _v1('/staff/calendar'),
          queryParameters: params,
        );
        final data = _asMap(res.data);
        return _asMapList(data['events'])
            .map(_mapCalendarEvent)
            .toList(growable: false);
      });

  @override
  Future<Result<List<CalendarConflictInfo>, AppFailure>> previewConflicts({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    int recurringWeeks = 1,
  }) =>
      _guard(() async {
        final conflicts = <CalendarConflictInfo>[];
        final weeks = recurringWeeks.clamp(1, 52);

        for (var i = 0; i < weeks; i++) {
          final wStart = startsAtUtc.add(Duration(days: 7 * i));
          final wEnd = endsAtUtc.add(Duration(days: 7 * i));
          final res = await _dio.get<dynamic>(
            _v1('/staff/calendar'),
            queryParameters: <String, dynamic>{
              'from': wStart.toUtc().toIso8601String(),
              'to': wEnd.toUtc().toIso8601String(),
              'venues': <String>[venueId],
            },
          );
          final events = _asMapList(_asMap(res.data)['events']);
          for (final raw in events) {
            if (raw['kind'] != 'booking') continue;
            final status =
                BookingStatus.fromWire((raw['status'] as String?) ?? 'draft');
            if (!status.isSlotBlocking) continue;
            final evStart = _parseUtc(raw['starts_at']);
            final evEnd = _parseUtc(raw['ends_at']);
            if (evStart.isBefore(wEnd) && evEnd.isAfter(wStart)) {
              conflicts.add(
                CalendarConflictInfo(
                  bookingId: (raw['id'] ?? '').toString(),
                  referenceCode: (raw['reference'] as String?) ?? '',
                  renterName: (raw['renter_name'] as String?) ?? 'Renter',
                  startsAtUtc: evStart,
                  endsAtUtc: evEnd,
                  status: status,
                  options: const <String>[
                    'Reschedule',
                    'Cancel & full refund',
                  ],
                ),
              );
            }
          }
        }
        return conflicts;
      });

  @override
  Future<Result<List<StaffCalendarEvent>, AppFailure>> createBlocks({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required BlockReason reason,
    required String title,
    required StaffMeDto? staffMe,
    String? notes,
    int recurringWeeks = 1,
    bool allowConflicts = false,
  }) =>
      _guard(() async {
        final res = await _dio.post<dynamic>(
          _v1('/staff/blocks'),
          data: <String, dynamic>{
            'venue_id': venueId,
            'starts_at': startsAtUtc.toUtc().toIso8601String(),
            'ends_at': endsAtUtc.toUtc().toIso8601String(),
            'reason': reason.wireValue,
            'title': title.trim(),
            if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
            'recurring_weekly_count': recurringWeeks.clamp(1, 52),
            'allow_conflicts': allowConflicts,
          },
        );
        final json = _asMap(res.data);
        final blocks = _asMapList(json['blocks']);
        final conflicts = _asMapList(json['conflicts']);
        if (conflicts.isNotEmpty && !allowConflicts && blocks.isEmpty) {
          throw ConflictFailure(
            message:
                '${conflicts.length} existing booking(s) overlap this window.',
            code: ErrorCode.slotUnavailable,
          );
        }

        final events = blocks.map((b) {
          final blockReason =
              BlockReason.fromWire((b['reason'] as String?) ?? reason.wireValue);
          return StaffCalendarEvent(
            id: (b['id'] ?? '').toString(),
            kind: CalendarEventKind.block,
            colorKey: blockReason == BlockReason.priorityReservation
                ? CalendarColorKey.institutePriority
                : CalendarColorKey.maintenance,
            venueId: (b['venue_id'] ?? venueId).toString(),
            venueName: (b['venue_name'] as String?) ?? 'Campus Venue',
            title: (b['title'] as String?) ?? title.trim(),
            startsAtUtc: _parseUtc(b['starts_at'], fallback: startsAtUtc),
            endsAtUtc: _parseUtc(b['ends_at'], fallback: endsAtUtc),
            blockReason: blockReason,
            notes: b['notes'] as String?,
          );
        }).toList(growable: false);

        _emitLocalEvent(
          StaffRealtimeEventType.calendarChanged,
          'Venue block created: ${title.trim()}',
        );
        return events;
      });

  @override
  Future<Result<StaffCalendarEvent, AppFailure>> createInternalBooking({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required String title,
    required int attendees,
    required StaffMeDto? staffMe,
    String? notes,
  }) =>
      _guard(() async {
        final res = await _dio.post<dynamic>(
          _v1('/staff/bookings/internal'),
          data: <String, dynamic>{
            'venue_id': venueId,
            'starts_at': startsAtUtc.toUtc().toIso8601String(),
            'ends_at': endsAtUtc.toUtc().toIso8601String(),
            'title': title.trim(),
            'attendees': attendees,
            if (notes != null && notes.trim().isNotEmpty)
              'internal_notes': notes.trim(),
          },
        );
        final json = _asMap(res.data);
        final id = (json['id'] ?? '').toString();
        final event = StaffCalendarEvent(
          id: id,
          bookingId: id,
          kind: CalendarEventKind.booking,
          colorKey: CalendarColorKey.internal,
          venueId: (json['venue_id'] ?? venueId).toString(),
          venueName: (json['venue_name'] as String?) ?? 'Campus Venue',
          title: title.trim(),
          reference: json['reference'] as String?,
          status: BookingStatus.fromWire(
            (json['status'] as String?) ?? 'confirmed',
          ),
          renterName: staffMe?.user.name ?? 'Internal',
          startsAtUtc: _parseUtc(json['starts_at'], fallback: startsAtUtc),
          endsAtUtc: _parseUtc(json['ends_at'], fallback: endsAtUtc),
          notes: notes?.trim(),
        );
        _emitLocalEvent(
          StaffRealtimeEventType.calendarChanged,
          'Internal event added: ${title.trim()}',
          bookingId: id,
        );
        return event;
      });

  @override
  Future<Result<void, AppFailure>> deleteBlock({
    required String blockId,
    required StaffMeDto? staffMe,
  }) =>
      _guard(() async {
        await _dio.delete<dynamic>(
          _v1('/staff/blocks/${Uri.encodeComponent(blockId)}'),
        );
        _emitLocalEvent(
          StaffRealtimeEventType.calendarChanged,
          'Venue block removed',
        );
      });

  @override
  Future<Result<PriorityReservationOutcome, AppFailure>>
      createPriorityReservation({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required String title,
    required StaffMeDto? staffMe,
    String? notes,
  }) =>
      _guard(() async {
        final res = await _dio.post<dynamic>(
          _v1('/staff/priority-reservations'),
          data: <String, dynamic>{
            'venue_id': venueId,
            'starts_at': startsAtUtc.toUtc().toIso8601String(),
            'ends_at': endsAtUtc.toUtc().toIso8601String(),
            'title': title.trim(),
            if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
          },
        );
        final json = _asMap(res.data);
        final blockId = (json['block_id'] ?? '').toString();
        final affected = _asMapList(json['affected_bookings']).map((a) {
          return CalendarConflictInfo(
            bookingId: (a['booking_id'] ?? '').toString(),
            referenceCode: (a['reference'] as String?) ?? '',
            renterName: (a['renter_name'] as String?) ?? 'Renter',
            startsAtUtc: _parseUtc(a['starts_at']),
            endsAtUtc: _parseUtc(a['ends_at']),
            status: BookingStatus.fromWire((a['status'] as String?) ?? 'confirmed'),
            options: List<String>.from((a['options'] as List?) ?? const []),
          );
        }).toList(growable: false);

        final event = StaffCalendarEvent(
          id: blockId,
          kind: CalendarEventKind.block,
          colorKey: CalendarColorKey.institutePriority,
          venueId: (json['venue_id'] ?? venueId).toString(),
          venueName: (json['venue_name'] as String?) ?? 'Campus Venue',
          title: (json['title'] as String?) ?? title.trim(),
          startsAtUtc: _parseUtc(json['starts_at'], fallback: startsAtUtc),
          endsAtUtc: _parseUtc(json['ends_at'], fallback: endsAtUtc),
          blockReason: BlockReason.priorityReservation,
          notes: notes?.trim(),
        );
        _emitLocalEvent(
          StaffRealtimeEventType.calendarChanged,
          'Priority reservation set: ${title.trim()}',
        );

        return PriorityReservationOutcome(
          blockId: blockId,
          event: event,
          affectedBookings: affected,
          undoToken: (json['undo_token'] as String?) ?? '',
          undoExpiresAtUtc: _parseUtc(
            json['undo_expires_at'],
            fallback: DateTime.now().toUtc().add(const Duration(seconds: 30)),
          ),
        );
      });

  @override
  Future<Result<void, AppFailure>> undoPriorityReservation({
    required String blockId,
    required String undoToken,
    required StaffMeDto? staffMe,
  }) =>
      _guard(() async {
        await _dio.post<dynamic>(
          _v1(
            '/staff/priority-reservations/'
            '${Uri.encodeComponent(blockId)}/undo',
          ),
          data: <String, dynamic>{'undo_token': undoToken},
        );
        _emitLocalEvent(
          StaffRealtimeEventType.calendarChanged,
          'Priority reservation undone',
        );
      });

  @override
  Future<Result<PassVerificationOutcome, AppFailure>> verifyPass(
    String token, {
    required StaffMeDto? staffMe,
  }) =>
      _guard(() async {
        final trimmed = token.trim();
        if (trimmed.isEmpty) {
          return const PassVerificationOutcome(
            valid: false,
            message: 'Scan or enter a QR pass token.',
          );
        }
        final res = await _dio.get<dynamic>(
          _v1('/pass/verify/${Uri.encodeComponent(trimmed)}'),
        );
        final json = _asMap(res.data);
        final valid = json['valid'] == true;
        final refCode = json['reference'] as String?;
        final reason = json['reason'] as String?;
        return PassVerificationOutcome(
          valid: valid,
          message: reason ??
              (valid
                  ? 'Valid entry pass${refCode != null ? ' ($refCode)' : ''}.'
                  : 'Pass could not be verified.'),
          bookingId: json['booking_id']?.toString(),
          referenceCode: refCode,
          venueName: json['venue_name'] as String?,
          renterName: json['renter_name'] as String?,
          startsAtUtc: json['starts_at'] == null
              ? null
              : _parseUtc(json['starts_at']),
          endsAtUtc: json['ends_at'] == null ? null : _parseUtc(json['ends_at']),
          attendees: (json['attendees'] as num?)?.toInt(),
        );
      });

  @override
  Future<Result<List<StaffNotificationItem>, AppFailure>> listNotifications() =>
      _guard(() async {
        final res = await _dio.get<dynamic>(
          _v1('/staff/notifications'),
          queryParameters: const <String, dynamic>{'limit': 100},
        );
        final data = _asMap(res.data);
        return _asMapList(data['items']).map((n) {
          final evWire = (n['event'] as String?) ?? 'booking_requested';
          final event = NotificationEvent.fromWire(evWire);
          final bookingId = n['booking_id']?.toString();
          return StaffNotificationItem(
            id: (n['id'] ?? '').toString(),
            event: event,
            title: _firstNonEmpty([n['subject']]) ?? _defaultNotificationTitle(event),
            body: (n['body'] as String?) ?? '',
            isRead: n['read_at'] != null,
            createdAtUtc: _parseUtc(n['created_at']),
            bookingId: bookingId,
            bookingReference: bookingId == null ? null : _referenceCache[bookingId],
          );
        }).toList(growable: false);
      });

  @override
  Future<Result<void, AppFailure>> markNotificationRead(String id) =>
      _guard(() async {
        await _dio.post<dynamic>(
          _v1('/staff/notifications/${Uri.encodeComponent(id)}/read'),
        );
      });

  @override
  Future<Result<void, AppFailure>> markAllNotificationsRead() =>
      _guard(() async {
        await _dio.post<dynamic>(_v1('/staff/notifications/read-all'));
      });

  @override
  Future<Result<void, AppFailure>> registerPushDevice(String token) =>
      _guard(() async {
        final platform = switch (defaultTargetPlatform) {
          TargetPlatform.iOS || TargetPlatform.macOS => 'ios',
          TargetPlatform.android => 'android',
          _ => 'web',
        };
        await _dio.post<dynamic>(
          _v1('/me/devices'),
          data: <String, dynamic>{
            'token': token.trim(),
            'platform': platform,
            'device_name': 'SJB Staff Console',
          },
        );
      });

  @override
  Future<Result<List<StaffPaymentRecord>, AppFailure>> listPayments({
    required StaffMeDto? staffMe,
  }) =>
      _guard(() async {
        await _warmBookingMetaIfPermitted(staffMe);
        final res = await _dio.get<dynamic>(
          _v1('/staff/payments'),
          queryParameters: const <String, dynamic>{'limit': 100},
        );
        final items = _asMapList(_asMap(res.data)['items']);
        return items.map((p) {
          final bookingId = (p['booking_id'] ?? '').toString();
          final meta = _bookingMetaCache[bookingId];
          final receipt = p['receipt'] as String?;
          return StaffPaymentRecord(
            id: (p['id'] ?? '').toString(),
            bookingId: bookingId,
            bookingReference:
                meta?.ref ?? receipt ?? _shortRef(bookingId),
            venueName: meta?.venue ?? 'Campus Venue',
            renterName: meta?.renter ?? 'Renter',
            amountPaise: (p['amount_paise'] as num?)?.toInt() ?? 0,
            status: PaymentStatus.fromWire(
              (p['status'] as String?) ?? 'created',
            ),
            method: PaymentMethodKind.fromWire(
              (p['method'] as String?) ?? 'other',
            ),
            createdAtUtc: _parseUtc(p['created_at']),
            capturedAtUtc: p['captured_at'] == null
                ? null
                : _parseUtc(p['captured_at']),
            providerOrderId: p['razorpay_order_id'] as String?,
          );
        }).toList(growable: false);
      });

  @override
  Future<Result<List<StaffDepositRecord>, AppFailure>> listDeposits({
    required StaffMeDto? staffMe,
  }) =>
      _guard(() async {
        final res = await _dio.get<dynamic>(
          _v1('/staff/deposits/due'),
          queryParameters: const <String, dynamic>{
            'include_all_held': true,
            'limit': 100,
          },
        );
        return _asMapList(_asMap(res.data)['items']).map((d) {
          final bookingId = (d['booking_id'] ?? '').toString();
          final endsAt = _parseUtc(d['event_ends_at'] ?? d['created_at']);
          final eligibleAt = _parseUtc(d['eligible_at'], fallback: endsAt);
          return StaffDepositRecord(
            id: (d['id'] ?? '').toString(),
            bookingId: bookingId,
            bookingReference: (d['booking_reference'] as String?) ??
                _referenceCache[bookingId] ??
                _shortRef(bookingId),
            venueName: (d['venue_name'] as String?) ?? 'Campus Venue',
            renterName: (d['renter_name'] as String?) ?? 'Renter',
            amountPaise: (d['amount_paise'] as num?)?.toInt() ?? 0,
            status: DepositStatus.fromWire((d['status'] as String?) ?? 'held'),
            eventEndsAtUtc: endsAt,
            eligibleAtUtc: eligibleAt,
            isDue: d['is_due'] == true,
            releasedAmountPaise:
                (d['released_amount_paise'] as num?)?.toInt() ?? 0,
          );
        }).toList(growable: false);
      });

  @override
  Future<Result<List<StaffInvoiceRecord>, AppFailure>> listInvoices({
    required StaffMeDto? staffMe,
  }) =>
      _guard(() async {
        await _warmBookingMetaIfPermitted(staffMe);
        final res = await _dio.get<dynamic>(
          _v1('/staff/invoices'),
          queryParameters: const <String, dynamic>{'limit': 100},
        );
        return _asMapList(_asMap(res.data)['items']).map((inv) {
          final bookingId = (inv['booking_id'] ?? '').toString();
          final meta = _bookingMetaCache[bookingId];
          final totals = inv['totals'] is Map
              ? _asMap(inv['totals'])
              : const <String, dynamic>{};
          final taxable = ((totals['taxable_paise'] ??
                      totals['taxable_subtotal_paise'] ??
                      totals['subtotal_paise'] ??
                      0) as num)
                  .toInt();
          final cgst = (totals['cgst_paise'] as num?)?.toInt() ?? 0;
          final sgst = (totals['sgst_paise'] as num?)?.toInt() ?? 0;
          final igst = (totals['igst_paise'] as num?)?.toInt() ?? 0;
          final gst = ((totals['gst_paise'] ??
                      totals['tax_paise'] ??
                      (cgst + sgst + igst)) as num)
                  .toInt();
          final deposit = (totals['deposit_paise'] as num?)?.toInt() ?? 0;
          final total = ((totals['total_paise'] ??
                      (taxable + gst + deposit)) as num)
                  .toInt();
          final gstLabel = igst > 0
              ? 'IGST 18%'
              : (cgst > 0 || sgst > 0)
                  ? 'CGST 9% + SGST 9%'
                  : gst > 0
                      ? 'GST 18%'
                      : 'GST exempt';

          return StaffInvoiceRecord(
            id: (inv['id'] ?? '').toString(),
            number: (inv['number'] as String?) ?? '',
            bookingId: bookingId,
            bookingReference: _firstNonEmpty([
                  totals['booking_reference'],
                  meta?.ref,
                ]) ??
                _shortRef(bookingId),
            renterName: _firstNonEmpty([
                  totals['renter_name'],
                  meta?.renter,
                ]) ??
                'Renter',
            venueName: _firstNonEmpty([
                  totals['venue_name'],
                  meta?.venue,
                ]) ??
                'Campus Venue',
            kind: (inv['kind'] as String?) ?? 'tax_invoice',
            taxablePaise: taxable,
            gstPaise: gst,
            depositPaise: deposit,
            totalPaise: total,
            issuedAtUtc: _parseUtc(inv['issued_at']),
            gstSplitLabel: gstLabel,
          );
        }).toList(growable: false);
      });

  @override
  Future<Result<StaffReconciliationSummary, AppFailure>> getReconciliation(
    DateTime dateIst, {
    required StaffMeDto? staffMe,
  }) =>
      _guard(() async {
        final ist = toIstWallClock(dateIst);
        final y = ist.year.toString().padLeft(4, '0');
        final m = ist.month.toString().padLeft(2, '0');
        final d = ist.day.toString().padLeft(2, '0');
        final res = await _dio.get<dynamic>(
          _v1('/staff/payments/reconciliation'),
          queryParameters: <String, dynamic>{'date': '$y-$m-$d'},
        );
        final json = _asMap(res.data);
        final parsedDate = DateTime.tryParse('${json['date']}T00:00:00Z') ??
            DateTime.utc(ist.year, ist.month, ist.day);

        return StaffReconciliationSummary(
          dateIst: parsedDate,
          totalRecords: (json['total_records'] as num?)?.toInt() ?? 0,
          matchedCount: (json['matched_count'] as num?)?.toInt() ?? 0,
          mismatchCount: (json['mismatch_count'] as num?)?.toInt() ?? 0,
          totalCapturedPaise:
              (json['total_captured_paise'] as num?)?.toInt() ?? 0,
        );
      });

  @override
  Future<Result<StaffBookingDocument, AppFailure>> verifyDocument({
    required String bookingId,
    required String documentId,
    required bool verified,
    required StaffMeDto? staffMe,
    String? note,
  }) =>
      _guard(() async {
        final res = await _dio.patch<dynamic>(
          _v1('/staff/documents/$documentId'),
          data: <String, dynamic>{
            'verified': verified,
            if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
          },
        );
        final d = _asMap(res.data);
        final rawUrl = _firstNonEmpty([
              d['preview_url'],
              d['presigned_url'],
              d['download_url'],
              d['url'],
            ]) ??
            '';
        return StaffBookingDocument(
          id: (d['id'] ?? documentId).toString(),
          kind: DocumentKind.fromWire((d['kind'] as String?) ?? 'other'),
          filename: _firstNonEmpty([d['filename'], d['file_name']]) ?? 'Document',
          mime: _firstNonEmpty([d['mime'], d['content_type']]) ?? 'application/pdf',
          sizeBytes: ((d['size'] ?? d['byte_size']) as num?)?.toInt() ?? 0,
          status: DocumentStatus.fromWire(
            (d['status'] as String?) ?? (verified ? 'verified' : 'rejected'),
          ),
          previewUrl: rawUrl,
          summaryNote: _firstNonEmpty([
            d['summary_note'],
            d['note'],
            note,
          ]),
        );
      });

  @override
  Future<Result<Uint8List, AppFailure>> downloadDocumentBytes({
    required String documentId,
    required StaffMeDto? staffMe,
    String? fallbackUrl,
  }) =>
      _guard(() async {
        try {
          final res = await _dio.get<List<int>>(
            _v1('/staff/documents/$documentId/download'),
            options: Options(responseType: ResponseType.bytes),
          );
          final data = res.data;
          if (data != null && data.isNotEmpty) {
            return Uint8List.fromList(data);
          }
        } on DioException catch (e) {
          if (fallbackUrl == null || fallbackUrl.isEmpty) rethrow;
          if (e.response?.statusCode != 404 && e.response?.statusCode != 405) {
            rethrow;
          }
        }
        if (fallbackUrl != null && fallbackUrl.isNotEmpty) {
          final res = await _dio.get<List<int>>(
            fallbackUrl,
            options: Options(responseType: ResponseType.bytes),
          );
          final data = res.data;
          if (data != null && data.isNotEmpty) {
            return Uint8List.fromList(data);
          }
        }
        throw const UnexpectedFailure(message: 'Document file is empty.');
      });

  @override
  Future<Result<void, AppFailure>> refundPayment({
    required String paymentId,
    required int amountPaise,
    required String reason,
    required StaffMeDto? staffMe,
  }) =>
      _guard(() async {
        await _dio.post<dynamic>(
          _v1('/staff/payments/$paymentId/refund'),
          data: <String, dynamic>{
            'amount_paise': amountPaise,
            'reason': reason.trim(),
          },
        );
      });

  @override
  Future<Result<void, AppFailure>> releaseDeposit({
    required String depositId,
    required int deductionPaise,
    required StaffMeDto? staffMe,
    String? notes,
  }) =>
      _guard(() async {
        await _dio.post<dynamic>(
          _v1('/staff/deposits/$depositId/release'),
          data: <String, dynamic>{
            'deductions': deductionPaise > 0
                ? <Map<String, dynamic>>[
                    <String, dynamic>{
                      'reason': (notes != null && notes.trim().isNotEmpty)
                          ? notes.trim()
                          : 'Post-event settlement deduction',
                      'amount_paise': deductionPaise,
                    },
                  ]
                : const <Object>[],
            if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
          },
        );
      });

  @override
  Future<Result<void, AppFailure>> reissueInvoice({
    required String invoiceId,
    required String reason,
    required StaffMeDto? staffMe,
  }) =>
      _guard(() async {
        await _dio.post<dynamic>(
          _v1('/staff/invoices/$invoiceId/reissue'),
          data: <String, dynamic>{'reason': reason.trim()},
        );
      });

  @override
  Future<Result<Uint8List, AppFailure>> downloadInvoicePdfBytes({
    required String invoiceId,
    required StaffMeDto? staffMe,
  }) =>
      _guard(() async {
        final res = await _dio.get<List<int>>(
          _v1('/staff/invoices/$invoiceId/pdf'),
          options: Options(responseType: ResponseType.bytes),
        );
        final data = res.data;
        if (data == null || data.isEmpty) {
          throw const UnexpectedFailure(message: 'Invoice PDF was empty.');
        }
        return Uint8List.fromList(data);
      });

  @override
  Future<Result<void, AppFailure>> requestEmailTwoFactorCode(
    String tempToken,
  ) =>
      _guard(() async {
        await _dio.post<dynamic>(
          _v1('/staff/auth/2fa/request-email-code'),
          data: <String, dynamic>{'temp_token': tempToken},
        );
      });

  @override
  Future<Result<void, AppFailure>> requestPasswordReset(String email) =>
      _guard(() async {
        await _dio.post<dynamic>(
          _v1('/staff/auth/password-reset/request'),
          data: <String, dynamic>{'email': email.trim()},
        );
      });

  @override
  Future<Result<void, AppFailure>> confirmPasswordReset({
    required String email,
    required String code,
    required String newPassword,
  }) =>
      _guard(() async {
        await _dio.post<dynamic>(
          _v1('/staff/auth/password-reset/confirm'),
          data: <String, dynamic>{
            'email': email.trim(),
            'code': code.trim(),
            'new_password': newPassword,
          },
        );
      });

  @override
  Future<Result<String, AppFailure>> enrollTotp() => _guard(() async {
        final res = await _dio.post<dynamic>(_v1('/staff/auth/totp/enroll'));
        final json = _asMap(res.data);
        return (json['provisioning_uri'] as String?) ?? '';
      });

  @override
  Future<Result<void, AppFailure>> confirmTotp(String code) => _guard(() async {
        await _dio.post<dynamic>(
          _v1('/staff/auth/totp/confirm'),
          data: <String, dynamic>{'code': code.trim()},
        );
      });

  Future<void> _warmBookingMetaIfPermitted(StaffMeDto? staffMe) async {
    if (staffMe != null && !staffMe.hasPermission(PermissionCode.bookingsView)) {
      return;
    }
    if (_bookingMetaCache.isNotEmpty) return;
    try {
      final res = await _dio.get<dynamic>(
        _v1('/staff/bookings'),
        queryParameters: const <String, dynamic>{'limit': 100},
      );
      for (final item in _asMapList(_asMap(res.data)['items'])) {
        _mapBookingSummary(item);
      }
    } on DioException {
      // Finance users without bookings.view safely fall back to receipt / ID.
    }
  }

  void _emitLocalEvent(
    StaffRealtimeEventType type,
    String summary, {
    String? bookingId,
  }) {
    if (_disposed || _realtimeController.isClosed) return;
    _realtimeController.add(
      StaffRealtimeEvent(
        id: 'local-${DateTime.now().microsecondsSinceEpoch}',
        type: type,
        summary: summary,
        occurredAtUtc: DateTime.now().toUtc(),
        bookingId: bookingId,
      ),
    );
  }

  KpiMetricDto _mapKpiTile(String key, Map<String, dynamic> tile) {
    final delta = (tile['delta_percent'] as num?)?.toDouble();
    final deltaLabel = delta == null
        ? 'Current period'
        : '${delta >= 0 ? '+' : ''}${delta.toStringAsFixed(1)}% vs prior';
    return KpiMetricDto(
      label: (tile['label'] as String?) ?? key,
      valueLabel: (tile['formatted'] as String?) ??
          (tile['value']?.toString() ?? '0'),
      deltaLabel: deltaLabel,
      deltaPositive: (delta ?? 0) >= 0,
      sparkline: (tile['sparkline'] as List?)
              ?.whereType<num>()
              .map((n) => n.toDouble())
              .toList(growable: false) ??
          const <double>[],
    );
  }

  StaffCalendarEvent _mapDashboardScheduleItem(Map<String, dynamic> row) {
    final id = (row['booking_id'] ?? row['id'] ?? '').toString();
    final status = BookingStatus.fromWire((row['status'] as String?) ?? 'confirmed');
    final isInternal = row['is_internal'] == true;
    return StaffCalendarEvent(
      id: id,
      bookingId: id,
      kind: CalendarEventKind.booking,
      colorKey: isInternal
          ? CalendarColorKey.internal
          : status == BookingStatus.confirmed
              ? CalendarColorKey.confirmed
              : CalendarColorKey.pendingHold,
      venueId: (row['venue_id'] ?? '').toString(),
      venueName: (row['venue_name'] as String?) ?? 'Campus Venue',
      title: (row['title'] as String?) ?? 'Campus Event',
      reference: row['reference'] as String?,
      status: status,
      renterName: row['renter_name'] as String?,
      startsAtUtc: _parseUtc(row['starts_at']),
      endsAtUtc: _parseUtc(row['ends_at']),
    );
  }

  StaffTimelineEntry _mapRecentActivityItem(Map<String, dynamic> row) {
    final evType = (row['event_type'] as String?) ?? 'created';
    final venueName = row['venue_name'] as String?;
    final ref = row['booking_reference'] as String?;
    final baseTitle = _humanEventTitle(evType);
    final label = ref != null && venueName != null
        ? '$baseTitle · $ref ($venueName)'
        : baseTitle;
    return StaffTimelineEntry(
      id: (row['id'] ?? '').toString(),
      bookingId: _firstNonEmpty([row['booking_id']?.toString()]),
      type: BookingEventType.fromWire(evType),
      title: label,
      occurredAtUtc: _parseUtc(row['created_at']),
      actorName: row['actor_name'] as String?,
      note: row['note'] as String?,
    );
  }

  StaffConsoleBooking _mapBookingSummary(Map<String, dynamic> json) {
    final id = (json['id'] ?? json['booking_id'] ?? '').toString();
    final ref = (json['reference'] as String?) ?? '';
    final venueName = (json['venue_name'] as String?) ?? 'Campus Venue';
    final renterName = (json['renter_name'] as String?) ?? 'Renter';
    final version = (json['version'] as num?)?.toInt() ?? 1;
    final eventDetails = json['event_details'] is Map
        ? _asMap(json['event_details'])
        : const <String, dynamic>{};
    final org = _firstNonEmpty([
          eventDetails['billing_name'],
          eventDetails['organisation'],
          eventDetails['organization'],
          json['organisation'],
          json['organization'],
          json['billing_name'],
        ]) ??
        '';
    final sla =
        json['sla'] is Map ? _asMap(json['sla']) : const <String, dynamic>{};
    final renterWire = (json['renter_type'] as String?) ?? 'external_individual';
    final category = RenterCategory.fromWire(renterWire);
    final needsPrincipal = json['needs_principal'] == true;
    final assignedRole = json['assigned_to_role'] as String?;
    final totalPaise = (json['total_paise'] as num?)?.toInt() ?? 0;

    if (id.isNotEmpty) {
      _versionCache[id] = version;
      if (ref.isNotEmpty) {
        _referenceCache[id] = ref;
      }
      _bookingMetaCache[id] = (
        ref: ref.isNotEmpty ? ref : _shortRef(id),
        venue: venueName,
        renter: org.isNotEmpty ? org : renterName,
      );
    }

    final venueIdStr = (json['venue_id'] ?? '').toString();
    final rawVenueThumb = _firstNonEmpty([
      json['venue_cover_url'],
      json['venue_thumb_url'],
      json['venue_image_url'],
    ]);
    final normalizedVenueThumb = rawVenueThumb == null
        ? null
        : normalizeRemoteUrl(
            rawVenueThumb,
            originBaseUrl: normalizeOriginBaseUrl(_dio.options.baseUrl),
          );

    return StaffConsoleBooking(
      id: id,
      referenceCode: ref,
      venueId: venueIdStr,
      venueName: venueName,
      venueCapacity: (json['venue_capacity'] as num?)?.toInt() ?? 0,
      venueCategory: _firstNonEmpty([
            json['venue_category'],
            json['category'],
          ]) ??
          '',
      venueThumbUrl: normalizedVenueThumb,
      eventName: _firstNonEmpty([
            json['event_title'],
            eventDetails['title'],
            eventDetails['name'],
            json['title'],
          ]) ??
          'Campus Event',
      eventType: _firstNonEmpty([
            json['event_type'],
            eventDetails['event_type'],
            eventDetails['category'],
          ]) ??
          (category == RenterCategory.internal ? 'Internal' : 'External'),
      purpose: _firstNonEmpty([
            json['purpose'],
            eventDetails['purpose'],
            eventDetails['description'],
          ]) ??
          '',
      aiSummary: _firstNonEmpty([
            json['ai_summary'],
            eventDetails['ai_summary'],
            json['purpose'],
            eventDetails['purpose'],
          ]) ??
          '',
      aiKeyword: _firstNonEmpty([
            json['ai_keyword'],
            eventDetails['ai_keyword'],
            json['event_type'],
            eventDetails['event_type'],
          ]) ??
          '',
      layoutLabel: _firstNonEmpty([
            eventDetails['layout'],
            json['layout'],
          ]) ??
          'Standard seating',
      renterId: (json['user_id'] ?? '').toString(),
      renterName: renterName,
      organisationName: org,
      renterCategory: category,
      renterVerified: true,
      startsAtUtc: _parseUtc(json['starts_at']),
      endsAtUtc: _parseUtc(json['ends_at']),
      attendees: (json['attendees'] as num?)?.toInt() ?? 1,
      totalPayablePaise: totalPaise,
      status: BookingStatus.fromWire((json['status'] as String?) ?? 'requested'),
      version: version,
      needsPrincipal: needsPrincipal,
      escalationReasons: needsPrincipal
          ? <String>[
              if (sla['label'] is String && (sla['label'] as String).isNotEmpty)
                sla['label'] as String
              else
                'Principal escalation required',
            ]
          : const <String>[],
      approvalProgress: StaffApprovalProgress(
        policyName: 'Campus approval policy',
        mode: ApprovalPolicyMode.sequential,
        steps: const <StaffApprovalStep>[],
        allowedRolesNow: assignedRole != null ? <String>[assignedRole] : const [],
        blockAdminOnly: needsPrincipal,
        isSatisfied: false,
        isRejected: false,
        summaryText: assignedRole != null
            ? 'Pending ${assignedRole.replaceAll('_', ' ')}'
            : 'Pending staff review',
        nextActor: assignedRole,
      ),
      checks: const <StaffAutomaticCheck>[],
      quote: PriceQuoteDto(
        lines: const <PriceQuoteLineDto>[],
        taxableSubtotalPaise: totalPaise,
        gstPaise: 0,
        depositPaise: 0,
        totalPayablePaise: totalPaise,
        taxSummaryNote: '',
      ),
      addons: const <StaffBookingAddonItem>[],
      documents: const <StaffBookingDocument>[],
      renterHistory: const StaffRenterHistory(
        totalBookings: 0,
        completedBookings: 0,
        cancelledBookings: 0,
        rejectedBookings: 0,
      ),
      timeline: const <StaffTimelineEntry>[],
      notes: const <StaffTimelineEntry>[],
      callLogs: const <StaffTimelineEntry>[],
      createdAtUtc: _parseUtc(json['created_at'] ?? json['submitted_at']),
      slaTargetHours: (sla['sla_hours'] as num?)?.toInt() ?? 24,
    );
  }

  StaffConsoleBooking _mapBookingDetail(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString();
    final ref = (json['reference'] as String?) ?? '';
    final venueName = (json['venue_name'] as String?) ?? 'Campus Venue';
    final version = (json['version'] as num?)?.toInt() ?? 1;

    final renter = json['renter'] is Map
        ? _asMap(json['renter'])
        : const <String, dynamic>{};
    final renterName = (renter['name'] as String?) ??
        (json['renter_name'] as String?) ??
        'Renter';
    final eventDetails = json['event_details'] is Map
        ? _asMap(json['event_details'])
        : const <String, dynamic>{};
    final org = _firstNonEmpty([
          eventDetails['billing_name'],
          eventDetails['organisation'],
          eventDetails['organization'],
          json['organisation'],
          json['organization'],
          renter['organisation'],
          renter['organization'],
        ]) ??
        '';
    final sla =
        json['sla'] is Map ? _asMap(json['sla']) : const <String, dynamic>{};
    final totalPaise = (json['total_paise'] as num?)?.toInt() ?? 0;

    if (id.isNotEmpty) {
      _versionCache[id] = version;
      if (ref.isNotEmpty) {
        _referenceCache[id] = ref;
      }
      _bookingMetaCache[id] = (
        ref: ref.isNotEmpty ? ref : _shortRef(id),
        venue: venueName,
        renter: org.isNotEmpty ? org : renterName,
      );
    }

    final timeline = _asMapList(json['timeline']).map(_mapEvent).toList();
    final notes = _asMapList(json['notes']).map(_mapEvent).toList();
    final callLogs = _asMapList(json['call_logs']).map(_mapEvent).toList();

    final approvalJson = json['approval_progress'] is Map
        ? _asMap(json['approval_progress'])
        : const <String, dynamic>{};
    final steps = _asMapList(approvalJson['steps']).map((s) {
      final rawState = (s['status'] as String?) ?? 'pending';
      final state = switch (rawState) {
        'approved' => ApprovalStepState.approved,
        'rejected' => ApprovalStepState.rejected,
        'skipped' => ApprovalStepState.skipped,
        _ => ApprovalStepState.pending,
      };
      return StaffApprovalStep(
        stepOrder: (s['step_order'] as num?)?.toInt() ?? 1,
        requiredRole: (s['required_role'] as String?) ?? 'administration',
        state: state,
        decidedByName: s['decided_by_name'] as String?,
        decidedAtUtc: s['decided_at'] == null
            ? null
            : _parseUtc(s['decided_at']),
        note: s['reason'] as String?,
      );
    }).toList(growable: false);

    final decidedSteps = steps
        .where(
          (s) =>
              s.state == ApprovalStepState.approved ||
              s.state == ApprovalStepState.rejected,
        )
        .toList(growable: false);
    final latestDecidedStep =
        decidedSteps.isNotEmpty ? decidedSteps.last : null;

    final checks = _asMapList(json['automatic_checks']).map((c) {
      final rawStatus = (c['status'] as String?) ?? 'pass';
      final checkStatus = switch (rawStatus) {
        'fail' => AutomaticCheckStatus.fail,
        'warn' => AutomaticCheckStatus.warn,
        _ => AutomaticCheckStatus.pass,
      };
      return StaffAutomaticCheck(
        key: (c['key'] as String?) ?? 'check',
        title: (c['title'] as String?) ?? 'Check',
        explanation:
            _firstNonEmpty([c['explanation'], c['detail']]) ?? '',
        status: checkStatus,
      );
    }).toList(growable: false);

    final addons = _asMapList(json['addons']).map((a) {
      return StaffBookingAddonItem(
        id: (a['addon_id'] ?? a['id'] ?? '').toString(),
        name: (a['name'] as String?) ?? 'Add-on',
        quantity: ((a['qty'] ?? a['quantity'] ?? 1) as num).toInt(),
        unit: AddonUnit.fromWire((a['unit'] as String?) ?? 'piece'),
        unitPricePaise: (a['unit_price_paise'] as num?)?.toInt() ?? 0,
      );
    }).toList(growable: false);

    final documents = _asMapList(json['documents']).map((d) {
      final rawDocUrl = _firstNonEmpty([
            d['preview_url'],
            d['presigned_url'],
            d['download_url'],
            d['public_url'],
            d['url'],
          ]) ??
          '';
      final resolvedUrl = rawDocUrl.isEmpty
          ? ''
          : normalizeRemoteUrl(
              rawDocUrl,
              originBaseUrl: normalizeOriginBaseUrl(_dio.options.baseUrl),
            );
      return StaffBookingDocument(
        id: (d['id'] ?? '').toString(),
        kind: DocumentKind.fromWire((d['kind'] as String?) ?? 'other'),
        filename: _firstNonEmpty([d['filename'], d['file_name']]) ?? 'Document',
        mime: _firstNonEmpty([d['mime'], d['content_type']]) ?? 'application/pdf',
        sizeBytes: ((d['size'] ?? d['byte_size']) as num?)?.toInt() ?? 0,
        status: DocumentStatus.fromWire((d['status'] as String?) ?? 'pending'),
        previewUrl: resolvedUrl,
        summaryNote: _firstNonEmpty([
          d['summary_note'],
          d['rejection_reason'],
          d['note'],
        ]),
      );
    }).toList(growable: false);

    final historyJson = json['renter_history'] is Map
        ? _asMap(json['renter_history'])
        : const <String, dynamic>{};

    final conditions = (json['conditions'] as List?)
            ?.map((e) => e.toString())
            .where((s) => s.trim().isNotEmpty)
            .toList(growable: false) ??
        const <String>[];
    final escalationReasons = (json['escalation_reasons'] as List?)
            ?.map((e) => e.toString())
            .where((s) => s.trim().isNotEmpty)
            .toList(growable: false) ??
        const <String>[];

    final snapshot = json['price_snapshot'] is Map
        ? _asMap(json['price_snapshot'])
        : const <String, dynamic>{};

    final rawDetailThumb = _firstNonEmpty([
      json['venue_cover_url'],
      json['venue_thumb_url'],
      json['venue_image_url'],
    ]);
    final detailThumbUrl = rawDetailThumb == null
        ? null
        : normalizeRemoteUrl(
            rawDetailThumb,
            originBaseUrl: normalizeOriginBaseUrl(_dio.options.baseUrl),
          );

    return StaffConsoleBooking(
      id: id,
      referenceCode: ref,
      venueId: (json['venue_id'] ?? '').toString(),
      venueName: venueName,
      venueCapacity: (json['venue_capacity'] as num?)?.toInt() ?? 0,
      venueCategory: _firstNonEmpty([
            json['venue_category'],
            json['category'],
          ]) ??
          '',
      venueThumbUrl: detailThumbUrl,
      eventName: _firstNonEmpty([
            json['event_title'],
            eventDetails['title'],
            eventDetails['name'],
            json['title'],
          ]) ??
          'Campus Event',
      eventType: _firstNonEmpty([
            json['event_type'],
            eventDetails['event_type'],
            eventDetails['category'],
          ]) ??
          'Academic / Conference',
      purpose: _firstNonEmpty([
            json['purpose'],
            eventDetails['purpose'],
            eventDetails['description'],
            eventDetails['title'],
          ]) ??
          '',
      aiSummary: _firstNonEmpty([
            json['ai_summary'],
            eventDetails['ai_summary'],
            json['purpose'],
            eventDetails['purpose'],
          ]) ??
          '',
      aiKeyword: _firstNonEmpty([
            json['ai_keyword'],
            eventDetails['ai_keyword'],
            json['event_type'],
            eventDetails['event_type'],
          ]) ??
          '',
      layoutLabel: _firstNonEmpty([
            eventDetails['layout'],
            eventDetails['seating'],
          ]) ??
          'Standard seating',
      renterId: (renter['id'] ?? '').toString(),
      renterName: renterName,
      organisationName: org,
      renterCategory: RenterCategory.fromWire(
        (json['renter_type'] as String?) ??
            (renter['renter_type'] as String?) ??
            'external_individual',
      ),
      renterVerified: renter['is_verified'] == true,
      renterEmail: renter['email'] as String?,
      renterPhone: renter['phone'] as String?,
      renterGstin: renter['gstin'] as String?,
      startsAtUtc: _parseUtc(json['starts_at']),
      endsAtUtc: _parseUtc(json['ends_at']),
      attendees: (json['attendees'] as num?)?.toInt() ?? 1,
      totalPayablePaise: totalPaise,
      status: BookingStatus.fromWire((json['status'] as String?) ?? 'requested'),
      version: version,
      needsPrincipal: json['needs_principal'] == true,
      escalationReasons: escalationReasons,
      approvalProgress: StaffApprovalProgress(
        policyName: (approvalJson['policy_name'] as String?) ??
            'Standard campus approval',
        mode: ApprovalPolicyMode.fromWire(
          (approvalJson['mode'] as String?) ?? 'any_one',
        ),
        steps: steps,
        allowedRolesNow: List<String>.from(
          (approvalJson['allowed_roles_now'] as List?) ?? const [],
        ),
        blockAdminOnly: approvalJson['block_admin_only'] == true,
        isSatisfied: approvalJson['is_satisfied'] == true,
        isRejected: approvalJson['is_rejected'] == true,
        summaryText: (approvalJson['summary_text'] as String?) ?? '',
        nextActor: approvalJson['next_actor'] as String?,
      ),
      checks: checks,
      quote: _mapPriceSnapshot(snapshot, fallbackTotalPaise: totalPaise),
      addons: addons,
      documents: documents,
      renterHistory: StaffRenterHistory(
        totalBookings: (historyJson['total_bookings'] as num?)?.toInt() ?? 0,
        completedBookings:
            (historyJson['completed_bookings'] as num?)?.toInt() ?? 0,
        cancelledBookings:
            (historyJson['cancelled_bookings'] as num?)?.toInt() ?? 0,
        rejectedBookings:
            (historyJson['rejected_bookings'] as num?)?.toInt() ?? 0,
      ),
      timeline: timeline,
      notes: notes,
      callLogs: callLogs,
      createdAtUtc: _parseUtc(json['created_at'] ?? json['submitted_at']),
      slaTargetHours: (sla['sla_hours'] as num?)?.toInt() ?? 24,
      paymentDeadlineUtc: json['payment_deadline'] == null
          ? null
          : _parseUtc(json['payment_deadline']),
      conditions: conditions,
      rejectionReason: latestDecidedStep?.state == ApprovalStepState.rejected
          ? latestDecidedStep?.note
          : null,
      decidedByName: latestDecidedStep?.decidedByName,
      decidedByRole: latestDecidedStep?.requiredRole,
      decidedAtUtc: latestDecidedStep?.decidedAtUtc,
    );
  }

  PriceQuoteDto _mapPriceSnapshot(
    Map<String, dynamic> json, {
    required int fallbackTotalPaise,
  }) {
    final lines = _asMapList(json['lines']).map((line) {
      final qty = line['quantity']?.toString();
      final unit = line['unit']?.toString();
      final subtitle = (qty != null && unit != null && qty != '1')
          ? '$qty $unit'
          : null;
      return PriceQuoteLineDto(
        key: (line['key'] as String?) ?? 'line',
        label: (line['label'] as String?) ?? '',
        amountPaise: (line['amount_paise'] as num?)?.toInt() ?? 0,
        subtitle: subtitle,
      );
    }).toList(growable: false);

    final cgst = (json['cgst_paise'] as num?)?.toInt() ?? 0;
    final sgst = (json['sgst_paise'] as num?)?.toInt() ?? 0;
    final igst = (json['igst_paise'] as num?)?.toInt() ?? 0;
    final gst = ((json['tax_paise'] ??
                json['gst_paise'] ??
                (cgst + sgst + igst)) as num)
            .toInt();
    final taxable = ((json['subtotal_paise'] ??
                json['taxable_subtotal_paise'] ??
                0) as num)
            .toInt();
    final deposit = (json['deposit_paise'] as num?)?.toInt() ?? 0;
    final total =
        ((json['total_paise'] ?? fallbackTotalPaise) as num).toInt();

    final explanations = (json['explanations'] as List?)
            ?.map((e) => e.toString())
            .where((s) => s.isNotEmpty)
            .toList(growable: false) ??
        const <String>[];
    final summaryNote = explanations.isNotEmpty
        ? explanations.join(' · ')
        : gst > 0
            ? 'Inclusive of applicable GST.'
            : 'GST exempt / internal billing.';

    return PriceQuoteDto(
      lines: lines,
      taxableSubtotalPaise: taxable,
      gstPaise: gst,
      depositPaise: deposit,
      totalPayablePaise: total,
      taxSummaryNote: summaryNote,
    );
  }

  StaffTimelineEntry _mapEvent(Map<String, dynamic> json) {
    final evType = (json['type'] as String?) ?? 'created';
    return StaffTimelineEntry(
      id: (json['id'] ?? '').toString(),
      type: BookingEventType.fromWire(evType),
      title: _humanEventTitle(evType),
      occurredAtUtc: _parseUtc(json['created_at']),
      actorName: json['actor_name'] as String?,
      note: json['note'] as String?,
      metadata: json['metadata'] is Map
          ? _asMap(json['metadata'])
          : const <String, dynamic>{},
    );
  }

  StaffCalendarEvent _mapCalendarEvent(Map<String, dynamic> json) {
    final kind = (json['kind'] as String?) == 'block'
        ? CalendarEventKind.block
        : CalendarEventKind.booking;
    final colorWire = (json['color_key'] as String?) ?? '';
    final colorKey = switch (colorWire) {
      'confirmed' => CalendarColorKey.confirmed,
      'pending_hold' => CalendarColorKey.pendingHold,
      'internal' => CalendarColorKey.internal,
      'institute_priority' => CalendarColorKey.institutePriority,
      'maintenance' => CalendarColorKey.maintenance,
      _ => kind == CalendarEventKind.block
          ? CalendarColorKey.maintenance
          : CalendarColorKey.confirmed,
    };
    final id = (json['id'] ?? '').toString();
    final reasonStr = json['reason'] as String?;

    return StaffCalendarEvent(
      id: id,
      bookingId: kind == CalendarEventKind.booking ? id : null,
      kind: kind,
      colorKey: colorKey,
      venueId: (json['venue_id'] ?? '').toString(),
      venueName: (json['venue_name'] as String?) ?? 'Campus Venue',
      title: (json['title'] as String?) ?? 'Event',
      startsAtUtc: _parseUtc(json['starts_at']),
      endsAtUtc: _parseUtc(json['ends_at']),
      reference: json['reference'] as String?,
      status: json['status'] == null
          ? null
          : BookingStatus.fromWire(json['status'] as String),
      renterName: json['renter_name'] as String?,
      needsPrincipal: json['needs_principal'] == true,
      blockReason: reasonStr == null ? null : BlockReason.fromWire(reasonStr),
      notes: kind == CalendarEventKind.block ? reasonStr : null,
    );
  }

  SavedQueueView _mapSavedView(Map<String, dynamic> json) {
    final f = json['filters'] is Map
        ? _asMap(json['filters'])
        : const <String, dynamic>{};

    final tabName = f['triageTab'] as String?;
    final triageTab = QueueTriageTab.values.firstWhere(
      (t) => t.name == tabName,
      orElse: () => QueueTriageTab.needsDecision,
    );
    final sortName = f['sort'] as String?;
    final sortOption = QueueSortOption.values.firstWhere(
      (s) => s.name == sortName,
      orElse: () => QueueSortOption.waitingDesc,
    );

    return SavedQueueView(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] as String?) ?? 'Saved view',
      isPinned: f['isPinned'] == true,
      filters: QueueFilterState(
        triageTab: triageTab,
        status: f['status'] == null
            ? null
            : BookingStatus.fromWire(f['status'] as String),
        venueId: f['venueId'] as String?,
        renterCategory: f['renterCategory'] == null
            ? null
            : RenterCategory.fromWire(f['renterCategory'] as String),
        needsPrincipalOnly: f['needsPrincipalOnly'] == true,
        minAmountPaise: (f['minAmountPaise'] as num?)?.toInt(),
        dateFromUtc: f['dateFromUtc'] == null
            ? null
            : _parseUtc(f['dateFromUtc']),
        dateToUtc: f['dateToUtc'] == null ? null : _parseUtc(f['dateToUtc']),
        searchQuery: (f['searchQuery'] as String?) ?? '',
        sort: sortOption,
      ),
    );
  }

  Map<String, dynamic> _serializeQueueFilters(
    QueueFilterState filters, {
    required bool isPinned,
  }) =>
      <String, dynamic>{
        'triageTab': filters.triageTab.name,
        if (filters.status != null) 'status': filters.status!.wireValue,
        if (filters.venueId != null) 'venueId': filters.venueId,
        if (filters.renterCategory != null)
          'renterCategory': filters.renterCategory!.wireValue,
        'needsPrincipalOnly': filters.needsPrincipalOnly,
        if (filters.minAmountPaise != null)
          'minAmountPaise': filters.minAmountPaise,
        if (filters.dateFromUtc != null)
          'dateFromUtc': filters.dateFromUtc!.toUtc().toIso8601String(),
        if (filters.dateToUtc != null)
          'dateToUtc': filters.dateToUtc!.toUtc().toIso8601String(),
        if (filters.searchQuery.isNotEmpty) 'searchQuery': filters.searchQuery,
        'sort': filters.sort.name,
        'isPinned': isPinned,
      };

  String _mapSortOption(QueueSortOption sort) {
    return switch (sort) {
      QueueSortOption.waitingDesc => 'created_asc',
      QueueSortOption.createdDesc => 'created_desc',
      QueueSortOption.dateAsc => 'starts_asc',
      QueueSortOption.amountDesc => 'amount_desc',
    };
  }

  String _humanEventTitle(String wireType) {
    return switch (wireType) {
      'created' => 'Request created',
      'submitted' => 'Request submitted',
      'opened_for_review' => 'Opened for review',
      'approved' => 'Approved',
      'approved_with_conditions' => 'Approved with conditions',
      'changes_requested' => 'Changes requested',
      'resubmitted' => 'Resubmitted by renter',
      'rejected' => 'Rejected',
      'forwarded' => 'Forwarded',
      'payment_initiated' => 'Payment initiated',
      'payment_captured' => 'Payment captured',
      'payment_failed' => 'Payment failed',
      'confirmed' => 'Booking confirmed',
      'completed' => 'Event completed',
      'expired' => 'Expired',
      'cancelled' => 'Cancelled',
      'rescheduled' => 'Rescheduled',
      'note_added' => 'Staff note added',
      'call_logged' => 'Call logged',
      'callback_requested' => 'Callback requested',
      'priority_affected' => 'Priority impact recorded',
      'deposit_released' => 'Deposit released',
      'refund_issued' => 'Refund issued',
      _ => wireType.replaceAll('_', ' '),
    };
  }

  String _defaultNotificationTitle(NotificationEvent event) {
    return switch (event) {
      NotificationEvent.requestReceivedStaff => 'New booking request',
      NotificationEvent.requestWaitingTooLong => 'Request awaiting SLA review',
      NotificationEvent.paymentReceived => 'Payment captured',
      NotificationEvent.paymentFailed => 'Payment failed',
      NotificationEvent.callbackRequested => 'Callback requested',
      NotificationEvent.priorityReservationAffected =>
        'Priority reservation notice',
      _ => 'Staff workspace update',
    };
  }

  String _shortRef(String id) {
    if (id.length <= 8) return id;
    return '#${id.substring(0, 8)}';
  }

  Map<String, dynamic> _asMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v));
    }
    throw const FormatException('Expected JSON object response.');
  }

  List<Map<String, dynamic>> _asMapList(dynamic raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw.whereType<Map<dynamic, dynamic>>().map(_asMap).toList();
  }

  String? _firstNonEmpty(Iterable<Object?> values) {
    for (final item in values) {
      final s = item?.toString().trim();
      if (s != null && s.isNotEmpty) return s;
    }
    return null;
  }

  DateTime _parseUtc(Object? raw, {DateTime? fallback}) {
    if (raw is DateTime) return raw.toUtc();
    if (raw is String && raw.isNotEmpty) {
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) return parsed.toUtc();
    }
    return fallback ?? DateTime.now().toUtc();
  }
}
