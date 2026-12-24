import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';
import 'package:video_player/video_player.dart';

/// Staff Console Login & 2FA Screen (`13_APP_B` §2 & `DESIGN_CONCEPT.md` §5):
/// - Expanded split: quiet architectural navy left panel + LinenCard form right
/// - Two-step sign-in: official email & password -> 6-box 2FA code / recovery code
/// - Forgot password via email OTP
/// - Local demo accounts quick-fill visible strictly when `ENV=local`
class StaffLoginScreen extends ConsumerStatefulWidget {
  const StaffLoginScreen({
    this.onSignedIn,
    this.sessionTimedOut = false,
    super.key,
  });

  final VoidCallback? onSignedIn;
  final bool sessionTimedOut;

  @override
  ConsumerState<StaffLoginScreen> createState() => _StaffLoginScreenState();
}

class _StaffLoginScreenState extends ConsumerState<StaffLoginScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _recoveryController = TextEditingController();

  String? _emailError;
  String? _passwordError;
  String? _twoFactorError;
  bool _useRecoveryCode = false;
  bool _emailCodeSent = false;
  bool _isDemoSigningIn = false;

  static const List<({String label, String email, String password})>
      _localAccounts = [
    (
      label: 'Principal',
      email: 'principal@sjbit.edu.in',
      password: 'SjbPrincipal@2026!',
    ),
    (
      label: 'Super Admin',
      email: 'super@sjbit.edu.in',
      password: 'SjbSuper@2026!',
    ),
    (
      label: 'Finance',
      email: 'finance@sjbit.edu.in',
      password: 'SjbFinance@2026!',
    ),
    (
      label: 'Coordinator',
      email: 'coordinator@sjbit.edu.in',
      password: 'SjbCoordinator@2026!',
    ),
  ];

  static const List<
          ({String label, String subtitle, String email, String password})>
      _demoLoginOptions = [
    (
      label: 'Principal login',
      subtitle:
          'principal@sjbit.edu.in · Venues, bookings, approvals & reports',
      email: 'principal@sjbit.edu.in',
      password: 'SjbPrincipal@2026!',
    ),
    (
      label: 'Super Admin login',
      subtitle: 'super@sjbit.edu.in · Full governance, roles, setup & audit',
      email: 'super@sjbit.edu.in',
      password: 'SjbSuper@2026!',
    ),
  ];

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _recoveryController.dispose();
    super.dispose();
  }

  Future<void> _submitCredentials() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final emailErr = Validators.email(email);
    final pwdErr = password.isEmpty ? 'Password is required.' : null;

    if (emailErr != null || pwdErr != null) {
      setState(() {
        _emailError = emailErr;
        _passwordError = pwdErr;
      });
      return;
    }

    setState(() {
      _emailError = null;
      _passwordError = null;
      _twoFactorError = null;
      _emailCodeSent = false;
      _useRecoveryCode = false;
    });

    await ref.read(authControllerProvider.notifier).signInStaff(
          email: email,
          password: password,
        );
  }

  Future<void> _submitTwoFactorCode(String code) async {
    setState(() => _twoFactorError = null);
    final ok = await ref
        .read(authControllerProvider.notifier)
        .verifyStaffTwoFactor(code.trim());
    if (!mounted) return;
    if (ok) {
      widget.onSignedIn?.call();
    } else {
      final err = ref.read(authControllerProvider).error;
      setState(() {
        _twoFactorError = err?.message ?? 'Invalid verification code.';
      });
    }
  }

  /// Temporary non-production testing helper: asks whether to sign in as
  /// Principal or Super Admin and redirects straight into the dashboard.
  Future<void> _openDemoFillPicker() async {
    if (_isDemoSigningIn) return;
    final chosen = await AppDialog.show<
        ({String label, String subtitle, String email, String password})>(
      context,
      title: 'Demo fill · Choose login',
      icon: AppIcons.userCheck,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Select which staff account you want to sign in with for testing:',
            style: context.text.body.withColor(context.colors.inkMuted),
          ),
          SizedBox(height: context.space.md),
          for (var i = 0; i < _demoLoginOptions.length; i++) ...[
            if (i > 0) SizedBox(height: context.space.sm),
            _DemoAccountChoiceTile(
              title: _demoLoginOptions[i].label,
              subtitle: _demoLoginOptions[i].subtitle,
              onTap: () => Navigator.of(context).pop(_demoLoginOptions[i]),
            ),
          ],
        ],
      ),
      actions: [
        AppSecondaryButton(
          label: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
    if (chosen == null || !mounted) return;
    await _demoSignInAs(chosen);
  }

  Future<void> _demoSignInAs(
    ({String label, String subtitle, String email, String password}) account,
  ) async {
    setState(() {
      _isDemoSigningIn = true;
      _emailController.text = account.email;
      _passwordController.text = account.password;
      _emailError = null;
      _passwordError = null;
      _twoFactorError = null;
      _emailCodeSent = false;
      _useRecoveryCode = false;
    });

    try {
      final authNotifier = ref.read(authControllerProvider.notifier);
      await authNotifier.signInStaff(
        email: account.email,
        password: account.password,
      );
      if (!mounted) return;
      final afterLogin = ref.read(authControllerProvider);
      if (afterLogin.status == AuthStatus.twoFactorPending) {
        final verified = await authNotifier.verifyStaffTwoFactor('000000');
        if (!mounted) return;
        if (verified) {
          widget.onSignedIn?.call();
          return;
        }
      } else if (afterLogin.isStaff) {
        widget.onSignedIn?.call();
        return;
      }
      final err = ref.read(authControllerProvider).error;
      if (err != null) {
        AppToast.show(
          context,
          message: err.message,
          tone: AppToastTone.danger,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isDemoSigningIn = false);
      }
    }
  }

  Future<void> _sendEmailFallbackCode() async {
    final temp = ref.read(authControllerProvider).tempToken;
    if (temp == null) return;
    final res = await ref
        .read(staffConsoleRepositoryProvider)
        .requestEmailTwoFactorCode(temp);
    if (!mounted) return;
    res.fold(
      ok: (_) {
        setState(() => _emailCodeSent = true);
        AppToast.show(
          context,
          message: 'A 6-digit verification code was sent to your staff email.',
        );
      },
      err: (err) => AppToast.show(
        context,
        message: err.message,
        tone: AppToastTone.danger,
      ),
    );
  }

  Future<void> _openForgotPasswordDialog() async {
    final emailCtrl = TextEditingController(text: _emailController.text.trim());
    final newPwdCtrl = TextEditingController();
    var otpCode = '';
    var step = 0;
    String? error;
    var busy = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AppDialog(
          title: 'Reset staff password',
          icon: AppIcons.lock,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (step == 0) ...[
                Text(
                  'Enter your official SJBIT email to receive a one-time reset code.',
                  style: ctx.text.body,
                ),
                SizedBox(height: ctx.space.md),
                AppTextField(
                  controller: emailCtrl,
                  label: 'Official staff email',
                  hintText: 'principal@sjbit.edu.in',
                  prefixIcon: AppIcons.mail,
                  errorText: error,
                ),
              ] else ...[
                Text(
                  'Enter the 6-digit reset code sent to ${emailCtrl.text.trim()} and choose a new password.',
                  style: ctx.text.body,
                ),
                SizedBox(height: ctx.space.md),
                AppOtpInput(
                  errorText: error,
                  onCompleted: (c) => otpCode = c,
                  onChanged: (c) => otpCode = c,
                ),
                SizedBox(height: ctx.space.md),
                AppPasswordField(
                  controller: newPwdCtrl,
                  label: 'New password',
                  hintText: 'At least 8 characters with uppercase & number',
                ),
              ],
            ],
          ),
          actions: [
            AppSecondaryButton(
              label: 'Cancel',
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            AppPrimaryButton(
              label: step == 0 ? 'Send reset code' : 'Update password',
              isLoading: busy,
              onPressed: () async {
                if (step == 0) {
                  setDialogState(() => busy = true);
                  final res = await ref
                      .read(staffConsoleRepositoryProvider)
                      .requestPasswordReset(emailCtrl.text.trim());
                  if (!ctx.mounted) return;
                  res.fold(
                    ok: (_) => setDialogState(() {
                      busy = false;
                      error = null;
                      step = 1;
                    }),
                    err: (e) => setDialogState(() {
                      busy = false;
                      error = e.message;
                    }),
                  );
                } else {
                  setDialogState(() => busy = true);
                  final res = await ref
                      .read(staffConsoleRepositoryProvider)
                      .confirmPasswordReset(
                        email: emailCtrl.text.trim(),
                        code: otpCode,
                        newPassword: newPwdCtrl.text,
                      );
                  if (!ctx.mounted) return;
                  res.fold(
                    ok: (_) {
                      Navigator.of(ctx).pop();
                      AppToast.show(
                        context,
                        message:
                            'Password updated. Sign in with your new password.',
                        tone: AppToastTone.success,
                      );
                    },
                    err: (e) => setDialogState(() {
                      busy = false;
                      error = e.message;
                    }),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
    emailCtrl.dispose();
    newPwdCtrl.dispose();
  }

  String _plainAuthError(AppFailure? failure) {
    if (failure == null) return '';
    if (failure is RateLimitedFailure) {
      final secs = failure.retryAfterSeconds;
      return secs != null
          ? 'Too many sign-in attempts. Please wait $secs seconds before trying again.'
          : 'Your account sign-in is temporarily locked due to repeated attempts. Please wait a few minutes.';
    }
    if (failure is AccountBlockedFailure) {
      return 'This staff account is currently suspended. Contact the Super Admin office.';
    }
    return failure.message;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final auth = ref.watch(authControllerProvider);
    final env = ref.watch(appEnvProvider);
    final apiConfig = ref.watch(apiConfigProvider);
    final showDevHelpers = apiConfig.useFakeApi && env.isLocal;
    final isExpanded = context.isExpanded;
    final isMedium = context.isMedium;

    final formWidget = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: context.radii.lgBorder,
          border: Border.all(color: c.line),
          boxShadow: context.elevation.e1,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 3,
              decoration: const BoxDecoration(gradient: AppColors.gradKesari),
            ),
            Padding(
              padding: EdgeInsets.all(s.lg),
              child: auth.status == AuthStatus.twoFactorPending
                  ? _buildTwoFactorStep(context, auth, showDevHelpers)
                  : _buildCredentialsStep(context, auth, showDevHelpers),
            ),
          ],
        ),
      ),
    );

    if (!isExpanded) {
      return Scaffold(
        backgroundColor: c.ivory50,
        body: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const HeritageBannerArtwork(),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(
                    horizontal: s.md,
                    vertical: s.xs,
                  ),
                  decoration: BoxDecoration(
                    gradient: Theme.of(context).brightness == Brightness.dark
                        ? null
                        : SjbSaffronHeaderTokens.bandBaseGradient,
                    border: Border(
                      bottom: BorderSide(
                        color: SjbSaffronHeaderTokens.brandSaffronAccent
                            .withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                  child: const Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SjbHeritageLogosRow(logoSize: 40),
                    ),
                  ),
                ),
                SizedBox(
                  height: isMedium ? 210 : 180,
                  child: const _StaffLoginArchitecturalPanel(bannerMode: true),
                ),
                Center(
                  child: Padding(
                    padding: EdgeInsets.all(isMedium ? s.xl : s.lg),
                    child: formWidget,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: c.ivory50,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _StaffLoginFullWidthHeader(),
          Expanded(
            child: Row(
              children: [
                const Expanded(
                  flex: 5,
                  child: _StaffLoginArchitecturalPanel(),
                ),
                Expanded(
                  flex: 6,
                  child: Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.symmetric(
                        horizontal: s.xl,
                        vertical: s.lg,
                      ),
                      child: formWidget,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCredentialsStep(
    BuildContext context,
    AuthState auth,
    bool showDevHelpers,
  ) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final errMsg = _plainAuthError(auth.error);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Staff sign in', style: t.h1),
        SizedBox(height: s.xxs),
        Text(
          'SJB Institute of Technology · Venue Administration',
          style: t.body.withColor(c.inkMuted),
        ),
        SizedBox(height: s.lg),
        if (widget.sessionTimedOut) ...[
          Container(
            padding: EdgeInsets.all(s.sm),
            decoration: BoxDecoration(
              color: c.warningSoft,
              borderRadius: context.radii.smBorder,
              border: Border.all(color: c.warningInk.withValues(alpha: 0.3)),
            ),
            child: Text(
              'Your session timed out after inactivity. Please sign in again.',
              style: t.caption.semibold.withColor(c.warningInk),
            ),
          ),
          SizedBox(height: s.md),
        ],
        if (errMsg.isNotEmpty) ...[
          Container(
            padding: EdgeInsets.all(s.sm),
            decoration: BoxDecoration(
              color: c.dangerSoft,
              borderRadius: context.radii.smBorder,
              border: Border.all(color: c.dangerInk.withValues(alpha: 0.3)),
            ),
            child: Text(
              errMsg,
              style: t.caption.semibold.withColor(c.dangerInk),
            ),
          ),
          SizedBox(height: s.md),
        ],
        AppTextField(
          controller: _emailController,
          label: 'Official email',
          hintText: 'name@sjbit.edu.in',
          prefixIcon: AppIcons.mail,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          errorText: _emailError,
          onChanged: (_) {
            if (_emailError != null) setState(() => _emailError = null);
          },
        ),
        SizedBox(height: s.md),
        AppPasswordField(
          controller: _passwordController,
          errorText: _passwordError,
          onChanged: (_) {
            if (_passwordError != null) setState(() => _passwordError = null);
          },
          onSubmitted: (_) => _submitCredentials(),
        ),
        SizedBox(height: s.xs),
        Align(
          alignment: Alignment.centerRight,
          child: AppTextButton(
            label: 'Forgot password?',
            onPressed: _openForgotPasswordDialog,
          ),
        ),
        SizedBox(height: s.md),
        AppPrimaryButton(
          label: 'Continue to 2FA',
          expanded: true,
          isLoading: auth.isBusy && !_isDemoSigningIn,
          onPressed: _isDemoSigningIn ? null : _submitCredentials,
        ),
        if (!ref.watch(appEnvProvider).isProduction) ...[
          SizedBox(height: s.sm),
          AppSecondaryButton(
            label: _isDemoSigningIn ? 'Signing in...' : 'Demo fill',
            leadingIcon: AppIcons.edit,
            expanded: true,
            isLoading: _isDemoSigningIn,
            onPressed:
                (_isDemoSigningIn || auth.isBusy) ? null : _openDemoFillPicker,
          ),
        ],
        if (showDevHelpers) ...[
          SizedBox(height: s.lg),
          Divider(color: c.line, height: 1),
          SizedBox(height: s.md),
          Text(
            'Local demo accounts (2FA code: 000000)',
            style: t.caption.semibold,
          ),
          SizedBox(height: s.xs),
          Wrap(
            spacing: s.xs,
            runSpacing: s.xs,
            children: [
              for (final acc in _localAccounts)
                AppChoiceChip(
                  label: acc.label,
                  selected: _emailController.text.trim() == acc.email,
                  onSelected: () {
                    setState(() {
                      _emailController.text = acc.email;
                      _passwordController.text = acc.password;
                      _emailError = null;
                      _passwordError = null;
                    });
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildTwoFactorStep(
    BuildContext context,
    AuthState auth,
    bool showDevHelpers,
  ) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            AppIconButton(
              icon: AppIcons.back,
              tooltip: 'Back to email & password',
              onPressed: () {
                setState(() {
                  _twoFactorError = null;
                  _useRecoveryCode = false;
                  _emailCodeSent = false;
                });
                ref
                    .read(authControllerProvider.notifier)
                    .resetToSignedOutLocally();
              },
            ),
            SizedBox(width: s.xs),
            Expanded(
              child: Text('Two-factor check', style: t.h2),
            ),
          ],
        ),
        SizedBox(height: s.xs),
        Text(
          _useRecoveryCode
              ? 'Enter one of your single-use staff recovery codes.'
              : _emailCodeSent
                  ? 'Enter the 6-digit verification code sent to ${_emailController.text.trim()}.'
                  : 'Enter the 6-digit code from your authenticator app.',
          style: t.body.withColor(c.inkMuted),
        ),
        SizedBox(height: s.lg),
        if (_useRecoveryCode) ...[
          AppTextField(
            controller: _recoveryController,
            label: 'Recovery code',
            hintText: 'ABCD-1234',
            errorText: _twoFactorError,
            onSubmitted: _submitTwoFactorCode,
          ),
          SizedBox(height: s.md),
          AppPrimaryButton(
            label: 'Verify recovery code',
            expanded: true,
            isLoading: auth.isBusy,
            onPressed: () => _submitTwoFactorCode(_recoveryController.text),
          ),
        ] else ...[
          AppOtpInput(
            errorText: _twoFactorError,
            onCompleted: _submitTwoFactorCode,
            onResend: _sendEmailFallbackCode,
          ),
          SizedBox(height: s.sm),
          AppTextButton(
            label: 'Send code to official email instead',
            onPressed: _sendEmailFallbackCode,
          ),
        ],
        SizedBox(height: s.xs),
        AppTextButton(
          label: _useRecoveryCode
              ? 'Use authenticator 6-digit code instead'
              : 'Use a recovery code',
          onPressed: () => setState(() {
            _useRecoveryCode = !_useRecoveryCode;
            _twoFactorError = null;
          }),
        ),
        if (showDevHelpers) ...[
          SizedBox(height: s.md),
          Container(
            padding: EdgeInsets.all(s.sm),
            decoration: BoxDecoration(
              color: c.brass100,
              borderRadius: context.radii.smBorder,
              border: Border.all(color: c.brass500.withValues(alpha: 0.45)),
            ),
            child: Text(
              'Local dev mode: enter 000000 to sign in.',
              style: t.caption.semibold.withColor(c.ink),
            ),
          ),
        ],
      ],
    );
  }
}

/// Quiet left navy architectural panel running `staff_login_timeline_loop.mp4`
/// with graceful `staff_home_stone.webp` poster fallback during init or tests.
class _StaffLoginArchitecturalPanel extends StatefulWidget {
  const _StaffLoginArchitecturalPanel({this.bannerMode = false});

  final bool bannerMode;

  @override
  State<_StaffLoginArchitecturalPanel> createState() =>
      _StaffLoginArchitecturalPanelState();
}

class _StaffLoginArchitecturalPanelState
    extends State<_StaffLoginArchitecturalPanel> {
  VideoPlayerController? _controller;
  bool _videoReady = false;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  Future<void> _initVideo() async {
    // Avoid unclipped HTML5 <video> PlatformView bleeding outside its bounds
    // on Flutter Web; the high-resolution stone atrium poster still renders.
    if (kIsWeb) return;
    try {
      final controller = VideoPlayerController.asset(
        'assets/videos/staff_login_timeline_loop.mp4',
      );
      _controller = controller;
      await controller.setLooping(true);
      await controller.setVolume(0);
      await controller.initialize();
      await controller.play();
      if (mounted) {
        setState(() => _videoReady = true);
      }
    } catch (_) {
      // Static architectural poster fallback remains visible seamlessly.
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final reduceMotion = context.motionPrefs.reduceMotion;

    final backdropAsset = widget.bannerMode
        ? AppDecorAssets.atriumDawnPortrait.fullImage()
        : AppDecorAssets.atriumDawnLandscape.fullImage();

    return ClipRect(
      child: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppColors.gradIndigoNight),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Opacity(
              opacity: 0.48,
              child: Image(
                image: backdropAsset,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Image(
                  image: AppDecorAssets.stoneWallNavy.cardImage(),
                  fit: BoxFit.cover,
                ),
              ),
            ),
            if (!kIsWeb && _videoReady && !reduceMotion && _controller != null)
              IgnorePointer(
                child: Opacity(
                  opacity: 0.35,
                  child: FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: _controller!.value.size.width > 0
                          ? _controller!.value.size.width
                          : 1280,
                      height: _controller!.value.size.height > 0
                          ? _controller!.value.size.height
                          : 720,
                      child: VideoPlayer(_controller!),
                    ),
                  ),
                ),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(gradient: AppColors.gradScrimWarmDark),
            ),
            CustomPaint(
              painter: _HairlineTimeGridPainter(
                lineColor: c.lineOnDark.withValues(alpha: 0.32),
              ),
            ),
            Padding(
              padding: widget.bannerMode
                  ? EdgeInsets.symmetric(horizontal: s.lg, vertical: s.md)
                  : EdgeInsets.all(s.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const BrandWordmark(
                    onDark: true,
                    showMark: true,
                    animateRule: true,
                  ),
                  const Spacer(),
                  if (!widget.bannerMode) ...[
                    Text(
                      '“Light of the Sacred Self”',
                      style: t.brandInvocation.withColor(c.saffron300),
                    ),
                    SizedBox(height: s.sm),
                    const DrawRule(),
                    SizedBox(height: s.md),
                  ],
                  Text(
                    'SJB Institute of Technology',
                    style: (widget.bannerMode ? t.h3 : t.h2).withColor(c.onNavy),
                  ),
                  SizedBox(height: s.xxs),
                  Text(
                    'Staff Console · Kengeri, Bengaluru',
                    style: (widget.bannerMode ? t.caption : t.body)
                        .withColor(c.onNavyMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-width institutional header bar for laptop Staff Sign-In viewports,
/// matching the light saffron main college website aesthetic and featuring
/// all 5 heritage & Silver Jubilee 25 Years logos cleanly edge to edge.
class _StaffLoginFullWidthHeader extends StatelessWidget {
  const _StaffLoginFullWidthHeader();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final content = HeritageContent.of(context);

    final leftTop = content.slots[0];
    final leftBottom = content.slots[1];
    final rightTop = content.slots[2];
    final rightBottom = content.emblem;
    final silverJubilee = content.silverJubilee;

    Widget medallion(HeritageSlot slot, {double size = 48}) => HeritageMedallion(
          image: slot.toImageProvider(),
          semanticLabel: slot.semanticLabel,
          size: size,
          isEmblem: slot.isEmblem,
          svgAssetPath: slot.isSvg ? slot.resolvedFile : null,
          package: slot.package,
          idleRotate: false,
        );

    return Directionality(
      textDirection: TextDirection.ltr,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: dark
              ? const LinearGradient(
                  colors: <Color>[Color(0xFF0F2238), Color(0xFF152A44)],
                )
              : SjbSaffronHeaderTokens.bandBaseGradient,
          border: Border(
            bottom: BorderSide(
              color: dark
                  ? c.lineOnDark
                  : SjbSaffronHeaderTokens.brandSaffronAccent,
              width: dark ? 1 : 2.5,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 10),
          child: Row(
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  medallion(leftTop),
                  const SizedBox(height: 8),
                  medallion(leftBottom),
                ],
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '|| Jai Sri Gurudev ||',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppTypography.packagedSansFontFamily,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.8,
                        color: dark ? c.saffron300 : SjbSaffronHeaderTokens.maroon,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Sri Adichunchanagiri Shikshana Trust \u00AE',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppTypography.serifFontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: dark ? c.onNavy : SjbSaffronHeaderTokens.ink,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'SJB INSTITUTE OF TECHNOLOGY',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppTypography.serifFontFamily,
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: dark
                            ? SjbSaffronHeaderTokens.cream
                            : SjbSaffronHeaderTokens.brandSaffron,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'AN AUTONOMOUS INSTITUTE UNDER VTU · Kengeri, Bengaluru – 560 060',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppTypography.packagedSansFontFamily,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                        color: dark
                            ? c.onNavyMuted
                            : SjbSaffronHeaderTokens.inkMuted,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Container(
                        height: 1.2,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: <Color>[
                              Colors.transparent,
                              (dark
                                      ? c.saffron400
                                      : SjbSaffronHeaderTokens
                                          .brandSaffronAccent)
                                  .withValues(alpha: 0.65),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      medallion(rightTop),
                      const SizedBox(height: 8),
                      medallion(rightBottom),
                    ],
                  ),
                  const SizedBox(width: 10),
                  medallion(silverJubilee, size: 68),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HairlineTimeGridPainter extends CustomPainter {
  const _HairlineTimeGridPainter({required this.lineColor});
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 0.75;
    const cols = 6;
    const rows = 8;
    for (var i = 1; i < cols; i++) {
      final x = (size.width / cols) * i;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var j = 1; j < rows; j++) {
      final y = (size.height / rows) * j;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_HairlineTimeGridPainter oldDelegate) =>
      oldDelegate.lineColor != lineColor;
}

class _DemoAccountChoiceTile extends StatelessWidget {
  const _DemoAccountChoiceTile({
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Material(
      color: c.surface,
      borderRadius: r.mdBorder,
      child: InkWell(
        onTap: onTap,
        borderRadius: r.mdBorder,
        child: Container(
          padding: EdgeInsets.all(s.md),
          decoration: BoxDecoration(
            borderRadius: r.mdBorder,
            border: Border.all(color: c.line),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: t.h3),
                    SizedBox(height: s.xxs),
                    Text(
                      subtitle,
                      style: t.caption.withColor(c.inkMuted),
                    ),
                  ],
                ),
              ),
              SizedBox(width: s.sm),
              AppIcon(AppIcons.forward, size: 18, color: c.navy900),
            ],
          ),
        ),
      ),
    );
  }
}
