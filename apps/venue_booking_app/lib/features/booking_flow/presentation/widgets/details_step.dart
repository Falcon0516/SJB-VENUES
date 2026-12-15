import 'dart:convert';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/booking_flow/controllers/booking_draft_controller.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/booking_flow_assets.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/demo_fill_helper.dart';
import 'package:venue_booking_app/features/profile/controllers/profile_controller.dart';
import 'package:venue_booking_app/features/profile/models/profile_models.dart';
import 'package:venue_booking_app/features/profile/presentation/widgets/document_preview_sheet.dart';

/// Step 3 — Event details, private document uploads, GST billing,
/// optional Talk to Administration card, and policy acknowledgements.
class DetailsStepView extends ConsumerStatefulWidget {
  const DetailsStepView({super.key});

  @override
  ConsumerState<DetailsStepView> createState() => _DetailsStepViewState();
}

class _DetailsStepViewState extends ConsumerState<DetailsStepView> {
  late final TextEditingController _eventNameCtrl;
  late final TextEditingController _attendeesCtrl;
  late final TextEditingController _purposeCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _billingNameCtrl;
  late final TextEditingController _gstinCtrl;
  bool _isDemoFilling = false;
  int _demoFillCount = 0;

  @override
  void initState() {
    super.initState();
    final draft = ref.read(bookingDraftControllerProvider).draft;
    _eventNameCtrl = TextEditingController(text: draft?.eventName ?? '');
    _attendeesCtrl = TextEditingController(
      text: draft == null ? '50' : '${draft.attendees}',
    );
    _purposeCtrl = TextEditingController(text: draft?.purpose ?? '');
    _notesCtrl = TextEditingController(text: draft?.organiserNotes ?? '');
    _billingNameCtrl = TextEditingController(text: draft?.billingName ?? '');
    _gstinCtrl = TextEditingController(text: draft?.billingGstin ?? '');
  }

  @override
  void dispose() {
    _eventNameCtrl.dispose();
    _attendeesCtrl.dispose();
    _purposeCtrl.dispose();
    _notesCtrl.dispose();
    _billingNameCtrl.dispose();
    _gstinCtrl.dispose();
    super.dispose();
  }

  String? _attendeesWarning(BookingDraft draft) {
    if (draft.attendees < 1) return 'Enter at least 1 attendee.';
    if (draft.exceedsVenueCapacity) {
      return 'Exceeds ${draft.venueName} maximum capacity of ${draft.venueCapacity} guests.';
    }
    if (draft.exceedsLayoutCapacity) {
      return 'With ${draft.layout.label} seating, recommended limit is ${draft.effectiveLayoutCapacity} guests. Consider Theatre layout or fewer guests.';
    }
    return null;
  }

