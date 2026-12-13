import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/domain/admin_models.dart';
import 'package:staff_console/features/admin/presentation/admin_providers.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';

/// Admin Panel — Contact, Meeting Slots & Callback Requests Inbox (prompt 14 §2.6).
class ContactAdminScreen extends ConsumerStatefulWidget {
  const ContactAdminScreen({super.key});

  @override
  ConsumerState<ContactAdminScreen> createState() => _ContactAdminScreenState();
}

class _ContactAdminScreenState extends ConsumerState<ContactAdminScreen> {
  int _tabIndex = 0;
  AdminContactConfig? _draft;
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _callbackHoursCtrl = TextEditingController();
  final TextEditingController _meetingLinkCtrl = TextEditingController();
  final TextEditingController _autoReplyCtrl = TextEditingController();

  @override
  void dispose() {
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _callbackHoursCtrl.dispose();
    _meetingLinkCtrl.dispose();
    _autoReplyCtrl.dispose();
    super.dispose();
  }

  void _syncControllers(AdminContactConfig cfg) {
    _draft = cfg;
    _emailCtrl.text = cfg.email;
    _phoneCtrl.text = cfg.phones.isEmpty ? '' : cfg.phones.first;
    _callbackHoursCtrl.text = cfg.callbackHours;
    _meetingLinkCtrl.text = cfg.meetingLinkTemplate;
    _autoReplyCtrl.text = cfg.autoReplyText;
  }

