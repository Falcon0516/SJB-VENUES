import 'package:design_system/components/buttons.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';

enum AppToastTone { info, success, warning, danger }

/// Restrained toast helper with optional Undo action (4 s default, 6 s with undo).
abstract final class AppToast {
  static void show(
    BuildContext context, {
    required String message,
    AppToastTone tone = AppToastTone.info,
    String? actionLabel,
    VoidCallback? onAction,
    Duration? duration,
  }) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final icon = switch (tone) {
      AppToastTone.info => AppIcons.info,
      AppToastTone.success => AppIcons.checkCircle,
      AppToastTone.warning => AppIcons.alert,
      AppToastTone.danger => AppIcons.alert,
    };
    final accent = switch (tone) {
      AppToastTone.info => c.saffron400,
      AppToastTone.success => c.success,
      AppToastTone.warning => c.warning,
      AppToastTone.danger => c.danger,
    };

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: duration ?? Duration(seconds: onAction != null ? 6 : 4),
          backgroundColor: c.navy900,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: r.mdBorder,
            side: BorderSide(
              color: c.saffron400.withValues(alpha: 0.35),
            ),
          ),
          content: Row(
            children: [
              AppIcon(icon, size: 18, color: accent),
              SizedBox(width: s.sm),
              Expanded(
                child: Text(
                  message,
                  style: context.text.body.withColor(c.onNavy),
                ),
              ),
            ],
          ),
          action: actionLabel != null && onAction != null
              ? SnackBarAction(
                  label: actionLabel,
                  textColor: c.saffron400,
                  onPressed: onAction,
                )
              : null,
        ),
      );
  }
}

/// Calm editorial modal dialog with warm saffron-cream border and mandatory top-right close button.
class AppDialog extends StatelessWidget {
  const AppDialog({
    required this.title,
    required this.body,
    required this.actions,
    this.icon,
    this.showCloseButton = true,
    this.onClose,
    super.key,
  });

  final String title;
  final Widget body;
  final List<Widget> actions;
  final AppIcons? icon;
  final bool showCloseButton;
  final VoidCallback? onClose;

