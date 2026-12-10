import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/motion/flip_counter.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';

@immutable
class BookingStepItem {
  const BookingStepItem({
    required this.title,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
}

/// Numbered booking stepper (1 Slot, 2 Add-ons, 3 Details, 4 Review).
/// Completed steps display a brass check; current step is navy; upcoming are hairline outlined.
class BookingStepper extends StatelessWidget {
  const BookingStepper({
    required this.steps,
    required this.currentIndex,
    this.onStepTap,
    super.key,
  });

  final List<BookingStepItem> steps;
  final int currentIndex;
  final ValueChanged<int>? onStepTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return Row(
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          Expanded(
            child: InkWell(
              onTap: onStepTap != null && i <= currentIndex
                  ? () => onStepTap!(i)
                  : null,
              borderRadius: context.radii.smBorder,
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: s.xs),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 1.5,
                            color: i == 0
                                ? Colors.transparent
                                : (i <= currentIndex ? c.brass500 : c.line),
                          ),
                        ),
                        _StepCircle(
                          index: i,
                          isDone: i < currentIndex,
                          isCurrent: i == currentIndex,
                        ),
                        Expanded(
                          child: Container(
                            height: 1.5,
                            color: i == steps.length - 1
                                ? Colors.transparent
                                : (i < currentIndex ? c.brass500 : c.line),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: s.xs),
                    Text(
                      steps[i].title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: (i == currentIndex
                              ? t.caption.semibold
                              : t.caption)
                          .withColor(i <= currentIndex ? c.ink : c.inkMuted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _StepCircle extends StatelessWidget {
  const _StepCircle({
    required this.index,
    required this.isDone,
    required this.isCurrent,
  });

  final int index;
  final bool isDone;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bg = isDone
        ? c.brass100
        : (isCurrent ? c.navy900 : c.surface);
    final border = isDone
        ? c.brass500
        : (isCurrent ? c.navy900 : c.line);

    return AnimatedContainer(
      duration: context.motion.fast,
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: border, width: 1.5),
      ),
      child: Center(
        child: isDone
            ? AppIcon(AppIcons.check, size: 14, color: c.brass500)
            : Text(
                '${index + 1}',
                style: context.text.caption.semibold.tabular.withColor(
                  isCurrent ? c.onNavy : c.inkMuted,
                ),
              ),
      ),
    );
  }
}

/// Quantity stepper pill with minus, [FlipCounter], and plus (48 px touch targets).
class QuantityFlipStepper extends StatelessWidget {
  const QuantityFlipStepper({
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 999,
    this.step = 1,
    super.key,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final int step;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final canDecrement = value - step >= min;
    final canIncrement = value + step <= max;

    return Container(
      height: s.minTouchTarget,
      decoration: BoxDecoration(
        color: value > 0 ? c.surface : c.ivory100,
        borderRadius: r.fullBorder,
        border: Border.all(color: value > 0 ? c.navy900 : c.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepperButton(
            icon: AppIcons.minus,
            tooltip: 'Decrease quantity',
            enabled: canDecrement,
            onTap: canDecrement ? () => onChanged(value - step) : null,
          ),
          SizedBox(
            width: 36,
            child: Center(
              child: FlipCounter(value: value),
            ),
          ),
          _StepperButton(
            icon: AppIcons.plus,
            tooltip: 'Increase quantity',
            enabled: canIncrement,
            onTap: canIncrement ? () => onChanged(value + step) : null,
          ),
        ],
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final AppIcons icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: context.radii.fullBorder,
        child: SizedBox(
          width: 40,
          height: context.space.minTouchTarget,
          child: Center(
            child: AppIcon(
              icon,
              size: 16,
              color: enabled ? c.ink : c.inkMuted.withValues(alpha: 0.38),
            ),
          ),
        ),
      ),
    );
  }
}
