import 'package:animations/animations.dart';
import 'package:design_system/tokens/colors.dart';
import 'package:design_system/tokens/motion.dart';
import 'package:design_system/tokens/radii.dart';
import 'package:design_system/tokens/spacing.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Shared gradient decoration and style helper for primary Saffron CTA buttons.
abstract final class AppGradientButtonStyle {
  static Gradient gradient(
    AppColors c, {
    bool hovered = false,
    bool disabled = false,
  }) {
    if (disabled) {
      return LinearGradient(
        colors: [
          c.primaryButtonFill.withValues(alpha: AppColors.disabledOpacity),
          c.primaryButtonFill.withValues(alpha: AppColors.disabledOpacity),
        ],
      );
    }
    if (c.isDark) {
      final alpha = hovered ? 0.96 : 0.85;
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          c.saffron400.withValues(alpha: alpha),
          c.saffron500.withValues(alpha: alpha),
        ],
      );
    }
    if (hovered) {
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [c.saffron700, c.saffron700],
      );
    }
    return AppColors.gradKesariCTA;
  }

  static BoxDecoration decoration(
    AppColors c,
    AppRadii r, {
    bool hovered = false,
    bool disabled = false,
  }) {
    return BoxDecoration(
      gradient: gradient(c, hovered: hovered, disabled: disabled),
      borderRadius: r.mdBorder,
    );
  }

  static ButtonStyle buttonStyle(
    AppColors c,
    AppTypography t,
    AppSpacing s,
    AppRadii r,
  ) {
    return FilledButton.styleFrom(
      backgroundColor: c.primaryButtonFill,
      foregroundColor: c.primaryButtonText,
      disabledBackgroundColor:
          c.primaryButtonFill.withValues(alpha: AppColors.disabledOpacity),
      disabledForegroundColor:
          c.primaryButtonText.withValues(alpha: AppColors.disabledOpacity),
      minimumSize: Size(s.minTouchTarget, s.buttonHeight),
      padding: EdgeInsets.symmetric(horizontal: s.lg, vertical: s.sm),
      shape: RoundedRectangleBorder(borderRadius: r.mdBorder),
      textStyle: t.body.semibold,
      elevation: 0,
    );
  }
}

/// Builds complete Material component themes so zero generic Material look leaks through.
abstract final class AppComponentThemes {
  static ColorScheme colorScheme(AppColors c) {
    return ColorScheme(
      brightness: c.brightness,
      primary: c.primaryButtonFill,
      onPrimary: c.primaryButtonText,
      primaryContainer: c.navy700,
      onPrimaryContainer: c.onNavy,
      secondary: c.saffron400,
      onSecondary: c.navy950,
      secondaryContainer: c.saffron100,
      onSecondaryContainer: c.ink,
      tertiary: c.info,
      onTertiary: c.onNavy,
      error: c.danger,
      onError: c.onNavy,
      errorContainer: c.dangerSoft,
      onErrorContainer: c.danger,
      surface: c.surface,
      onSurface: c.ink,
      surfaceContainerLowest: c.ivory50,
      surfaceContainerLow: c.ivory100,
      surfaceContainer: c.surface,
      surfaceContainerHigh: c.surfaceRaised,
      surfaceContainerHighest: c.ivory100,
      onSurfaceVariant: c.inkMuted,
      outline: c.line,
      outlineVariant: c.line,
      shadow: c.navy950,
      scrim: c.navy950,
      inverseSurface: c.navy900,
      onInverseSurface: c.onNavy,
      inversePrimary: c.saffron400,
    );
  }

  static FilledButtonThemeData filledButton(
    AppColors c,
    AppTypography t,
    AppSpacing s,
    AppRadii r,
  ) {
    return FilledButtonThemeData(
      style: AppGradientButtonStyle.buttonStyle(c, t, s, r),
    );
  }