  static Future<T?> show<T>(
    BuildContext context, {
    required String title,
    required Widget body,
    required List<Widget> actions,
    AppIcons? icon,
    bool showCloseButton = true,
    bool dismissible = true,
    VoidCallback? onClose,
  }) {
    final reduce = context.motionPrefs.reduceMotion;
    final motion = context.motion;
    final c = context.colors;

    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: dismissible,
      barrierLabel: title,
      barrierColor: c.navy950.withValues(alpha: 0.45),
      transitionDuration: reduce ? Duration.zero : motion.base,
      pageBuilder: (_, __, ___) => AppDialog(
        title: title,
        body: body,
        actions: actions,
        icon: icon,
        showCloseButton: showCloseButton,
        onClose: onClose,
      ),
      transitionBuilder: (ctx, animation, secondaryAnimation, child) {
        if (reduce) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: motion.curveEmphasizedDecel,
          reverseCurve: motion.curveEmphasizedAccel,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    final closeButton = AppIconButton(
      icon: AppIcons.close,
      tooltip: 'Close dialog',
      size: 18,
      color: c.ink,
      backgroundColor: c.ivory100,
      borderColor: c.line,
      onPressed: onClose ?? () => Navigator.of(context).maybePop(),
    );

    return Dialog(
      backgroundColor: c.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: r.lgBorder,
        side: BorderSide(
          color: c.isDark ? c.lineOnDark : c.saffron300.withValues(alpha: 0.55),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: EdgeInsets.all(s.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (icon != null) ...[
                Row(
                  children: [
                    AppIcon(icon!, size: 28, color: c.brassInk),
                    const Spacer(),
                    if (showCloseButton) closeButton,
                  ],
                ),
                SizedBox(height: s.sm),
                Text(title, style: t.h2),
              ] else ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(top: s.xs),
                        child: Text(title, style: t.h2),
                      ),
                    ),
                    if (showCloseButton) ...[
                      SizedBox(width: s.sm),
                      closeButton,
                    ],
                  ],
                ),
              ],
              SizedBox(height: s.sm),
              Flexible(child: body),
              if (actions.isNotEmpty) ...[
                SizedBox(height: s.lg),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: s.sm,
                    runSpacing: s.xs,
                    children: actions,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Modal bottom sheet with grab handle, Fraunces heading, and top-right close affordance.
class AppBottomSheet extends StatelessWidget {
  const AppBottomSheet({
    required this.title,
    required this.child,
    this.subtitle,
    this.footer,
    this.showCloseButton = true,
    this.onClose,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? footer;
  final bool showCloseButton;
  final VoidCallback? onClose;

  static Future<T?> show<T>(
    BuildContext context, {
    required String title,
    required Widget child,
    String? subtitle,
    Widget? footer,
    bool showCloseButton = true,
    bool dismissible = true,
    VoidCallback? onClose,
  }) {
    final reduce = context.motionPrefs.reduceMotion;
    final motion = context.motion;
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      isDismissible: dismissible,
      enableDrag: dismissible,
      useSafeArea: true,
      sheetAnimationStyle: AnimationStyle(
        duration: reduce ? Duration.zero : motion.base,
        reverseDuration: reduce ? Duration.zero : motion.fast,
        curve: motion.curveEmphasizedDecel,
        reverseCurve: motion.curveEmphasizedAccel,
      ),
      builder: (_) => AppBottomSheet(
        title: title,
        subtitle: subtitle,
        footer: footer,
        showCloseButton: showCloseButton,
        onClose: onClose,
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(r.lg)),
        border: Border(
          top: BorderSide(
            color:
                c.isDark ? c.lineOnDark : c.saffron300.withValues(alpha: 0.55),
          ),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        s.lg,
        s.sm,
        s.lg,
        s.lg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: c.line,
                borderRadius: r.fullBorder,
              ),
            ),
          ),
          SizedBox(height: s.md),
          Row(
            children: [
              Expanded(child: Text(title, style: t.h2)),
              if (showCloseButton)
                AppIconButton(
                  icon: AppIcons.close,
                  tooltip: 'Close',
                  size: 18,
                  color: c.ink,
                  backgroundColor: c.ivory100,
                  borderColor: c.line,
                  onPressed: onClose ?? () => Navigator.of(context).maybePop(),
                ),
            ],
          ),
          if (subtitle != null) ...[
            SizedBox(height: s.xxs),
            Text(subtitle!, style: t.body.withColor(c.inkMuted)),
          ],
          SizedBox(height: s.md),
          Flexible(child: SingleChildScrollView(child: child)),
          if (footer != null) ...[
            SizedBox(height: s.md),
            footer!,
          ],
        ],
      ),
    );
  }
}

/// Consequence-aware confirmation sheet (file 02 §4.1 rule 3: always say what will happen).
class ConfirmationSheet extends StatelessWidget {
  const ConfirmationSheet({
    required this.title,
    required this.consequenceText,
    required this.confirmLabel,
    required this.onConfirm,
    this.cancelLabel = 'Go back',
    this.destructive = false,
    this.details,
    super.key,
  });

