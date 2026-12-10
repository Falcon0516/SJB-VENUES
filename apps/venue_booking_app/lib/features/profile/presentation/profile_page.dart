import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:dynamic_forms/dynamic_forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/booking_flow_assets.dart';
import 'package:venue_booking_app/features/profile/controllers/profile_controller.dart';
import 'package:venue_booking_app/features/profile/presentation/widgets/profile_subpages.dart';

/// Complete Renter Profile page with institution banner, overlapping avatar,
/// dynamic `/forms/profile` extra fields, billing/GSTIN, documents vault,
/// payment history, preferences (theme, motion, notifications), help, and account actions.
class ProfilePage extends ConsumerWidget {
  const ProfilePage({
    required this.onOpenDocuments,
    required this.onOpenPayments,
    required this.onOpenNotificationPreferences,
    required this.onOpenHelp,
    required this.onSignedOut,
    super.key,
  });

  final VoidCallback onOpenDocuments;
  final VoidCallback onOpenPayments;
  final VoidCallback onOpenNotificationPreferences;
  final VoidCallback onOpenHelp;
  final VoidCallback onSignedOut;

  Future<void> _pickAvatar(BuildContext context, WidgetRef ref) async {
    await AppBottomSheet.show<void>(
      context,
      title: 'Update profile photo',
      child: MediaUploadPicker(
        label: 'Choose photo',
        onFilesPicked: (files) async {
          Navigator.of(context).pop();
          for (final f in files.take(1)) {
            await ref
                .read(profileControllerProvider.notifier)
                .uploadAvatarBytes(f.name, f.mime, f.bytes);
          }
        },
      ),
    );
  }

