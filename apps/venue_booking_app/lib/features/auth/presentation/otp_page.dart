import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:venue_booking_app/features/auth/data/renter_auth_repository.dart';
import 'package:venue_booking_app/features/auth/domain/auth_models.dart';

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
    final displayTarget = widget.identifier.isEmpty
        ? 'your contact'
        : widget.identifier;

    return Scaffold(
      backgroundColor: c.surface,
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
                      tooltip: 'Back',
                      onPressed: () =>
                          context.canPop() ? context.pop() : context.go('/login'),
                    ),
                  ),
                  SizedBox(height: s.md),
                  Text('Verify your code', style: t.h1),
                  SizedBox(height: s.xs),
                  Text(
                    'Enter the 6-digit code sent to $displayTarget.',
                    style: t.body.withColor(c.inkMuted),
                  ),
                  SizedBox(height: s.lg),
                  LinenCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AppOtpInput(
                          errorText: _errorText,
                          onChanged: (v) {
                            _code = v;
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
                        if (env.useFakeApi && env.isLocal) ...[
                          SizedBox(height: s.sm),
                          Text(
                            'Local dev mode: use 123456',
                            style: t.caption.withColor(c.brassInk),
                          ),
                        ],
                        SizedBox(height: s.lg),
                        AppPrimaryButton(
                          label: 'Verify and continue',
                          expanded: true,
                          isLoading: actionState.isBusy,
                          onPressed: actionState.isBusy
                              ? null
                              : () => _verify(_code),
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
