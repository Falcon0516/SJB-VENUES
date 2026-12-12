import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:venue_booking_app/features/auth/data/renter_auth_repository.dart';
import 'package:venue_booking_app/features/splash/splash.dart';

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
    final ok =
        await ref.read(renterAuthControllerProvider.notifier).signInDemoAccount();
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
          SizedBox(height: s.md),
        ],
        const BrandWordmark(
          showMark: true,
        ),
        SizedBox(height: s.lg),
        Text('Welcome', style: t.h1),
        SizedBox(height: s.xs),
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
        SizedBox(height: s.lg),
        AppPrimaryButton(
          label: 'Continue with Google',
          leadingIcon: AppIcons.userCheck,
          expanded: true,
          isLoading: actionState.isBusy,
          onPressed: actionState.isBusy
              ? null
              : () => _handleGoogleSignIn(context, ref),
        ),
        SizedBox(height: s.sm),
        AppSecondaryButton(
          label: 'Continue with phone',
          leadingIcon: AppIcons.phone,
          expanded: true,
          onPressed: actionState.isBusy
              ? null
              : () => context.push('/login/phone${_encodedFromQuery()}'),
        ),
        SizedBox(height: s.sm),
        AppSecondaryButton(
          label: 'Continue with email',
          leadingIcon: AppIcons.mail,
          expanded: true,
          onPressed: actionState.isBusy
              ? null
              : () => context.push('/login/email${_encodedFromQuery()}'),
        ),
        SizedBox(height: s.md),
        Divider(color: c.line, height: 1),
        SizedBox(height: s.sm),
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
            if (env.useFakeApi && env.isLocal)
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
            backgroundColor: c.surface,
            body: Row(
              children: [
                const Expanded(
                  child: _SplitPhotoPanel(),
                ),
                Expanded(
                  child: SafeArea(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.all(s.xl),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 400),
                          child: formContent,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          )
        : Scaffold(
            backgroundColor: c.surface,
            body: Column(
              children: [
                // Calm 25% top photograph strip
                Expanded(
                  flex: 25,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const AppBundledImage(
                        assetPath: 'assets/hero/login_split.webp',
                        fallbackAsset: AppDecorAssets.stoneWallNavy,
                        semanticLabel: 'SJB campus colonnade',
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [c.scrimTop, c.scrimBottom],
                            stops: const [0.25, 1.0],
                          ),
                        ),
                      ),
                      Positioned(
                        top: s.sm,
                        left: s.sm,
                        child: SafeArea(
                          bottom: false,
                          child: AppIconButton(
                            icon: AppIcons.back,
                            tooltip: 'Back',
                            color: c.ink,
                            backgroundColor: c.surface,
                            borderColor: c.line,
                            onPressed: () => _handleBack(context, ref),
                          ),
                        ),
                      ),
                      Positioned(
                        left: s.lg,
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
                  flex: 75,
                  child: SafeArea(
                    top: false,
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(s.lg, s.lg, s.lg, s.xl),
                      child: formContent,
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

    return Stack(
      fit: StackFit.expand,
      children: [
        const AppBundledImage(
          assetPath: 'assets/hero/login_split.webp',
          fallbackAsset: AppDecorAssets.stoneWallNavy,
          semanticLabel: 'SJB Institute of Technology campus hall',
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [c.scrimTop, c.scrimBottom],
              stops: const [0.35, 1.0],
            ),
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
                Container(width: 48, height: 1.5, color: c.brass500),
                SizedBox(height: s.md),
                Text(
                  'A quiet atrium for lectures, convocations, and civic gatherings.',
                  style: t.h1.withColor(c.onNavy),
                ),
                SizedBox(height: s.xs),
                Text(
                  'SJB Institute of Technology, Kengeri, Bengaluru',
                  style: t.body.withColor(c.onNavyMuted),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