  Future<void> _confirmDeleteAccount(BuildContext context, WidgetRef ref) async {
    final confirmed = await ConfirmationSheet.show(
      context,
      title: 'Delete your account',
      consequenceText:
          'Your profile access and saved preferences will be removed immediately. Issued GST tax invoices and payment ledger records are retained for 8 years as required under Indian GST law.',
      confirmLabel: 'Delete my account',
      cancelLabel: 'Keep account',
      destructive: true,
    );
    if (confirmed && context.mounted) {
      await ref.read(profileControllerProvider.notifier).deleteAccount();
      if (context.mounted) onSignedOut();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(profileControllerProvider);
    final controller = ref.read(profileControllerProvider.notifier);
    final profile = state.profile;
    final themeMode = ref.watch(themeModeProvider);
    final motionPrefs = ref.watch(motionPreferencesProvider);

    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Material(
      color: c.ivory50,
      child: ListView(
        padding: EdgeInsets.fromLTRB(s.lg, s.lg, s.lg, s.huge),
      children: [
        // Banner + overlapping avatar header
        Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: r.lgBorder,
            border: Border.all(color: c.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 136,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (profile.customBannerUrl != null)
                      SjbNetworkImage(url: profile.customBannerUrl!)
                    else
                      A08DecorAssetImage(
                        assetPath: A08Assets.bannerCard(
                          profile.bannerStyle.assetName,
                        ),
                        fallbackIcon: AppIcons.building,
                        darkSurface: true,
                      ),
                    Positioned(
                      right: s.sm,
                      top: s.sm,
                      child: AppSecondaryButton(
                        label: 'Edit profile',
                        leadingIcon: AppIcons.edit,
                        onPressed: () => ProfileEditSheet.show(context),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(s.lg, 0, s.lg, s.lg),
                child: Transform.translate(
                  offset: const Offset(0, -28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: () => _pickAvatar(context, ref),
                        child: AppAvatar(
                          name: profile.name,
                          size: 68,
                          verified: true,
                        ),
                      ),
                      SizedBox(height: s.sm),
                      Text(profile.name, style: t.h1),
                      SizedBox(height: s.xxs),
                      Text(
                        '${profile.organisationName} · ${profile.profession}',
                        style: t.bodyLarge.withColor(c.inkMuted),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        SizedBox(height: s.xl),

        OpenSection(
          title: 'Personal & billing',
          showTopRule: false,
          trailing: AppTextButton(
            label: 'Edit',
            leadingIcon: AppIcons.edit,
            onPressed: () => ProfileEditSheet.show(context),
          ),
          child: LinenCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ProfileInfoRow(label: 'Email', value: profile.email),
                Divider(color: c.line, height: 1),
                _ProfileInfoRow(label: 'Mobile', value: profile.phone),
                Divider(color: c.line, height: 1),
                _ProfileInfoRow(
                  label: 'Renter category',
                  value: profile.renterType == RenterType.externalOrganisation
                      ? 'External organisation'
                      : 'External individual',
                ),
                Divider(color: c.line, height: 1),
                _ProfileInfoRow(
                  label: 'GSTIN',
                  value: profile.gstin.isEmpty
                      ? 'Not provided (optional)'
                      : profile.gstin,
                ),
                Divider(color: c.line, height: 1),
                _ProfileInfoRow(
                  label: 'Billing state',
                  value:
                      '${profile.billingStateCode} · ${IndianBillingState.byCode(profile.billingStateCode).name}',
                ),
              ],
            ),
          ),
        ),

        if (state.profileFormSchema != null) ...[
          SizedBox(height: s.xl),
          OpenSection(
            title: 'Additional details',
            subtitle: 'Fields configured by Campus Administration.',
            child: LinenCard(
              child: DynamicFormRenderer(
                schema: state.profileFormSchema!,
                answers: {
                  'organisation_name': profile.organisationName,
                  'gstin': profile.gstin,
                  'org_description': profile.organisationDescription,
                  ...profile.extraAnswers,
                },
                submitLabel: 'Save extra details',
                onChanged: controller.updateExtraFields,
                onSubmit: () => AppToast.show(
                  context,
                  message: 'Organisation fields saved.',
                  tone: AppToastTone.success,
                ),
              ),
            ),
          ),
        ],

        SizedBox(height: s.xl),

        OpenSection(
          title: 'Records & vault',
          child: Column(
            children: [
              _ProfileActionRow(
                icon: AppIcons.folder,
                title: 'Documents vault',
                subtitle:
                    formatPlural(state.documents.length, 'saved document'),
                onTap: onOpenDocuments,
              ),
              SizedBox(height: s.sm),
              _ProfileActionRow(
                icon: AppIcons.receipt,
                title: 'Payments & GST invoices',
                subtitle:
                    formatPlural(state.payments.length, 'transaction'),
                onTap: onOpenPayments,
              ),
              SizedBox(height: s.sm),
              _ProfileActionRow(
                icon: AppIcons.help,
                title: 'Help, FAQs & policies',
                subtitle: 'Cancellation tiers, terms, privacy, campus contact',
                onTap: onOpenHelp,
              ),
            ],
          ),
        ),

        SizedBox(height: s.xl),

        OpenSection(
          title: 'Preferences',
          child: LinenCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ProfileActionRow(
                  icon: AppIcons.bell,
                  title: 'Notification channels & quiet hours',
                  subtitle: 'Manage push, email, SMS, and IST quiet hours',
                  onTap: onOpenNotificationPreferences,
                ),
                SizedBox(height: s.md),
                Divider(color: c.line, height: 1),
                SizedBox(height: s.md),
                Text('Appearance', style: t.body.semibold),
                SizedBox(height: s.xs),
                AppSegmentedControl<ThemeMode>(
                  segments: const {
                    ThemeMode.system: 'System',
                    ThemeMode.light: 'Light',
                    ThemeMode.dark: 'Dark',
                  },
                  selected: themeMode,
                  onChanged: (next) =>
                      ref.read(themeModeProvider.notifier).state = next,
                ),
                SizedBox(height: s.md),
                ToggleWithDescription(
                  title: 'Reduce motion',
                  description:
                      'Replace slide and parallax motion with calm cross-fades.',
                  value: motionPrefs.reduceMotion,
                  onChanged: (v) => ref
                      .read(motionPreferencesProvider.notifier)
                      .state = motionPrefs.copyWith(reduceMotion: v),
                ),
              ],
            ),
          ),
        ),

        SizedBox(height: s.xl),

        OpenSection(
          title: 'Account',
          child: Wrap(
            spacing: s.sm,
            runSpacing: s.sm,
            children: [
              AppSecondaryButton(
                label: 'Sign out',
                leadingIcon: AppIcons.logout,
                onPressed: () async {
                  await controller.signOut();
                  if (context.mounted) onSignedOut();
                },
              ),
              AppDestructiveButton(
                label: 'Delete my account',
                leadingIcon: AppIcons.trash,
                isLoading: state.isDeleting,
                onPressed: () => _confirmDeleteAccount(context, ref),
              ),
            ],
          ),
        ),
        ],
      ),
    );
  }
}

class _ProfileInfoRow extends StatelessWidget {
  const _ProfileInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final s = context.space;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: s.sm),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text(label, style: t.caption)),
          Expanded(
            flex: 3,
            child: Text(
              value,
              style: t.body.semibold.tabular,
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileActionRow extends StatelessWidget {
  const _ProfileActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final AppIcons icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Material(
      color: c.surface,
      borderRadius: r.mdBorder,
      child: InkWell(
        onTap: onTap,
        borderRadius: r.mdBorder,
        child: Container(
          padding: EdgeInsets.all(s.md),
          decoration: BoxDecoration(
            borderRadius: r.mdBorder,
            border: Border.all(color: c.line),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.ivory100,
                  borderRadius: r.smBorder,
                ),
                child: Center(child: AppIcon(icon, size: 18, color: c.navy900)),
              ),
              SizedBox(width: s.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: t.bodyLarge.semibold),
                    Text(subtitle, style: t.caption),
                  ],
                ),
              ),
              AppIcon(AppIcons.chevronRight, size: 18, color: c.inkMuted),
            ],
          ),
        ),
      ),
    );
  }
}
