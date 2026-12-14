import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/bookings/data/booking_file_actions.dart';
import 'package:venue_booking_app/features/profile/controllers/profile_controller.dart';
import 'package:venue_booking_app/features/profile/models/profile_models.dart';
import 'package:venue_booking_app/features/profile/presentation/widgets/document_preview_sheet.dart';
import 'package:venue_booking_app/features/splash/presentation/widgets/atrium_asset_video.dart';

/// Edit profile bottom sheet with inline validation for personal, organisation, and GST billing fields.
class ProfileEditSheet extends ConsumerStatefulWidget {
  const ProfileEditSheet({super.key});

  static Future<void> show(BuildContext context) {
    return AppBottomSheet.show<void>(
      context,
      title: 'Edit profile & billing',
      subtitle: 'Changes save to your account and populate future bookings.',
      child: const ProfileEditSheet(),
    );
  }

  @override
  ConsumerState<ProfileEditSheet> createState() => _ProfileEditSheetState();
}

class _ProfileEditSheetState extends ConsumerState<ProfileEditSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _orgCtrl;
  late final TextEditingController _professionCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _gstinCtrl;
  late String _stateCode;
  late ProfileBannerStyle _bannerStyle;

  String? _nameErr;
  String? _emailErr;
  String? _phoneErr;
  String? _gstinErr;

  @override
  void initState() {
    super.initState();
    final p = ref.read(profileControllerProvider).profile;
    _nameCtrl = TextEditingController(text: p.name);
    _emailCtrl = TextEditingController(text: p.email);
    _phoneCtrl = TextEditingController(
      text: p.phone.replaceFirst('+91', '').trim(),
    );
    _orgCtrl = TextEditingController(text: p.organisationName);
    _professionCtrl = TextEditingController(text: p.profession);
    _descCtrl = TextEditingController(text: p.organisationDescription);
    _gstinCtrl = TextEditingController(text: p.gstin);
    _stateCode = p.billingStateCode;
    _bannerStyle = p.bannerStyle;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _orgCtrl.dispose();
    _professionCtrl.dispose();
    _descCtrl.dispose();
    _gstinCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final nameErr =
        Validators.requiredField(_nameCtrl.text, label: 'Full name');
    final emailErr = Validators.email(_emailCtrl.text);
    final phoneErr = Validators.indianPhone(_phoneCtrl.text);
    final gstinErr = Validators.gstin(_gstinCtrl.text);

    setState(() {
      _nameErr = nameErr;
      _emailErr = emailErr;
      _phoneErr = phoneErr;
      _gstinErr = gstinErr;
    });
    if (nameErr != null ||
        emailErr != null ||
        phoneErr != null ||
        gstinErr != null) {
      return;
    }

    final current = ref.read(profileControllerProvider).profile;
    final next = current.copyWith(
      name: _nameCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      phone: Validators.normalizeIndianPhone(_phoneCtrl.text) ?? current.phone,
      organisationName: _orgCtrl.text.trim(),
      profession: _professionCtrl.text.trim(),
      organisationDescription: _descCtrl.text.trim(),
      gstin: _gstinCtrl.text.trim().toUpperCase(),
      billingStateCode: _stateCode,
      bannerStyle: _bannerStyle,
    );
    await ref.read(profileControllerProvider.notifier).saveProfile(next);
    if (mounted) {
      Navigator.of(context).pop();
      AppToast.show(
        context,
        message: 'Profile & billing details updated.',
        tone: AppToastTone.success,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final t = context.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AppTextField(
          controller: _nameCtrl,
          label: 'Full name',
          requiredField: true,
          errorText: _nameErr,
        ),
        SizedBox(height: s.md),
        AppTextField(
          controller: _emailCtrl,
          label: 'Email address',
          requiredField: true,
          errorText: _emailErr,
          keyboardType: TextInputType.emailAddress,
        ),
        SizedBox(height: s.md),
        AppPhoneField(
          controller: _phoneCtrl,
          requiredField: true,
          errorText: _phoneErr,
        ),
        SizedBox(height: s.md),
        AppTextField(
          controller: _orgCtrl,
          label: 'Organisation / institution',
        ),
        SizedBox(height: s.md),
        AppTextField(
          controller: _professionCtrl,
          label: 'Role / profession',
        ),
        SizedBox(height: s.md),
        AppTextArea(
          controller: _descCtrl,
          label: 'About your organisation',
          minLines: 2,
          maxLines: 3,
        ),
        SizedBox(height: s.md),
        AppTextField(
          controller: _gstinCtrl,
          label: 'GSTIN (optional)',
          hintText: '29AAACB1234F1Z5',
          errorText: _gstinErr,
          maxLength: 15,
        ),
        SizedBox(height: s.md),
        AppDropdown<String>(
          label: 'Billing state',
          items: IndianBillingState.commonStates.map((e) => e.code).toList(),
          value: _stateCode,
          itemLabel: (code) {
            final st = IndianBillingState.byCode(code);
            return '${st.code} · ${st.name}';
          },
          onChanged: (v) {
            if (v != null) setState(() => _stateCode = v);
          },
        ),
        SizedBox(height: s.md),
        Text('Banner material', style: t.caption.semibold),
        SizedBox(height: s.xs),
        Wrap(
          spacing: s.xs,
          runSpacing: s.xs,
          children: [
            for (final style in ProfileBannerStyle.values)
              AppChoiceChip(
                label: style.label,
                selected: _bannerStyle == style,
                onSelected: () => setState(() => _bannerStyle = style),
              ),
          ],
        ),
        SizedBox(height: s.md),
        MediaUploadPicker(
          label: 'Upload custom banner image',
          subtitle: 'Replaces banner material texture',
          onFilesPicked: (files) async {
            for (final f in files.take(1)) {
              await ref
                  .read(profileControllerProvider.notifier)
                  .uploadBannerBytes(f.name, f.mime, f.bytes);
            }
          },
        ),
        SizedBox(height: s.lg),
        AppPrimaryButton(
          label: 'Save changes',
          expanded: true,
          onPressed: _save,
        ),
      ],
    );
  }
}

