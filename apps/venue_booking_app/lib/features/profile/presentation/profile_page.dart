import 'dart:async';
import 'dart:typed_data';

import 'package:api_client/api_client.dart';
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
import 'package:venue_booking_app/features/profile/data/profile_service.dart';
import 'package:venue_booking_app/features/profile/presentation/widgets/profile_subpages.dart';
import 'package:venue_booking_app/features/venues/domain/venue_media_resolver.dart';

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

  Future<({String name, String mime, Uint8List bytes})?> _pickSingleImage(
    BuildContext context, {
    required String title,
    required String pickerLabel,
    String? subtitle,
  }) async {
    final completer =
        Completer<({String name, String mime, Uint8List bytes})?>();
    final sheetFuture =
        AppBottomSheet.show<({String name, String mime, Uint8List bytes})?>(
      context,
      title: title,
      subtitle: subtitle,
      onClose: () {
        if (!completer.isCompleted) completer.complete(null);
      },
      child: Builder(
        builder: (sheetCtx) => MediaUploadPicker(
          label: pickerLabel,
          allowMultiple: false,
          acceptRasterOnly: true,
          subtitle: 'PNG, JPEG, WebP, or AVIF up to 10 MB',
          onFilesPicked: (files) {
            final picked = files.isEmpty ? null : files.first;
            if (!completer.isCompleted) {
              completer.complete(picked);
            }
            if (sheetCtx.mounted && Navigator.of(sheetCtx).canPop()) {
              Navigator.of(sheetCtx).pop(picked);
            }
          },
        ),
      ),
    );
    final sheetResult = await sheetFuture;
    if (!completer.isCompleted) {
      completer.complete(sheetResult);
    }
    final picked = await completer.future;
    if (picked == null) return null;
    if (picked.bytes.length > 10 * 1024 * 1024) {
      if (context.mounted) {
        AppToast.show(
          context,
          message: '${picked.name} exceeds the 10 MB image upload limit.',
          tone: AppToastTone.danger,
        );
      }
      return null;
    }
    return picked;
  }

  Future<void> _pickAvatar(BuildContext context, WidgetRef ref) async {
    final picked = await _pickSingleImage(
      context,
      title: 'Update profile photo',
      pickerLabel: 'Choose photo',
    );
    if (picked == null) return;
    await ref
        .read(profileControllerProvider.notifier)
        .uploadAvatarBytes(picked.name, picked.mime, picked.bytes);
    final err = ref.read(profileControllerProvider).error;
    if (err != null && context.mounted) {
      AppToast.show(context, message: err.message, tone: AppToastTone.danger);
    }
  }

  Future<void> _pickBanner(BuildContext context, WidgetRef ref) async {
    final picked = await _pickSingleImage(
      context,
      title: 'Upload profile banner',
      pickerLabel: 'Choose banner image',
    );
    if (picked == null) return;
    await ref
        .read(profileControllerProvider.notifier)
        .uploadBannerBytes(picked.name, picked.mime, picked.bytes);
    final err = ref.read(profileControllerProvider).error;
    if (err != null && context.mounted) {
      AppToast.show(context, message: err.message, tone: AppToastTone.danger);
    }
  }

  Future<String?> _pickDynamicFormImage(
    BuildContext context,
    WidgetRef ref,
    DynamicFormField field,
  ) async {
    final picked = await _pickSingleImage(
      context,
      title: field.label,
      subtitle: 'Take a photo or choose an image from your device.',
      pickerLabel: 'Select image',
    );
    if (picked == null) return null;

    final isBanner = field.key.contains('banner');
    final purpose = isBanner ? 'institution_banner' : 'profile_photo';
    final res = await ref.read(profileServiceProvider).uploadProfileImage(
          fileName: picked.name,
          contentType: picked.mime,
          bytes: picked.bytes,
          purpose: purpose,
        );
    return res.fold<Future<String?>>(
      ok: (url) async {
        await ref
            .read(profileControllerProvider.notifier)
            .setUploadedMediaPreview(
              isBanner: isBanner,
              bytes: picked.bytes,
              url: url,
            );
        if (context.mounted) {
          AppToast.show(
            context,
            message: isBanner
                ? 'Institution banner uploaded.'
                : 'Profile photo uploaded.',
            tone: AppToastTone.success,
          );
        }
        return url;
      },
      err: (failure) async {
        if (context.mounted) {
          AppToast.show(
            context,
            message: failure.message,
            tone: AppToastTone.danger,
          );
        }
        return null;
      },
    );
  }

  Future<void> _confirmDeleteAccount(
    BuildContext context,
    WidgetRef ref,
  ) async {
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
    final kannadaEnabled = ref.watch(kannadaEnabledProvider);

    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final env = ref.watch(appEnvProvider);
    final useFake = env.useFakeApi;
    final avatarProvider = VenueMediaResolver.resolveAvatarProvider(
      useFakeApi: useFake,
      photoUrl: profile.avatarUrl,
      memoryBytes: state.avatarPreviewBytes,
      originBaseUrl: env.originBaseUrl,
    );

    return Material(
      color: c.ivory50,
      child: AppPullToRefreshIndicator(
        onRefresh: controller.loadAll,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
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
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: AppColors.gradIndigoNight,
                          ),
                        ),
                        if (state.bannerPreviewBytes != null)
                          Image.memory(
                            state.bannerPreviewBytes!,
                            fit: BoxFit.cover,
                          )
                        else if (profile.customBannerUrl != null &&
                            (!useFake ||
                                profile.customBannerUrl!
                                    .startsWith('asset://')))
                          SjbNetworkImage(url: profile.customBannerUrl!)
                        else ...[
                          Opacity(
                            opacity: 0.32,
                            child: A08DecorAssetImage(
                              assetPath: A08Assets.bannerCard(
                                profile.bannerStyle.assetName,
                              ),
                              fallbackIcon: AppIcons.building,
                              darkSurface: true,
                            ),
                          ),
                          const IgnorePointer(
                            child: Opacity(
                              opacity: 0.55,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: AppColors.gradSunrise,
                                ),
                              ),
                            ),
                          ),
                        ],
                        Positioned(
                          right: s.sm,
                          top: s.sm,
                          child: Wrap(
                            spacing: s.xs,
                            children: [
                              AppIconButton(
                                icon: AppIcons.camera,
                                tooltip: 'Upload banner photo',
                                color: c.onNavy,
                                backgroundColor:
                                    c.navy900.withValues(alpha: 0.78),
                                borderColor: c.lineOnDark,
                                onPressed: () => _pickBanner(context, ref),
                              ),
                              AppSecondaryButton(
                                label: 'Edit profile',
                                leadingIcon: AppIcons.edit,
                                onPressed: () => ProfileEditSheet.show(context),
                              ),
                            ],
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
                          Semantics(
                            button: true,
                            label: 'Change profile photo',
                            child: GestureDetector(
                              onTap: () => _pickAvatar(context, ref),
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  // Static heritage gradient ring (never rotates on user avatar)
                                  Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: AppColors.gradHeritageRing,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: BoxDecoration(
                                        color: c.surface,
                                        shape: BoxShape.circle,
                                      ),
                                      child: AppAvatar(
                                        name: profile.name,
                                        image: avatarProvider,
                                        size: 68,
                                        verified: true,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    right: -2,
                                    top: -2,
                                    child: Container(
                                      width: 24,
                                      height: 24,
                                      decoration: BoxDecoration(
                                        color: c.navy900,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: c.surface,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: Center(
                                        child: AppIcon(
                                          AppIcons.camera,
                                          size: 12,
                                          color: c.saffron400,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(height: s.sm),
                          Text(profile.name, style: t.h1),
                          SizedBox(height: s.xxs),
                          Text(
                            '${profile.organisationName} · ${profile.profession}',
                            style: t.bodyLarge.withColor(c.inkMuted),
                          ),
                          if (kannadaEnabled) ...[
                            SizedBox(height: s.xxs),
                            Text(
                              'ಎಸ್.ಜೆ.ಬಿ. ತಾಂತ್ರಿಕ ಮಹಾವಿದ್ಯಾಲಯ · ಶ್ರೀ ಆದಿಚುಂಚನಗಿರಿ ಶಿಕ್ಷಣ ಟ್ರಸ್ಟ್ ®',
                              style: t.body.kannada.withColor(c.saffronInk),
                            ),
                          ],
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
                      value:
                          profile.renterType == RenterType.externalOrganisation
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
                      ...profile.extraAnswers,
                      if (profile.organisationName.isNotEmpty) ...{
                        'organisation': profile.organisationName,
                        'organisation_name': profile.organisationName,
                      },
                      if (profile.profession.isNotEmpty)
                        'profession': profile.profession,
                      if (profile.organisationDescription.isNotEmpty)
                        'org_description': profile.organisationDescription,
                      if (profile.gstin.isNotEmpty) 'gstin': profile.gstin,
                      if (profile.billingAddress.isNotEmpty)
                        'billing_address': profile.billingAddress,
                      if (profile.avatarUrl != null &&
                          profile.avatarUrl!.isNotEmpty) ...{
                        'photo_url': profile.avatarUrl,
                        'avatar_url': profile.avatarUrl,
                        'profile_photo': profile.avatarUrl,
                      },
                      if (profile.customBannerUrl != null &&
                          profile.customBannerUrl!.isNotEmpty) ...{
                        'banner_url': profile.customBannerUrl,
                        'institution_banner': profile.customBannerUrl,
                        'custom_banner_url': profile.customBannerUrl,
                      },
                    },
                    submitLabel: 'Save extra details',
                    onPickImageAsync: (field) =>
                        _pickDynamicFormImage(context, ref, field),
                    onChanged: controller.updateExtraFields,
                    onSubmit: () async {
                      await controller.saveProfile(
                        ref.read(profileControllerProvider).profile,
                      );
                      if (!context.mounted) return;
                      final err = ref.read(profileControllerProvider).error;
                      AppToast.show(
                        context,
                        message: err?.message ?? 'Organisation fields saved.',
                        tone: err != null
                            ? AppToastTone.danger
                            : AppToastTone.success,
                      );
                    },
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
                    subtitle:
                        'Cancellation tiers, terms, privacy, campus contact',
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
                    Text('Heritage header language', style: t.body.semibold),
                    SizedBox(height: s.xxs),
                    Text(
                      'Display institutional title & trust lines in Kannada on Heritage Sheet and Headers.',
                      style: t.caption.withColor(c.inkMuted),
                    ),
                    SizedBox(height: s.xs),
                    AppSegmentedControl<bool>(
                      segments: const {
                        false: 'EN',
                        true: 'ಕನ್ನಡ',
                      },
                      selected: kannadaEnabled,
                      onChanged: (next) => ref
                          .read(kannadaEnabledProvider.notifier)
                          .setEnabled(enabled: next),
                    ),
                    if (kannadaEnabled) ...[
                      SizedBox(height: s.xs),
                      Text(
                        'ಎಸ್.ಜೆ.ಬಿ. ತಾಂತ್ರಿಕ ಮಹಾವಿದ್ಯಾಲಯ · ಶ್ರೀ ಆದಿಚುಂಚನಗಿರಿ ಶಿಕ್ಷಣ ಟ್ರಸ್ಟ್ ®',
                        style: t.body.kannada.withColor(c.saffronInk),
                      ),
                    ],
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
