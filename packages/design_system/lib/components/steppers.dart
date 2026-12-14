import 'dart:async';

import 'package:core/core.dart';
import 'package:design_system/components/buttons.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/motion/flip_counter.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/colors.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
/// Completed steps display a saffron check; current step is Midnight Navy;
/// connecting threads animate smoothly with M10 `gradKesari` fill.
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
                          child: i == 0
                              ? const SizedBox(height: 2)
                              : _ThreadLine(filled: i <= currentIndex),
                        ),
                        _StepCircle(
                          index: i,
                          isDone: i < currentIndex,
                          isCurrent: i == currentIndex,
                        ),
                        Expanded(
                          child: i == steps.length - 1
                              ? const SizedBox(height: 2)
                              : _ThreadLine(filled: i < currentIndex),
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

/// M10 Thread Fill: smooth left-to-right `gradKesari` connecting segment.
class _ThreadLine extends StatelessWidget {
  const _ThreadLine({required this.filled});

  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final reduce = context.motionPrefs.reduceMotion;

    return SizedBox(
      height: 2,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: c.line),
          AnimatedFractionallySizedBox(
            duration: reduce ? Duration.zero : context.motion.threadFill,
            curve: context.motion.curveEmphasizedDecel,
            alignment: Alignment.centerLeft,
            widthFactor: filled ? 1.0 : 0.0,
            child: const DecoratedBox(
              decoration: BoxDecoration(gradient: AppColors.gradKesari),
            ),
          ),
        ],
      ),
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
    final reduce = context.motionPrefs.reduceMotion;
    final bg = isDone ? c.saffron100 : (isCurrent ? c.navy900 : c.surface);
    final border = isDone
        ? c.saffron400
        : (isCurrent ? (c.isDark ? c.saffron400 : c.navy900) : c.line);

    return AnimatedContainer(
      duration: reduce ? Duration.zero : context.motion.fast,
      curve: context.motion.curveEmphasizedDecel,
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: border, width: 1.5),
      ),
      child: Center(
        child: isDone
            ? AppIcon(AppIcons.check, size: 14, color: c.saffronInk)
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

/// Quantity stepper pill with minus, tappable direct-entry [FlipCounter], plus,
/// press-and-hold accelerating repeat, and optional quick-add preset chips.
class QuantityFlipStepper extends StatefulWidget {
  const QuantityFlipStepper({
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 999,
    this.step = 1,
    this.minNonZero,
    this.allowDirectInput = true,
    this.allowQuickPresets,
    this.quickPresets,
    this.unitPricePaise,
    super.key,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final int step;
  final int? minNonZero;
  final bool allowDirectInput;
  final bool? allowQuickPresets;
  final List<int>? quickPresets;
  final int? unitPricePaise;

  @override
  State<QuantityFlipStepper> createState() => _QuantityFlipStepperState();
}

class _QuantityFlipStepperState extends State<QuantityFlipStepper> {
  late int _liveValue;

  @override
  void initState() {
    super.initState();
    _liveValue = widget.value;
  }

  @override
  void didUpdateWidget(covariant QuantityFlipStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    _liveValue = widget.value;
  }

  int get _effectiveMinNonZero =>
      (widget.minNonZero ?? widget.min).clamp(widget.min, widget.max);

  int _normalize(int candidate) {
    final clamped = candidate.clamp(widget.min, widget.max);
    if (widget.minNonZero != null &&
        widget.min == 0 &&
        clamped > 0 &&
        clamped < _effectiveMinNonZero) {
      return _effectiveMinNonZero;
    }
    return clamped;
  }

  void _stepBy(int delta) {
    final current = _liveValue;
    int next;
    if (delta > 0) {
      if (widget.minNonZero != null && current == 0) {
        next = _effectiveMinNonZero + (delta - widget.step);
      } else {
        next = current + delta;
      }
      next = _normalize(next);
    } else {
      next = current + delta;
      if (widget.minNonZero != null &&
          widget.min == 0 &&
          next < _effectiveMinNonZero) {
        next = 0;
      } else {
        next = _normalize(next);
      }
    }
    if (next != _liveValue) {
      _liveValue = next;
      widget.onChanged(next);
    }
  }

  List<int> _resolveQuickPresets() {
    if (widget.quickPresets != null) {
      return widget.quickPresets!
          .where((p) => p > 0 && p <= widget.max)
          .toSet()
          .toList();
    }
    if (widget.max >= 100) return const [10, 50, 100];
    if (widget.max >= 50) return const [10, 25, 50];
    if (widget.max >= 20) return [5, 10, widget.max];
    return const [];
  }

  Future<void> _openDirectInput() async {
    if (!widget.allowDirectInput) return;
    final presets = _resolveQuickPresets();
    final result = await showGeneralDialog<int>(
      context: context,
      barrierLabel: 'Set quantity',
      barrierColor: context.colors.navy950.withValues(alpha: 0.45),
      transitionDuration: context.motionPrefs.effectiveDuration(
        context.motion.fast,
      ),
      pageBuilder: (ctx, _, __) => _QuantityEntryPopover(
        initialValue: widget.value,
        min: widget.min,
        max: widget.max,
        minNonZero: widget.minNonZero,
        unitPricePaise: widget.unitPricePaise,
        quickPresets: presets,
      ),
    );
    if (result != null && mounted) {
      final normalized = _normalize(result);
      if (normalized != widget.value) {
        _liveValue = normalized;
        widget.onChanged(normalized);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;
    final t = context.text;
    final canDecrement = widget.value - widget.step >= widget.min ||
        (widget.minNonZero != null && widget.min == 0 && widget.value > 0);
    final canIncrement = widget.value + widget.step <= widget.max ||
        (widget.minNonZero != null &&
            widget.value == 0 &&
            _effectiveMinNonZero <= widget.max);
    final showPresets =
        (widget.allowQuickPresets ?? (widget.max >= 20)) && widget.max >= 5;
    final presets = showPresets ? _resolveQuickPresets() : const <int>[];

    final pill = Container(
      height: s.minTouchTarget,
      decoration: BoxDecoration(
        color: widget.value > 0 ? c.surface : c.ivory100,
        borderRadius: r.fullBorder,
        border: Border.all(
          color:
              widget.value > 0 ? (c.isDark ? c.brass500 : c.navy900) : c.line,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepperButton(
            icon: AppIcons.minus,
            tooltip: 'Decrease quantity',
            enabled: canDecrement,
            onStep: canDecrement
                ? (multiplier) => _stepBy(-widget.step * multiplier)
                : null,
          ),
          Semantics(
            button: widget.allowDirectInput,
            excludeSemantics: widget.allowDirectInput,
            label: widget.allowDirectInput
                ? 'Quantity ${widget.value}. Tap to enter exact number'
                : 'Quantity ${widget.value}',
            child: Tooltip(
              message: widget.allowDirectInput ? 'Tap to type quantity' : '',
              child: InkWell(
                onTap: widget.allowDirectInput ? _openDirectInput : null,
                borderRadius: r.smBorder,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: 50,
                    minHeight: s.minTouchTarget,
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: s.xs),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.only(bottom: 1),
                        decoration: widget.allowDirectInput
                            ? BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: widget.value > 0
                                        ? c.brass500
                                        : c.lineStrong,
                                    width: 1.5,
                                  ),
                                ),
                              )
                            : null,
                        child: FlipCounter(value: widget.value),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          _StepperButton(
            icon: AppIcons.plus,
            tooltip: 'Increase quantity',
            enabled: canIncrement,
            onStep: canIncrement
                ? (multiplier) => _stepBy(widget.step * multiplier)
                : null,
          ),
        ],
      ),
    );

    if (presets.isEmpty) {
      return pill;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        pill,
        SizedBox(height: s.xs),
        Wrap(
          spacing: s.xxs,
          runSpacing: s.xxs,
          alignment: WrapAlignment.end,
          children: [
            for (final preset in presets)
              _QuickPresetChip(
                label: '+$preset',
                enabled: widget.value < widget.max,
                onTap: () {
                  final next = _normalize(widget.value + preset);
                  if (next != widget.value) {
                    _liveValue = next;
                    widget.onChanged(next);
                  }
                },
              ),
          ],
        ),
        if (widget.unitPricePaise != null && widget.value > 0) ...[
          SizedBox(height: s.xxs),
          Text(
            formatInrFromPaise(widget.value * widget.unitPricePaise!),
            style: t.caption.semibold.tabular.withColor(c.brassInk),
          ),
        ],
      ],
    );
  }
}

class _QuickPresetChip extends StatelessWidget {
  const _QuickPresetChip({
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final r = context.radii;
    final t = context.text;

    return Semantics(
      button: true,
      enabled: enabled,
      label: 'Add $label',
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: r.fullBorder,
        child: Container(
          constraints: const BoxConstraints(minHeight: 28, minWidth: 38),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: enabled ? c.ivory100 : c.ivory50,
            borderRadius: r.fullBorder,
            border: Border.all(
              color: enabled
                  ? c.lineStrong
                  : c.line.withValues(alpha: AppColors.disabledOpacity),
            ),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: t.caption.semibold.tabular.withColor(
                enabled
                    ? c.ink
                    : c.inkMuted.withValues(alpha: AppColors.disabledOpacity),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuantityEntryPopover extends StatefulWidget {
  const _QuantityEntryPopover({
    required this.initialValue,
    required this.min,
    required this.max,
    required this.quickPresets,
    this.minNonZero,
    this.unitPricePaise,
  });

  final int initialValue;
  final int min;
  final int max;
  final int? minNonZero;
  final int? unitPricePaise;
  final List<int> quickPresets;

  @override
  State<_QuantityEntryPopover> createState() => _QuantityEntryPopoverState();
}

class _QuantityEntryPopoverState extends State<_QuantityEntryPopover> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  String? _clampedHint;
  bool _popped = false;

  @override
  void initState() {
    super.initState();
    final initialText = widget.initialValue.toString();
    _controller = TextEditingController(text: initialText)
      ..selection = TextSelection(
        baseOffset: 0,
        extentOffset: initialText.length,
      );
    _focusNode = FocusNode();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  int _clampedValue() {
    final parsed = int.tryParse(_controller.text.trim()) ?? widget.min;
    final clamped = parsed.clamp(widget.min, widget.max);
    if (widget.minNonZero != null &&
        widget.min == 0 &&
        clamped > 0 &&
        clamped < widget.minNonZero!) {
      return widget.minNonZero!.clamp(widget.min, widget.max);
    }
    return clamped;
  }

  void _handleTextChanged(String raw) {
    if (raw.isEmpty) {
      setState(() => _clampedHint = null);
      return;
    }
    final parsed = int.tryParse(raw);
    if (parsed != null && parsed > widget.max) {
      final capped = widget.max.toString();
      _controller.value = TextEditingValue(
        text: capped,
        selection: TextSelection.collapsed(offset: capped.length),
      );
      setState(() => _clampedHint = 'Capped at maximum ${widget.max}');
      return;
    }
    if (parsed != null && parsed < widget.min) {
      setState(() => _clampedHint = 'Minimum quantity is ${widget.min}');
      return;
    }
    setState(() => _clampedHint = null);
  }

  void _applyExact(int target) {
    final clamped = target.clamp(widget.min, widget.max);
    final text = clamped.toString();
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: 0, extentOffset: text.length),
    );
    setState(() => _clampedHint = null);
  }

  void _commitAndClose() {
    if (_popped || !mounted) return;
    _popped = true;
    Navigator.of(context).pop<int>(_clampedValue());
  }

  void _cancelAndClose() {
    if (_popped || !mounted) return;
    _popped = true;
    Navigator.of(context).pop<int>();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final previewQty = _clampedValue();

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _commitAndClose,
              child: const ColoredBox(color: Colors.transparent),
            ),
          ),
          Center(
            child: Padding(
              padding: EdgeInsets.only(
                left: s.md,
                right: s.md,
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Material(
                  color: c.surfaceRaised,
                  shape: RoundedRectangleBorder(
                    borderRadius: r.lgBorder,
                    side: BorderSide(color: c.lineStrong),
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(s.lg),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Set quantity', style: t.h3),
                                  Text(
                                    'Allowed range: ${widget.min} – ${widget.max}',
                                    style: t.caption.tabular,
                                  ),
                                ],
                              ),
                            ),
                            AppIconButton(
                              icon: AppIcons.close,
                              tooltip: 'Cancel',
                              size: 18,
                              color: c.ink,
                              backgroundColor: c.ivory100,
                              borderColor: c.line,
                              onPressed: _cancelAndClose,
                            ),
                          ],
                        ),
                        SizedBox(height: s.md),
                        TextField(
                          controller: _controller,
                          focusNode: _focusNode,
                          autofocus: true,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done,
                          textAlign: TextAlign.center,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          style: t.h1.tabular,
                          onChanged: _handleTextChanged,
                          onSubmitted: (_) => _commitAndClose(),
                          decoration: InputDecoration(
                            hintText: '${widget.min}',
                            helperText: _clampedHint,
                            helperStyle: t.caption.withColor(c.warningInk),
                          ),
                        ),
                        if (widget.unitPricePaise != null) ...[
                          SizedBox(height: s.sm),
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: s.sm,
                              vertical: s.xs,
                            ),
                            decoration: BoxDecoration(
                              color: c.ivory100,
                              borderRadius: r.smBorder,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('Subtotal', style: t.caption.semibold),
                                Text(
                                  formatInrFromPaise(
                                    previewQty * widget.unitPricePaise!,
                                  ),
                                  style: t.bodyLarge.semibold.tabular
                                      .withColor(c.brassInk),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (widget.quickPresets.isNotEmpty ||
                            widget.max > 0) ...[
                          SizedBox(height: s.sm),
                          Wrap(
                            spacing: s.xs,
                            runSpacing: s.xs,
                            children: [
                              if (widget.min == 0)
                                _QuickPresetChip(
                                  label: '0',
                                  enabled: true,
                                  onTap: () => _applyExact(0),
                                ),
                              for (final p in widget.quickPresets)
                                _QuickPresetChip(
                                  label: '+$p',
                                  enabled: previewQty < widget.max,
                                  onTap: () => _applyExact(previewQty + p),
                                ),
                              _QuickPresetChip(
                                label: 'Max ${widget.max}',
                                enabled: previewQty != widget.max,
                                onTap: () => _applyExact(widget.max),
                              ),
                            ],
                          ),
                        ],
                        SizedBox(height: s.md),
                        AppPrimaryButton(
                          label: 'Apply quantity',
                          expanded: true,
                          onPressed: _commitAndClose,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepperButton extends StatefulWidget {
  const _StepperButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onStep,
  });

  final AppIcons icon;
  final String tooltip;
  final bool enabled;
  final void Function(int multiplier)? onStep;

  @override
  State<_StepperButton> createState() => _StepperButtonState();
}

class _StepperButtonState extends State<_StepperButton> {
  Timer? _holdDelayTimer;
  Timer? _repeatTimer;
  int _tickCount = 0;
  bool _repeated = false;

  void _stopRepeat() {
    _holdDelayTimer?.cancel();
    _holdDelayTimer = null;
    _repeatTimer?.cancel();
    _repeatTimer = null;
    _tickCount = 0;
  }

  void _startHold() {
    if (!widget.enabled || widget.onStep == null) return;
    _stopRepeat();
    _repeated = false;
    _holdDelayTimer = Timer(const Duration(milliseconds: 360), () {
      if (!mounted || !widget.enabled || widget.onStep == null) return;
      _repeated = true;
      _scheduleTick();
    });
  }

  void _scheduleTick() {
    if (!mounted || !widget.enabled || widget.onStep == null) {
      _stopRepeat();
      return;
    }
    _tickCount += 1;
    final multiplier = _tickCount >= 14
        ? 10
        : _tickCount >= 6
            ? 5
            : 1;
    widget.onStep!(multiplier);
    final nextInterval = _tickCount >= 14
        ? const Duration(milliseconds: 55)
        : _tickCount >= 6
            ? const Duration(milliseconds: 85)
            : const Duration(milliseconds: 130);
    _repeatTimer = Timer(nextInterval, _scheduleTick);
  }

  @override
  void didUpdateWidget(covariant _StepperButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled || widget.onStep == null) {
      _stopRepeat();
    }
  }

  @override
  void dispose() {
    _stopRepeat();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.tooltip,
      child: GestureDetector(
        onTapDown: widget.enabled ? (_) => _startHold() : null,
        onTapUp: (_) => _stopRepeat(),
        onTapCancel: _stopRepeat,
        child: InkWell(
          onTap: widget.enabled && widget.onStep != null
              ? () {
                  if (_repeated) {
                    _repeated = false;
                    return;
                  }
                  widget.onStep!(1);
                }
              : null,
          borderRadius: context.radii.fullBorder,
          child: SizedBox(
            width: 40,
            height: context.space.minTouchTarget,
            child: Center(
              child: AppIcon(
                widget.icon,
                size: 16,
                color: widget.enabled
                    ? c.ink
                    : c.inkMuted.withValues(alpha: AppColors.disabledOpacity),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
