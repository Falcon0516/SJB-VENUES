import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';
import 'package:staff_console/features/admin/presentation/admin_providers.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';
import 'package:staff_console/features/admin/presentation/widgets/broadcast_sms_panel.dart';

/// Admin Panel — Broadcast & Termux SMS Queue + Notification Templates (prompt 14 §2.7).
class NotificationsAdminScreen extends ConsumerStatefulWidget {
  const NotificationsAdminScreen({
    this.initialShowBroadcast = false,
    super.key,
  });

  final bool initialShowBroadcast;

  @override
  ConsumerState<NotificationsAdminScreen> createState() =>
      _NotificationsAdminScreenState();
}

class _NotificationsAdminScreenState
    extends ConsumerState<NotificationsAdminScreen> {
  late int _tabIndex;
  String? _lastHandledSection;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialShowBroadcast ? 0 : 1;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final section = _querySection(context);
    if (section != null && section != _lastHandledSection) {
      _lastHandledSection = section;
      if (section == 'broadcast') {
        _tabIndex = 0;
      } else if (section == 'templates') {
        _tabIndex = 1;
      }
    }
  }

  @override
  void didUpdateWidget(covariant NotificationsAdminScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialShowBroadcast != oldWidget.initialShowBroadcast &&
        widget.initialShowBroadcast) {
      _tabIndex = 0;
    }
  }

  String? _querySection(BuildContext context) {
    try {
      return GoRouterState.of(context).uri.queryParameters['section'];
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;

    return AdminPermissionGate(
      viewPermission: PermissionCode.notificationsEdit,
      editPermission: PermissionCode.notificationsEdit,
      builder: (context, {required canEdit}) {
        final asyncTemplates = ref.watch(adminNotificationTemplatesProvider);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: c.surface,
              padding: EdgeInsets.symmetric(horizontal: s.lg, vertical: s.xs),
              child: AppTabs(
                tabs: const [
                  'Broadcast & Termux SMS Queue',
                  'Notification Templates',
                ],
                selectedIndex: _tabIndex,
                onSelected: (i) => setState(() => _tabIndex = i),
              ),
            ),
            Expanded(
              child: _tabIndex == 0
                  ? const BroadcastSmsPanel()
                  : StaffAsyncView<List<AdminNotificationTemplateItem>>(
                      value: asyncTemplates,
                      onRetry: () =>
                          ref.invalidate(adminNotificationTemplatesProvider),
                      data: (templates) => _NotificationsAdminBody(
                        templates: templates,
                        canEdit: canEdit,
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _NotificationsAdminBody extends ConsumerStatefulWidget {
  const _NotificationsAdminBody({
    required this.templates,
    required this.canEdit,
  });

  final List<AdminNotificationTemplateItem> templates;
  final bool canEdit;

  @override
  ConsumerState<_NotificationsAdminBody> createState() =>
      _NotificationsAdminBodyState();
}

class _NotificationsAdminBodyState
    extends ConsumerState<_NotificationsAdminBody> {
  AdminNotificationTemplateItem? _selected;
  final TextEditingController _subjectCtrl = TextEditingController();
  final TextEditingController _bodyCtrl = TextEditingController();
  final TextEditingController _dltCtrl = TextEditingController();
  final TextEditingController _testRecipientCtrl =
      TextEditingController(text: 'renter.org@example.com');

  @override
  void initState() {
    super.initState();
    if (widget.templates.isNotEmpty) {
      _select(widget.templates.first);
    }
  }

  @override
  void dispose() {
    _subjectCtrl.dispose();
    _bodyCtrl.dispose();
    _dltCtrl.dispose();
    _testRecipientCtrl.dispose();
    super.dispose();
  }

  void _select(AdminNotificationTemplateItem t) {
    _selected = t;
    _subjectCtrl.text = t.subject;
    _bodyCtrl.text = t.body;
    _dltCtrl.text = t.dltTemplateId;
  }

  String _renderSample(String raw) {
    return raw
        .replaceAll('{{renter_name}}', 'Meera Kulkarni')
        .replaceAll('{{venue_name}}', 'Main Auditorium')
        .replaceAll('{{reference_code}}', 'VH-2026-0042')
        .replaceAll('{{event_date}}', 'Sat, 14 Feb · 9:00 am IST')
        .replaceAll('{{amount_inr}}', formatInrFromPaise(4880800));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final c = context.colors;

    return MasterDetail(
      master: ListView(
        padding: EdgeInsets.all(s.md),
        children: [
          Text('Notification templates', style: context.text.h2),
          SizedBox(height: s.xs),
          Text(
            'Edit wording per event and channel, check SMS DLT IDs, and test send to Mailpit.',
            style: context.text.caption.withColor(c.inkMuted),
          ),
          SizedBox(height: s.md),
          for (final item in widget.templates)
            Padding(
              padding: EdgeInsets.only(bottom: s.xs),
              child: InkWell(
                onTap: () => setState(() => _select(item)),
                borderRadius: context.radii.mdBorder,
                child: Container(
                  padding: EdgeInsets.all(s.sm),
                  decoration: BoxDecoration(
                    color: _selected?.id == item.id
                        ? c.brass100.withValues(alpha: 0.5)
                        : c.surface,
                    borderRadius: context.radii.mdBorder,
                    border: Border.all(
                      color: _selected?.id == item.id ? c.brass500 : c.line,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.event.wireValue.replaceAll('_', ' '),
                              style: context.text.body.semibold,
                            ),
                            Text(
                              item.channel.toUpperCase(),
                              style: context.text.caption,
                            ),
                          ],
                        ),
                      ),
                      StatusPill(
                        label: item.isActive ? 'Enabled' : 'Muted',
                        tone: item.isActive
                            ? StatusTone.success
                            : StatusTone.neutral,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      detail: _selected == null
          ? const EmptyStateView(
              title: 'Select a template',
              message: 'Pick an event template to preview and edit.',
            )
          : ListView(
              padding: EdgeInsets.all(s.lg),
              children: [
                PageHeader(
                  title: _selected!.event.wireValue.replaceAll('_', ' '),
                  description:
                      'Channel: ${_selected!.channel.toUpperCase()}',
                ),
                LinenCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ToggleWithDescription(
                        title: 'Enable ${_selected!.channel} for this event',
                        description:
                            'Automatically dispatches when this booking event occurs.',
                        value: _selected!.isActive,
                        enabled: widget.canEdit,
                        onChanged: (v) => setState(
                          () => _selected = _selected!.copyWith(isActive: v),
                        ),
                      ),
                      SizedBox(height: s.sm),
                      if (_selected!.channel != 'sms') ...[
                        AppTextField(
                          controller: _subjectCtrl,
                          label: 'Subject line',
                          enabled: widget.canEdit,
                          onChanged: (v) => setState(
                            () => _selected = _selected!.copyWith(subject: v),
                          ),
                        ),
                        SizedBox(height: s.sm),
                      ],
                      if (_selected!.channel == 'sms') ...[
                        AppTextField(
                          controller: _dltCtrl,
                          label: 'TRAI DLT Template ID',
                          enabled: widget.canEdit,
                          helperText:
                              'Required for Indian SMS gateways (see docs/DLT_TEMPLATES.md).',
                          onChanged: (v) => setState(
                            () => _selected =
                                _selected!.copyWith(dltTemplateId: v),
                          ),
                        ),
                        SizedBox(height: s.sm),
                      ],
                      Text(
                        'Variables palette (tap to insert)',
                        style: context.text.caption.semibold,
                      ),
                      SizedBox(height: s.xs),
                      Wrap(
                        spacing: s.xs,
                        runSpacing: s.xs,
                        children: [
                          for (final v in _selected!.variables)
                            AppChoiceChip(
                              label: '{{$v}}',
                              selected: false,
                              onSelected: () {
                                if (!widget.canEdit) return;
                                _bodyCtrl.text = '${_bodyCtrl.text} {{$v}}';
                                setState(
                                  () => _selected = _selected!
                                      .copyWith(body: _bodyCtrl.text),
                                );
                              },
                            ),
                        ],
                      ),
                      SizedBox(height: s.sm),
                      AppTextArea(
                        controller: _bodyCtrl,
                        label: 'Message template',
                        enabled: widget.canEdit,
                        helperText: _selected!.channel == 'sms'
                            ? '${_bodyCtrl.text.length} / 160 characters (1 SMS segment)'
                            : null,
                        onChanged: (v) => setState(
                          () => _selected = _selected!.copyWith(body: v),
                        ),
                      ),
                      SizedBox(height: s.md),
                      if (widget.canEdit)
                        AppPrimaryButton(
                          label: 'Save template',
                          leadingIcon: AppIcons.check,
                          onPressed: () async {
                            final res = await ref
                                .read(adminRepositoryProvider)
                                .saveNotificationTemplate(_selected!);
                            if (!context.mounted) return;
                            res.fold(
                              ok: (_) {
                                ref.invalidate(
                                  adminNotificationTemplatesProvider,
                                );
                                AppToast.show(
                                  context,
                                  message: 'Notification template saved.',
                                  tone: AppToastTone.success,
                                );
                              },
                              err: (f) => AppToast.show(
                                context,
                                message: f.message,
                                tone: AppToastTone.danger,
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
                SizedBox(height: s.md),
                SummaryCard(
                  overline: 'Sample render',
                  title: _renderSample(_selected!.subject),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _renderSample(_selected!.body),
                        style: context.text.body,
                      ),
                      SizedBox(height: s.md),
                      Divider(color: c.line, height: 1),
                      SizedBox(height: s.md),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: AppTextField(
                              controller: _testRecipientCtrl,
                              label: 'Test recipient (email or E.164 phone)',
                            ),
                          ),
                          SizedBox(width: s.sm),
                          AppSecondaryButton(
                            label: 'Test send',
                            leadingIcon: AppIcons.send,
                            onPressed: () async {
                              final res = await ref
                                  .read(adminRepositoryProvider)
                                  .sendTestNotification(
                                    templateId: _selected!.id,
                                    recipientEmail:
                                        _testRecipientCtrl.text.trim(),
                                  );
                              if (!context.mounted) return;
                              res.fold(
                                ok: (msg) => AppToast.show(
                                  context,
                                  message: msg,
                                  tone: AppToastTone.success,
                                ),
                                err: (f) => AppToast.show(
                                  context,
                                  message: f.message,
                                  tone: AppToastTone.danger,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
