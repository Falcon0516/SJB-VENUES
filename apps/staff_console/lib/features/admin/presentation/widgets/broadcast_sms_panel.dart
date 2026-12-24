import 'dart:async';

import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';
import 'package:staff_console/features/admin/presentation/admin_providers.dart';

/// Principal Custom Notification & Queued SMS Composer + Live Termux SMS Queue Monitor.
class BroadcastSmsPanel extends ConsumerStatefulWidget {
  const BroadcastSmsPanel({
    this.showHodDirectory = false,
    this.autoRefreshInterval = const Duration(seconds: 4),
    super.key,
  });

  final bool showHodDirectory;
  final Duration autoRefreshInterval;

  @override
  ConsumerState<BroadcastSmsPanel> createState() => _BroadcastSmsPanelState();
}

class _BroadcastSmsPanelState extends ConsumerState<BroadcastSmsPanel> {
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _messageCtrl = TextEditingController();
  final TextEditingController _customPhonesCtrl = TextEditingController();

  BroadcastAudience _audience = BroadcastAudience.allHods;
  String? _selectedVenueId;
  bool _sendInApp = true;
  bool _sendSms = true;
  bool _optimizeWithAi = true;

  bool _isPreviewing = false;
  bool _isSending = false;
  SmsPreviewDto? _smsPreview;
  BroadcastRecord? _lastConfirmation;
  String? _validationError;

  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _pollTimer = Timer.periodic(widget.autoRefreshInterval, (_) {
      if (!mounted) return;
      ref.invalidate(adminSmsQueueStatusProvider);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _titleCtrl.dispose();
    _messageCtrl.dispose();
    _customPhonesCtrl.dispose();
    super.dispose();
  }

  _ParsedPhoneList _parseAndValidatePhones(String raw) =>
      _parsePhoneList(raw);

  Future<void> _previewSms() async {
    final title = _titleCtrl.text.trim();
    final message = _messageCtrl.text.trim();
    if (title.isEmpty && message.isEmpty) {
      setState(() {
        _validationError = 'Enter a title or message before previewing SMS.';
      });
      return;
    }
    setState(() {
      _validationError = null;
      _isPreviewing = true;
    });
    final res = await ref.read(adminRepositoryProvider).previewBroadcastSms(
          title: title,
          message: message,
          optimizeWithAi: _optimizeWithAi,
        );
    if (!mounted) return;
    setState(() => _isPreviewing = false);
    res.fold(
      ok: (preview) => setState(() => _smsPreview = preview),
      err: (f) => AppToast.show(
        context,
        message: f.message,
        tone: AppToastTone.danger,
      ),
    );
  }

  Future<void> _sendBroadcast(List<AdminVenueItem> venues) async {
    final title = _titleCtrl.text.trim();
    final message = _messageCtrl.text.trim();
    if (title.isEmpty || message.isEmpty) {
      setState(() {
        _validationError = 'Both title and message body are required.';
      });
      return;
    }
    if (!_sendInApp && !_sendSms) {
      setState(() {
        _validationError =
            'Enable at least one delivery channel (In-App or Termux SMS).';
      });
      return;
    }
    String? venueId;
    if (_audience == BroadcastAudience.specificVenueHod) {
      venueId = _resolveSelectedVenue(venues)?.id;
      if (venueId == null || venueId.isEmpty) {
        setState(() {
          _validationError = 'Select a venue for Specific Venue HOD broadcast.';
        });
        return;
      }
    }
    final phoneParse = _parseAndValidatePhones(_customPhonesCtrl.text);
    if (phoneParse.invalidEntries.isNotEmpty) {
      setState(() {
        _validationError =
            'Invalid phone format: ${phoneParse.invalidEntries.first}. Use 10-digit (9845012345) or E.164 (+919845099999).';
      });
      return;
    }
    if (_audience == BroadcastAudience.customPhones &&
        phoneParse.normalized.isEmpty) {
      setState(() {
        _validationError =
            'Enter at least one 10-digit or E.164 phone number.';
      });
      return;
    }

    setState(() {
      _validationError = null;
      _isSending = true;
    });

    final res = await ref.read(adminRepositoryProvider).sendBroadcast(
          title: title,
          message: message,
          audience: _audience,
          venueId: venueId,
          customPhones: phoneParse.normalized,
          sendInApp: _sendInApp,
          sendSms: _sendSms,
          optimizeSmsWithAi: _optimizeWithAi,
        );
    if (!mounted) return;
    setState(() => _isSending = false);

    res.fold(
      ok: (record) {
        setState(() => _lastConfirmation = record);
        ref
          ..invalidate(adminSmsQueueStatusProvider)
          ..invalidate(adminBroadcastsProvider);
        AppToast.show(
          context,
          message: record.defaultBannerText,
          tone: AppToastTone.success,
        );
      },
      err: (f) => AppToast.show(
        context,
        message: f.message,
        tone: AppToastTone.danger,
      ),
    );
  }

  AdminVenueItem? _resolveSelectedVenue(List<AdminVenueItem> venues) {
    if (venues.isEmpty) return null;
    if (_selectedVenueId != null) {
      final match = venues.where((v) => v.id == _selectedVenueId).firstOrNull;
      if (match != null) return match;
    }
    final csc = venues
        .where((v) => v.name.toLowerCase().contains('csc'))
        .firstOrNull;
    return csc ?? venues.first;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final venues = ref.watch(adminVenuesProvider).valueOrNull ?? const <AdminVenueItem>[];
    final queueAsync = ref.watch(adminSmsQueueStatusProvider);
    final broadcastsAsync = ref.watch(adminBroadcastsProvider);

    final composerCard = _buildComposerCard(context, venues);
    final monitorColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildQueueMonitorCard(context, queueAsync),
        SizedBox(height: s.md),
        _buildRecentBroadcastsCard(context, broadcastsAsync),
      ],
    );

