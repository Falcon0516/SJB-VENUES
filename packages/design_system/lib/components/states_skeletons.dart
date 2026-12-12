import 'package:core/core.dart';
import 'package:design_system/components/buttons.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/motion/shimmer.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';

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

/// Calm empty state with line icon/still-life frame, one clear sentence, and optional action.
class EmptyStateView extends StatefulWidget {
  const EmptyStateView({
    required this.title,
    required this.message,
    this.icon = AppIcons.calendarCheck,
    this.actionLabel,
    this.onAction,
    this.illustration,
    super.key,
  });

  final String title;
  final String message;
  final AppIcons icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? illustration;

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

    return AnimatedOpacity(
      opacity: _visible ? 1 : 0,
      duration: reduce ? Duration.zero : context.motion.hero,
      child: AnimatedSlide(
        offset: _visible || reduce ? Offset.zero : const Offset(0, 0.02),
        duration: reduce ? Duration.zero : context.motion.hero,
        curve: context.motion.curveDecelerate,
        child: Padding(
          padding: EdgeInsets.all(s.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.illustration != null)
                  widget.illustration!
                else
                  Container(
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
                        color: c.brassInk,
                      ),
                    ),
                  ),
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

/// Error state mapped cleanly from [AppFailure] or custom message with retry button.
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
    final effectiveMessage = message ??
        failure?.message ??
        'Please check your connection and try again.';
    return EmptyStateView(
      icon: failure is OfflineFailure ? AppIcons.offline : AppIcons.alert,
      title: failure is ForbiddenFailure ? 'Access restricted' : title,
      message: effectiveMessage,
      actionLabel: onRetry == null ? null : retryLabel,
      onAction: onRetry,
    );
  }
}

/// Forbidden / permission-denied state (required for every screen).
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
    return EmptyStateView(
      icon: AppIcons.lock,
      title: 'Permission required',
      message: message,
      actionLabel: onBack == null ? null : 'Return home',
      onAction: onBack,
    );
  }
}

/// Quiet offline status banner shown above content when connectivity drops.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({
    this.message = 'You are offline. Saved passes and schedules remain available.',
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
        color: c.navy900,
        border: Border(bottom: BorderSide(color: c.brass500)),
      ),
      child: Row(
        children: [
          AppIcon(AppIcons.offline, size: 16, color: c.brass500),
          SizedBox(width: s.sm),
          Expanded(
            child: Text(
              message,
              style: t.caption.withColor(c.onNavy),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              child: Text(
                'Retry',
                style: t.caption.semibold.withColor(c.brass500),
              ),
            ),
        ],
      ),
    );
  }
}
