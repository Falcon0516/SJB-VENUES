import 'package:core/core.dart';
import 'package:design_system/brand/heritage_models.dart';
import 'package:design_system/components/buttons.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/motion/shimmer.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/assets.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class AppSkeletonBox extends StatelessWidget {
  const AppSkeletonBox({
    this.width,
    this.height = 16,
    this.borderRadius,
    super.key,
  });

  final double? width;
  final double height;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: context.colors.ivory100,
          borderRadius: borderRadius ?? context.radii.smBorder,
        ),
      ),
    );
  }
}

class AppSkeletonLine extends StatelessWidget {
  const AppSkeletonLine({
    this.widthFraction = 1.0,
    this.height = 14,
    super.key,
  });

  final double widthFraction;
  final double height;

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: widthFraction,
      child: AppSkeletonBox(height: height),
    );
  }
}

class VenueCardSkeleton extends StatelessWidget {
  const VenueCardSkeleton({this.aspectRatio = 3 / 2, super.key});

  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: r.mdBorder,
        border: Border.all(color: c.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: aspectRatio,
            child: const AppSkeletonBox(borderRadius: BorderRadius.zero),
          ),
          Padding(
            padding: EdgeInsets.all(s.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppSkeletonLine(widthFraction: 0.65, height: 18),
                SizedBox(height: s.sm),
                Row(
                  children: [
                    const AppSkeletonBox(width: 84, height: 24),
                    SizedBox(width: s.xs),
                    const AppSkeletonBox(width: 112, height: 24),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ApprovalCardSkeleton extends StatelessWidget {
  const ApprovalCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    return Container(
      padding: EdgeInsets.all(s.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: context.radii.mdBorder,
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppSkeletonLine(widthFraction: 0.3, height: 20),
          SizedBox(height: s.sm),
          const AppSkeletonLine(widthFraction: 0.92, height: 18),
          SizedBox(height: s.xs),
          const AppSkeletonLine(widthFraction: 0.65, height: 18),
          SizedBox(height: s.md),
          Wrap(
            spacing: s.sm,
            runSpacing: s.xs,
            children: const [
              AppSkeletonBox(width: 96, height: 36),
              AppSkeletonBox(width: 120, height: 36),
            ],
          ),
        ],
      ),
    );
  }
}

class KpiTileSkeleton extends StatelessWidget {
  const KpiTileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    return Container(
      padding: EdgeInsets.all(s.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: context.radii.mdBorder,
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppSkeletonLine(widthFraction: 0.5, height: 12),
          SizedBox(height: s.sm),
          const AppSkeletonLine(widthFraction: 0.4, height: 32),
          SizedBox(height: s.xs),
          const AppSkeletonLine(widthFraction: 0.6, height: 12),
        ],
      ),
    );
  }
}

const ColorFilter _monochromeFilter = ColorFilter.matrix(<double>[
  0.2126,
  0.7152,
  0.0722,
  0,
  0,
  0.2126,
  0.7152,
  0.0722,
  0,
  0,
  0.2126,
  0.7152,
  0.0722,
  0,
  0,
  0,
  0,
  0,
  1,
  0,
]);

/// Institutional college emblem ④ badge for Forbidden & Maintenance states.
/// Strictly uses `college_emblem` only — never Heritage portraits.
class _CollegeEmblemMark extends StatelessWidget {
  const _CollegeEmblemMark({
    this.monochrome = false,
  });

  static const double _size = 56;
  final bool monochrome;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final emblem = HeritageContent.of(context).emblem;

    var artwork = emblem.isSvg
        ? SvgPicture.asset(
            emblem.resolvedFile,
            package: emblem.package,
          )
        : Image(
            image: emblem.toImageProvider(),
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            errorBuilder: (_, __, ___) => AppIcon(
              AppIcons.shieldCheck,
              size: _size * 0.5,
              color: monochrome ? c.inkMuted : c.royal,
            ),
          );

    if (monochrome) {
      artwork = ColorFiltered(
        colorFilter: _monochromeFilter,
        child: artwork,
      );
    }