  void _mutateDraft(
    AdminContactConfig Function(AdminContactConfig current) transform,
  ) {
    final current = _draft;
    if (current == null) return;
    setState(() => _draft = transform(current));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    return AdminPermissionGate(
      viewPermission: PermissionCode.contactEdit,
      editPermission: PermissionCode.contactEdit,
      builder: (context, {required canEdit}) {
        final asyncCfg = ref.watch(adminContactConfigProvider);
        return StaffAsyncView<AdminContactConfig>(
          value: asyncCfg,
          onRetry: () => ref.invalidate(adminContactConfigProvider),
          data: (cfg) {
            if (_draft == null) {
              _syncControllers(cfg);
            }
            final d = _draft!;

            return ListView(
              padding: EdgeInsets.all(s.lg),
              children: [
                const PageHeader(
                  title: 'Contact & Meetings',
                  description:
                      'Configure administration phone numbers, callback hours, meeting slots, and handle callback requests.',
                ),
                AppTabs(
                  tabs: [
                    'Contact & meeting slots',
                    'Callback requests (${d.callbacks.length})',
                  ],
                  selectedIndex: _tabIndex,
                  onSelected: (i) => setState(() => _tabIndex = i),
                ),
                SizedBox(height: s.lg),
                if (_tabIndex == 0)
                  ResponsiveGrid(
                    expandedColumns: 2,
                    children: [
                      LinenCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AppTextField(
                              label: 'Office email',
                              enabled: canEdit,
                              controller: _emailCtrl,
                              onChanged: (v) => _mutateDraft(
                                (cur) => cur.copyWith(email: v),
                              ),
                            ),
                            SizedBox(height: s.sm),
                            AppTextField(
                              label: 'Primary phone',
                              enabled: canEdit,
                              controller: _phoneCtrl,
                              onChanged: (v) => _mutateDraft(
                                (cur) => cur.copyWith(
                                  phones: [v, ...cur.phones.skip(1)],
                                ),
                              ),
                            ),
                            SizedBox(height: s.sm),
                            AppTextField(
                              label: 'Callback hours',
                              enabled: canEdit,
                              controller: _callbackHoursCtrl,
                              onChanged: (v) => _mutateDraft(
                                (cur) => cur.copyWith(callbackHours: v),
                              ),
                            ),
                            SizedBox(height: s.sm),
                            AppTextField(
                              label: 'Meeting link template',
                              enabled: canEdit,
                              controller: _meetingLinkCtrl,
                              onChanged: (v) => _mutateDraft(
                                (cur) => cur.copyWith(meetingLinkTemplate: v),
                              ),
                            ),
                            SizedBox(height: s.sm),
                            AppTextArea(
                              label: 'Auto-reply acknowledgement',
                              enabled: canEdit,
                              controller: _autoReplyCtrl,
                              onChanged: (v) => _mutateDraft(
                                (cur) => cur.copyWith(autoReplyText: v),
                              ),
                            ),
                            SizedBox(height: s.md),
                            if (canEdit)
                              AppPrimaryButton(
                                label: 'Save contact settings',
                                leadingIcon: AppIcons.check,
                                onPressed: () async {
                                  final res = await ref
                                      .read(adminRepositoryProvider)
                                      .saveContactConfig(_draft!);
                                  if (!context.mounted) return;
                                  res.fold(
                                    ok: (saved) {
                                      setState(() => _syncControllers(saved));
                                      ref.invalidate(adminContactConfigProvider);
                                      AppToast.show(
                                        context,
                                        message: 'Contact settings saved.',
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
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          PlasterCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'RENTER PREVIEW',
                                  style: context.text.overline
                                      .withColor(context.colors.brass500),
                                ),
                                SizedBox(height: s.xs),
                                Text(
                                  'Talk to administration',
                                  style: context.text.h2
                                      .withColor(context.colors.onNavy),
                                ),
                                SizedBox(height: s.sm),
                                Text(
                                  d.callbackHours,
                                  style: context.text.body
                                      .withColor(context.colors.onNavyMuted),
                                ),
                                SizedBox(height: s.sm),
                                Text(
                                  '${d.phones.join(' · ')}\n${d.email}',
                                  style: context.text.body.tabular
                                      .withColor(context.colors.onNavy),
                                ),
                                SizedBox(height: s.md),
                                Text(
                                  d.autoReplyText,
                                  style: context.text.caption
                                      .withColor(context.colors.onNavyMuted),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: s.md),
                          SummaryCard(
                            overline: 'Weekly schedule',
                            title: 'Recurring meeting slots',
                            child: Column(
                              children: [
                                for (final slot in d.slots)
                                  Padding(
                                    padding: EdgeInsets.only(bottom: s.xs),
                                    child: InkWell(
                                      onTap: () => AppDialog.show<void>(
                                        context,
                                        icon: AppIcons.calendarCheck,
                                        title:
                                            '${slot.dayOfWeek} · ${slot.startTime}–${slot.endTime} IST',
                                        body: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            StatusPill(
                                              label: slot.isActive
                                                  ? 'Active (${slot.capacity} slots)'
                                                  : 'Paused',
                                              tone: slot.isActive
                                                  ? StatusTone.success
                                                  : StatusTone.neutral,
                                            ),
                                            SizedBox(height: s.sm),
                                            Text(
                                              'In-person campus briefing window for organisers.',
                                              style: context.text.body,
                                            ),
                                          ],
                                        ),
                                        actions: [
                                          AppPrimaryButton(
                                            label: 'Close',
                                            onPressed: () =>
                                                Navigator.of(context).pop(),
                                          ),
                                        ],
                                      ),
                                      borderRadius: context.radii.smBorder,
                                      child: Container(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: s.sm,
                                          vertical: s.xs,
                                        ),
                                        decoration: BoxDecoration(
                                          color: context.colors.surface,
                                          borderRadius: context.radii.smBorder,
                                          border: Border.all(
                                            color: context.colors.line,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '${slot.dayOfWeek} · ${slot.startTime}–${slot.endTime} IST',
                                                style: context.text.body.tabular,
                                              ),
                                            ),
                                            StatusPill(
                                              label: '${slot.capacity} slots',
                                              tone: slot.isActive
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
                          ),
                        ],
                      ),
                    ],
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final cb in d.callbacks)
                        Padding(
                          padding: EdgeInsets.only(bottom: s.md),
                          child: SummaryCard(
                            overline:
                                '${cb.createdAtLabel} · ${cb.preferredWindow}',
                            title: cb.renterName,
                            trailing: StatusPill(
                              label: cb.status,
                              tone: cb.status == 'completed'
                                  ? StatusTone.success
                                  : StatusTone.warning,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${cb.phone} — ${cb.topic}',
                                  style: context.text.body,
                                ),
                                if (cb.staffNote.isNotEmpty) ...[
                                  SizedBox(height: s.xs),
                                  Text(
                                    'Staff note: ${cb.staffNote}',
                                    style: context.text.caption,
                                  ),
                                ],
                                if (canEdit && cb.status != 'completed') ...[
                                  SizedBox(height: s.md),
                                  AppPrimaryButton(
                                    label: 'Mark called',
                                    leadingIcon: AppIcons.phone,
                                    onPressed: () async {
                                      final noteCtrl = TextEditingController();
                                      final note =
                                          await AppDialog.show<String>(
                                        context,
                                        icon: AppIcons.phone,
                                        title:
                                            'Log callback notes · ${cb.renterName}',
                                        body: AppTextArea(
                                          controller: noteCtrl,
                                          label: 'Outcome & follow-up notes',
                                          hintText:
                                              'e.g. Confirmed hall walk-through for Friday 3 pm.',
                                          minLines: 2,
                                          maxLines: 4,
                                        ),
                                        actions: [
                                          AppSecondaryButton(
                                            label: 'Cancel',
                                            onPressed: () =>
                                                Navigator.of(context).pop(),
                                          ),
                                          AppPrimaryButton(
                                            label: 'Save & mark called',
                                            onPressed: () =>
                                                Navigator.of(context).pop(
                                              noteCtrl.text.trim(),
                                            ),
                                          ),
                                        ],
                                      );
                                      noteCtrl.dispose();
                                      if (note == null ||
                                          note.isEmpty ||
                                          !context.mounted) {
                                        return;
                                      }
                                      final res = await ref
                                          .read(adminRepositoryProvider)
                                          .markCallbackCalled(cb.id, note);
                                      if (!context.mounted) return;
                                      res.fold(
                                        ok: (updated) {
                                          setState(() {
                                            _draft = d.copyWith(
                                              callbacks: [
                                                for (final item in d.callbacks)
                                                  if (item.id == updated.id)
                                                    updated
                                                  else
                                                    item,
                                              ],
                                            );
                                          });
                                          AppToast.show(
                                            context,
                                            message:
                                                'Callback marked completed.',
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
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            );
          },
        );
      },
    );
  }
}
