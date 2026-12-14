import 'package:design_system/theme/component_themes.dart';
import 'package:design_system/tokens/colors.dart';
import 'package:design_system/tokens/elevation.dart';
import 'package:design_system/tokens/motion.dart';
import 'package:design_system/tokens/radii.dart';
import 'package:design_system/tokens/spacing.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';

/// Constructs light and dark [ThemeData] completely configured for The Quiet Atrium.
abstract final class AppTheme {
  static ThemeData light({bool isDesktop = false}) => _build(
        colors: AppColors.light,
        elevation: AppElevation.light,
        isDesktop: isDesktop,
      );

  static ThemeData dark({bool isDesktop = false}) => _build(
        colors: AppColors.dark,
        elevation: AppElevation.dark,
        isDesktop: isDesktop,
      );

  static ThemeData _build({
    required AppColors colors,
    required AppElevation elevation,
    required bool isDesktop,
  }) {
    const spacing = AppSpacing.standard;
    const radii = AppRadii.standard;
    const motion = AppMotion.standard;
    final typography = AppTypography.forScale(
      colors: colors,
      isDesktop: isDesktop,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: colors.brightness,
      colorScheme: AppComponentThemes.colorScheme(colors),
      scaffoldBackgroundColor: colors.ivory50,
      canvasColor: colors.ivory50,
      fontFamily: AppTypography.packagedSansFontFamily,
      fontFamilyFallback: const [
        AppTypography.packagedSerifFontFamily,
        AppTypography.packagedKannadaSansFontFamily,
        AppTypography.packagedKannadaSerifFontFamily,
      ],
      textTheme: typography.toMaterialTextTheme(),
      splashFactory: NoSplash.splashFactory,
      highlightColor: colors.pressedOverlay,
      hoverColor: colors.hoverOverlay,
      focusColor: colors.focusRing.withValues(alpha: 0.14),
      dividerColor: colors.line,
      filledButtonTheme:
          AppComponentThemes.filledButton(colors, typography, spacing, radii),
      outlinedButtonTheme: AppComponentThemes.outlinedButton(
        colors,
        typography,
        spacing,
        radii,
      ),
      textButtonTheme:
          AppComponentThemes.textButton(colors, typography, spacing, radii),
      iconButtonTheme: AppComponentThemes.iconButton(colors, spacing, radii),
      inputDecorationTheme: AppComponentThemes.inputDecoration(
        colors,
        typography,
        spacing,
        radii,
      ),
      chipTheme: AppComponentThemes.chip(colors, typography, spacing, radii),
      tabBarTheme: AppComponentThemes.tabBar(colors, typography),
      dialogTheme: AppComponentThemes.dialog(colors, typography, radii),
      bottomSheetTheme: AppComponentThemes.bottomSheet(colors, radii),
      snackBarTheme: AppComponentThemes.snackBar(colors, typography, radii),
      switchTheme: AppComponentThemes.switchTheme(colors),
      sliderTheme: AppComponentThemes.slider(colors, typography),
      checkboxTheme: AppComponentThemes.checkbox(colors, radii),
      radioTheme: AppComponentThemes.radio(colors),
      datePickerTheme: AppComponentThemes.datePicker(colors, typography, radii),
      tooltipTheme:
          AppComponentThemes.tooltip(colors, typography, spacing, radii),
      scrollbarTheme: AppComponentThemes.scrollbar(colors, radii),
      dividerTheme: AppComponentThemes.divider(colors),
      cardTheme: AppComponentThemes.card(colors, radii),
      pageTransitionsTheme: AppComponentThemes.pageTransitions(motion),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.ivory50,
        foregroundColor: colors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: typography.h2,
      ),
      extensions: [
        colors,
        typography,
        spacing,
        radii,
        elevation,
        motion,
      ],
    );
  }
}

/// Concise typed accessors so feature widgets never hard-code colours, spacing, or typography.
extension DesignSystemContextX on BuildContext {
  AppColors get colors =>
      Theme.of(this).extension<AppColors>() ?? AppColors.light;

  AppTypography get text =>
      Theme.of(this).extension<AppTypography>() ??
      AppTypography.forScale(colors: colors, isDesktop: false);

  AppSpacing get space =>
      Theme.of(this).extension<AppSpacing>() ?? AppSpacing.standard;

  AppRadii get radii =>
      Theme.of(this).extension<AppRadii>() ?? AppRadii.standard;

  AppElevation get elevation =>
      Theme.of(this).extension<AppElevation>() ?? AppElevation.light;

  AppMotion get motion =>
      Theme.of(this).extension<AppMotion>() ?? AppMotion.standard;

  MotionPreferences get motionPrefs => MotionPreferencesScope.of(this);

  bool get isOnDarkSurface => colors.isDark || AppSurfaceScope.of(this);
}

/// Propagates dark-surface contrast context (e.g. inside `PlasterCard` on light mode).
class AppSurfaceScope extends InheritedWidget {
  const AppSurfaceScope({
    required this.onDark,
    required super.child,
    super.key,
  });

  final bool onDark;

  static bool of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppSurfaceScope>();
    return scope?.onDark ?? false;
  }

  @override
  bool updateShouldNotify(AppSurfaceScope oldWidget) =>
      oldWidget.onDark != onDark;
}
