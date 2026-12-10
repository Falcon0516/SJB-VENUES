import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:venue_booking_app/features/auth/data/renter_auth_repository.dart';
import 'package:venue_booking_app/features/auth/domain/auth_models.dart';

class SetPasswordPage extends ConsumerStatefulWidget {
  const SetPasswordPage({this.fromLocation, super.key});

  final String? fromLocation;

  @override
  ConsumerState<SetPasswordPage> createState() => _SetPasswordPageState();
}

class _SetPasswordPageState extends ConsumerState<SetPasswordPage> {
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();

  String? _passwordError;
  String? _confirmError;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _continueNext() {
    final safeFrom = sanitizeAuthReturnRoute(widget.fromLocation);
    final state = ref.read(renterAuthControllerProvider);
    if (state.needsProfileOnboarding) {
      context.go('/onboarding/profile?from=${Uri.encodeComponent(safeFrom)}');
    } else {
      context.go(safeFrom);
    }
  }

  Future<void> _submit() async {
    final pw = _passwordController.text;
    final pwErr = Validators.passwordStrength(pw);
    final confirmErr = _confirmController.text != pw
        ? 'Passwords do not match.'
        : null;
    setState(() {
      _passwordError = pwErr;
      _confirmError = confirmErr;
    });
    if (pwErr != null || confirmErr != null) return;

    final ok = await ref
        .read(renterAuthControllerProvider.notifier)
        .setPassword(pw);
    if (!mounted) return;
    if (!ok) {
      final msg = ref.read(renterAuthControllerProvider).errorMessage ??
          'Unable to save password.';
      AppToast.show(context, message: msg, tone: AppToastTone.danger);
      return;
    }
    AppToast.show(
      context,
      message: 'Password saved for future sign-ins.',
      tone: AppToastTone.success,
    );
    _continueNext();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final actionState = ref.watch(renterAuthControllerProvider);
    final strength = PasswordStrengthResult.evaluate(_passwordController.text);

    final meterColor = switch (strength.score) {
      <= 1 => c.danger,
      2 => c.warning,
      3 => c.brass500,
      _ => c.success,
    };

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
                  Text('Set your password', style: t.h1),
                  SizedBox(height: s.xs),
                  Text(
                    'Use a password for quick sign-in next time, or request an email code whenever you prefer.',
                    style: t.body.withColor(c.inkMuted),
                  ),
                  SizedBox(height: s.lg),
                  LinenCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AppPasswordField(
                          controller: _passwordController,
                          label: 'New password',
                          hintText: 'At least 8 characters',
                          requiredField: true,
                          errorText: _passwordError,
                          onChanged: (_) => setState(() => _passwordError = null),
                        ),
                        SizedBox(height: s.sm),
                        // 4-segment strength meter
                        Row(
                          children: [
                            for (var i = 0; i < 4; i++) ...[
                              Expanded(
                                child: AnimatedContainer(
                                  duration: context.motion.fast,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: i < strength.score
                                        ? meterColor
                                        : c.line,
                                    borderRadius: context.radii.fullBorder,
                                  ),
                                ),
                              ),
                              if (i < 3) SizedBox(width: s.xs),
                            ],
                          ],
                        ),
                        SizedBox(height: s.xs),
                        Text(
                          'Strength: ${strength.label}',
                          style: t.caption.semibold.withColor(
                            strength.score == 0 ? c.inkMuted : meterColor,
                          ),
                        ),
                        SizedBox(height: s.xs),
                        _RuleCheckItem(
                          met: strength.hasMinLength,
                          label: 'At least 8 characters',
                        ),
                        _RuleCheckItem(
                          met: strength.hasUppercase,
                          label: 'One uppercase letter',
                        ),
                        _RuleCheckItem(
                          met: strength.hasLowercase,
                          label: 'One lowercase letter',
                        ),
                        _RuleCheckItem(
                          met: strength.hasNumber,
                          label: 'One number',
                        ),
                        SizedBox(height: s.md),
                        AppPasswordField(
                          controller: _confirmController,
                          label: 'Confirm password',
                          hintText: 'Re-enter password',
                          requiredField: true,
                          errorText: _confirmError,
                          onChanged: (_) => setState(() => _confirmError = null),
                          onSubmitted: (_) => _submit(),
                        ),
                        SizedBox(height: s.lg),
                        AppPrimaryButton(
                          label: 'Save password',
                          expanded: true,
                          isLoading: actionState.isBusy,
                          onPressed: actionState.isBusy ? null : _submit,
                        ),
                        SizedBox(height: s.xs),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: AppTextButton(
                            label: 'Skip for now',
                            onPressed: actionState.isBusy ? null : _continueNext,
                          ),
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

class _RuleCheckItem extends StatelessWidget {
  const _RuleCheckItem({required this.met, required this.label});

  final bool met;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: EdgeInsets.only(top: context.space.xxs),
      child: Row(
        children: [
          AppIcon(
            met ? AppIcons.checkCircle : AppIcons.clock,
            size: 14,
            color: met ? c.success : c.inkMuted,
          ),
          SizedBox(width: context.space.xs),
          Text(
            label,
            style: context.text.caption.withColor(met ? c.ink : c.inkMuted),
          ),
        ],
      ),
    );
  }
}
