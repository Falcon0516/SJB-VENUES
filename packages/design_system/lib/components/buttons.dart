import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/colors.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';

/// Shared press-scale wrapper (0.98 on press over 90 ms) with accessible focus & min 48 px touch target.
class _PressableButtonShell extends StatefulWidget {
  const _PressableButtonShell({
    required this.onPressed,
    required this.isLoading,
    required this.builder,
  });

  final VoidCallback? onPressed;
  final bool isLoading;
  final Widget Function(
    BuildContext context, {
    required bool hovered,
    required bool pressed,
  }) builder;

  @override
  State<_PressableButtonShell> createState() => _PressableButtonShellState();
}

class _PressableButtonShellState extends State<_PressableButtonShell> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.isLoading;
    final reduce = context.motionPrefs.reduceMotion;

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: Listener(
        onPointerDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: (!reduce && _pressed && enabled) ? 0.98 : 1.0,
          duration: context.motion.instant,
          curve: context.motion.curveStandard,
          child: widget.builder(
            context,
            hovered: _hovered,
            pressed: _pressed,
          ),
        ),
      ),
    );
  }
}

class _ButtonContent extends StatelessWidget {
  const _ButtonContent({
    required this.label,
    required this.color,
    required this.isLoading,
    this.leadingIcon,
    this.trailingIcon,
  });

  final String label;
  final Color color;
  final bool isLoading;
  final AppIcons? leadingIcon;
  final AppIcons? trailingIcon;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    if (isLoading) {
      return SizedBox(
        height: 18,
        width: 18,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(color),
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (leadingIcon != null) ...[
          AppIcon(leadingIcon!, size: 18, color: color),
          SizedBox(width: s.xs),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (trailingIcon != null) ...[
          SizedBox(width: s.xs),
          AppIcon(trailingIcon!, size: 18, color: color),
        ],
      ],
    );
  }
}

/// Primary navy (or ivory when inverted on dark header) CTA button.
class AppPrimaryButton extends StatelessWidget {
  const AppPrimaryButton({
    required this.label,
    required this.onPressed,
    this.leadingIcon,
    this.trailingIcon,
    this.isLoading = false,
    this.expanded = false,
    this.inverted = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppIcons? leadingIcon;
  final AppIcons? trailingIcon;
  final bool isLoading;
  final bool expanded;
  final bool inverted;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final fill = inverted ? c.onNavy : c.primaryButtonFill;
    final hoverFill = inverted ? c.onNavyMuted : c.navy700;
    final fg = inverted ? c.navy950 : c.primaryButtonText;

    return _PressableButtonShell(
      onPressed: onPressed,
      isLoading: isLoading,
      builder: (context, {required hovered, required pressed}) {
        final button = FilledButton(
          onPressed: isLoading ? null : onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: hovered && onPressed != null ? hoverFill : fill,
            foregroundColor: fg,
            disabledBackgroundColor:
                fill.withValues(alpha: AppColors.disabledOpacity),
            disabledForegroundColor:
                fg.withValues(alpha: AppColors.disabledOpacity),
            minimumSize: Size(
              expanded ? double.infinity : s.minTouchTarget,
              s.buttonHeight,
            ),
            shape: RoundedRectangleBorder(borderRadius: r.mdBorder),
            textStyle: context.text.body.semibold,
          ),
          child: _ButtonContent(
            label: label,
            color: onPressed == null
                ? fg.withValues(alpha: AppColors.disabledOpacity)
                : fg,
            isLoading: isLoading,
            leadingIcon: leadingIcon,
            trailingIcon: trailingIcon,
          ),
        );
        return expanded ? SizedBox(width: double.infinity, child: button) : button;
      },
    );
  }
}

/// Secondary 1 px outlined button.
class AppSecondaryButton extends StatelessWidget {
  const AppSecondaryButton({
    required this.label,
    required this.onPressed,
    this.leadingIcon,
    this.trailingIcon,
    this.isLoading = false,
    this.expanded = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppIcons? leadingIcon;
  final AppIcons? trailingIcon;
  final bool isLoading;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final fg = c.ink;

    return _PressableButtonShell(
      onPressed: onPressed,
      isLoading: isLoading,
      builder: (context, {required hovered, required pressed}) {
        final button = OutlinedButton(
          onPressed: isLoading ? null : onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: fg,
            disabledForegroundColor:
                fg.withValues(alpha: AppColors.disabledOpacity),
            backgroundColor: hovered && onPressed != null
                ? c.hoverOverlay
                : Colors.transparent,
            side: BorderSide(
              color: onPressed == null
                  ? c.line
                  : (c.isDark ? c.lineOnDark : c.navy900),
            ),
            minimumSize: Size(
              expanded ? double.infinity : s.minTouchTarget,
              s.buttonHeight,
            ),
            shape: RoundedRectangleBorder(borderRadius: r.mdBorder),
            textStyle: context.text.body.semibold,
          ),
          child: _ButtonContent(
            label: label,
            color: onPressed == null
                ? fg.withValues(alpha: AppColors.disabledOpacity)
                : fg,
            isLoading: isLoading,
            leadingIcon: leadingIcon,
            trailingIcon: trailingIcon,
          ),
        );
        return expanded ? SizedBox(width: double.infinity, child: button) : button;
      },
    );
  }
}

