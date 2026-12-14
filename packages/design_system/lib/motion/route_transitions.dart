import 'package:animations/animations.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/colors.dart';
import 'package:flutter/scheduler.dart';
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

/// Coordinates M12 [TopNavProgressHairline] sweeps across route changes.
class TopNavProgressController extends ChangeNotifier {
  int _generation = 0;
  bool _disposed = false;

  int get generation => _generation;

  /// Triggers a 3 px saffron sweep across the top chrome.
  void trigger() {
    if (_disposed) return;
    _generation++;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) notifyListeners();
      });
    } else {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// [NavigatorObserver] compatible with `MaterialApp` and `GoRouter.observers`.
class AppNavigationProgressObserver extends NavigatorObserver {
  AppNavigationProgressObserver(this.controller);

  final TopNavProgressController controller;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) controller.trigger();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) controller.trigger();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) controller.trigger();
  }
}

/// 3 px `gradKesari` top progress hairline that sweeps during route navigation (M12).
///
/// Functional feedback (≤ 420 ms), so it remains responsive under Reduce Motion.
class TopNavProgressHairline extends StatefulWidget {
  const TopNavProgressHairline({
    required this.controller,
    this.height = 3.0,
    super.key,
  });

  final TopNavProgressController controller;
  final double height;

  @override
  State<TopNavProgressHairline> createState() => _TopNavProgressHairlineState();
}

class _TopNavProgressHairlineState extends State<TopNavProgressHairline>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );
  int _lastGen = 0;

  @override
  void initState() {
    super.initState();
    _lastGen = widget.controller.generation;
    widget.controller.addListener(_onRouteChange);
  }

  @override
  void didUpdateWidget(covariant TopNavProgressHairline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onRouteChange);
      _lastGen = widget.controller.generation;
      widget.controller.addListener(_onRouteChange);
    }
  }

  void _onRouteChange() {
    if (!mounted || widget.controller.generation == _lastGen) return;
    _lastGen = widget.controller.generation;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _anim.forward(from: 0);
      });
    } else {
      _anim.forward(from: 0);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onRouteChange);
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _anim,
        builder: (context, _) {
          if (_anim.isDismissed || _anim.isCompleted) {
            return SizedBox(height: widget.height);
          }
          final t = context.motion.curveEmphasizedDecel.transform(_anim.value);
          final opacity = _anim.value > 0.8
              ? (1 - (_anim.value - 0.8) / 0.2).clamp(0.0, 1.0)
              : 1.0;
          return SizedBox(
            height: widget.height,
            child: Opacity(
              opacity: opacity,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: t.clamp(0.0, 1.0),
                child: const DecoratedBox(
                  decoration: BoxDecoration(gradient: AppColors.gradKesari),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