  final String title;
  final String consequenceText;
  final String confirmLabel;
  final VoidCallback onConfirm;
  final String cancelLabel;
  final bool destructive;
  final Widget? details;

  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String consequenceText,
    required String confirmLabel,
    String cancelLabel = 'Go back',
    bool destructive = false,
    Widget? details,
  }) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => ConfirmationSheet(
        title: title,
        consequenceText: consequenceText,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        destructive: destructive,
        details: details,
        onConfirm: () => Navigator.of(ctx).pop(true),
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    return AppBottomSheet(
      title: title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(s.md),
            decoration: BoxDecoration(
              color: destructive ? c.dangerSoft : c.brass100,
              borderRadius: context.radii.mdBorder,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIcon(
                  destructive ? AppIcons.alert : AppIcons.info,
                  size: 18,
                  color: destructive ? c.danger : c.brass500,
                ),
                SizedBox(width: s.sm),
                Expanded(
                  child: Text(consequenceText, style: t.body),
                ),
              ],
            ),
          ),
          if (details != null) ...[
            SizedBox(height: s.md),
            details!,
          ],
          SizedBox(height: s.lg),
          Row(
            children: [
              Expanded(
                child: AppSecondaryButton(
                  label: cancelLabel,
                  onPressed: () => Navigator.of(context).pop(false),
                  expanded: true,
                ),
              ),
              SizedBox(width: s.md),
              Expanded(
                child: destructive
                    ? AppDestructiveButton(
                        label: confirmLabel,
                        onPressed: onConfirm,
                        expanded: true,
                        filled: true,
                      )
                    : AppPrimaryButton(
                        label: confirmLabel,
                        onPressed: onConfirm,
                        expanded: true,
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Right-hand desktop drawer for filters and detail inspection.
class AppSideDrawer extends StatelessWidget {
  const AppSideDrawer({
    required this.title,
    required this.child,
    this.width = 380,
    this.footer,
    super.key,
  });

  final String title;
  final Widget child;
  final double width;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    return Drawer(
      width: width,
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(s.lg, s.md, s.sm, s.md),
              child: Row(
                children: [
                  Expanded(child: Text(title, style: context.text.h2)),
                  AppIconButton(
                    icon: AppIcons.close,
                    tooltip: 'Close panel',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Divider(color: c.line, height: 1),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(s.lg),
                child: child,
              ),
            ),
            if (footer != null) ...[
              Divider(color: c.line, height: 1),
              Padding(padding: EdgeInsets.all(s.lg), child: footer),
            ],
          ],
        ),
      ),
    );
  }
}

/// Design-system styled tooltip wrapper.
class AppTooltip extends StatelessWidget {
  const AppTooltip({
    required this.message,
    required this.child,
    super.key,
  });

  final String message;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: message,
      child: child,
    );
  }
}

/// Modal dialog displayed when an authentication session expires (UIUX §12.2).
/// Never displays Heritage portraits; offers one primary Re-authenticate action.
class SessionExpiredDialog extends StatelessWidget {
  const SessionExpiredDialog({
    required this.onReauthenticate,
    this.title = 'Session expired',
    this.message =
        'For your security, your session has ended. Sign in again to continue.',
    this.actionLabel = 'Re-authenticate',
    super.key,
  });

  final VoidCallback onReauthenticate;
  final String title;
  final String message;
  final String actionLabel;

  static Future<void> show(
    BuildContext context, {
    required VoidCallback onReauthenticate,
    String title = 'Session expired',
    String message =
        'For your security, your session has ended. Sign in again to continue.',
    String actionLabel = 'Re-authenticate',
  }) {
    final reduce = context.motionPrefs.reduceMotion;
    final motion = context.motion;
    final c = context.colors;
    return showGeneralDialog<void>(
      context: context,
      barrierLabel: title,
      barrierColor: c.navy950.withValues(alpha: 0.5),
      transitionDuration: reduce ? Duration.zero : motion.base,
      pageBuilder: (ctx, _, __) => SessionExpiredDialog(
        title: title,
        message: message,
        actionLabel: actionLabel,
        onReauthenticate: () {
          Navigator.of(ctx).pop();
          onReauthenticate();
        },
      ),
      transitionBuilder: (ctx, animation, _, child) {
        if (reduce) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: motion.curveEmphasizedDecel,
          reverseCurve: motion.curveEmphasizedAccel,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;

    return AppDialog(
      title: title,
      icon: AppIcons.lock,
      showCloseButton: false,
      body: Container(
        width: double.infinity,
        padding: EdgeInsets.all(s.md),
        decoration: BoxDecoration(
          color: c.navy900,
          borderRadius: r.mdBorder,
          border: Border.all(color: c.lineOnDark),
        ),
        child: Text(
          message,
          style: t.body.withColor(c.onNavy),
        ),
      ),
      actions: [
        AppPrimaryButton(
          label: actionLabel,
          leadingIcon: AppIcons.lock,
          onPressed: onReauthenticate,
        ),
      ],
    );
  }
}
