import 'dart:async';
import 'dart:typed_data';

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:dynamic_forms/dynamic_forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:venue_booking_app/features/auth/data/renter_auth_repository.dart';
import 'package:venue_booking_app/features/auth/domain/auth_models.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/demo_fill_helper.dart';
import 'package:venue_booking_app/features/profile/controllers/profile_controller.dart';
import 'package:venue_booking_app/features/profile/data/profile_service.dart';

final profileFormDefinitionProvider =
    FutureProvider<FormDefinitionDto>((ref) async {
  final res = await ref.watch(formsRepositoryProvider).getPublishedForm(
        FormKey.profile,
      );
  return res.fold(
    ok: (form) => form,
    err: (f) => throw f,
  );
});

class ProfileOnboardingPage extends ConsumerStatefulWidget {
  const ProfileOnboardingPage({this.fromLocation, super.key});

  final String? fromLocation;

  @override
  ConsumerState<ProfileOnboardingPage> createState() =>
      _ProfileOnboardingPageState();
}

class _ProfileOnboardingPageState extends ConsumerState<ProfileOnboardingPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _orgController = TextEditingController();
  final TextEditingController _professionController = TextEditingController();

  RenterType _renterType = RenterType.externalOrganisation;
  bool _acceptedTerms = false;
  Map<String, dynamic> _dynamicAnswers = const {};
  String? _nameError;
  String? _orgError;
  String? _consentError;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authControllerProvider).user;
    if (user != null) {
      _nameController.text = user.name;
      _orgController.text = user.organisationName ?? '';
      _professionController.text = user.profession ?? '';
      _renterType = user.renterType ?? RenterType.externalOrganisation;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _orgController.dispose();
    _professionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final nameErr = Validators.requiredField(
      _nameController.text,
      label: 'Full name',
    );
    final orgErr = _renterType == RenterType.externalOrganisation
        ? Validators.requiredField(
            _orgController.text,
            label: 'Organisation name',
          )
        : null;
    final consentErr = _acceptedTerms
        ? null
        : 'Please review and accept the booking terms and privacy notice.';

    setState(() {
      _nameError = nameErr;
      _orgError = orgErr;
      _consentError = consentErr;
    });
    if (nameErr != null || orgErr != null || consentErr != null) return;

    final rawGstin = _dynamicAnswers['gstin']?.toString();
    final gstErr = Validators.gstin(rawGstin);
    if (gstErr != null) {
      AppToast.show(context, message: gstErr, tone: AppToastTone.danger);
      return;
    }

    String? nonEmpty(Object? raw) {
      final s = raw?.toString().trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    final draft = RenterProfileDraft(
      name: _nameController.text.trim(),
      renterType: _renterType,
      organisationName: nonEmpty(_orgController.text) ??
          nonEmpty(_dynamicAnswers['organisation']) ??
          nonEmpty(_dynamicAnswers['organisation_name']),
      profession: nonEmpty(_professionController.text) ??
          nonEmpty(_dynamicAnswers['profession']),
      organisationDescription: nonEmpty(_dynamicAnswers['org_description']),
      gstin: nonEmpty(rawGstin),
      billingAddress: nonEmpty(_dynamicAnswers['billing_address']),
      photoUrl: nonEmpty(_dynamicAnswers['photo_url']) ??
          nonEmpty(_dynamicAnswers['avatar_url']) ??
          nonEmpty(_dynamicAnswers['profile_photo']),
      bannerUrl: nonEmpty(_dynamicAnswers['banner_url']) ??
          nonEmpty(_dynamicAnswers['institution_banner']) ??
          nonEmpty(_dynamicAnswers['custom_banner_url']),
      extraAnswers: _dynamicAnswers,
    );

    final ok = await ref
        .read(renterAuthControllerProvider.notifier)
        .completeProfileOnboarding(draft);
    if (!mounted) return;
    if (ok) {
      context.go(sanitizeAuthReturnRoute(widget.fromLocation));
    } else {
      final errMsg = ref.read(renterAuthControllerProvider).errorMessage;
      if (errMsg != null && errMsg.isNotEmpty) {
        AppToast.show(context, message: errMsg, tone: AppToastTone.danger);
      }
    }
  }

  /// Temporary non-production helper matching Step 3's Demo fill button so
  /// testers can populate profile onboarding details with one click.
  void _handleDemoFillProfile(FormDefinitionDto? formDto) {
    final userName = ref.read(authControllerProvider).user?.name.trim() ?? '';
    final nextAnswers = Map<String, dynamic>.from(_dynamicAnswers);

    if (formDto != null) {
      for (final sec in formDto.sections) {
        for (final field in sec.fields) {
          final existing = nextAnswers[field.key];
          final k = field.key.toLowerCase();
          final hasInvalidGstin = k.contains('gst') &&
              existing is String &&
              existing.trim().isNotEmpty &&
              Validators.gstin(existing) != null;
          final isUnset = existing == null ||
              (existing is String && existing.trim().isEmpty) ||
              (existing is List && existing.isEmpty);
          if (!isUnset && !hasInvalidGstin) continue;
          final type = DynamicFieldType.fromWire(field.type);
          if (type == DynamicFieldType.imageUpload) {
            continue;
          } else if (k.contains('gst')) {
            const prefix = '29AABCU9603R1Z';
            nextAnswers[field.key] =
                '$prefix${Validators.computeGstinCheckChar(prefix)}';
          } else if (k.contains('address')) {
            nextAnswers[field.key] =
                'No. 42, BGS Health & Education City, Kengeri, Bengaluru 560060';
          } else if (k.contains('description') || k.contains('about') || k.contains('bio')) {
            nextAnswers[field.key] =
                'Community service and educational outreach organisation hosting civic events.';
          } else if (k.contains('dept') || k.contains('department')) {
            nextAnswers[field.key] = 'Academic Outreach Cell';
          } else if (k.contains('desig') || k.contains('role') || k.contains('title')) {
            nextAnswers[field.key] = 'Programme Convenor';
          } else if (k.contains('phone') || k.contains('mobile')) {
            nextAnswers[field.key] = '+919845012345';
          } else if (type == DynamicFieldType.toggle) {
            nextAnswers[field.key] = true;
          } else if (type == DynamicFieldType.number || type == DynamicFieldType.slider) {
            nextAnswers[field.key] = (field.min ?? 10).round();
          } else if (type == DynamicFieldType.dropdown && field.options.isNotEmpty) {
            nextAnswers[field.key] = field.options.first.value;
          } else if (type == DynamicFieldType.multiChoice && field.options.isNotEmpty) {
            nextAnswers[field.key] = [field.options.first.value];
          } else if (type == DynamicFieldType.singleChoice && field.options.isNotEmpty) {
            nextAnswers[field.key] = field.options.first.value;
          } else if (type == DynamicFieldType.longText) {
            nextAnswers[field.key] = 'Sample ${field.label} details for venue booking profile.';
          } else if (type == DynamicFieldType.url) {
            nextAnswers[field.key] = 'https://sjbit.edu.in';
          } else if (type == DynamicFieldType.text) {
            nextAnswers[field.key] = 'Sample ${field.label}';
          }
        }
      }
    }

    setState(() {
      if (userName.isNotEmpty) {
        _nameController.text = userName;
      } else if (_nameController.text.trim().isEmpty) {
        _nameController.text = 'Meera Kulkarni';
      }
      _renterType = RenterType.externalOrganisation;
      _orgController.text = 'Rotary Club of Kengeri';
      _professionController.text = 'Programme Convenor';
      _dynamicAnswers = nextAnswers;
      _acceptedTerms = true;
      _nameError = null;
      _orgError = null;
      _consentError = null;
    });

    AppToast.show(
      context,
      message: 'Demo profile details filled.',
      tone: AppToastTone.success,
    );
  }

  Future<String?> _pickImage(DynamicFormField field) async {
    final completer =
        Completer<({String name, String mime, Uint8List bytes})?>();
    final sheetFuture = AppBottomSheet.show<
        ({String name, String mime, Uint8List bytes})?>(
      context,
      title: field.label,
      subtitle: 'Take a photo or choose an image from your device.',
      onClose: () {
        if (!completer.isCompleted) completer.complete(null);
      },
      child: Builder(
        builder: (sheetCtx) => MediaUploadPicker(
          label: 'Select image',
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
    if (picked == null || !mounted) return null;
    if (picked.bytes.length > 10 * 1024 * 1024) {
      AppToast.show(
        context,
        message: '${picked.name} exceeds the 10 MB image upload limit.',
        tone: AppToastTone.danger,
      );
      return null;
    }

    final isBanner = field.key.contains('banner');
    final purpose = isBanner ? 'institution_banner' : 'profile_photo';
    final res = await ref.read(profileServiceProvider).uploadProfileImage(
          fileName: picked.name,
          contentType: picked.mime,
          bytes: picked.bytes,
          purpose: purpose,
        );
    if (!mounted) return null;

    return res.fold<Future<String?>>(
      ok: (url) async {
        await ref
            .read(profileControllerProvider.notifier)
            .setUploadedMediaPreview(
              isBanner: isBanner,
              bytes: picked.bytes,
              url: url,
            );
        return url;
      },
      err: (failure) async {
        if (mounted) {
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

  DynamicFormSchema _convertDynamicSchema(FormDefinitionDto dto) {
    const hardcodedKeys = <String>{
      'organisation_name',
      'organisation',
      'profession',
    };
    return DynamicFormSchema(
      key: dto.key,
      version: dto.version,
      title: dto.title,
      sections: [
        for (final sec in dto.sections)
          DynamicFormSectionSchema(
            id: sec.id,
            title: sec.title,
            description: sec.description,
            fields: [
              for (final f in sec.fields)
                if (!hardcodedKeys.contains(f.key))
                  DynamicFieldSchema(
                    key: f.key,
                    type: DynamicFieldType.fromWire(f.type),
                    label: f.label,
                    required: f.required,
                    helpText: f.helpText,
                    placeholder: f.placeholder,
                    mapsTo: f.mapsTo,
                    min: f.min,
                    max: f.max,
                    step: f.step,
                    unitLabel: f.unitLabel,
                    options: [
                      for (final o in f.options)
                        DynamicFieldOption(
                          value: o.value,
                          label: o.label,
                          iconKey: o.iconKey,
                          description: o.description,
                        ),
                    ],
                  ),
            ],
          ),
      ].where((sec) => sec.fields.isNotEmpty).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final formAsync = ref.watch(profileFormDefinitionProvider);
    final actionState = ref.watch(renterAuthControllerProvider);
    final env = ref.watch(appEnvProvider);

    return Scaffold(
      backgroundColor: c.ivory50,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(s.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Complete your profile', style: t.h1),
                            SizedBox(height: s.xs),
                            Text(
                              'This appears on your venue requests and GST tax invoices. You can edit more details anytime.',
                              style: t.body.withColor(c.inkMuted),
                            ),
                          ],
                        ),
                      ),
                      if (!env.isProduction) ...[
                        SizedBox(width: s.sm),
                        DemoFillActionButton(
                          isLoading: actionState.isBusy,
                          onPressed: () =>
                              _handleDemoFillProfile(formAsync.valueOrNull),
                        ),
                      ],
                    ],
                  ),
                  SizedBox(height: s.lg),
                  LinenCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AppTextField(
                          controller: _nameController,
                          label: 'Full name',
                          hintText: 'Meera Kulkarni',
                          prefixIcon: AppIcons.profile,
                          requiredField: true,
                          errorText: _nameError,
                          onChanged: (_) {
                            if (_nameError != null) {
                              setState(() => _nameError = null);
                            }
                          },
                        ),
                        SizedBox(height: s.md),
                        Text('Renter category', style: t.caption.semibold),
                        SizedBox(height: s.xs),
                        Wrap(
                          spacing: s.xs,
                          runSpacing: s.xs,
                          children: [
                            AppChoiceChip(
                              label: 'External organisation',
                              icon: AppIcons.building,
                              selected:
                                  _renterType == RenterType.externalOrganisation,
                              onSelected: () => setState(
                                () =>
                                    _renterType = RenterType.externalOrganisation,
                              ),
                            ),
                            AppChoiceChip(
                              label: 'External individual',
                              icon: AppIcons.profile,
                              selected:
                                  _renterType == RenterType.externalIndividual,
                              onSelected: () => setState(
                                () => _renterType = RenterType.externalIndividual,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: s.md),
                        AppTextField(
                          controller: _orgController,
                          label: _renterType == RenterType.externalOrganisation
                              ? 'Organisation or institution name'
                              : 'Organisation (optional)',
                          hintText: 'Rotary Club of Kengeri',
                          prefixIcon: AppIcons.building,
                          requiredField:
                              _renterType == RenterType.externalOrganisation,
                          errorText: _orgError,
                          onChanged: (_) {
                            if (_orgError != null) {
                              setState(() => _orgError = null);
                            }
                          },
                        ),
                        SizedBox(height: s.md),
                        AppTextField(
                          controller: _professionController,
                          label: 'Role or profession',
                          hintText: 'Programme Convenor',
                          prefixIcon: AppIcons.documentId,
                        ),
                        formAsync.when(
                          loading: () => Padding(
                            padding: EdgeInsets.only(top: s.md),
                            child: const AppSkeletonLine(height: 44),
                          ),
                          error: (_, __) => const SizedBox.shrink(),
                          data: (dto) {
                            final schema = _convertDynamicSchema(dto);
                            if (schema.sections.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: EdgeInsets.only(top: s.lg),
                              child: DynamicFormRenderer(
                                schema: schema,
                                answers: _dynamicAnswers,
                                onPickImageAsync: _pickImage,
                                onChanged: (next) =>
                                    setState(() => _dynamicAnswers = next),
                              ),
                            );
                          },
                        ),
                        SizedBox(height: s.md),
                        Divider(color: c.line, height: 1),
                        SizedBox(height: s.sm),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Checkbox(
                              value: _acceptedTerms,
                              onChanged: (v) => setState(() {
                                _acceptedTerms = v ?? false;
                                _consentError = null;
                              }),
                            ),
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(top: s.xs),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'I agree to SJB Institute of Technology venue booking terms and privacy notice.',
                                      style: t.body,
                                    ),
                                    Wrap(
                                      spacing: s.xs,
                                      children: [
                                        AppTextButton(
                                          label: 'Booking terms',
                                          onPressed: () =>
                                              context.push('/policies/terms'),
                                        ),
                                        AppTextButton(
                                          label: 'Privacy notice',
                                          onPressed: () =>
                                              context.push('/policies/privacy'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_consentError != null) ...[
                          SizedBox(height: s.xs),
                          Text(
                            _consentError!,
                            style: t.caption.withColor(c.danger),
                          ),
                        ],
                        SizedBox(height: s.lg),
                        AppPrimaryButton(
                          label: 'Continue to venues',
                          trailingIcon: AppIcons.forward,
                          expanded: true,
                          isLoading: actionState.isBusy,
                          onPressed: actionState.isBusy ? null : _submit,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