/// Renter documents vault page for managing letters, photo IDs, and permits.
class DocumentsVaultPage extends ConsumerWidget {
  const DocumentsVaultPage({
    required this.onBack,
    super.key,
  });

  final VoidCallback onBack;

  Future<void> _uploadNew(BuildContext context, WidgetRef ref) async {
    final useFake = ref.read(appEnvProvider).useFakeApi;
    var selectedKind = DocumentKind.orgLetter;
    await AppBottomSheet.show<void>(
      context,
      title: 'Add document to vault',
      subtitle:
          'Private documents are stored securely for reuse across bookings.',
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: ctx.space.xs,
                runSpacing: ctx.space.xs,
                children: [
                  for (final kind in DocumentKind.values)
                    AppChoiceChip(
                      label: kind.wireValue.replaceAll('_', ' ').toUpperCase(),
                      selected: selectedKind == kind,
                      onSelected: () =>
                          setSheetState(() => selectedKind = kind),
                    ),
                ],
              ),
              SizedBox(height: ctx.space.md),
              MediaUploadPicker(
                allowDocuments: true,
                label: 'Upload PDF, camera photo, or gallery image',
                subtitle: 'Up to 15 MB',
                onFilesPicked: (files) async {
                  Navigator.of(context).pop();
                  for (final f in files.take(1)) {
                    await ref
                        .read(profileControllerProvider.notifier)
                        .addVaultDocument(
                          kind: selectedKind,
                          fileName: f.name,
                          contentType: f.mime,
                          bytes: f.bytes,
                        );
                  }
                },
              ),
              if (useFake) ...[
                SizedBox(height: ctx.space.sm),
                AppSecondaryButton(
                  label: 'Attach sample authorisation letter',
                  leadingIcon: AppIcons.file,
                  onPressed: () async {
                    Navigator.of(context).pop();
                    await ref
                        .read(profileControllerProvider.notifier)
                        .addVaultDocument(
                          kind: DocumentKind.eventPermit,
                          fileName: 'event_clearance_permit.pdf',
                          contentType: 'application/pdf',
                          bytes: Uint8List.fromList(
                            utf8.encode('%PDF-1.4 Permit'),
                          ),
                        );
                  },
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(profileControllerProvider);
    final controller = ref.read(profileControllerProvider.notifier);
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Scaffold(
      backgroundColor: c.ivory50,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: s.renterContentMaxWidth),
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
                      child: Text('Documents vault', style: t.h1),
                    ),
                    AppPrimaryButton(
                      label: 'Add document',
                      leadingIcon: AppIcons.upload,
                      onPressed: () => _uploadNew(context, ref),
                    ),
                  ],
                ),
                SizedBox(height: s.lg),
                if (state.documents.isEmpty)
                  Column(
                    children: [
                      const AtriumEmptyIllustration(
                        objectAssetPath:
                            'assets/decor/objects/folder_ribbon@card.webp',
                      ),
                      SizedBox(height: s.md),
                      EmptyStateView(
                        title: 'No documents saved yet',
                        message:
                            'Upload your organisation authorisation letter or ID once to reuse across requests.',
                        icon: AppIcons.folder,
                        actionLabel: 'Upload document',
                        onAction: () => _uploadNew(context, ref),
                      ),
                    ],
                  )
                else
                  for (final doc in state.documents) ...[
                    Material(
                      color: c.surface,
                      borderRadius: r.mdBorder,
                      child: InkWell(
                        onTap: () => DocumentPreviewSheet.show(
                          context,
                          document: doc,
                        ),
                        borderRadius: r.mdBorder,
                        child: Container(
                          padding: EdgeInsets.all(s.md),
                          decoration: BoxDecoration(
                            borderRadius: r.mdBorder,
                            border: Border.all(color: c.line),
                          ),
                          child: Row(
                            children: [
                              AppIcon(
                                AppIcons.file,
                                size: 22,
                                color: c.isDark ? c.brass500 : c.navy900,
                              ),
                              SizedBox(width: s.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      doc.fileName,
                                      style: t.bodyLarge.semibold,
                                    ),
                                    Text(
                                      '${doc.kind.wireValue.replaceAll('_', ' ').toUpperCase()} · ${(doc.byteSize / 1024).toStringAsFixed(1)} KB',
                                      style: t.caption.tabular,
                                    ),
                                  ],
                                ),
                              ),
                              AppIconButton(
                                icon: AppIcons.eye,
                                tooltip: 'Inspect document',
                                onPressed: () => DocumentPreviewSheet.show(
                                  context,
                                  document: doc,
                                ),
                              ),
                              AppIconButton(
                                icon: AppIcons.trash,
                                tooltip: 'Delete document',
                                color: c.danger,
                                onPressed: () =>
                                    controller.removeVaultDocument(doc.id),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: s.sm),
                  ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Renter payments and GST invoices history page.
class PaymentsHistoryPage extends ConsumerWidget {
  const PaymentsHistoryPage({
    required this.onBack,
    required this.onOpenBooking,
    super.key,
  });

  final VoidCallback onBack;
  final ValueChanged<String> onOpenBooking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(profileControllerProvider);
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Scaffold(
      backgroundColor: c.ivory50,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: s.renterContentMaxWidth),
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
                      child: Text('Payments & invoices', style: t.h1),
                    ),
                  ],
                ),
                SizedBox(height: s.lg),
                if (state.payments.isEmpty)
                  const EmptyStateView(
                    title: 'No payments recorded yet',
                    message:
                        'Receipts, GST tax invoices, and security deposit release logs will appear here.',
                    icon: AppIcons.receipt,
                  )
                else
                  for (final p in state.payments) ...[
                    Container(
                      padding: EdgeInsets.all(s.md),
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: r.mdBorder,
                        border: Border.all(color: c.line),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${p.bookingReference} · ${p.venueName}',
                                  style: t.bodyLarge.semibold.tabular,
                                ),
                              ),
                              StatusPill(
                                label: p.status == PaymentStatus.refunded
                                    ? 'Refunded'
                                    : 'Paid',
                                tone: p.status == PaymentStatus.refunded
                                    ? StatusTone.info
                                    : StatusTone.success,
                              ),
                            ],
                          ),
                          SizedBox(height: s.xs),
                          Row(
                            children: [
                              Text(
                                formatInrFromPaise(p.amountPaise),
                                style: t.h3.tabular,
                              ),
                              SizedBox(width: s.sm),
                              Text(
                                '${p.method.wireValue.toUpperCase()} · ${formatDateIst(p.createdAtUtc, includeYear: true)}',
                                style: t.caption.tabular,
                              ),
                            ],
                          ),
                          if (p.depositStatus != null) ...[
                            SizedBox(height: s.xxs),
                            Text(
                              'Security deposit (${formatInrFromPaise(p.depositAmountPaise)}): ${p.depositStatus!.wireValue}',
                              style: t.caption,
                            ),
                          ],
                          SizedBox(height: s.sm),
                          Wrap(
                            spacing: s.xs,
                            children: [
                              if (p.invoiceNumber != null)
                                AppSecondaryButton(
                                  label: 'Save PDF ${p.invoiceNumber}',
                                  leadingIcon: AppIcons.download,
                                  onPressed: () => BookingFileActions
                                      .downloadAndSaveInvoicePdf(
                                    context,
                                    ref,
                                    bookingId: p.bookingId,
                                    invoiceNumber: p.invoiceNumber!,
                                  ),
                                ),
                              AppTextButton(
                                label: 'View booking',
                                onPressed: () => onOpenBooking(p.bookingId),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: s.sm),
                  ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Administration-approved SJBIT campus stats loaded from `assets/config/campus_stats.json`.
final campusStatsProvider = FutureProvider<List<StatStripItem>>((ref) async {
  try {
    final raw = await rootBundle.loadString('assets/config/campus_stats.json');
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final list = decoded['stats'] as List<dynamic>? ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(
          (item) => StatStripItem(
            value: (item['value'] as num?)?.toInt() ?? 0,
            suffix: item['suffix']?.toString() ?? '',
            label: item['label']?.toString() ?? '',
          ),
        )
        .where((item) => item.value > 0 && item.label.isNotEmpty)
        .toList(growable: false);
  } catch (_) {
    return const <StatStripItem>[];
  }
});

/// Help, FAQs, campus contact, and CMS policy viewer.
class HelpAndPoliciesPage extends ConsumerWidget {
  const HelpAndPoliciesPage({
    required this.onBack,
    super.key,
  });

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policies = ref.watch(profileControllerProvider).policies;
    final settings = ref.watch(publicSettingsProvider).valueOrNull;
    final showKannada = ref.watch(kannadaEnabledProvider);
    final stats = ref.watch(campusStatsProvider).valueOrNull ?? const [];
    final rawPhone = settings?.contactPhone.trim() ?? '';
    final phone = rawPhone.isNotEmpty ? rawPhone : '+91 80 2861 2445';
    final rawEmail = settings?.contactEmail.trim() ?? '';
    final email = rawEmail.isNotEmpty ? rawEmail : 'venues@sjbit.edu.in';
    final brandingInst = settings?.branding?.institutionName?.trim() ?? '';
    final settingsInst = settings?.institutionName.trim() ?? '';
    final instName = brandingInst.isNotEmpty
        ? brandingInst
        : (settingsInst.isNotEmpty
            ? settingsInst
            : 'SJB Institute of Technology');
    final brandingAddress = settings?.branding?.address?.trim() ?? '';
    final address = brandingAddress.isNotEmpty
        ? brandingAddress
        : '$instName, Kengeri, Bengaluru 560060';
    final shortName = settings?.branding?.shortName?.trim() ?? '';
    final officeTitle = shortName.isNotEmpty
        ? '$shortName Venue Administration Office'
        : 'Venue Administration Office';
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Scaffold(
      backgroundColor: c.ivory50,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: s.renterContentMaxWidth),
            child: ListView(
              padding: EdgeInsets.fromLTRB(s.lg, s.md, s.lg, s.huge),
              children: [
                ClipRRect(
                  borderRadius: r.mdBorder,
                  child: const HeritageBannerArtwork(),
                ),
                SizedBox(height: s.lg),
                Row(
                  children: [
                    AppIconButton(
                      icon: AppIcons.back,
                      tooltip: 'Back',
                      onPressed: onBack,
                    ),
                    SizedBox(width: s.xs),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Help & campus policies', style: t.h1),
                          if (showKannada) ...[
                            SizedBox(height: s.xxs),
                            Text(
                              'ಎಸ್.ಜೆ.ಬಿ. ತಾಂತ್ರಿಕ ಮಹಾವಿದ್ಯಾಲಯ · ಶ್ರೀ ಆದಿಚುಂಚನಗಿರಿ ಶಿಕ್ಷಣ ಟ್ರಸ್ಟ್ ®',
                              style: t.body.kannada.withColor(c.saffronInk),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: s.xs),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: DrawRule(showOrnaments: true),
                ),
                SizedBox(height: s.lg),
                Container(
                  padding: EdgeInsets.all(s.lg),
                  decoration: BoxDecoration(
                    color: c.saffron100,
                    borderRadius: r.mdBorder,
                    border: Border.all(
                      color: c.saffron400.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    children: [
                      AppIcon(AppIcons.phone, size: 20, color: c.saffronInk),
                      SizedBox(width: s.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(officeTitle, style: t.h3),
                            Text(
                              '$phone · $email',
                              style: t.body.tabular,
                            ),
                            Text(
                              address,
                              style: t.caption,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (stats.isNotEmpty) ...[
                  SizedBox(height: s.lg),
                  SjbStatsStrip(items: stats),
                ],
                SizedBox(height: s.xl),
                for (final doc in policies) ...[
                  OpenSection(
                    title: doc.title,
                    showTopRule: doc != policies.first,
                    child: Text(doc.body, style: t.bodyLarge),
                  ),
                  SizedBox(height: s.lg),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