  static OutlinedButtonThemeData outlinedButton(
    AppColors c,
    AppTypography t,
    AppSpacing s,
    AppRadii r,
  ) {
    return OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.saffronInk,
        disabledForegroundColor:
            c.saffronInk.withValues(alpha: AppColors.disabledOpacity),
        overlayColor: c.saffron100.withValues(alpha: 0.6),
        side: BorderSide(color: c.isDark ? c.saffron400 : c.saffron600),
        minimumSize: Size(s.minTouchTarget, s.buttonHeight),
        padding: EdgeInsets.symmetric(horizontal: s.lg, vertical: s.sm),
        shape: RoundedRectangleBorder(borderRadius: r.mdBorder),
        textStyle: t.body.semibold,
      ),
    );
  }

  static TextButtonThemeData textButton(
    AppColors c,
    AppTypography t,
    AppSpacing s,
    AppRadii r,
  ) {
    return TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.royal,
        disabledForegroundColor:
            c.royal.withValues(alpha: AppColors.disabledOpacity),
        minimumSize: Size(s.minTouchTarget, s.minTouchTarget),
        padding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.xs),
        shape: RoundedRectangleBorder(borderRadius: r.smBorder),
        textStyle: t.body.semibold,
      ),
    );
  }

  static IconButtonThemeData iconButton(
    AppColors c,
    AppSpacing s,
    AppRadii r,
  ) {
    return IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: c.ink,
        minimumSize: Size(s.minTouchTarget, s.minTouchTarget),
        shape: RoundedRectangleBorder(borderRadius: r.fullBorder),
      ),
    );
  }

  static InputDecorationTheme inputDecoration(
    AppColors c,
    AppTypography t,
    AppSpacing s,
    AppRadii r,
  ) {
    final baseBorder = OutlineInputBorder(
      borderRadius: r.smBorder,
      borderSide: BorderSide(color: c.line),
    );
    final focusedBorder = OutlineInputBorder(
      borderRadius: r.smBorder,
      borderSide: BorderSide(color: c.focusRing, width: 2),
    );
    final errorBorder = OutlineInputBorder(
      borderRadius: r.smBorder,
      borderSide: BorderSide(color: c.danger, width: 1.5),
    );
    return InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      contentPadding: EdgeInsets.symmetric(horizontal: s.md, vertical: s.sm),
      constraints: BoxConstraints(minHeight: s.inputHeight),
      hintStyle: t.body.withColor(c.inkMuted),
      labelStyle: t.body.withColor(c.inkMuted),
      floatingLabelStyle: t.caption.withColor(c.focusRing),
      errorStyle: t.caption.withColor(c.danger),
      border: baseBorder,
      enabledBorder: baseBorder,
      focusedBorder: focusedBorder,
      errorBorder: errorBorder,
      focusedErrorBorder: errorBorder,
      disabledBorder: OutlineInputBorder(
        borderRadius: r.smBorder,
        borderSide: BorderSide(
          color: c.line.withValues(alpha: AppColors.disabledOpacity),
        ),
      ),
    );
  }

  static ChipThemeData chip(
    AppColors c,
    AppTypography t,
    AppSpacing s,
    AppRadii r,
  ) {
    return ChipThemeData(
      backgroundColor: c.surface,
      selectedColor: c.navy900,
      disabledColor: c.ivory100,
      padding: EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xs),
      labelStyle: t.body.medium,
      secondaryLabelStyle: t.body.medium.withColor(c.onNavy),
      side: BorderSide(color: c.line),
      shape: RoundedRectangleBorder(borderRadius: r.smBorder),
      showCheckmark: false,
    );
  }

  static TabBarThemeData tabBar(AppColors c, AppTypography t) {
    return TabBarThemeData(
      labelColor: c.ink,
      unselectedLabelColor: c.inkMuted,
      labelStyle: t.body.semibold,
      unselectedLabelStyle: t.body.medium,
      indicatorColor: c.saffron400,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: c.line,
    );
  }

  static DialogThemeData dialog(
    AppColors c,
    AppTypography t,
    AppRadii r,
  ) {
    return DialogThemeData(
      backgroundColor: c.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: r.lgBorder),
      titleTextStyle: t.h2,
      contentTextStyle: t.body,
      elevation: 0,
    );
  }

  static BottomSheetThemeData bottomSheet(
    AppColors c,
    AppRadii r,
  ) {
    return BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(r.lg)),
      ),
      elevation: 0,
      showDragHandle: false,
    );
  }

  static SnackBarThemeData snackBar(
    AppColors c,
    AppTypography t,
    AppRadii r,
  ) {
    return SnackBarThemeData(
      backgroundColor: c.navy900,
      contentTextStyle: t.body.withColor(c.onNavy),
      actionTextColor: c.saffron400,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: r.mdBorder),
      elevation: 0,
    );
  }

  static SwitchThemeData switchTheme(AppColors c) {
    return SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return c.inkMuted.withValues(alpha: AppColors.disabledOpacity);
        }
        if (states.contains(WidgetState.selected)) {
          return c.isDark ? c.navy950 : c.ivory50;
        }
        return c.inkMuted;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return c.isDark ? c.saffron400 : c.saffron600;
        }
        return c.ivory100;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.transparent;
        return c.lineStrong;
      }),
    );
  }

  static SliderThemeData slider(AppColors c, AppTypography t) {
    return SliderThemeData(
      activeTrackColor: c.isDark ? c.saffron400 : c.saffron600,
      inactiveTrackColor: c.line,
      thumbColor: c.saffron400,
      overlayColor: c.saffron400.withValues(alpha: 0.14),
      valueIndicatorColor: c.navy900,
      valueIndicatorTextStyle: t.caption.tabular.withColor(c.onNavy),
      trackHeight: 4,
    );
  }

  static CheckboxThemeData checkbox(AppColors c, AppRadii r) {
    return CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return c.isDark ? c.saffron400 : c.saffron600;
        }
        return Colors.transparent;
      }),
      checkColor: WidgetStatePropertyAll(c.primaryButtonText),
      side: BorderSide(color: c.line, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    );
  }

  static RadioThemeData radio(AppColors c) {
    return RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return c.isDark ? c.saffron400 : c.saffron600;
        }
        return c.inkMuted;
      }),
    );
  }

  static DatePickerThemeData datePicker(
    AppColors c,
    AppTypography t,
    AppRadii r,
  ) {
    return DatePickerThemeData(
      backgroundColor: c.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: c.navy900,
      headerForegroundColor: c.onNavy,
      headerHeadlineStyle: t.h2.withColor(c.onNavy),
      weekdayStyle: t.caption,
      dayStyle: t.body.tabular,
      rangeSelectionBackgroundColor: c.saffron100,
      todayBorder: BorderSide(color: c.saffron500),
      todayForegroundColor: WidgetStatePropertyAll(c.saffronInk),
      shape: RoundedRectangleBorder(borderRadius: r.lgBorder),
    );
  }

  static TooltipThemeData tooltip(
    AppColors c,
    AppTypography t,
    AppSpacing s,
    AppRadii r,
  ) {
    return TooltipThemeData(
      decoration: BoxDecoration(
        color: c.navy900,
        borderRadius: r.smBorder,
        border: Border.all(color: c.lineOnDark),
      ),
      textStyle: t.caption.withColor(c.onNavy),
      padding: EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xs),
    );
  }

  static ScrollbarThemeData scrollbar(AppColors c, AppRadii r) {
    return ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(c.inkMuted.withValues(alpha: 0.32)),
      radius: Radius.circular(r.full),
      thickness: const WidgetStatePropertyAll(6),
    );
  }

  static DividerThemeData divider(AppColors c) {
    return DividerThemeData(
      color: c.line,
      thickness: 1,
      space: 1,
    );
  }

  static CardThemeData card(AppColors c, AppRadii r) {
    return CardThemeData(
      color: c.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: r.mdBorder,
        side: BorderSide(color: c.line),
      ),
    );
  }

  static PageTransitionsTheme pageTransitions(AppMotion motion) {
    return const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: SharedAxisPageTransitionsBuilder(
          transitionType: SharedAxisTransitionType.horizontal,
        ),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: FadeThroughPageTransitionsBuilder(),
        TargetPlatform.linux: FadeThroughPageTransitionsBuilder(),
        TargetPlatform.windows: FadeThroughPageTransitionsBuilder(),
      },
    );
  }
}
