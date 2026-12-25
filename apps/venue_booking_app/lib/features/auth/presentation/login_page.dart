import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:venue_booking_app/features/auth/data/renter_auth_repository.dart';

class LoginPage extends ConsumerWidget {
  const LoginPage({this.fromLocation, super.key});

  final String? fromLocation;

  String get _safeFrom => sanitizeAuthReturnRoute(fromLocation);

  String _encodedFromQuery() {
    if (fromLocation == null || fromLocation!.isEmpty) return '';
    return '?from=${Uri.encodeComponent(_safeFrom)}';
  }

  void _handleBack(BuildContext context, WidgetRef ref) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
        return;
      }
      final isSignedIn = ref.read(authControllerProvider).isSignedIn;
      final target = _safeFrom;
      final requiresAuth = target.startsWith('/bookings') ||
          target.startsWith('/payments') ||
          target.startsWith('/profile') ||
          target.startsWith('/notifications');
      router.go((!isSignedIn && requiresAuth) ? '/explore' : target);
      return;
    }
    Navigator.of(context).maybePop();
  }

  Future<void> _handleGoogleSignIn(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(renterAuthControllerProvider.notifier);
    final ok = await notifier.signInWithGoogle();
    if (!context.mounted) return;
    if (!ok) {
      final msg = ref.read(renterAuthControllerProvider).errorMessage ??
          'Unable to sign in with Google.';
      AppToast.show(context, message: msg, tone: AppToastTone.danger);
      return;
    }
    final state = ref.read(renterAuthControllerProvider);
    if (state.needsProfileOnboarding) {
      context.go('/onboarding/profile${_encodedFromQuery()}');
    } else {
      context.go(_safeFrom);
    }
  }

  Future<void> _handleDemoSignIn(BuildContext context, WidgetRef ref) async {
    final ok = await ref
        .read(renterAuthControllerProvider.notifier)
        .signInDemoAccount();
    if (!context.mounted) return;
    if (ok) {
      context.go(_safeFrom);
    } else {
      AppToast.show(
        context,
        message: 'Could not start demo session.',
        tone: AppToastTone.danger,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final env = ref.watch(appEnvProvider);
    final actionState = ref.watch(renterAuthControllerProvider);
    final isExpanded = context.isExpanded;
    final isShortViewport = MediaQuery.sizeOf(context).height < 780;

    final formContent = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isExpanded) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: AppTextButton(
              label: 'Back',
              leadingIcon: AppIcons.back,
              onPressed: () => _handleBack(context, ref),
            ),
          ),
          SizedBox(height: isShortViewport ? s.xs : s.md),
        ],
        const BrandWordmark(
          showMark: true,
        ),
        SizedBox(height: isShortViewport ? s.sm : s.lg),
        Text('Welcome', style: t.h1),
        SizedBox(height: isShortViewport ? s.xxs : s.xs),
        Text(
          'Sign in to submit requests, track approvals, and access your campus passes.',
          style: t.body.withColor(c.inkMuted),
        ),
        if (actionState.errorMessage != null) ...[
          SizedBox(height: s.md),
          Container(
            padding: EdgeInsets.all(s.sm),
            decoration: BoxDecoration(
              color: c.dangerSoft,
              borderRadius: context.radii.smBorder,
              border: Border.all(color: c.danger),
            ),
            child: Row(
              children: [
                AppIcon(AppIcons.alert, size: 16, color: c.danger),
                SizedBox(width: s.xs),
                Expanded(
                  child: Text(
                    actionState.errorMessage!,
                    style: t.caption.withColor(c.danger),
                  ),
                ),
              ],
            ),
          ),
        ],
        SizedBox(height: isShortViewport ? s.sm : s.lg),
        AppPrimaryButton(
          label: 'Continue with Google',
          leadingIcon: AppIcons.userCheck,
          expanded: true,
          isLoading: actionState.isBusy,
          onPressed: actionState.isBusy
              ? null
              : () => _handleGoogleSignIn(context, ref),
        ),
        SizedBox(height: isShortViewport ? s.xs : s.sm),
        AppSecondaryButton(
          label: 'Continue with phone',
          leadingIcon: AppIcons.phone,
          expanded: true,
          onPressed: actionState.isBusy
              ? null
              : () => context.push('/login/phone${_encodedFromQuery()}'),
        ),
        SizedBox(height: isShortViewport ? s.xs : s.sm),
        AppSecondaryButton(
          label: 'Continue with email',
          leadingIcon: AppIcons.mail,
          expanded: true,
          onPressed: actionState.isBusy
              ? null
              : () => context.push('/login/email${_encodedFromQuery()}'),
        ),
        SizedBox(height: isShortViewport ? s.xs : s.md),
        Divider(color: c.line, height: 1),
        SizedBox(height: isShortViewport ? s.xs : s.sm),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: s.xs,
          children: [
            AppTextButton(
              label: 'Browse venues',
              leadingIcon: AppIcons.explore,
              onPressed: () => context.go('/explore'),
            ),
            if (!env.isProduction &&
                (env.useFakeApi || env.authMode == AuthMode.dev))
              AppTextButton(
                label: 'Use demo account',
                onPressed: actionState.isBusy
                    ? null
                    : () => _handleDemoSignIn(context, ref),
              ),
          ],
        ),
        SizedBox(height: s.sm),
        Wrap(
          spacing: s.md,
          children: [
            AppTextButton(
              label: 'Terms of booking',
              onPressed: () => context.push('/policies/terms'),
            ),
            AppTextButton(
              label: 'Privacy notice',
              onPressed: () => context.push('/policies/privacy'),
            ),
          ],
        ),
      ],
    );

    final router = GoRouter.maybeOf(context);
    final canPopRoute = router?.canPop() ?? Navigator.of(context).canPop();

    final scaffold = isExpanded
        ? Scaffold(
            backgroundColor: c.ivory50,
            body: Column(
              children: [
                const _LoginFullWidthHeader(),
                Expanded(
                  child: Row(
                    children: [
                      const Expanded(
                        child: _SplitPhotoPanel(),
                      ),
                      Expanded(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: c.isDark
                                ? AppColors.gradDawnDark
                                : AppColors.gradDawn,
                          ),
                          child: SafeArea(
                            top: false,
                            child: Center(
                              child: SingleChildScrollView(
                                padding: EdgeInsets.symmetric(
                                  horizontal: isShortViewport ? s.md : s.xl,
                                  vertical: isShortViewport ? s.sm : s.md,
                                ),
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 420),
                                  child: ClipRRect(
                                    borderRadius: context.radii.mdBorder,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Container(
                                          height: 3,
                                          decoration: const BoxDecoration(
                                            gradient: AppColors.gradKesari,
                                          ),
                                        ),
                                        LinenCard(
                                          padding: EdgeInsets.all(
                                            isShortViewport ? s.md : s.lg,
                                          ),
                                          borderRadius: BorderRadius.vertical(
                                            bottom: Radius.circular(
                                              context.radii.md,
                                            ),
                                          ),
                                          child: formContent,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )
        : Scaffold(
            backgroundColor: c.ivory50,
            body: Column(
              children: [
                const SafeArea(
                  bottom: false,
                  child: _LoginCompactHeader(),
                ),
                // Compact dark Midnight Navy atrium header
                SizedBox(
                  height: isShortViewport ? 68 : 136,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(
                        color: c.navy900,
                        child: Image(
                          image: AppDecorAssets.atriumDawnPortrait.fullImage(),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              ColoredBox(color: c.navy900),
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: c.isDark
                              ? AppColors.gradScrimWarmDark
                              : AppColors.gradScrimWarm,
                        ),
                      ),
                      Positioned(
                        top: s.sm,
                        left: s.sm,
                        child: AppIconButton(
                          icon: AppIcons.back,
                          tooltip: 'Back',
                          color: c.ink,
                          backgroundColor: c.surface,
                          borderColor: c.line,
                          onPressed: () => _handleBack(context, ref),
                        ),
                      ),
                      Positioned(
                        left: s.lg,
                        right: s.lg,
                        bottom: s.md,
                        child: Text(
                          'SJB Institute of Technology · Kengeri',
                          style: t.caption.semibold.withColor(c.onNavy),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: c.isDark
                          ? AppColors.gradDawnDark
                          : AppColors.gradDawn,
                    ),
                    child: SafeArea(
                      top: false,
                      child: SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          s.lg,
                          isShortViewport ? s.sm : s.lg,
                          s.lg,
                          s.xl,
                        ),
                        child: formContent,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );

    return PopScope(
      canPop: canPopRoute,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleBack(context, ref);
        }
      },
      child: scaffold,
    );
  }
}

class _SplitPhotoPanel extends StatelessWidget {
  const _SplitPhotoPanel();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    return ColoredBox(
      color: c.navy900,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            image: true,
            label: 'SJB Institute of Technology campus atrium at dawn',
            child: Image(
              image: AppDecorAssets.atriumDawnLandscape.fullImage(),
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => ColoredBox(color: c.navy900),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: c.isDark
                  ? AppColors.gradScrimWarmDark
                  : AppColors.gradScrimWarm,
            ),
          ),
          Positioned(
            left: s.xl,
            right: s.xl,
            bottom: s.xl,
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const DrawRule(width: 64, showOrnaments: true),
                  SizedBox(height: s.md),
                  Text(
                    'A quiet atrium for lectures, convocations, and civic gatherings.',
                    style: t.h1.withColor(c.onNavy),
                  ),
                  SizedBox(height: s.xs),
                  Text(
                    'Light of the Sacred Self · SJB Institute of Technology, Kengeri, Bengaluru',
                    style: t.body.withColor(c.onNavyMuted),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoginFullWidthHeader extends StatelessWidget {
  const _LoginFullWidthHeader();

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

    Widget medallion(HeritageSlot slot, {double size = 40}) => HeritageMedallion(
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
              ? LinearGradient(
                  colors: <Color>[c.navy900, c.navy700],
                )
              : SjbSaffronHeaderTokens.bandBaseGradient,
          border: Border(
            bottom: BorderSide(
              color: dark
                  ? c.lineOnDark
                  : SjbSaffronHeaderTokens.brandSaffronAccent,
              width: dark ? 1 : 2,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 6),
          child: Row(
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  medallion(leftTop),
                  const SizedBox(height: 4),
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
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.6,
                        color:
                            dark ? c.saffron300 : SjbSaffronHeaderTokens.maroon,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Sri Adichunchanagiri Shikshana Trust \u00AE',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppTypography.serifFontFamily,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: dark ? c.onNavy : SjbSaffronHeaderTokens.ink,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'SJB INSTITUTE OF TECHNOLOGY',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppTypography.serifFontFamily,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: dark
                            ? SjbSaffronHeaderTokens.cream
                            : SjbSaffronHeaderTokens.brandSaffron,
                        height: 1.12,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'AN AUTONOMOUS INSTITUTE UNDER VTU · Kengeri, Bengaluru – 560 060',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppTypography.packagedSansFontFamily,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4,
                        color: dark
                            ? c.onNavyMuted
                            : SjbSaffronHeaderTokens.inkMuted,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Container(
                        height: 1,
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
                      const SizedBox(height: 4),
                      medallion(rightBottom),
                    ],
                  ),
                  const SizedBox(width: 10),
                  medallion(silverJubilee, size: 62),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoginCompactHeader extends StatelessWidget {
  const _LoginCompactHeader();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark ? c.navy900 : null,
        gradient: dark ? null : SjbSaffronHeaderTokens.bandBaseGradient,
        border: Border(
          bottom: BorderSide(
            color: dark
                ? c.lineOnDark
                : SjbSaffronHeaderTokens.brandSaffronAccent
                    .withValues(alpha: 0.45),
          ),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: s.md, vertical: 6),
        child: const Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SjbHeritageLogosRow(logoSize: 38),
          ),
        ),
      ),
    );
  }
}
