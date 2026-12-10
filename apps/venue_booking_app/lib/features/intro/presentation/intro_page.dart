import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:venue_booking_app/features/intro/data/intro_repository.dart';
import 'package:venue_booking_app/features/intro/domain/intro_step.dart';
import 'package:venue_booking_app/features/splash/splash.dart';
import 'package:venue_booking_app/l10n/app_localizations.dart';

class IntroPage extends ConsumerStatefulWidget {
  const IntroPage({this.fromLocation, super.key});

  final String? fromLocation;

  @override
  ConsumerState<IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends ConsumerState<IntroPage> {
  bool _submitting = false;

  Future<void> _completeIntro({required String destination}) async {
    if (_submitting) return;
    setState(() => _submitting = true);
    await ref.read(introRepositoryProvider).markIntroSeen();
    if (!mounted) return;
    context.go(destination);
  }

  String get _exploreTarget {
    final candidate = widget.fromLocation;
    if (candidate != null &&
        candidate.startsWith('/') &&
        !candidate.startsWith('//') &&
        candidate != '/intro' &&
        candidate != '/splash') {
      return candidate;
    }
    return '/explore';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final l10n = AppLocalizations.of(context);
    final steps = ref.watch(introRepositoryProvider).getSteps();
    final isExpanded = context.isExpanded;

    if (isExpanded) {
      return Scaffold(
        backgroundColor: c.ivory50,
        body: Row(
          children: [
            Expanded(
              flex: 55,
              child: _HeroPanel(
                tagline: l10n.brandTagline,
                showCaptionOverlay: true,
              ),
            ),
            Expanded(
              flex: 45,
              child: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(s.xl),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const BrandWordmark(
                            showMark: true,
                            animateRule: true,
                          ),
                          SizedBox(height: s.lg),
                          Text(
                            'Book campus spaces with clarity',
                            style: t.h1,
                          ),
                          SizedBox(height: s.lg),
                          StaggeredList(
                            staggerStep: context.motion.staggerSlow,
                            spacing: s.md,
                            children: [
                              for (final step in steps)
                                _IntroStepRow(step: step),
                            ],
                          ),
                          SizedBox(height: s.xl),
                          Row(
                            children: [
                              SizedBox(
                                width: 280,
                                child: AppPrimaryButton(
                                  label: l10n.getStarted,
                                  trailingIcon: AppIcons.forward,
                                  isLoading: _submitting,
                                  onPressed: () =>
                                      _completeIntro(destination: _exploreTarget),
                                ),
                              ),
                              SizedBox(width: s.md),
                              AppTextButton(
                                label: 'Sign in',
                                onPressed: () => _completeIntro(
                                  destination:
                                      '/login?from=${Uri.encodeComponent(_exploreTarget)}',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: c.ivory50,
      body: Column(
        children: [
          Expanded(
            flex: 52,
            child: _HeroPanel(
              tagline: l10n.brandTagline,
              showCaptionOverlay: true,
            ),
          ),
          Expanded(
            flex: 48,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(s.lg, s.lg, s.lg, s.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        child: StaggeredList(
                          staggerStep: context.motion.staggerSlow,
                          spacing: s.md,
                          children: [
                            for (final step in steps) _IntroStepRow(step: step),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: s.md),
                    AppPrimaryButton(
                      label: l10n.getStarted,
                      trailingIcon: AppIcons.forward,
                      expanded: true,
                      isLoading: _submitting,
                      onPressed: () =>
                          _completeIntro(destination: _exploreTarget),
                    ),
                    SizedBox(height: s.xs),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: AppTextButton(
                        label: 'Already have an account? Sign in',
                        onPressed: () => _completeIntro(
                          destination:
                              '/login?from=${Uri.encodeComponent(_exploreTarget)}',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroPanel extends StatelessWidget {
  const _HeroPanel({
    required this.tagline,
    required this.showCaptionOverlay,
  });

  final String tagline;
  final bool showCaptionOverlay;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    return Stack(
      fit: StackFit.expand,
      children: [
        const KenBurns(
          child: AppBundledImage(
            assetPath: 'assets/hero/intro_hero.webp',
            fallbackAsset: AppDecorAssets.archLightOnWall,
            semanticLabel: 'SJB Institute of Technology campus atrium',
          ),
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
        if (showCaptionOverlay)
          Positioned(
            left: s.lg,
            right: s.lg,
            bottom: s.lg,
            child: SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'SJB Institute of Technology · Kengeri',
                    style: t.overline.withColor(c.brass500),
                  ),
                  SizedBox(height: s.xxs),
                  Text(
                    tagline,
                    style: t.h1.withColor(c.onNavy),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _IntroStepRow extends StatelessWidget {
  const _IntroStepRow({required this.step});

  final IntroStep step;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: c.ivory100,
            borderRadius: r.smBorder,
            border: Border.all(color: c.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                opacity: 0.45,
                child: AppBundledImage(
                  assetPath: step.assetPath,
                  fallbackAsset: step.fallbackAsset,
                  useCardFallback: true,
                ),
              ),
              Center(
                child: AppIcon(
                  step.icon,
                  size: 20,
                  color: c.isDark ? c.brass500 : c.navy900,
                ),
              ),
            ],
          ),
        ),
        SizedBox(width: s.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    step.numeral,
                    style: t.h3.tabular.withColor(c.brass500),
                  ),
                  SizedBox(width: s.xs),
                  Expanded(
                    child: Text(
                      step.title,
                      style: t.h3,
                    ),
                  ),
                ],
              ),
              SizedBox(height: s.xxs),
              Text(
                step.description,
                style: t.body.withColor(c.inkMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
