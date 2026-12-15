import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/features/auth/data/renter_auth_repository.dart';
import 'package:venue_booking_app/features/auth/domain/auth_models.dart';
import 'package:venue_booking_app/features/auth/presentation/widgets/saffron_auth_shell.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/demo_fill_helper.dart';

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

  Future<void> _handleDemoFill() async {
    final prefs = ref.read(sharedPreferencesProvider);
    final persona = await DemoFillCycler.advanceAndGetPersona(prefs);
    if (!mounted) return;
    setState(() {
      _phoneController.text = DemoFillCycler.local10DigitPhone(persona);
      _renterType = persona.renterType;
      _phoneError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final t = context.text;
    final env = ref.watch(appEnvProvider);
    final actionState = ref.watch(renterAuthControllerProvider);

    return SaffronAuthShell(
      title: 'Sign in with phone',
      subtitle:
          'We will send a 6-digit verification code to your Indian mobile number.',
      onBack: () => context.canPop() ? context.pop() : context.go('/login'),
      headerTrailing: !env.isProduction
          ? DemoFillActionButton(
              isLoading: actionState.isBusy,
              onPressed: _handleDemoFill,
            )
          : null,
      cardChild: Column(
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
                selected: _renterType == RenterType.externalOrganisation,
                onSelected: () => setState(
                  () => _renterType = RenterType.externalOrganisation,
                ),
              ),
              AppChoiceChip(
                label: 'External individual',
                icon: AppIcons.profile,
                selected: _renterType == RenterType.externalIndividual,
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
    );
  }
}
