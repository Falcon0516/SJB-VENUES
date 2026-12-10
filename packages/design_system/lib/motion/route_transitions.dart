import 'package:animations/animations.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:flutter/widgets.dart';

/// Shared-axis route builder respecting reduced-motion preferences.
class SharedAxisRoute<T> extends PageRouteBuilder<T> {
  SharedAxisRoute({
    required WidgetBuilder builder,
    SharedAxisTransitionType transitionType =
        SharedAxisTransitionType.horizontal,
    super.settings,
  }) : super(
          transitionDuration: const Duration(milliseconds: 300),
          reverseTransitionDuration: const Duration(milliseconds: 260),
          pageBuilder: (context, animation, secondaryAnimation) =>
              builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            if (context.motionPrefs.reduceMotion) {
              return FadeTransition(opacity: animation, child: child);
            }
            return SharedAxisTransition(
              animation: animation,
              secondaryAnimation: secondaryAnimation,
              transitionType: transitionType,
              child: child,
            );
          },
        );
}

/// Container-transform-style route for venue card -> detail hero transitions.
class ContainerTransformRoute<T> extends PageRouteBuilder<T> {
  ContainerTransformRoute({
    required WidgetBuilder builder,
    super.settings,
  }) : super(
          transitionDuration: const Duration(milliseconds: 420),
          reverseTransitionDuration: const Duration(milliseconds: 340),
          pageBuilder: (context, animation, secondaryAnimation) =>
              builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            if (context.motionPrefs.reduceMotion) {
              return FadeTransition(opacity: animation, child: child);
            }
            return FadeThroughTransition(
              animation: animation,
              secondaryAnimation: secondaryAnimation,
              child: child,
            );
          },
        );
}
