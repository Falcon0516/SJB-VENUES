import 'dart:async';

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

    final draft = RenterProfileDraft(
      name: _nameController.text.trim(),
      renterType: _renterType,
      organisationName: _orgController.text.trim().isEmpty
          ? null
          : _orgController.text.trim(),
      profession: _professionController.text.trim().isEmpty
          ? null
          : _professionController.text.trim(),
      gstin: rawGstin?.trim().isEmpty ?? true ? null : rawGstin!.trim(),
      extraAnswers: _dynamicAnswers,
    );

    final ok = await ref
        .read(renterAuthControllerProvider.notifier)
        .completeProfileOnboarding(draft);
    if (!mounted) return;
    if (ok) {
      context.go(sanitizeAuthReturnRoute(widget.fromLocation));
    }
  }

  DynamicFormSchema _convertDynamicSchema(FormDefinitionDto dto) {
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
                if (f.key != 'organisation_name')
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
                  Text('Complete your profile', style: t.h1),
                  SizedBox(height: s.xs),
                  Text(
                    'This appears on your venue requests and GST tax invoices. You can edit more details anytime.',
                    style: t.body.withColor(c.inkMuted),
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
                                onPickImageAsync: (field) async {
                                  final completer = Completer<String?>();
                                  await AppBottomSheet.show<void>(
                                    context,
                                    title: field.label,
                                    onClose: () {
                                      if (!completer.isCompleted) {
                                        completer.complete(null);
                                      }
                                      Navigator.of(context).maybePop();
                                    },
                                    child: MediaUploadPicker(
                                      label: 'Select image',
                                      onFilesPicked: (files) async {
                                        Navigator.of(context).pop();
                                        if (files.isEmpty) {
                                          if (!completer.isCompleted) {
                                            completer.complete(null);
                                          }
                                          return;
                                        }
                                        final f = files.first;
                                        final res = await ref
                                            .read(profileServiceProvider)
                                            .uploadProfileImage(
                                              fileName: f.name,
                                              contentType: f.mime,
                                              bytes: f.bytes,
                                              purpose: 'onboarding_${field.key}',
                                            );
                                        if (!completer.isCompleted) {
                                          completer.complete(res.getOrNull);
                                        }
                                      },
                                    ),
                                  );
                                  if (!completer.isCompleted) {
                                    completer.complete(null);
                                  }
                                  return completer.future;
                                },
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
