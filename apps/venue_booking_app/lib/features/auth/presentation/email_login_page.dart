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

class EmailLoginPage extends ConsumerStatefulWidget {
  const EmailLoginPage({this.fromLocation, super.key});

  final String? fromLocation;

  @override
  ConsumerState<EmailLoginPage> createState() => _EmailLoginPageState();
}

class _EmailLoginPageState extends ConsumerState<EmailLoginPage> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _otpMode = false;
  RenterType _renterType = RenterType.externalOrganisation;
  String? _emailError;
  String? _passwordError;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitPasswordLogin() async {
    final emailErr = Validators.email(_emailController.text);
    final passErr = _passwordController.text.isEmpty
        ? 'Enter your password or use an email code.'
        : null;
    setState(() {
      _emailError = emailErr;
      _passwordError = passErr;
    });
    if (emailErr != null || passErr != null) return;

    final ok =
        await ref.read(renterAuthControllerProvider.notifier).loginWithPassword(
              email: _emailController.text.trim(),
              password: _passwordController.text,
            );
    if (!mounted) return;
    if (!ok) {
      final msg = ref.read(renterAuthControllerProvider).errorMessage ??
          'Email or password could not be verified.';
      AppToast.show(context, message: msg, tone: AppToastTone.danger);
      return;
    }

    final from = sanitizeAuthReturnRoute(widget.fromLocation);
    final state = ref.read(renterAuthControllerProvider);
    if (state.needsProfileOnboarding) {
      context.go('/onboarding/profile?from=${Uri.encodeComponent(from)}');
    } else {
      context.go(from);
    }
  }

  Future<void> _sendEmailOtp() async {
    final emailErr = Validators.email(_emailController.text);
    setState(() => _emailError = emailErr);
    if (emailErr != null) return;

    final email = _emailController.text.trim();
    final ok = await ref.read(renterAuthControllerProvider.notifier).requestOtp(
          channel: OtpChannel.email,
          identifier: email,
        );
    if (!mounted) return;
    if (!ok) {
      final msg = ref.read(renterAuthControllerProvider).errorMessage ??
          'Could not send email verification code.';
      AppToast.show(context, message: msg, tone: AppToastTone.danger);
      return;
    }

    final from = sanitizeAuthReturnRoute(widget.fromLocation);
    unawaited(
      context.push(
        '/otp?channel=email'
        '&identifier=${Uri.encodeComponent(email)}'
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
      _emailController.text = persona.email;
      _passwordController.text = persona.password;
      _renterType = persona.renterType;
      _emailError = null;
      _passwordError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final t = context.text;
    final env = ref.watch(appEnvProvider);
    final actionState = ref.watch(renterAuthControllerProvider);

    return SaffronAuthShell(
      title: 'Sign in with email',
      subtitle:
          'First-time visitors verify with a one-time code, then set a password.',
      onBack: () => context.canPop() ? context.pop() : context.go('/login'),
      headerTrailing: !env.isProduction
          ? DemoFillActionButton(
              isLoading: actionState.isBusy,
              onPressed: _handleDemoFill,
            )
          : null,
      aboveCard: AppSegmentedControl<bool>(
        segments: const {
          false: 'Password',
          true: 'Email me a code',
        },
        selected: _otpMode,
        onChanged: (v) => setState(() {
          _otpMode = v;
          _passwordError = null;
        }),
      ),
      cardChild: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            controller: _emailController,
            label: 'Email address',
            hintText: 'convenor@organisation.org',
            prefixIcon: AppIcons.mail,
            keyboardType: TextInputType.emailAddress,
            requiredField: true,
            errorText: _emailError,
            onChanged: (_) {
              if (_emailError != null) {
                setState(() => _emailError = null);
              }
            },
          ),
          SizedBox(height: s.md),
          if (!_otpMode) ...[
            AppPasswordField(
              controller: _passwordController,
              requiredField: true,
              errorText: _passwordError,
              onChanged: (_) {
                if (_passwordError != null) {
                  setState(() => _passwordError = null);
                }
              },
              onSubmitted: (_) => _submitPasswordLogin(),
            ),
            SizedBox(height: s.lg),
            AppPrimaryButton(
              label: 'Sign in',
              expanded: true,
              isLoading: actionState.isBusy,
              onPressed: actionState.isBusy ? null : _submitPasswordLogin,
            ),
            SizedBox(height: s.xs),
            Align(
              alignment: Alignment.centerLeft,
              child: AppTextButton(
                label: 'Email me a code instead',
                onPressed: actionState.isBusy
                    ? null
                    : () => setState(() => _otpMode = true),
              ),
            ),
          ] else ...[
            Text('Booking as', style: t.caption.semibold),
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
            SizedBox(height: s.lg),
            AppPrimaryButton(
              label: 'Send verification code',
              trailingIcon: AppIcons.forward,
              expanded: true,
              isLoading: actionState.isBusy,
              onPressed: actionState.isBusy ? null : _sendEmailOtp,
            ),
          ],
        ],
      ),
    );
  }
}
