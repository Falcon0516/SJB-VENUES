import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:venue_booking_app/features/auth/data/renter_auth_repository.dart';
import 'package:venue_booking_app/features/auth/domain/auth_models.dart';
import 'package:venue_booking_app/features/auth/presentation/widgets/saffron_auth_shell.dart';
import 'package:venue_booking_app/features/booking_flow/presentation/widgets/demo_fill_helper.dart';

class OtpVerificationPage extends ConsumerStatefulWidget {
  const OtpVerificationPage({
    required this.channel,
    required this.identifier,
    this.renterType = RenterType.externalIndividual,
    this.fromLocation,
    super.key,
  });

  final OtpChannel channel;
  final String identifier;
  final RenterType renterType;
  final String? fromLocation;

  @override
  ConsumerState<OtpVerificationPage> createState() =>
      _OtpVerificationPageState();
}

class _OtpVerificationPageState extends ConsumerState<OtpVerificationPage> {
  String _code = '';
  String? _errorText;
  bool _demoOtpFilled = false;

  void _fillDevOtp() {
    setState(() {
      _code = '123456';
      _errorText = null;
      _demoOtpFilled = true;
    });
  }

  Future<void> _verify(String code) async {
    if (code.length < 6) {
      setState(() => _errorText = 'Enter all 6 digits.');
      return;
    }
    setState(() => _errorText = null);

    final ok = await ref.read(renterAuthControllerProvider.notifier).verifyOtp(
          channel: widget.channel,
          identifier: widget.identifier,
          code: code,
          renterType: widget.renterType,
        );

    if (!mounted) return;
    if (!ok) {
      setState(() {
        _errorText = ref.read(renterAuthControllerProvider).errorMessage ??
            'Verification code does not match.';
      });
      return;
    }

    final state = ref.read(renterAuthControllerProvider);
    final safeFrom = sanitizeAuthReturnRoute(widget.fromLocation);
    final encodedFrom = Uri.encodeComponent(safeFrom);
    if (state.needsPasswordSetup) {
      context.go('/set-password?from=$encodedFrom');
    } else if (state.needsProfileOnboarding) {
      context.go('/onboarding/profile?from=$encodedFrom');
    } else {
      context.go(safeFrom);
    }
  }

  Future<void> _resend() async {
    final ok = await ref.read(renterAuthControllerProvider.notifier).requestOtp(
          channel: widget.channel,
          identifier: widget.identifier,
        );
    if (!mounted) return;
    if (ok) {
      AppToast.show(
        context,
        message: 'A new verification code has been sent.',
        tone: AppToastTone.success,
      );
    } else {
      final msg = ref.read(renterAuthControllerProvider).errorMessage ??
          'Unable to resend right now.';
      AppToast.show(context, message: msg, tone: AppToastTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final env = ref.watch(appEnvProvider);
    final actionState = ref.watch(renterAuthControllerProvider);
    final displayTarget =
        widget.identifier.isEmpty ? 'your contact' : widget.identifier;
    final showDevFill =
        !env.isProduction && (env.useFakeApi || env.authMode == AuthMode.dev);

    return SaffronAuthShell(
      title: 'Verify your code',
      subtitle: 'Enter the 6-digit code sent to $displayTarget.',
      backTooltip: 'Back',
      onBack: () => context.canPop() ? context.pop() : context.go('/login'),
      headerTrailing: showDevFill
          ? DemoFillActionButton(
              isLoading: actionState.isBusy,
              onPressed: _fillDevOtp,
            )
          : null,
      cardChild: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppOtpInput(
            errorText: _errorText,
            onChanged: (v) {
              _code = v;
              if (_demoOtpFilled) {
                setState(() => _demoOtpFilled = false);
              }
              if (_errorText != null && v.length < 6) {
                setState(() => _errorText = null);
              }
            },
            onCompleted: (code) {
              _code = code;
              _verify(code);
            },
            onResend: _resend,
          ),
          if (showDevFill) ...[
            SizedBox(height: s.sm),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _demoOtpFilled
                        ? 'Dev OTP 123456 filled — tap Verify and continue.'
                        : 'Local dev mode: use 123456',
                    style: t.caption.withColor(
                      _demoOtpFilled ? c.successInk : c.brassInk,
                    ),
                  ),
                ),
                if (_demoOtpFilled)
                  const StatusPill(
                    label: '123456',
                    tone: StatusTone.success,
                  ),
              ],
            ),
          ],
          SizedBox(height: s.lg),
          AppPrimaryButton(
            label: 'Verify and continue',
            expanded: true,
            isLoading: actionState.isBusy,
            onPressed: actionState.isBusy ? null : () => _verify(_code),
          ),
        ],
      ),
    );
  }
}
