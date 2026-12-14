import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/theme/component_themes.dart';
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

/// M9 single diagonal sheen (`360 ms`, `topLeft -> bottomRight`) triggered once on hover-enter or press.
class _SingleSheenOverlay extends StatefulWidget {
  const _SingleSheenOverlay({
    required this.triggerActive,
    required this.enabled,
  });

  final bool triggerActive;
  final bool enabled;

  @override
  State<_SingleSheenOverlay> createState() => _SingleSheenOverlayState();
}

class _SingleSheenOverlayState extends State<_SingleSheenOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );

  @override
  void didUpdateWidget(covariant _SingleSheenOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled || context.motionPrefs.disableSheen) {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      _controller.value = 0;
      return;
    }
    if (!oldWidget.triggerActive && widget.triggerActive) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || context.motionPrefs.disableSheen) {
      return const SizedBox.shrink();
    }
    return RepaintBoundary(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            if (_controller.status == AnimationStatus.dismissed ||
                _controller.value == 0 ||
                _controller.value == 1) {
              return const SizedBox.shrink();
            }
            final t = context.motion.curveEmphasizedDecel
                .transform(_controller.value);
            final sweep = -1.4 + (t * 2.8);
            return DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment(sweep - 0.55, -1),
                  end: Alignment(sweep + 0.55, 1),
                  colors: [
                    Colors.white.withValues(alpha: 0),
                    Colors.white.withValues(alpha: 0.22),
                    Colors.white.withValues(alpha: 0),
                  ],
                  stops: const [0.0, 0.5, 1.0],
                ),
              ),
            );
          },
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

/// Primary Saffron CTA button (`gradKesariCTA` gradient fill + M9 single diagonal sheen + focus ring),
/// or high-contrast ivory when [inverted] on dark surfaces.
class AppPrimaryButton extends StatefulWidget {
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
  State<AppPrimaryButton> createState() => _AppPrimaryButtonState();
}

class _AppPrimaryButtonState extends State<AppPrimaryButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final enabled = widget.onPressed != null && !widget.isLoading;
    final fg = widget.inverted ? c.navy950 : c.primaryButtonText;
    final effectiveFg =
        enabled ? fg : fg.withValues(alpha: AppColors.disabledOpacity);

    return _PressableButtonShell(
      onPressed: widget.onPressed,
      isLoading: widget.isLoading,
      builder: (context, {required hovered, required pressed}) {
        final decoration = widget.inverted
            ? BoxDecoration(
                color: !enabled
                    ? c.onNavy.withValues(alpha: AppColors.disabledOpacity)
                    : (hovered ? c.onNavyMuted : c.onNavy),
                borderRadius: r.mdBorder,
              )
            : AppGradientButtonStyle.decoration(
                c,
                r,
                hovered: hovered && enabled,
                disabled: !enabled,
              );

        final button = FilledButton(
          onPressed: widget.isLoading ? null : widget.onPressed,
          onFocusChange: (focused) => setState(() => _focused = focused),
          style: FilledButton.styleFrom(
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            foregroundColor: fg,
            disabledForegroundColor:
                fg.withValues(alpha: AppColors.disabledOpacity),
            overlayColor: widget.inverted
                ? c.navy950.withValues(alpha: AppColors.pressedOpacity)
                : Colors.white.withValues(alpha: AppColors.pressedOpacity),
            elevation: 0,
            minimumSize: Size(
              widget.expanded ? double.infinity : s.minTouchTarget,
              s.buttonHeight,
            ),
            shape: RoundedRectangleBorder(borderRadius: r.mdBorder),
            textStyle: context.text.body.semibold,
          ),
          child: _ButtonContent(
            label: widget.label,
            color: effectiveFg,
            isLoading: widget.isLoading,
            leadingIcon: widget.leadingIcon,
            trailingIcon: widget.trailingIcon,
          ),
        );

        final decorated = AnimatedContainer(
          duration: context.motionPrefs.reduceMotion
              ? Duration.zero
              : context.motion.instant,
          decoration: BoxDecoration(
            borderRadius: r.mdBorder,
            border: _focused && enabled
                ? Border.all(color: c.focusRing, width: 2)
                : null,
          ),
          child: ClipRRect(
            borderRadius: r.mdBorder,
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                Positioned.fill(
                  child: DecoratedBox(decoration: decoration),
                ),
                button,
                if (!widget.inverted)
                  Positioned.fill(
                    child: _SingleSheenOverlay(
                      triggerActive: hovered || pressed,
                      enabled: enabled,
                    ),
                  ),
              ],
            ),
          ),
        );

        return widget.expanded
            ? SizedBox(width: double.infinity, child: decorated)
            : decorated;
      },
    );
  }
}

/// Secondary 1.2 px saffron-outlined button with warm saffron100 hover wash.
class AppSecondaryButton extends StatefulWidget {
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
  State<AppSecondaryButton> createState() => _AppSecondaryButtonState();
}

class _AppSecondaryButtonState extends State<AppSecondaryButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final enabled = widget.onPressed != null && !widget.isLoading;
    final fg = c.saffronInk;
    final outlineColor = !enabled
        ? c.line
        : (_focused ? c.focusRing : (c.isDark ? c.saffron400 : c.saffronInk));

    return _PressableButtonShell(
      onPressed: widget.onPressed,
      isLoading: widget.isLoading,
      builder: (context, {required hovered, required pressed}) {
        final button = OutlinedButton(
          onPressed: widget.isLoading ? null : widget.onPressed,
          onFocusChange: (focused) => setState(() => _focused = focused),
          style: OutlinedButton.styleFrom(
            foregroundColor: fg,
            disabledForegroundColor:
                fg.withValues(alpha: AppColors.disabledOpacity),
            backgroundColor: hovered && enabled
                ? c.saffron100.withValues(alpha: c.isDark ? 0.55 : 0.72)
                : Colors.transparent,
            side: BorderSide(
              color: outlineColor,
              width: _focused && enabled ? 2.0 : 1.2,
            ),
            minimumSize: Size(
              widget.expanded ? double.infinity : s.minTouchTarget,
              s.buttonHeight,
            ),
            shape: RoundedRectangleBorder(borderRadius: r.mdBorder),
            textStyle: context.text.body.semibold,
          ),
          child: _ButtonContent(
            label: widget.label,
            color:
                enabled ? fg : fg.withValues(alpha: AppColors.disabledOpacity),
            isLoading: widget.isLoading,
            leadingIcon: widget.leadingIcon,
            trailingIcon: widget.trailingIcon,
          ),
        );
        return widget.expanded
            ? SizedBox(width: double.infinity, child: button)
            : button;
      },
    );
  }
}

/// Text button with subtle saffron underline on web/desktop hover.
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
    final fg = color ?? (c.isDark ? c.saffron400 : c.royal);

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
              decoration: hovered && onPressed != null
                  ? TextDecoration.underline
                  : null,
              decorationColor: c.saffron400,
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
              : (hovered && onPressed != null
                  ? c.dangerSoft
                  : Colors.transparent),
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
        return expanded
            ? SizedBox(width: double.infinity, child: button)
            : button;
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
                style:
                    context.text.caption.tabular.withColor(c.navy950).copyWith(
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