    return ListView(
      padding: EdgeInsets.all(s.lg),
      children: [
        const PageHeader(
          title: 'Broadcast & Termux SMS Queue',
          description:
              'Send institutional push notifications and AI-condensed <=160-char SMS alerts via Android Termux gateway.',
        ),
        if (context.isExpanded)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 6, child: composerCard),
              SizedBox(width: s.lg),
              Expanded(flex: 5, child: monitorColumn),
            ],
          )
        else ...[
          composerCard,
          SizedBox(height: s.lg),
          monitorColumn,
        ],
        if (widget.showHodDirectory) ...[
          SizedBox(height: s.lg),
          const _HodDirectorySection(),
        ],
      ],
    );
  }

  Widget _buildComposerCard(
    BuildContext context,
    List<AdminVenueItem> venues,
  ) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final selectedVenue = _resolveSelectedVenue(venues);
    final phoneParse = _parseAndValidatePhones(_customPhonesCtrl.text);
    final isCustomPrimary = _audience == BroadcastAudience.customPhones;
    final phoneInlineError = phoneParse.invalidEntries.isNotEmpty
        ? 'Invalid number: ${phoneParse.invalidEntries.first}. Use 10-digit (9845012345) or E.164 (+919845099999).'
        : null;

    return LinenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIcon(AppIcons.send, size: 18, color: c.brassInk),
              SizedBox(width: s.xs),
              Expanded(
                child: Text(
                  'Principal Custom Notification & SMS Composer',
                  style: t.h3,
                ),
              ),
            ],
          ),
          SizedBox(height: s.md),
          if (_lastConfirmation != null) ...[
            _ConfirmationBanner(
              message: _lastConfirmation!.defaultBannerText,
              onDismiss: () => setState(() => _lastConfirmation = null),
            ),
            SizedBox(height: s.md),
          ],
          if (_validationError != null) ...[
            Container(
              padding: EdgeInsets.all(s.sm),
              decoration: BoxDecoration(
                color: c.dangerSoft,
                borderRadius: context.radii.smBorder,
                border: Border.all(color: c.dangerInk),
              ),
              child: Row(
                children: [
                  AppIcon(AppIcons.alert, size: 16, color: c.dangerInk),
                  SizedBox(width: s.xs),
                  Expanded(
                    child: Text(
                      _validationError!,
                      style: t.caption.semibold.withColor(c.dangerInk),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: s.md),
          ],
          AppTextField(
            controller: _titleCtrl,
            label: 'Notification title',
            hintText: 'e.g. Urgent: Auditorium Schedule Update',
            maxLength: 100,
            requiredField: true,
            helperText: '${_titleCtrl.text.length} / 100 characters',
            onChanged: (_) => setState(() => _validationError = null),
          ),
          SizedBox(height: s.sm),
          AppTextArea(
            controller: _messageCtrl,
            label: 'Message body',
            hintText:
                'Enter the full announcement. Grok AI can condense it under 160 chars for single-segment SMS.',
            maxLines: 5,
            requiredField: true,
            onChanged: (_) => setState(() => _validationError = null),
          ),
          SizedBox(height: s.sm),
          AppDropdown<BroadcastAudience>(
            label: 'Target audience',
            items: BroadcastAudience.values,
            value: _audience,
            itemLabel: (a) => a.label,
            onChanged: (next) {
              if (next != null) {
                setState(() {
                  _audience = next;
                  _validationError = null;
                });
              }
            },
          ),
          if (_audience == BroadcastAudience.specificVenueHod) ...[
            SizedBox(height: s.sm),
            if (venues.isEmpty)
              Text(
                'Loading campus venues...',
                style: t.caption.withColor(c.inkMuted),
              )
            else
              AppDropdown<String>(
                label: 'Select venue HOD',
                items: venues.map((v) => v.id).toList(growable: false),
                value: selectedVenue?.id,
                itemLabel: (id) {
                  final v = venues.firstWhere(
                    (item) => item.id == id,
                    orElse: () => venues.first,
                  );
                  final dept = (v.departmentCode ?? '').trim();
                  final phone = (v.hodPhone ?? '').trim();
                  final deptLabel = dept.isEmpty ? '' : ' ($dept)';
                  final phoneLabel =
                      phone.isEmpty ? 'No HOD phone' : phone;
                  return '${v.name}$deptLabel · $phoneLabel';
                },
                onChanged: (val) => setState(() => _selectedVenueId = val),
              ),
          ],
          SizedBox(height: s.sm),
          AppTextArea(
            controller: _customPhonesCtrl,
            label: isCustomPrimary
                ? 'Custom phone numbers (10-digit or +91, comma or newline separated)'
                : 'Additional phone numbers (optional — 10-digit or +91, comma or newline separated)',
            hintText: '9845012345, +919845099999',
            requiredField: isCustomPrimary,
            errorText: phoneInlineError,
            helperText: isCustomPrimary
                ? 'Primary SMS recipients (${phoneParse.normalized.length} valid)'
                : 'These numbers will also receive the SMS alongside ${_audience.label} (${phoneParse.normalized.length} additional)',
            minLines: 2,
            maxLines: 4,
            onChanged: (_) => setState(() => _validationError = null),
          ),
          if (phoneParse.normalized.isNotEmpty) ...[
            SizedBox(height: s.xs),
            Wrap(
              spacing: s.xs,
              runSpacing: s.xs,
              children: [
                for (final phone in phoneParse.normalized)
                  StatusPill(
                    label: phone,
                    tone: StatusTone.info,
                    icon: AppIcons.phone,
                  ),
              ],
            ),
          ],
          SizedBox(height: s.md),
          Divider(color: c.line, height: 1),
          SizedBox(height: s.sm),
          ToggleWithDescription(
            title: 'Send In-App Notification',
            description:
                'Delivers immediately to the Staff Console bell & Mobile Alerts tab.',
            value: _sendInApp,
            onChanged: (v) => setState(() => _sendInApp = v),
          ),
          SizedBox(height: s.xs),
          ToggleWithDescription(
            title: 'Queue SMS via Termux Gateway',
            description:
                'Enqueues 1-by-1 FIFO delivery with 3.0s rate limit and daily cap protection.',
            value: _sendSms,
            onChanged: (v) => setState(() => _sendSms = v),
          ),
          SizedBox(height: s.xs),
          ToggleWithDescription(
            title: 'Optimize under 160 chars with Grok AI',
            description:
                'Condenses long announcements into a crisp single-segment SMS.',
            value: _optimizeWithAi,
            enabled: _sendSms,
            onChanged: (v) => setState(() => _optimizeWithAi = v),
          ),
          if (_smsPreview != null) ...[
            SizedBox(height: s.md),
            _SmsPreviewBox(preview: _smsPreview!),
          ],
          SizedBox(height: s.md),
          Wrap(
            spacing: s.sm,
            runSpacing: s.sm,
            children: [
              AppSecondaryButton(
                label: 'Preview <=160-char SMS',
                leadingIcon: AppIcons.eye,
                isLoading: _isPreviewing,
                onPressed: _sendSms ? _previewSms : null,
              ),
              AppPrimaryButton(
                label: 'Trigger Notification & Queue SMS',
                leadingIcon: AppIcons.send,
                isLoading: _isSending,
                onPressed: () => _sendBroadcast(venues),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQueueMonitorCard(
    BuildContext context,
    AsyncValue<SmsQueueStatusDto> queueAsync,
  ) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    return LinenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIcon(AppIcons.mobile, size: 18, color: c.brassInk),
              SizedBox(width: s.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Live Termux SMS Queue Monitor', style: t.h3),
                    Text(
                      'Auto-refreshes every ${widget.autoRefreshInterval.inSeconds}s for FIFO delivery tracking',
                      style: t.caption.withColor(c.inkMuted),
                    ),
                  ],
                ),
              ),
              AppIconButton(
                icon: AppIcons.refresh,
                tooltip: 'Refresh SMS queue',
                onPressed: () => ref.invalidate(adminSmsQueueStatusProvider),
              ),
            ],
          ),
          SizedBox(height: s.md),
          queueAsync.when(
            loading: () => const Column(
              children: [
                AppSkeletonLine(height: 22),
                SizedBox(height: 10),
                AppSkeletonLine(height: 54),
              ],
            ),
            error: (err, _) => ErrorStateView(
              failure: err is AppFailure ? err : null,
              message: 'Unable to fetch Termux SMS queue status.',
              onRetry: () => ref.invalidate(adminSmsQueueStatusProvider),
            ),
            data: (queue) {
              final (gwLabel, gwTone, gwIcon) = _gatewayPillMeta(queue);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: s.xs,
                    runSpacing: s.xs,
                    children: [
                      StatusPill(label: gwLabel, tone: gwTone, icon: gwIcon),
                      StatusPill(
                        label: '${queue.sentToday} / ${queue.dailyCap} today',
                        tone: queue.sentToday >= queue.dailyCap
                            ? StatusTone.danger
                            : StatusTone.neutral,
                        icon: AppIcons.checkDouble,
                      ),
                      StatusPill(
                        label: '${queue.rateLimitSeconds.toStringAsFixed(1)}s gap',
                        tone: StatusTone.info,
                        icon: AppIcons.clock,
                      ),
                      StatusPill(
                        label: '${queue.pendingCount} pending FIFO',
                        tone: queue.pendingCount > 0
                            ? StatusTone.warning
                            : StatusTone.success,
                        icon: AppIcons.hourglass,
                      ),
                    ],
                  ),
                  SizedBox(height: s.md),
                  Divider(color: c.line, height: 1),
                  SizedBox(height: s.sm),
                  if (queue.items.isEmpty)
                    const EmptyStateView(
                      title: 'SMS queue is clear',
                      message:
                          'Queued and dispatched Termux SMS items will appear here.',
                      icon: AppIcons.mobile,
                    )
                  else
                    Column(
                      children: [
                        for (final item in queue.items.take(10)) ...[
                          _SmsQueueItemTile(item: item),
                          SizedBox(height: s.xs),
                        ],
                      ],
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildRecentBroadcastsCard(
    BuildContext context,
    AsyncValue<List<BroadcastRecord>> broadcastsAsync,
  ) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    return LinenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIcon(AppIcons.history, size: 18, color: c.inkMuted),
              SizedBox(width: s.xs),
              Expanded(child: Text('Recent Broadcasts', style: t.h3)),
            ],
          ),
          SizedBox(height: s.sm),
          broadcastsAsync.when(
            loading: () => const AppSkeletonLine(height: 18),
            error: (err, _) => ErrorStateView(
              failure: err is AppFailure ? err : null,
              message: 'Unable to load broadcast history.',
              onRetry: () => ref.invalidate(adminBroadcastsProvider),
            ),
            data: (items) {
              if (items.isEmpty) {
                return Text(
                  'No broadcasts sent yet.',
                  style: t.caption.withColor(c.inkMuted),
                );
              }
              return Column(
                children: [
                  for (final b in items.take(5)) ...[
                    Container(
                      padding: EdgeInsets.all(s.sm),
                      decoration: BoxDecoration(
                        color: c.ivory100,
                        borderRadius: context.radii.smBorder,
                        border: Border.all(color: c.line),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  b.title,
                                  style: t.body.semibold,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              StatusPill(
                                label: b.displayAudience,
                                tone: StatusTone.brass,
                              ),
                            ],
                          ),
                          SizedBox(height: s.xxs),
                          Text(
                            b.message,
                            style: t.caption,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          SizedBox(height: s.xxs),
                          Text(
                            '${b.inAppSentCount} in-app · ${b.smsQueuedCount} SMS · ${formatRelativeTime(b.createdAtUtc)}',
                            style: t.caption.withColor(c.inkMuted),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: s.xs),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  (String, StatusTone, AppIcons) _gatewayPillMeta(SmsQueueStatusDto queue) {
    final s = queue.gatewayStatus;
    if (s == 'connected' || s == 'ready' || s == 'ok' || queue.gatewayConnected) {
      return (
        'Termux Gateway: Connected',
        StatusTone.success,
        AppIcons.checkCircle,
      );
    }
    if (s == 'console') {
      return (
        'Termux Gateway: Dev Console',
        StatusTone.info,
        AppIcons.info,
      );
    }
    if (s == 'not_configured') {
      return (
        'Termux Gateway: Not Configured',
        StatusTone.warning,
        AppIcons.alert,
      );
    }
    return (
      'Termux Gateway: Unreachable',
      StatusTone.danger,
      AppIcons.alert,
    );
  }
}

class _ConfirmationBanner extends StatelessWidget {
  const _ConfirmationBanner({
    required this.message,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    return Container(
      padding: EdgeInsets.all(s.sm),
      decoration: BoxDecoration(
        color: c.successSoft,
        borderRadius: context.radii.smBorder,
        border: Border.all(color: c.successInk),
      ),
      child: Row(
        children: [
          AppIcon(AppIcons.checkCircle, size: 18, color: c.successInk),
          SizedBox(width: s.xs),
          Expanded(
            child: Text(
              message,
              style: t.body.semibold.withColor(c.successInk),
            ),
          ),
          AppIconButton(
            icon: AppIcons.close,
            tooltip: 'Dismiss confirmation',
            color: c.successInk,
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

class _SmsPreviewBox extends StatelessWidget {
  const _SmsPreviewBox({required this.preview});

  final SmsPreviewDto preview;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final within = preview.charCount <= 160;

    return Container(
      padding: EdgeInsets.all(s.md),
      decoration: BoxDecoration(
        color: within ? c.successSoft.withValues(alpha: 0.45) : c.warningSoft,
        borderRadius: context.radii.mdBorder,
        border: Border.all(color: within ? c.successInk : c.warningInk),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: s.xs,
            runSpacing: s.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusPill(
                label: '${preview.charCount} / 160 chars',
                tone: within ? StatusTone.success : StatusTone.warning,
                icon: within ? AppIcons.checkCircle : AppIcons.alert,
              ),
              if (preview.aiOptimized)
                const StatusPill(
                  label: 'Grok AI condensed',
                  tone: StatusTone.brass,
                  icon: AppIcons.customise,
                ),
              Text(
                '${preview.segments} SMS segment${preview.segments == 1 ? '' : 's'}',
                style: t.caption.withColor(c.inkMuted),
              ),
            ],
          ),
          SizedBox(height: s.sm),
          Text(preview.smsText, style: t.body),
        ],
      ),
    );
  }
}

class _SmsQueueItemTile extends StatelessWidget {
  const _SmsQueueItemTile({required this.item});

  final SmsQueueItemDto item;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    final (label, tone, icon) = switch (item.status) {
      'sent' => ('SENT', StatusTone.success, AppIcons.checkCircle),
      'sending' => ('SENDING', StatusTone.info, AppIcons.send),
      'failed' => ('FAILED', StatusTone.danger, AppIcons.alert),
      _ => ('QUEUED', StatusTone.warning, AppIcons.hourglass),
    };

    return Container(
      padding: EdgeInsets.all(s.sm),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: context.radii.smBorder,
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${item.recipientLabel} · ${item.phone}',
                  style: t.body.semibold.tabular,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(width: s.xs),
              StatusPill(label: label, tone: tone, icon: icon),
            ],
          ),
          SizedBox(height: s.xxs),
          Text(
            item.message,
            style: t.caption,
          ),
          SizedBox(height: s.xxs),
          Row(
            children: [
              Text(
                '${item.charCount} chars',
                style: t.caption.tabular.withColor(c.inkMuted),
              ),
              SizedBox(width: s.sm),
              Expanded(
                child: Text(
                  formatRelativeTime(item.sentAtUtc ?? item.createdAtUtc),
                  style: t.caption.withColor(c.inkMuted),
                ),
              ),
            ],
          ),
          if (item.errorMessage != null && item.errorMessage!.isNotEmpty) ...[
            SizedBox(height: s.xxs),
            Text(
              item.errorMessage!,
              style: t.caption.withColor(c.dangerInk),
            ),
          ],
        ],
      ),
    );
  }
}

_ParsedPhoneList _parsePhoneList(String raw) {
  final tokens = raw
      .split(RegExp(r'[,\n;]+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty);
  final normalized = <String>[];
  final seen = <String>{};
  final invalid = <String>[];
  for (final token in tokens) {
    final result = _normalizePhoneToken(token);
    if (result == null) {
      invalid.add(token);
    } else if (seen.add(result)) {
      normalized.add(result);
    }
  }
  return _ParsedPhoneList(
    normalized: normalized,
    invalidEntries: invalid,
  );
}

String? _normalizePhoneToken(String raw) {
  final cleaned = raw.trim().replaceAll(RegExp(r'[\s\-()]'), '');
  if (cleaned.isEmpty) return null;
  if (RegExp(r'^\d{10}$').hasMatch(cleaned)) {
    return '+91$cleaned';
  }
  if (RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(cleaned)) {
    return cleaned;
  }
  return null;
}

class _ParsedPhoneList {
  const _ParsedPhoneList({
    required this.normalized,
    required this.invalidEntries,
  });

  final List<String> normalized;
  final List<String> invalidEntries;
}

class _DepartmentHodControllers {
  _DepartmentHodControllers({
    required this.department,
    required this.hodName,
    required this.hodPhone,
    required this.hodEmail,
  });

  final DepartmentHodContactDto department;
  final TextEditingController hodName;
  final TextEditingController hodPhone;
  final TextEditingController hodEmail;

  void dispose() {
    hodName.dispose();
    hodPhone.dispose();
    hodEmail.dispose();
  }
}

class _HodVenueControllers {
  _HodVenueControllers({
    required this.venue,
    required this.deptCode,
    required this.hodName,
    required this.hodPhone,
    required this.hodEmail,
  });

  final HodVenueEntryDto venue;
  final TextEditingController deptCode;
  final TextEditingController hodName;
  final TextEditingController hodPhone;
  final TextEditingController hodEmail;

  void dispose() {
    deptCode.dispose();
    hodName.dispose();
    hodPhone.dispose();
    hodEmail.dispose();
  }
}

class _HodDirectorySection extends ConsumerStatefulWidget {
  const _HodDirectorySection();

  @override
  ConsumerState<_HodDirectorySection> createState() =>
      _HodDirectorySectionState();
}

class _HodDirectorySectionState extends ConsumerState<_HodDirectorySection> {
  static const List<SmsRoutingSummaryDto> _fallbackRoutingMatrix =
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

  final TextEditingController _principalPhonesCtrl = TextEditingController();
  final TextEditingController _managementPhonesCtrl = TextEditingController();
  final List<_DepartmentHodControllers> _deptRows = [];
  final List<_HodVenueControllers> _venueRows = [];
  HodDirectoryDto? _syncedDirectory;
  bool _isSaving = false;
  String? _saveMessage;
  String? _errorMessage;

  @override
  void dispose() {
    _principalPhonesCtrl.dispose();
    _managementPhonesCtrl.dispose();
    for (final row in _deptRows) {
      row.dispose();
    }
    for (final row in _venueRows) {
      row.dispose();
    }
    super.dispose();
  }

  void _syncFromDirectory(HodDirectoryDto dir) {
    if (_syncedDirectory == dir) return;
    _syncedDirectory = dir;
    _principalPhonesCtrl.text = dir.effectivePrincipalPhones.join(', ');
    _managementPhonesCtrl.text = dir.effectiveManagementPhones.join(', ');
    for (final row in _deptRows) {
      row.dispose();
    }
    _deptRows
      ..clear()
      ..addAll([
        for (final d in dir.departmentHods)
          _DepartmentHodControllers(
            department: d,
            hodName: TextEditingController(text: d.hodName ?? ''),
            hodPhone: TextEditingController(text: d.hodPhone ?? ''),
            hodEmail: TextEditingController(text: d.hodEmail ?? ''),
          ),
      ]);
    for (final row in _venueRows) {
      row.dispose();
    }
    _venueRows
      ..clear()
      ..addAll([
        for (final v in dir.venues)
          _HodVenueControllers(
            venue: v,
            deptCode: TextEditingController(text: v.departmentCode ?? ''),
            hodName: TextEditingController(text: v.hodName ?? ''),
            hodPhone: TextEditingController(text: v.hodPhone ?? ''),
            hodEmail: TextEditingController(text: v.hodEmail ?? ''),
          ),
      ]);
  }

  String? _optionalPhoneError(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (_normalizePhoneToken(trimmed) == null) {
      return 'Use 10-digit (9845012345) or E.164 (+919845099999)';
    }
    return null;
  }

  String? _multiPhoneError(String raw) {
    final parsed = _parsePhoneList(raw);
    if (parsed.invalidEntries.isEmpty) return null;
    return 'Invalid number: ${parsed.invalidEntries.first}. Use 10-digit or +91, comma-separated.';
  }

  String? _normalizeOptionalPhone(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    return _normalizePhoneToken(trimmed) ?? trimmed;
  }

  Future<void> _saveDirectory() async {
    final principalErr = _multiPhoneError(_principalPhonesCtrl.text);
    final managementErr = _multiPhoneError(_managementPhonesCtrl.text);
    if (principalErr != null) {
      setState(() {
        _errorMessage = 'Invalid Principal Phone Number(s): $principalErr';
        _saveMessage = null;
      });
      return;
    }
    if (managementErr != null) {
      setState(() {
        _errorMessage =
            'Invalid College Management Phone Number(s): $managementErr';
        _saveMessage = null;
      });
      return;
    }
    for (final row in _deptRows) {
      final err = _optionalPhoneError(row.hodPhone.text);
      if (err != null) {
        setState(() {
          _errorMessage =
              'Invalid HOD Phone for ${row.department.label}: $err';
          _saveMessage = null;
        });
        return;
      }
    }
    for (final row in _venueRows) {
      final err = _optionalPhoneError(row.hodPhone.text);
      if (err != null) {
        setState(() {
          _errorMessage = 'Invalid HOD Phone for ${row.venue.name}: $err';
          _saveMessage = null;
        });
        return;
      }
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
      _saveMessage = null;
    });

    final principalPhones = _parsePhoneList(_principalPhonesCtrl.text).normalized;
    final managementPhones =
        _parsePhoneList(_managementPhonesCtrl.text).normalized;
    final updatedDepts = [
      for (final row in _deptRows)
        row.department.copyWith(
          hodName: row.hodName.text.trim(),
          hodPhone: _normalizeOptionalPhone(row.hodPhone.text) ?? '',
          hodEmail: row.hodEmail.text.trim(),
        ),
    ];
    final updatedVenues = [
      for (final row in _venueRows)
        row.venue.copyWith(
          departmentCode: row.deptCode.text.trim(),
          hodName: row.hodName.text.trim(),
          hodPhone: _normalizeOptionalPhone(row.hodPhone.text) ?? '',
          hodEmail: row.hodEmail.text.trim(),
        ),
    ];

    final res = await ref.read(adminRepositoryProvider).updateHodDirectory(
          venues: updatedVenues,
          principalPhone:
              principalPhones.isNotEmpty ? principalPhones.first : null,
          adminOfficePhone:
              managementPhones.isNotEmpty ? managementPhones.first : null,
          principalPhones: principalPhones,
          managementPhones: managementPhones,
          departmentHods: updatedDepts,
        );
    if (!mounted) return;
    setState(() => _isSaving = false);

    res.fold(
      ok: (saved) {
        setState(() {
          _syncedDirectory = null;
          _syncFromDirectory(saved);
          _saveMessage =
              'Saved HOD & escalation SMS routing directory (${saved.venues.length} venues).';
        });
        ref
          ..invalidate(adminHodDirectoryProvider)
          ..invalidate(adminVenuesProvider);
        AppToast.show(
          context,
          message: 'HOD & escalation directory saved.',
          tone: AppToastTone.success,
        );
      },
      err: (f) {
        setState(() => _errorMessage = f.message);
        AppToast.show(
          context,
          message: f.message,
          tone: AppToastTone.danger,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final dirAsync = ref.watch(adminHodDirectoryProvider);

    return LinenCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIcon(AppIcons.shieldCheck, size: 18, color: c.brassInk),
              SizedBox(width: s.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'HOD & Escalation SMS Routing Directory (Super Admin only)',
                      style: t.h3,
                    ),
                    Text(
                      'Configure Principal, College Management, Department HOD contacts, and per-venue overrides. Changes made in Users → Staff & Faculty sync here automatically.',
                      style: t.caption.withColor(c.inkMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: s.md),
          dirAsync.when(
            loading: () => const Column(
              children: [
                AppSkeletonLine(height: 22),
                SizedBox(height: 10),
                AppSkeletonLine(height: 56),
              ],
            ),
            error: (err, _) => ErrorStateView(
              failure: err is AppFailure ? err : null,
              message: 'Unable to load HOD & escalation directory.',
              onRetry: () => ref.invalidate(adminHodDirectoryProvider),
            ),
            data: (dir) {
              _syncFromDirectory(dir);
              final routingRules = dir.routingSummary.isNotEmpty
                  ? dir.routingSummary
                  : _fallbackRoutingMatrix;
              final principalParsed =
                  _parsePhoneList(_principalPhonesCtrl.text).normalized;
              final managementParsed =
                  _parsePhoneList(_managementPhonesCtrl.text).normalized;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ActiveSmsRoutingMatrixCard(rules: routingRules),
                  SizedBox(height: s.md),
                  if (_saveMessage != null) ...[
                    _ConfirmationBanner(
                      message: _saveMessage!,
                      onDismiss: () => setState(() => _saveMessage = null),
                    ),
                    SizedBox(height: s.md),
                  ],
                  if (_errorMessage != null) ...[
                    Container(
                      padding: EdgeInsets.all(s.sm),
                      decoration: BoxDecoration(
                        color: c.dangerSoft,
                        borderRadius: context.radii.smBorder,
                        border: Border.all(color: c.dangerInk),
                      ),
                      child: Row(
                        children: [
                          AppIcon(AppIcons.alert, size: 16, color: c.dangerInk),
                          SizedBox(width: s.xs),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: t.caption.semibold.withColor(c.dangerInk),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: s.md),
                  ],
                  ResponsiveGrid(
                    expandedColumns: 2,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppTextField(
                            controller: _principalPhonesCtrl,
                            label: 'Principal Phone Number(s)',
                            hintText: '9845011100, +919845011101',
                            helperText:
                                '10-digit or E.164, comma-separated (${principalParsed.length} active)',
                            prefixIcon: AppIcons.phone,
                            keyboardType: TextInputType.phone,
                            errorText:
                                _multiPhoneError(_principalPhonesCtrl.text),
                            onChanged: (_) =>
                                setState(() => _errorMessage = null),
                          ),
                          if (principalParsed.isNotEmpty) ...[
                            SizedBox(height: s.xs),
                            Wrap(
                              spacing: s.xs,
                              runSpacing: s.xs,
                              children: [
                                for (final p in principalParsed)
                                  StatusPill(
                                    label: p,
                                    tone: StatusTone.brass,
                                    icon: AppIcons.phone,
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppTextField(
                            controller: _managementPhonesCtrl,
                            label: 'College Management Phone Number(s)',
                            hintText: '8028612445, +919845022200',
                            helperText:
                                '10-digit or E.164, comma-separated (${managementParsed.length} active)',
                            prefixIcon: AppIcons.phone,
                            keyboardType: TextInputType.phone,
                            errorText:
                                _multiPhoneError(_managementPhonesCtrl.text),
                            onChanged: (_) =>
                                setState(() => _errorMessage = null),
                          ),
                          if (managementParsed.isNotEmpty) ...[
                            SizedBox(height: s.xs),
                            Wrap(
                              spacing: s.xs,
                              runSpacing: s.xs,
                              children: [
                                for (final p in managementParsed)
                                  StatusPill(
                                    label: p,
                                    tone: StatusTone.info,
                                    icon: AppIcons.phone,
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                  if (_deptRows.isNotEmpty) ...[
                    SizedBox(height: s.md),
                    Divider(color: c.line, height: 1),
                    SizedBox(height: s.md),
                    Text(
                      'Department HOD Contacts (CSE / CSC, ISE, Dept Seminar)',
                      style: t.bodyLarge.semibold,
                    ),
                    SizedBox(height: s.xs),
                    Text(
                      'Receives bookings & approvals ONLY for their mapped departmental seminar halls (never payment/refund SMS).',
                      style: t.caption.withColor(c.inkMuted),
                    ),
                    SizedBox(height: s.sm),
                    for (final deptRow in _deptRows) ...[
                      Container(
                        padding: EdgeInsets.all(s.md),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: context.radii.mdBorder,
                          border: Border.all(color: c.line),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    deptRow.department.label,
                                    style: t.body.semibold,
                                  ),
                                ),
                                StatusPill(
                                  label: deptRow.department.departmentCode,
                                  tone: StatusTone.brass,
                                ),
                              ],
                            ),
                            SizedBox(height: s.sm),
                            ResponsiveGrid(
                              children: [
                                AppTextField(
                                  controller: deptRow.hodName,
                                  label: 'HOD Name',
                                  hintText: 'e.g. Dr. Kavitha S.',
                                ),
                                AppTextField(
                                  controller: deptRow.hodPhone,
                                  label: 'HOD Phone',
                                  hintText: '9845011102 or +919845011102',
                                  prefixIcon: AppIcons.phone,
                                  keyboardType: TextInputType.phone,
                                  errorText: _optionalPhoneError(
                                    deptRow.hodPhone.text,
                                  ),
                                  onChanged: (_) =>
                                      setState(() => _errorMessage = null),
                                ),
                                AppTextField(
                                  controller: deptRow.hodEmail,
                                  label: 'HOD Email',
                                  hintText: 'hod.cse@sjbit.edu.in',
                                  prefixIcon: AppIcons.mail,
                                  keyboardType: TextInputType.emailAddress,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: s.sm),
                    ],
                  ],
                  SizedBox(height: s.md),
                  Divider(color: c.line, height: 1),
                  SizedBox(height: s.md),
                  Text('Per-Venue Override Table', style: t.bodyLarge.semibold),
                  SizedBox(height: s.xs),
                  Text(
                    'Optional venue-level HOD overrides for specific halls.',
                    style: t.caption.withColor(c.inkMuted),
                  ),
                  SizedBox(height: s.sm),
                  for (final row in _venueRows) ...[
                    Container(
                      padding: EdgeInsets.all(s.md),
                      decoration: BoxDecoration(
                        color: c.ivory100,
                        borderRadius: context.radii.mdBorder,
                        border: Border.all(color: c.line),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  row.venue.name,
                                  style: t.body.semibold,
                                ),
                              ),
                              StatusPill(
                                label: row.venue.slug,
                                tone: StatusTone.neutral,
                              ),
                            ],
                          ),
                          SizedBox(height: s.sm),
                          ResponsiveGrid(
                            expandedColumns: 2,
                            children: [
                              AppTextField(
                                controller: row.deptCode,
                                label: 'Dept Code',
                                hintText: 'e.g. CSE, ADMIN',
                              ),
                              AppTextField(
                                controller: row.hodName,
                                label: 'HOD Name',
                                hintText: 'e.g. Dr. Kavitha S.',
                              ),
                              AppTextField(
                                controller: row.hodPhone,
                                label: 'HOD Phone (10-digit or +91)',
                                hintText: '9845011102 or +919845011102',
                                prefixIcon: AppIcons.phone,
                                keyboardType: TextInputType.phone,
                                errorText:
                                    _optionalPhoneError(row.hodPhone.text),
                                onChanged: (_) =>
                                    setState(() => _errorMessage = null),
                              ),
                              AppTextField(
                                controller: row.hodEmail,
                                label: 'HOD Email',
                                hintText: 'hod.cse@sjbit.edu.in',
                                prefixIcon: AppIcons.mail,
                                keyboardType: TextInputType.emailAddress,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: s.sm),
                  ],
                  SizedBox(height: s.sm),
                  Align(
                    alignment: Alignment.centerRight,
                    child: AppPrimaryButton(
                      label: 'Save HOD Directory',
                      leadingIcon: AppIcons.checkCircle,
                      isLoading: _isSaving,
                      onPressed: _saveDirectory,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ActiveSmsRoutingMatrixCard extends StatelessWidget {
  const _ActiveSmsRoutingMatrixCard({required this.rules});

  final List<SmsRoutingSummaryDto> rules;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;

    return Container(
      padding: EdgeInsets.all(s.md),
      decoration: BoxDecoration(
        color: c.ivory100,
        borderRadius: r.mdBorder,
        border: Border.all(color: c.brass500),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(AppIcons.workflow, size: 18, color: c.brassInk),
              SizedBox(width: s.xs),
              Expanded(
                child: Text('Active SMS Routing Matrix', style: t.bodyLarge.semibold),
              ),
              const StatusPill(
                label: 'Live Routing Policy',
                tone: StatusTone.brass,
              ),
            ],
          ),
          SizedBox(height: s.sm),
          for (var i = 0; i < rules.length; i++) ...[
            _SmsRoutingMatrixRow(rule: rules[i]),
            if (i < rules.length - 1) SizedBox(height: s.xs),
          ],
        ],
      ),
    );
  }
}

class _SmsRoutingMatrixRow extends StatelessWidget {
  const _SmsRoutingMatrixRow({required this.rule});

  final SmsRoutingSummaryDto rule;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;
    final isExcludedPayment = rule.ruleKey == 'payment_refund' ||
        (rule.excludesHodReason?.toLowerCase().contains('strictly') ?? false);

    return Container(
      padding: EdgeInsets.all(s.sm),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: r.smBorder,
        border: Border.all(
          color: isExcludedPayment ? c.warningInk.withValues(alpha: 0.4) : c.line,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: AppIcon(
              rule.includesHod
                  ? AppIcons.users
                  : (isExcludedPayment ? AppIcons.rupee : AppIcons.shieldCheck),
              size: 16,
              color: isExcludedPayment
                  ? c.warningInk
                  : (rule.includesHod ? c.saffronInk : c.navy900),
            ),
          ),
          SizedBox(width: s.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(rule.scopeLabel, style: t.body.semibold),
                const SizedBox(height: 2),
                Text(
                  rule.excludesHodReason != null &&
                          rule.excludesHodReason!.isNotEmpty
                      ? '${rule.recipientsLabel} · ${rule.excludesHodReason}'
                      : rule.recipientsLabel,
                  style: t.caption.withColor(
                    isExcludedPayment ? c.warningInk : c.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: s.xs),
          StatusPill(
            label: rule.includesHod ? 'Includes HOD' : 'No HOD',
            tone: rule.includesHod
                ? StatusTone.brass
                : (isExcludedPayment ? StatusTone.warning : StatusTone.info),
          ),
        ],
      ),
    );
  }
}
