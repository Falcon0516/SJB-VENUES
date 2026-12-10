import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/features/notifications/controllers/notifications_controller.dart';

/// Channel & quiet-hours preferences + FCM/local push device registration screen.
class NotificationPreferencesPage extends ConsumerWidget {
  const NotificationPreferencesPage({
    required this.onBack,
    super.key,
  });

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(notificationsControllerProvider);
    final controller = ref.read(notificationsControllerProvider.notifier);
    final prefs = state.preferences;
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return Scaffold(
      backgroundColor: c.ivory50,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: EdgeInsets.fromLTRB(s.lg, s.md, s.lg, s.huge),
              children: [
                Row(
                  children: [
                    AppIconButton(
                      icon: AppIcons.back,
                      tooltip: 'Back',
                      onPressed: onBack,
                    ),
                    SizedBox(width: s.xs),
                    Expanded(
                      child: Text('Notification preferences', style: t.h2),
                    ),
                  ],
                ),
                SizedBox(height: s.lg),
                OpenSection(
                  title: 'Delivery channels',
                  subtitle:
                      'Critical payment receipts and security alerts are always sent.',
                  showTopRule: false,
                  child: LinenCard(
                    child: Column(
                      children: [
                        ToggleWithDescription(
                          title: 'Push notifications',
                          description:
                              'Real-time alerts when requests are approved or 24-hour reminders trigger.',
                          value: prefs.pushEnabled,
                          onChanged: (v) => controller.updatePreferences(
                            prefs.copyWith(pushEnabled: v),
                          ),
                        ),
                        Divider(color: c.line, height: 1),
                        ToggleWithDescription(
                          title: 'Email updates',
                          description:
                              'Branded booking summaries and attached GST PDF invoices.',
                          value: prefs.emailEnabled,
                          onChanged: (v) => controller.updatePreferences(
                            prefs.copyWith(emailEnabled: v),
                          ),
                        ),
                        Divider(color: c.line, height: 1),
                        ToggleWithDescription(
                          title: 'SMS alerts',
                          description:
                              'Short transactional updates for payment deadlines and gate passes.',
                          value: prefs.smsEnabled,
                          onChanged: (v) => controller.updatePreferences(
                            prefs.copyWith(smsEnabled: v),
                          ),
                        ),
                        Divider(color: c.line, height: 1),
                        ToggleWithDescription(
                          title: 'In-app inbox',
                          description:
                              'Show unread badges and full event logs inside SJB Venue Hub.',
                          value: prefs.inAppEnabled,
                          onChanged: (v) => controller.updatePreferences(
                            prefs.copyWith(inAppEnabled: v),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: s.xl),
                OpenSection(
                  title: 'Quiet hours',
                  child: LinenCard(
                    child: ToggleWithDescription(
                      title: 'Respect IST quiet hours (${prefs.quietStartIst} – ${prefs.quietEndIst} IST)',
                      description:
                          'Non-urgent reminders wait until morning campus hours.',
                      value: prefs.quietHoursEnabled,
                      onChanged: (v) => controller.updatePreferences(
                        prefs.copyWith(quietHoursEnabled: v),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: s.xl),
                OpenSection(
                  title: 'This device',
                  subtitle: 'Registered with /me/devices (FCM or local dev fallback).',
                  child: LinenCard(
                    child: Row(
                      children: [
                        AppIcon(
                          state.registeredDeviceToken != null
                              ? AppIcons.checkCircle
                              : AppIcons.mobile,
                          size: 20,
                          color: state.registeredDeviceToken != null
                              ? c.success
                              : c.inkMuted,
                        ),
                        SizedBox(width: s.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                state.registeredDeviceToken != null
                                    ? 'Push notifications enabled on this device'
                                    : 'Device not yet registered',
                                style: t.body.semibold,
                              ),
                              if (state.registeredDeviceToken != null)
                                Text(
                                  state.registeredDeviceToken!,
                                  style: t.caption.tabular,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                        ),
                        SizedBox(width: s.sm),
                        if (state.registeredDeviceToken == null)
                          AppPrimaryButton(
                            label: 'Enable',
                            onPressed: () async {
                              final ok = await controller.registerDevice();
                              if (context.mounted) {
                                AppToast.show(
                                  context,
                                  message: ok
                                      ? 'Device registered for push alerts.'
                                      : 'Unable to register device right now.',
                                  tone: ok
                                      ? AppToastTone.success
                                      : AppToastTone.danger,
                                );
                              }
                            },
                          )
                        else
                          AppSecondaryButton(
                            label: 'Unregister',
                            onPressed: controller.unregisterDevice,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