  Future<void> _openDocumentUploader(
    BuildContext context,
    DocumentKind kind,
    String title,
  ) async {
    final controller = ref.read(bookingDraftControllerProvider.notifier);
    await AppBottomSheet.show<void>(
      context,
      title: 'Upload $title',
      subtitle: 'Files are stored in your private document vault (PDF, PNG, JPEG, or WebP up to 15 MB).',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          MediaUploadPicker(
            allowDocuments: true,
            label: 'Select $title',
            subtitle: 'PDF or clear photo up to 15 MB',
            onFilesPicked: (files) async {
              Navigator.of(context).pop();
              for (final f in files.take(1)) {
                await controller.uploadDocument(
                  kind: kind,
                  fileName: f.name,
                  contentType: f.mime,
                  bytes: f.bytes,
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Future<void> _openCallbackSheet(BuildContext context, BookingDraft draft) async {
    final useFake = ref.read(appEnvProvider).useFakeApi;
    final profilePhone = ref
        .read(profileControllerProvider)
        .profile
        .phone
        .replaceFirst('+91', '')
        .trim();
    final initialPhone =
        profilePhone.isNotEmpty ? profilePhone : (useFake ? '9845012345' : '');
    final nameCtrl = TextEditingController(text: draft.billingName);
    final phoneCtrl = TextEditingController(text: initialPhone);
    final notesCtrl = TextEditingController();
    String? phoneError;

    await AppBottomSheet.show<void>(
      context,
      title: 'Request a callback',
      subtitle: ref.read(bookingDraftControllerProvider).contactInfo?.callbackHours ??
          'Mon–Sat · 9:30 am to 4:30 pm IST',
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          final isBusy = ref.watch(bookingDraftControllerProvider).isRequestingCallback;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              AppTextField(
                controller: nameCtrl,
                label: 'Contact name',
                requiredField: true,
              ),
              SizedBox(height: ctx.space.md),
              AppPhoneField(
                controller: phoneCtrl,
                errorText: phoneError,
                requiredField: true,
                onChanged: (_) {
                  if (phoneError != null) {
                    setSheetState(() => phoneError = null);
                  }
                },
              ),
              SizedBox(height: ctx.space.md),
              AppTextArea(
                controller: notesCtrl,
                label: 'Questions for administration (optional)',
                hintText: 'Stage setup timing, security clearance, or catering zones...',
                minLines: 2,
                maxLines: 4,
              ),
              SizedBox(height: ctx.space.lg),
              AppPrimaryButton(
                label: 'Send callback request',
                leadingIcon: AppIcons.phone,
                expanded: true,
                isLoading: isBusy,
                onPressed: () async {
                  final normalized = Validators.normalizeIndianPhone(phoneCtrl.text);
                  if (normalized == null) {
                    setSheetState(
                      () => phoneError = 'Enter a valid 10-digit Indian mobile number.',
                    );
                    return;
                  }
                  final ok = await ref
                      .read(bookingDraftControllerProvider.notifier)
                      .submitCallbackRequest(
                        name: nameCtrl.text.trim().isEmpty
                            ? 'Organiser'
                            : nameCtrl.text.trim(),
                        phone: normalized,
                        notes: notesCtrl.text.trim(),
                      );
                  if (ctx.mounted) {
                    Navigator.of(ctx).pop();
                    AppToast.show(
                      context,
                      message: ok
                          ? 'Callback request sent to Campus Administration.'
                          : 'Unable to send callback request right now.',
                      tone: ok ? AppToastTone.success : AppToastTone.danger,
                    );
                  }
                },
              ),
            ],
          );
        },
      ),
    );
    nameCtrl.dispose();
    phoneCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _handleDemoFill(BookingDraft draft) async {
    if (_isDemoFilling) return;
    setState(() => _isDemoFilling = true);
    try {
      final controller = ref.read(bookingDraftControllerProvider.notifier);
      final prefs = ref.read(sharedPreferencesProvider);
      final userEmail = ref.read(authControllerProvider).user?.email;
      final demo = buildDemoFillValues(
        draft,
        prefs: prefs,
        currentUserEmail: userEmail,
        alignToCurrentUser: _demoFillCount == 0,
      );
      _demoFillCount += 1;

      _eventNameCtrl.text = demo.eventName;
      _attendeesCtrl.text = '${demo.attendees}';
      _purposeCtrl.text = demo.purpose;
      _notesCtrl.text = demo.organiserNotes;
      _billingNameCtrl.text = demo.billingName;
      _gstinCtrl.text = demo.billingGstin;

      controller.updateDetails(
        eventName: demo.eventName,
        eventType: demo.eventType,
        attendees: demo.attendees,
        purpose: demo.purpose,
        organiserNotes: demo.organiserNotes,
        billingName: demo.billingName,
        billingGstin: demo.billingGstin,
        billingStateCode: demo.billingStateCode,
        acceptedTerms: true,
        acceptedCancellationPolicy: true,
      );

      await attachDemoDocuments(controller);
    } finally {
      if (mounted) {
        setState(() => _isDemoFilling = false);
      }
    }

    if (!mounted) return;
    final docs = ref.read(bookingDraftControllerProvider).draft?.documents ??
        const <DraftDocumentItem>[];
    final orgLetterDoc = docs
        .where((d) => d.kind == DocumentKind.orgLetter)
        .firstOrNull;
    final idProofDoc = docs
        .where((d) => d.kind == DocumentKind.idProof)
        .firstOrNull;
    final docsReady = orgLetterDoc != null &&
        orgLetterDoc.errorMessage == null &&
        orgLetterDoc.isComplete &&
        idProofDoc != null &&
        idProofDoc.errorMessage == null &&
        idProofDoc.isComplete;

    AppToast.show(
      context,
      message: docsReady
          ? 'Demo event details and supporting documents filled.'
          : 'Demo event details filled, but one or more document uploads failed.',
      tone: docsReady ? AppToastTone.success : AppToastTone.warning,
    );
  }

  void _previewDocument(BuildContext context, DraftDocumentItem doc) {
    DocumentPreviewSheet.show(
      context,
      document: VaultDocumentRecord(
        id: doc.id,
        kind: doc.kind,
        fileName: doc.fileName,
        contentType: doc.contentType,
        byteSize: doc.byteSize,
        uploadedAtIso: DateTime.now().toUtc().toIso8601String(),
        publicUrl: doc.publicUrl,
      ),
      previewBytes: doc.previewBytes,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(bookingDraftControllerProvider);
    final controller = ref.read(bookingDraftControllerProvider.notifier);
    final draft = state.draft;
    if (draft == null) return const SizedBox.shrink();

    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final eventNameErr = draft.eventName.isNotEmpty && draft.eventName.trim().length < 3
        ? 'Enter at least 3 characters for the event title.'
        : null;
    final purposeErr = draft.purpose.isNotEmpty && draft.purpose.trim().length < 10
        ? 'Add a brief 10+ character description for review.'
        : null;
    final attendeesWarn = _attendeesWarning(draft);
    final gstinErr = Validators.gstin(draft.billingGstin);
    final contact = state.contactInfo;
    final env = ref.watch(appEnvProvider);
    final useFake = env.useFakeApi;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpenSection(
          title: 'Event details',
          subtitle: 'Used by campus administration when reviewing your booking.',
          showTopRule: false,
          trailing: !env.isProduction
              ? DemoFillActionButton(
                  isLoading: _isDemoFilling,
                  onPressed: () => _handleDemoFill(draft),
                )
              : null,
          child: LinenCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTextField(
                  controller: _eventNameCtrl,
                  label: 'Event title',
                  hintText: 'e.g. Kengeri Civic Leadership Conclave',
                  requiredField: true,
                  errorText: eventNameErr,
                  onChanged: (v) => controller.updateDetails(eventName: v),
                ),
                SizedBox(height: s.md),
                Text(
                  'Event type',
                  style: t.caption.semibold.withColor(c.ink),
                ),
                SizedBox(height: s.xs),
                Wrap(
                  spacing: s.xs,
                  runSpacing: s.xs,
                  children: [
                    for (final kind in BookingEventKind.values)
                      _EventKindChip(
                        kind: kind,
                        selected: draft.eventType == kind,
                        onTap: () => controller.updateDetails(eventType: kind),
                      ),
                  ],
                ),
                SizedBox(height: s.md),
                AppTextField(
                  controller: _attendeesCtrl,
                  label: 'Expected attendance',
                  hintText: 'Number of guests',
                  helperText:
                      'Max ${draft.venueCapacity} (${draft.layout.label} recommended: ${draft.effectiveLayoutCapacity})',
                  errorText: draft.exceedsVenueCapacity ? attendeesWarn : null,
                  requiredField: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (raw) {
                    final parsed = int.tryParse(raw) ?? 0;
                    controller.updateDetails(attendees: parsed);
                  },
                ),
                if (!draft.exceedsVenueCapacity && attendeesWarn != null) ...[
                  SizedBox(height: s.xs),
                  Container(
                    padding: EdgeInsets.all(s.sm),
                    decoration: BoxDecoration(
                      color: c.warningSoft,
                      borderRadius: r.smBorder,
                    ),
                    child: Row(
                      children: [
                        AppIcon(AppIcons.alert, size: 16, color: c.warning),
                        SizedBox(width: s.xs),
                        Expanded(
                          child: Text(
                            attendeesWarn,
                            style: t.caption.withColor(c.ink),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                SizedBox(height: s.md),
                AppTextArea(
                  controller: _purposeCtrl,
                  label: 'Purpose and programme summary',
                  hintText:
                      'Describe your programme, guest profile, and any stage or catering requirements.',
                  requiredField: true,
                  errorText: purposeErr,
                  onChanged: (v) => controller.updateDetails(purpose: v),
                ),
                SizedBox(height: s.md),
                AppTextArea(
                  controller: _notesCtrl,
                  label: 'Notes for administration (optional)',
                  hintText:
                      'Stage load-in timings, VIP parking, or housekeeping instructions.',
                  minLines: 2,
                  maxLines: 3,
                  onChanged: (v) => controller.updateDetails(organiserNotes: v),
                ),
              ],
            ),
          ),
        ),

        SizedBox(height: s.xl),

        OpenSection(
          title: 'Documents',
          subtitle: 'Uploaded securely to the private documents bucket.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DocumentUploadTile(
                kind: DocumentKind.orgLetter,
                title: 'Organisation letter',
                subtitle: 'Official letterhead or authorisation note (PDF / image)',
                existing: draft.documents
                    .where((d) => d.kind == DocumentKind.orgLetter)
                    .firstOrNull,
                onUploadTap: () => _openDocumentUploader(
                  context,
                  DocumentKind.orgLetter,
                  'Organisation letter',
                ),
                onQuickAttachSample: useFake
                    ? () => controller.uploadDocument(
                          kind: DocumentKind.orgLetter,
                          fileName: 'organisation_authorisation.pdf',
                          contentType: 'application/pdf',
                          bytes: Uint8List.fromList(
                            utf8.encode('%PDF-1.4 SJB Sample'),
                          ),
                        )
                    : null,
                onPreview: (d) => _previewDocument(context, d),
                onRemove: controller.removeDocument,
              ),
              SizedBox(height: s.sm),
              _DocumentUploadTile(
                kind: DocumentKind.idProof,
                title: 'Organiser ID proof',
                subtitle: 'Government or institutional photo ID',
                existing: draft.documents
                    .where((d) => d.kind == DocumentKind.idProof)
                    .firstOrNull,
                onUploadTap: () => _openDocumentUploader(
                  context,
                  DocumentKind.idProof,
                  'Organiser ID proof',
                ),
                onQuickAttachSample: useFake
                    ? () => controller.uploadDocument(
                          kind: DocumentKind.idProof,
                          fileName: 'organiser_id_proof.pdf',
                          contentType: 'application/pdf',
                          bytes: Uint8List.fromList(
                            utf8.encode('%PDF-1.4 SJB ID'),
                          ),
                        )
                    : null,
                onPreview: (d) => _previewDocument(context, d),
                onRemove: controller.removeDocument,
              ),
            ],
          ),
        ),

        SizedBox(height: s.xl),

        OpenSection(
          title: 'Billing details',
          subtitle: 'Used on your GST tax invoice.',
          child: LinenCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTextField(
                  controller: _billingNameCtrl,
                  label: 'Billing / organisation name',
                  hintText: 'Name to appear on the GST invoice',
                  requiredField: true,
                  onChanged: (v) => controller.updateDetails(billingName: v),
                ),
                SizedBox(height: s.md),
                AppTextField(
                  controller: _gstinCtrl,
                  label: 'GSTIN (optional)',
                  hintText: 'e.g. 29AAACB1234F1Z5',
                  helperText:
                      'Provide a 15-character GSTIN if claiming input tax credit.',
                  errorText: gstinErr,
                  maxLength: 15,
                  onChanged: (v) =>
                      controller.updateDetails(billingGstin: v.toUpperCase()),
                ),
                SizedBox(height: s.md),
                AppDropdown<String>(
                  label: 'Billing state',
                  items: IndianBillingState.commonStates
                      .map((e) => e.code)
                      .toList(),
                  value: draft.billingStateCode,
                  itemLabel: (code) {
                    final st = IndianBillingState.byCode(code);
                    return '${st.code} · ${st.name}';
                  },
                  helperText: draft.isIntraState
                      ? 'Karnataka (29): tax splits evenly into CGST 9% + SGST 9%.'
                      : 'Outside Karnataka: IGST 18% applies.',
                  onChanged: (code) {
                    if (code != null) {
                      controller.updateDetails(billingStateCode: code);
                    }
                  },
                ),
              ],
            ),
          ),
        ),

        SizedBox(height: s.xl),

        if (contact != null) ...[
          OpenSection(
            title: 'Talk to administration (optional)',
            subtitle: contact.autoReplyNote,
            child: LinenCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AppIcon(AppIcons.phone, size: 18, color: c.brass500),
                      SizedBox(width: s.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              contact.phones.first,
                              style: t.bodyLarge.semibold.tabular,
                            ),
                            Text(
                              '${contact.email} · ${contact.callbackHours}',
                              style: t.caption,
                            ),
                          ],
                        ),
                      ),
                      AppSecondaryButton(
                        label: 'Copy number',
                        leadingIcon: AppIcons.copy,
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: contact.phones.first),
                          );
                          AppToast.show(
                            context,
                            message:
                                'Copied ${contact.phones.first} to clipboard.',
                          );
                        },
                      ),
                    ],
                  ),
                  SizedBox(height: s.md),
                  Divider(color: c.line, height: 1),
                  SizedBox(height: s.md),
                  Text(
                    'Book a quick video call slot',
                    style: t.body.semibold,
                  ),
                  SizedBox(height: s.xs),
                  Wrap(
                    spacing: s.xs,
                    runSpacing: s.xs,
                    children: [
                      for (final slot in contact.meetingSlots)
                        AppChoiceChip(
                          label: slot.label,
                          icon: AppIcons.video,
                          selected: draft.selectedMeetingSlotId == slot.id,
                          onSelected: () => controller.selectMeetingSlot(slot),
                        ),
                    ],
                  ),
                  if (draft.meetingLink != null) ...[
                    SizedBox(height: s.sm),
                    Container(
                      padding: EdgeInsets.all(s.sm),
                      decoration: BoxDecoration(
                        color: c.successSoft,
                        borderRadius: r.smBorder,
                      ),
                      child: Row(
                        children: [
                          AppIcon(
                            AppIcons.video,
                            size: 16,
                            color: c.success,
                          ),
                          SizedBox(width: s.xs),
                          Expanded(
                            child: Text(
                              'Meeting reserved (${draft.selectedMeetingSlotLabel}): ${draft.meetingLink}',
                              style: t.caption.semibold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  SizedBox(height: s.md),
                  Row(
                    children: [
                      AppSecondaryButton(
                        label: draft.callbackRequested
                            ? 'Callback requested'
                            : 'Request a callback',
                        leadingIcon: draft.callbackRequested
                            ? AppIcons.checkCircle
                            : AppIcons.phone,
                        onPressed: () => _openCallbackSheet(context, draft),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: s.xl),
        ],

        OpenSection(
          title: 'Acknowledgements',
          child: Column(
            children: [
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: draft.acceptedTerms,
                onChanged: (v) =>
                    controller.updateDetails(acceptedTerms: v ?? false),
                title: Text(
                  'I agree to the SJB Institute of Technology venue rules and campus quiet hours (08:00 am – 08:00 pm IST).',
                  style: t.body,
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: draft.acceptedCancellationPolicy,
                onChanged: (v) => controller.updateDetails(
                  acceptedCancellationPolicy: v ?? false,
                ),
                title: Text(
                  'I understand the cancellation refund tiers and refundable security deposit release terms.',
                  style: t.body,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EventKindChip extends StatelessWidget {
  const _EventKindChip({
    required this.kind,
    required this.selected,
    required this.onTap,
  });

  final BookingEventKind kind;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;

    return Semantics(
      button: true,
      selected: selected,
      label: kind.label,
      child: InkWell(
        onTap: onTap,
        borderRadius: r.smBorder,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xs),
          decoration: BoxDecoration(
            color: selected ? c.navy900 : c.surface,
            borderRadius: r.smBorder,
            border: Border.all(
              color: selected ? c.brass500 : c.line,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: A08DecorAssetImage(
                  assetPath: A08Assets.eventCard(kind.wireValue),
                  fallbackIcon: AppIcons.calendar,
                  borderRadius: BorderRadius.circular(4),
                  darkSurface: selected,
                ),
              ),
              SizedBox(width: s.xs),
              Text(
                kind.label,
                style: context.text.caption.semibold.withColor(
                  selected ? c.onNavy : c.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DocumentUploadTile extends StatelessWidget {
  const _DocumentUploadTile({
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.existing,
    required this.onUploadTap,
    required this.onQuickAttachSample,
    required this.onPreview,
    required this.onRemove,
  });

  final DocumentKind kind;
  final String title;
  final String subtitle;
  final DraftDocumentItem? existing;
  final VoidCallback onUploadTap;
  final VoidCallback? onQuickAttachSample;
  final ValueChanged<DraftDocumentItem> onPreview;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Container(
      padding: EdgeInsets.all(s.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: r.mdBorder,
        border: Border.all(
          color: existing != null && existing!.isComplete ? c.brass500 : c.line,
        ),
      ),
      child: Row(
        children: [
          if (existing != null && existing!.isUploading)
            ProgressRing(progress: existing!.progress, size: 42)
          else
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: c.ivory100,
                borderRadius: r.smBorder,
              ),
              child: Center(
                child: AppIcon(
                  existing != null ? AppIcons.checkCircle : AppIcons.upload,
                  size: 20,
                  color: existing != null ? c.success : c.navy900,
                ),
              ),
            ),
          SizedBox(width: s.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.body.semibold),
                SizedBox(height: s.xxs),
                if (existing == null)
                  Text(subtitle, style: t.caption)
                else if (existing!.errorMessage != null)
                  Text(
                    existing!.errorMessage!,
                    style: t.caption.withColor(c.danger),
                  )
                else
                  Text(
                    '${existing!.fileName} · ${(existing!.byteSize / 1024).toStringAsFixed(1)} KB',
                    style: t.caption.tabular.withColor(c.success),
                  ),
              ],
            ),
          ),
          SizedBox(width: s.sm),
          if (existing == null)
            Wrap(
              spacing: s.xs,
              children: [
                AppSecondaryButton(
                  label: 'Upload',
                  leadingIcon: AppIcons.upload,
                  onPressed: onUploadTap,
                ),
                if (onQuickAttachSample != null)
                  AppTextButton(
                    label: 'Use sample',
                    onPressed: onQuickAttachSample,
                  ),
              ],
            )
          else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIconButton(
                  icon: AppIcons.eye,
                  tooltip: 'Preview document',
                  onPressed: () => onPreview(existing!),
                ),
                AppIconButton(
                  icon: AppIcons.trash,
                  tooltip: 'Remove document',
                  color: c.danger,
                  onPressed: () => onRemove(existing!.id),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
