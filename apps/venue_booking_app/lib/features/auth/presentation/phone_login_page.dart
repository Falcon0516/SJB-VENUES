import 'dart:async';

import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:venue_booking_app/features/auth/data/renter_auth_repository.dart';
import 'package:venue_booking_app/features/auth/domain/auth_models.dart';

class PhoneLoginPage extends ConsumerStatefulWidget {
  const PhoneLoginPage({this.fromLocation, super.key});

  final String? fromLocation;

  @override
  ConsumerState<PhoneLoginPage> createState() => _PhoneLoginPageState();
}

class _PhoneLoginPageState extends ConsumerState<PhoneLoginPage> {
  final TextEditingController _phoneController = TextEditingController();
  RenterType _renterType = RenterType.externalOrganisation;
  String? _phoneError;

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final err = Validators.indianPhone(_phoneController.text);
    setState(() => _phoneError = err);
    if (err != null) return;

    final normalized = Validators.normalizeIndianPhone(_phoneController.text);
    if (normalized == null) return;

    final ok = await ref.read(renterAuthControllerProvider.notifier).requestOtp(
          channel: OtpChannel.phone,
          identifier: normalized,
        );
    if (!mounted) return;
    if (!ok) {
      final msg = ref.read(renterAuthControllerProvider).errorMessage ??
          'Could not send verification code.';
      AppToast.show(context, message: msg, tone: AppToastTone.danger);
      return;
    }

    final from = sanitizeAuthReturnRoute(widget.fromLocation);
    unawaited(
      context.push(
        '/otp?channel=phone'
        '&identifier=${Uri.encodeComponent(normalized)}'
        '&renterType=${_renterType.wireValue}'
        '&from=${Uri.encodeComponent(from)}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final actionState = ref.watch(renterAuthControllerProvider);

    return Scaffold(
      backgroundColor: c.ivory50,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(s.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AppIconButton(
                      icon: AppIcons.back,
                      tooltip: 'Back to sign in',
                      onPressed: () =>
                          context.canPop() ? context.pop() : context.go('/login'),
                    ),
                  ),
                  SizedBox(height: s.md),
                  Text('Sign in with phone', style: t.h1),
                  SizedBox(height: s.xs),
                  Text(
                    'We will send a 6-digit verification code to your Indian mobile number.',
                    style: t.body.withColor(c.inkMuted),
                  ),
                  SizedBox(height: s.lg),
                  LinenCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Booking as',
                          style: t.caption.semibold,
                        ),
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
                        AppPhoneField(
                          controller: _phoneController,
                          requiredField: true,
                          errorText: _phoneError,
                          helperText: '10-digit Indian mobile number (+91)',
                          onChanged: (_) {
                            if (_phoneError != null) {
                              setState(() => _phoneError = null);
                            }
                          },
                        ),
                        SizedBox(height: s.lg),
                        AppPrimaryButton(
                          label: 'Send verification code',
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