    return Semantics(
      image: true,
      label: emblem.semanticLabel,
      child: Container(
        width: _size,
        height: _size,
        padding: const EdgeInsets.all(_size * 0.12),
        decoration: BoxDecoration(
          color: c.isDark ? c.surfaceRaised : Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: c.lineStrong),
        ),
        child: ClipOval(child: artwork),
      ),
    );
  }
}

/// Calm empty state with diya line illustration or icon frame, one clear sentence, and optional action.
/// Never displays Heritage portraits.
class EmptyStateView extends StatefulWidget {
  const EmptyStateView({
    required this.title,
    required this.message,
    this.icon = AppIcons.diya,
    this.actionLabel,
    this.onAction,
    this.illustration,
    this.showDiya = true,
    super.key,
  });

  final String title;
  final String message;
  final AppIcons icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? illustration;
  final bool showDiya;

  @override
  State<EmptyStateView> createState() => _EmptyStateViewState();
}

class _EmptyStateViewState extends State<EmptyStateView> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final reduce = context.motionPrefs.reduceMotion;

    final Widget visual;
    if (widget.illustration != null) {
      visual = widget.illustration!;
    } else if (widget.showDiya) {
      final diyaAsset = c.isDark
          ? AppDecorAssets.diyaIllustrationDark128
          : AppDecorAssets.diyaIllustrationLight128;
      visual = Container(
        width: 76,
        height: 88,
        padding: EdgeInsets.all(s.xs),
        decoration: BoxDecoration(
          color: c.ivory100,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(38),
            bottom: Radius.circular(10),
          ),
          border: Border.all(color: c.line),
        ),
        child: Center(
          child: Image(
            image: diyaAsset.cardImage(),
            width: 56,
            height: 56,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => AppIcon(
              widget.icon,
              size: 28,
              color: c.saffronInk,
            ),
          ),
        ),
      );
    } else {
      visual = Container(
        width: 64,
        height: 76,
        decoration: BoxDecoration(
          color: c.ivory100,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(32),
            bottom: Radius.circular(8),
          ),
          border: Border.all(color: c.line),
        ),
        child: Center(
          child: AppIcon(
            widget.icon,
            size: 28,
            color: c.saffronInk,
          ),
        ),
      );
    }

    return AnimatedOpacity(
      opacity: _visible || reduce ? 1 : 0,
      duration: reduce ? Duration.zero : context.motion.hero,
      child: AnimatedSlide(
        offset: _visible || reduce ? Offset.zero : const Offset(0, 0.02),
        duration: reduce ? Duration.zero : context.motion.hero,
        curve: context.motion.curveEmphasizedDecel,
        child: Padding(
          padding: EdgeInsets.all(s.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                visual,
                SizedBox(height: s.lg),
                Text(widget.title, style: t.h2),
                SizedBox(height: s.xs),
                Text(
                  widget.message,
                  style: t.body.withColor(c.inkMuted),
                ),
                if (widget.actionLabel != null && widget.onAction != null) ...[
                  SizedBox(height: s.lg),
                  AppPrimaryButton(
                    label: widget.actionLabel!,
                    onPressed: widget.onAction,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Calm warm error card mapped cleanly from [AppFailure] or custom message with retry button.
/// Never displays Heritage portraits.
class ErrorStateView extends StatelessWidget {
  const ErrorStateView({
    this.failure,
    this.title = 'Unable to load right now',
    this.message,
    this.onRetry,
    this.retryLabel = 'Try again',
    super.key,
  });

  final AppFailure? failure;
  final String title;
  final String? message;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final isOffline = failure is OfflineFailure;
    final effectiveTitle =
        failure is ForbiddenFailure ? 'Access restricted' : title;
    final effectiveMessage = message ??
        failure?.message ??
        'Please check your connection and try again.';

    return Padding(
      padding: EdgeInsets.all(s.xl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Container(
          padding: EdgeInsets.all(s.lg),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: r.mdBorder,
            border: Border.all(color: c.line),
            boxShadow: context.elevation.e1,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: isOffline ? c.warningSoft : c.dangerSoft,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: (isOffline ? c.warning : c.danger)
                        .withValues(alpha: 0.35),
                  ),
                ),
                child: Center(
                  child: AppIcon(
                    isOffline ? AppIcons.offline : AppIcons.alert,
                    size: 22,
                    color: isOffline ? c.warningInk : c.dangerInk,
                  ),
                ),
              ),
              SizedBox(height: s.md),
              Text(effectiveTitle, style: t.h2),
              SizedBox(height: s.xs),
              Text(
                effectiveMessage,
                style: t.body.withColor(c.inkMuted),
              ),
              if (onRetry != null) ...[
                SizedBox(height: s.lg),
                AppPrimaryButton(
                  label: retryLabel,
                  leadingIcon: AppIcons.refresh,
                  onPressed: onRetry,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Forbidden / permission-denied state (UIUX §12.2).
/// Displays monochrome `college_emblem` (56 px) + clear role explanation; never displays portraits.
class ForbiddenStateView extends StatelessWidget {
  const ForbiddenStateView({
    this.message =
        'Your role does not include access to this section. Contact the Super Admin if you need permission.',
    this.onBack,
    super.key,
  });

  final String message;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return Padding(
      padding: EdgeInsets.all(s.xl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _CollegeEmblemMark(monochrome: true),
            SizedBox(height: s.lg),
            Text('Permission required', style: t.h2),
            SizedBox(height: s.xs),
            Text(
              message,
              style: t.body.withColor(c.inkMuted),
            ),
            if (onBack != null) ...[
              SizedBox(height: s.lg),
              AppSecondaryButton(
                label: 'Return home',
                leadingIcon: AppIcons.back,
                onPressed: onBack,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Scheduled maintenance state (UIUX §12.2).
/// Displays `college_emblem` + calm downtime explanation; never displays portraits.
class MaintenanceStateView extends StatelessWidget {
  const MaintenanceStateView({
    this.title = 'Scheduled maintenance',
    this.message =
        'Campus venue services are undergoing brief maintenance. Please check back shortly.',
    this.actionLabel = 'Back home',
    this.onBack,
    super.key,
  });

  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return Padding(
      padding: EdgeInsets.all(s.xl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _CollegeEmblemMark(),
            SizedBox(height: s.lg),
            Text(title, style: t.h2),
            SizedBox(height: s.xs),
            Text(
              message,
              style: t.body.withColor(c.inkMuted),
            ),
            if (onBack != null) ...[
              SizedBox(height: s.lg),
              AppSecondaryButton(
                label: actionLabel,
                leadingIcon: AppIcons.home,
                onPressed: onBack,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 404 / Not found state (UIUX §12.2).
/// Displays calm `diya` icon frame (or optional `college_emblem`) + action; never displays portraits.
class NotFoundStateView extends StatelessWidget {
  const NotFoundStateView({
    this.title = 'Page not found',
    this.message =
        'The requested page or booking could not be found. Return home to continue.',
    this.actionLabel = 'Back home',
    this.onBack,
    this.showEmblem = false,
    super.key,
  });

  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback? onBack;
  final bool showEmblem;

  @override
  Widget build(BuildContext context) {
    return EmptyStateView(
      title: title,
      message: message,
      showDiya: !showEmblem,
      illustration: showEmblem ? const _CollegeEmblemMark() : null,
      actionLabel: onBack == null ? null : actionLabel,
      onAction: onBack,
    );
  }
}

/// Warm gold/amber offline warning banner shown above content when connectivity drops.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({
    this.message = "You're offline. Showing saved details.",
    this.onRetry,
    super.key,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.sm),
      decoration: BoxDecoration(
        color: c.warningSoft,
        border: Border(bottom: BorderSide(color: c.warning)),
      ),
      child: Row(
        children: [
          AppIcon(AppIcons.offline, size: 16, color: c.warningInk),
          SizedBox(width: s.sm),
          Expanded(
            child: Text(
              message,
              style: t.caption.semibold.withColor(c.warningInk),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              child: Text(
                'Retry',
                style: t.caption.semibold.withColor(c.warningInk),
              ),
            ),
        ],
      ),
    );
  }
}
