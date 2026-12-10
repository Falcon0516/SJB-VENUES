import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/widgets.dart';

enum TimelineStepStatus { completed, active, upcoming, error }

@immutable
class TimelineStepData {
  const TimelineStepData({
    required this.title,
    required this.status,
    this.subtitle,
    this.timestamp,
  });

  final String title;
  final String? subtitle;
  final String? timestamp;
  final TimelineStepStatus status;
}

/// Vertical booking/approval status timeline with animated fill line and gentle active pulse.
class TimelineProgress extends StatefulWidget {
  const TimelineProgress({
    required this.steps,
    super.key,
  });

  final List<TimelineStepData> steps;

  @override
  State<TimelineProgress> createState() => _TimelineProgressState();
}

class _TimelineProgressState extends State<TimelineProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  bool get _hasActiveStep =>
      widget.steps.any((step) => step.status == TimelineStepStatus.active);

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  @override
  void didUpdateWidget(covariant TimelineProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
  }

  void _syncPulse() {
    final shouldAnimate = !context.motionPrefs.disableLoops && _hasActiveStep;
    if (shouldAnimate) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat(reverse: true);
      }
    } else if (_pulseController.isAnimating) {
      _pulseController.stop();
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final disableLoops = context.motionPrefs.disableLoops;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < widget.steps.length; i++)
          _TimelineRow(
            step: widget.steps[i],
            isLast: i == widget.steps.length - 1,
            pulse: disableLoops ? kAlwaysCompleteAnimation : _pulseController,
            t: t,
          ),
      ],
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.step,
    required this.isLast,
    required this.pulse,
    required this.t,
  });

  final TimelineStepData step;
  final bool isLast;
  final Animation<double> pulse;
  final AppTypography t;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dotColor = switch (step.status) {
      TimelineStepStatus.completed => colors.success,
      TimelineStepStatus.active => colors.brass500,
      TimelineStepStatus.error => colors.danger,
      TimelineStepStatus.upcoming => colors.line,
    };

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                const SizedBox(height: 4),
                if (step.status == TimelineStepStatus.active)
                  AnimatedBuilder(
                    animation: pulse,
                    builder: (context, _) {
                      final scale = 1.0 + (pulse.value * 0.16);
                      return Transform.scale(
                        scale: scale,
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colors.brass500,
                            border: Border.all(
                              color: colors.brass100,
                              width: 2.5,
                            ),
                          ),
                        ),
                      );
                    },
                  )
                else
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: step.status == TimelineStepStatus.upcoming
                          ? colors.surface
                          : dotColor,
                      border: Border.all(
                        color: dotColor,
                        width: 1.5,
                      ),
                    ),
                  ),
                if (!isLast)
                  Expanded(
                    child: AnimatedContainer(
                      duration: context.motion.base,
                      width: 1.5,
                      margin: EdgeInsets.symmetric(vertical: context.space.xxs),
                      color: step.status == TimelineStepStatus.completed
                          ? colors.success
                          : colors.line,
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(width: context.space.sm),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : context.space.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          step.title,
                          style: step.status == TimelineStepStatus.upcoming
                              ? t.body.withColor(colors.inkMuted)
                              : t.body.semibold,
                        ),
                      ),
                      if (step.timestamp != null)
                        Text(
                          step.timestamp!,
                          style: t.caption.tabular,
                        ),
                    ],
                  ),
                  if (step.subtitle != null) ...[
                    SizedBox(height: context.space.xxs),
                    Text(
                      step.subtitle!,
                      style: t.caption,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
