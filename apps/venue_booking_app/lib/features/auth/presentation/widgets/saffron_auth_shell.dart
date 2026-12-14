import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';

/// Shared Saffron Atrium auth page shell (UIUX §6.2):
/// - `gradDawn` / `gradDawnDark` canvas backdrop
/// - Centered tappable Compact/Mini [HeritageBanner] above the card
/// - Optional back action, title, subtitle
/// - [LinenCard] crowned with a `3 px` [AppColors.gradKesari] illuminated edge
class SaffronAuthShell extends ConsumerWidget {
  const SaffronAuthShell({
    required this.title,
    required this.subtitle,
    required this.cardChild,
    this.onBack,
    this.backTooltip = 'Back to sign in',
    this.headerTrailing,
    this.aboveCard,
    this.maxWidth = 440,
    super.key,
  });

  final String title;
  final String subtitle;
  final Widget cardChild;
  final VoidCallback? onBack;
  final String backTooltip;
  final Widget? headerTrailing;
  final Widget? aboveCard;
  final double maxWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;
    final showKannada = ref.watch(kannadaEnabledProvider);
    final isCompactWidth = MediaQuery.sizeOf(context).width < 420;

    return Scaffold(
      backgroundColor: c.ivory50,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: c.isDark ? AppColors.gradDawnDark : AppColors.gradDawn,
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(s.lg),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: MotionPreferencesScope(
                        preferences: context.motionPrefs.copyWith(
                          lowPowerMode: true,
                        ),
                        child: HeritageBanner(
                          variant: isCompactWidth
                              ? HeritageVariant.mini
                              : HeritageVariant.compact,
                          showKannada: showKannada,
                          onTap: () => showSjbHeritageSheet(
                            context,
                            showKannada: showKannada,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: s.md),
                    if (onBack != null) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: AppIconButton(
                          icon: AppIcons.back,
                          tooltip: backTooltip,
                          onPressed: onBack,
                        ),
                      ),
                      SizedBox(height: s.sm),
                    ],
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: t.h1),
                              SizedBox(height: s.xs),
                              Text(
                                subtitle,
                                style: t.body.withColor(c.inkMuted),
                              ),
                            ],
                          ),
                        ),
                        if (headerTrailing != null) ...[
                          SizedBox(width: s.sm),
                          headerTrailing!,
                        ],
                      ],
                    ),
                    SizedBox(height: s.lg),
                    if (aboveCard != null) ...[
                      aboveCard!,
                      SizedBox(height: s.md),
                    ],
                    ClipRRect(
                      borderRadius: r.mdBorder,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            height: 3,
                            decoration: const BoxDecoration(
                              gradient: AppColors.gradKesari,
                            ),
                          ),
                          LinenCard(
                            borderRadius: BorderRadius.vertical(
                              bottom: Radius.circular(r.md),
                            ),
                            child: cardChild,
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
      ),
    );
  }
}