/// Text button with subtle brass underline on web/desktop hover.
class AppTextButton extends StatelessWidget {
  const AppTextButton({
    required this.label,
    required this.onPressed,
    this.leadingIcon,
    this.trailingIcon,
    this.isLoading = false,
    this.color,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppIcons? leadingIcon;
  final AppIcons? trailingIcon;
  final bool isLoading;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final fg = color ?? (c.isDark ? c.brass500 : c.navy900);

    return _PressableButtonShell(
      onPressed: onPressed,
      isLoading: isLoading,
      builder: (context, {required hovered, required pressed}) {
        return TextButton(
          onPressed: isLoading ? null : onPressed,
          style: TextButton.styleFrom(
            foregroundColor: fg,
            disabledForegroundColor:
                fg.withValues(alpha: AppColors.disabledOpacity),
            minimumSize: Size(s.minTouchTarget, s.minTouchTarget),
            textStyle: context.text.body.semibold.copyWith(
              decoration:
                  hovered && onPressed != null ? TextDecoration.underline : null,
              decorationColor: c.brass500,
              decorationThickness: 1.5,
            ),
          ),
          child: _ButtonContent(
            label: label,
            color: onPressed == null
                ? fg.withValues(alpha: AppColors.disabledOpacity)
                : fg,
            isLoading: isLoading,
            leadingIcon: leadingIcon,
            trailingIcon: trailingIcon,
          ),
        );
      },
    );
  }
}

/// Outlined destructive button (used for Reject, Cancel booking, Delete).
class AppDestructiveButton extends StatelessWidget {
  const AppDestructiveButton({
    required this.label,
    required this.onPressed,
    this.leadingIcon,
    this.isLoading = false,
    this.expanded = false,
    this.filled = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppIcons? leadingIcon;
  final bool isLoading;
  final bool expanded;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final fg = filled ? c.onNavy : c.danger;

    return _PressableButtonShell(
      onPressed: onPressed,
      isLoading: isLoading,
      builder: (context, {required hovered, required pressed}) {
        final style = OutlinedButton.styleFrom(
          foregroundColor: fg,
          backgroundColor: filled
              ? c.danger
              : (hovered && onPressed != null ? c.dangerSoft : Colors.transparent),
          side: filled ? BorderSide.none : BorderSide(color: c.danger),
          minimumSize: Size(
            expanded ? double.infinity : s.minTouchTarget,
            s.buttonHeight,
          ),
          shape: RoundedRectangleBorder(borderRadius: r.mdBorder),
          textStyle: context.text.body.semibold,
        );
        final button = OutlinedButton(
          onPressed: isLoading ? null : onPressed,
          style: style,
          child: _ButtonContent(
            label: label,
            color: fg,
            isLoading: isLoading,
            leadingIcon: leadingIcon,
          ),
        );
        return expanded ? SizedBox(width: double.infinity, child: button) : button;
      },
    );
  }
}

/// Circular outline icon button enforcing 48 px minimum touch target.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.color,
    this.backgroundColor,
    this.borderColor,
    this.badgeCount,
    this.size = 20,
    super.key,
  });

  final AppIcons icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final Color? color;
  final Color? backgroundColor;
  final Color? borderColor;
  final int? badgeCount;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final effectiveColor = color ?? c.ink;

    Widget btn = IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        minimumSize: Size(s.minTouchTarget, s.minTouchTarget),
        backgroundColor: backgroundColor,
        side: borderColor == null ? null : BorderSide(color: borderColor!),
      ),
      icon: AppIcon(
        icon,
        size: size,
        color: onPressed == null
            ? effectiveColor.withValues(alpha: AppColors.disabledOpacity)
            : effectiveColor,
        semanticLabel: tooltip,
      ),
    );

    if (badgeCount != null && badgeCount! > 0) {
      btn = Stack(
        clipBehavior: Clip.none,
        children: [
          btn,
          Positioned(
            right: 6,
            top: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: c.brass500,
                borderRadius: context.radii.fullBorder,
              ),
              child: Text(
                badgeCount! > 99 ? '99+' : '$badgeCount',
                style: context.text.caption.tabular.withColor(c.navy950).copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
          ),
        ],
      );
    }

    return btn;
  }
}
