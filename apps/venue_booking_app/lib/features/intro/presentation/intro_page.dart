import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  final PageController _plateController = PageController();
  int _activePlate = 0;
  bool _submitting = false;

  @override
  void dispose() {
    _plateController.dispose();
    super.dispose();
  }

  Future<void> _completeIntro({required String destination}) async {
    if (_submitting) return;
    setState(() => _submitting = true);
    await ref.read(introRepositoryProvider).markIntroSeen();
    if (!mounted) return;
    context.go(destination);
  }

  void _selectPlate(int index) {
    HapticFeedback.selectionClick();
    setState(() => _activePlate = index);
    if (_plateController.hasClients) {
      _plateController.animateToPage(
        index,
        duration: context.motion.base,
        curve: context.motion.curveStandard,
      );
    }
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
    final r = context.radii;
    final l10n = AppLocalizations.of(context);
    final defaultSteps = ref.watch(introRepositoryProvider).getSteps();
    final steps = ref.watch(introStepsProvider).valueOrNull ?? defaultSteps;
    final isExpanded = context.isExpanded;

    final showcase = _IntroArchShowcase(
      controller: _plateController,
      activeIndex: _activePlate,
      tagline: l10n.brandTagline,
      steps: steps,
      onPageChanged: (i) => setState(() => _activePlate = i),
      onSelectIndicator: _selectPlate,
    );

    if (isExpanded) {
      return Scaffold(
        backgroundColor: c.surface,
        body: Column(
          children: [
            const HeritageBannerArtwork(),
            Expanded(
              child: Row(
                children: [
                  Expanded(flex: 56, child: showcase),
                  Expanded(
                    flex: 44,
                    child: SafeArea(
                      top: false,
                      child: Center(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.all(s.xl),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 480),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Book campus spaces with clarity',
                                  style: t.h1,
                                ),
                                SizedBox(height: s.xs),
                                const DrawRule(
                                  width: 120,
                                  showOrnaments: true,
                                ),
                                SizedBox(height: s.lg),
                                StaggeredList(
                                  staggerStep: context.motion.staggerSlow,
                                  spacing: s.md,
                                  children: [
                                    for (var i = 0; i < steps.length; i++)
                                      _IntroStepRow(
                                        step: steps[i],
                                        selected: _activePlate == i,
                                        onTap: () => _selectPlate(i),
                                      ),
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
                                        onPressed: () => _completeIntro(
                                          destination: _exploreTarget,
                                        ),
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
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: c.navy900,
      body: Column(
        children: [
          const SafeArea(
            bottom: false,
            child: HeritageBannerArtwork(),
          ),
          Expanded(
            flex: 48,
            child: showcase,
          ),
          Expanded(
            flex: 52,
            child: Container(
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(r.lg)),
                border: Border(top: BorderSide(color: c.line)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(s.lg, s.md, s.lg, s.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Book campus spaces with clarity',
                                style: t.h2,
                              ),
                              SizedBox(height: s.xs),
                              const DrawRule(showOrnaments: true),
                              SizedBox(height: s.md),
                              StaggeredList(
                                staggerStep: context.motion.staggerSlow,
                                spacing: s.md,
                                children: [
                                  for (var i = 0; i < steps.length; i++)
                                    _IntroStepRow(
                                      step: steps[i],
                                      selected: _activePlate == i,
                                      onTap: () => _selectPlate(i),
                                    ),
                                ],
                              ),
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
          ),
        ],
      ),
    );
  }
}

class _IntroArchShowcase extends StatelessWidget {
  const _IntroArchShowcase({
    required this.controller,
    required this.activeIndex,
    required this.tagline,
    required this.steps,
    required this.onPageChanged,
    required this.onSelectIndicator,
  });

  final PageController controller;
  final int activeIndex;
  final String tagline;
  final List<IntroStep> steps;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onSelectIndicator;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;

    final disableParallax = context.motionPrefs.disableParallaxAndTilt;
    final plates =
        <({String kicker, String caption, AppDecorAsset asset, String label})>[
      (
        kicker: 'SJB INSTITUTE OF TECHNOLOGY · KENGERI',
        caption: tagline,
        asset: AppDecorAssets.archPlateA,
        label: 'SJB campus atrium archival plate',
      ),
      (
        kicker: 'ACOUSTICS & SEATING CONFIGURATIONS',
        caption: steps.length > 1
            ? steps[1].title
            : 'Tailor layouts, mics & chairs cleanly',
        asset: AppDecorAssets.archPlateB,
        label: 'Main auditorium seating plate',
      ),
      (
        kicker: 'SEMINAR HALLS & GALLERIES',
        caption: steps.length > 2
            ? steps[2].title
            : 'Transparent GST breakdown & pass',
        asset: AppDecorAssets.archPlateC,
        label: 'Campus seminar and conference hall plate',
      ),
    ];

    return Container(
      color: c.navy900,
      padding: EdgeInsets.fromLTRB(s.lg, s.md, s.lg, s.md),
      child: Column(
        children: [
          Expanded(
            child: ArchFrame(
              showBrassBorder: true,
              child: ColoredBox(
                color: c.navy950,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PageView.builder(
                      controller: controller,
                      itemCount: plates.length,
                      onPageChanged: onPageChanged,
                      itemBuilder: (context, index) {
                        final plate = plates[index];
                        final imageWidget = Semantics(
                          label: plate.label,
                          image: true,
                          child: Image(
                            image: plate.asset.fullImage(),
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => ColoredBox(
                              color: c.navy950,
                            ),
                          ),
                        );

                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            if (disableParallax)
                              imageWidget
                            else
                              ClipRect(
                                child: AnimatedBuilder(
                                  animation: controller,
                                  builder: (context, child) {
                                    final page = controller.hasClients &&
                                            controller
                                                .position.hasContentDimensions
                                        ? (controller.page ??
                                            activeIndex.toDouble())
                                        : activeIndex.toDouble();
                                    final delta =
                                        (page - index).clamp(-1.0, 1.0);
                                    return FractionalTranslation(
                                      translation: Offset(delta * 0.12, 0),
                                      child: Transform.scale(
                                        scale: 1.12,
                                        child: child,
                                      ),
                                    );
                                  },
                                  child: imageWidget,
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
                              left: s.lg,
                              right: s.lg,
                              bottom: s.lg,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    plate.kicker,
                                    style: t.overline.withColor(c.saffron400),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  SizedBox(height: s.xxs),
                                  Text(
                                    plate.caption,
                                    style: t.h2.withColor(c.onNavy),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(height: s.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < plates.length; i++) ...[
                Semantics(
                  button: true,
                  selected: i == activeIndex,
                  label: 'Slide ${i + 1} of ${plates.length}',
                  child: InkWell(
                    onTap: () => onSelectIndicator(i),
                    borderRadius: r.fullBorder,
                    child: Padding(
                      padding: EdgeInsets.all(s.xxs),
                      child: AnimatedContainer(
                        duration: context.motion.fast,
                        width: i == activeIndex ? 24 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: i == activeIndex
                              ? c.brass500
                              : c.onNavyMuted.withValues(alpha: 0.45),
                          borderRadius: r.fullBorder,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _IntroStepRow extends StatelessWidget {
  const _IntroStepRow({
    required this.step,
    required this.selected,
    required this.onTap,
  });

  final IntroStep step;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;

    return InkWell(
      onTap: onTap,
      borderRadius: r.mdBorder,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: s.xxs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: selected ? c.navy900 : c.ivory100,
                borderRadius: r.smBorder,
                border: Border.all(color: selected ? c.brass500 : c.line),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Opacity(
                    opacity: selected ? 0.25 : 0.45,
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
                      color: selected
                          ? c.brass500
                          : (c.isDark ? c.brass500 : c.navy900),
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
                        style: t.h3.tabular.withColor(c.brassInk),
                      ),
                      SizedBox(width: s.xs),
                      Expanded(
                        child: Text(
                          step.title,
                          style: t.h3.withColor(c.ink),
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
        ),
      ),
    );
  }
}
