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
    this.autoRefreshInterval = const Duration(seconds: 4),
    super.key,
  });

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

  List<String> _parseCustomPhones(String raw) {
    return raw
        .split(RegExp(r'[,\n;]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
  }

  bool _isValidE164OrDigits(String phone) =>
      RegExp(r'^\+?\d{10,15}$').hasMatch(phone);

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
    final customPhones = _audience == BroadcastAudience.customPhones
        ? _parseCustomPhones(_customPhonesCtrl.text)
        : const <String>[];
    if (_audience == BroadcastAudience.customPhones) {
      if (customPhones.isEmpty) {
        setState(() {
          _validationError = 'Enter at least one E.164 phone number.';
        });
        return;
      }
      final invalid = customPhones.where((p) => !_isValidE164OrDigits(p)).toList();
      if (invalid.isNotEmpty) {
        setState(() {
          _validationError =
              'Invalid phone format: ${invalid.first}. Use E.164 like +919845011102.';
        });
        return;
      }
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
          customPhones: customPhones,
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
    final parsedPhones = _parseCustomPhones(_customPhonesCtrl.text);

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
          if (_audience == BroadcastAudience.customPhones) ...[
            SizedBox(height: s.sm),
            AppTextArea(
              controller: _customPhonesCtrl,
              label: 'Custom E.164 phone numbers',
              hintText: '+919845011102, +919880012345',
              helperText:
                  'Comma or newline separated (${parsedPhones.length} recipient${parsedPhones.length == 1 ? '' : 's'})',
              minLines: 2,
              maxLines: 4,
              onChanged: (_) => setState(() => _validationError = null),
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
