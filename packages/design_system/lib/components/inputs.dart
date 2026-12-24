import 'dart:async';

import 'package:core/core.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class _FieldChrome extends StatelessWidget {
  const _FieldChrome({
    required this.child,
    this.label,
    this.helperText,
    this.errorText,
    this.requiredField = false,
  });

  final Widget child;
  final String? label;
  final String? helperText;
  final String? errorText;
  final bool requiredField;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Row(
            children: [
              Flexible(
                child: Text(
                  label!,
                  style: t.caption.semibold.withColor(c.ink),
                ),
              ),
              if (requiredField)
                Text(' *', style: t.caption.semibold.withColor(c.brassInk)),
            ],
          ),
          SizedBox(height: s.xs),
        ],
        child,
        if (errorText != null && errorText!.isNotEmpty) ...[
          SizedBox(height: s.xxs),
          Row(
            children: [
              AppIcon(AppIcons.alert, size: 14, color: c.danger),
              SizedBox(width: s.xxs),
              Expanded(
                child: Text(
                  errorText!,
                  style: t.caption.withColor(c.danger),
                ),
              ),
            ],
          ),
        ] else if (helperText != null && helperText!.isNotEmpty) ...[
          SizedBox(height: s.xxs),
          Text(helperText!, style: t.caption),
        ],
      ],
    );
  }
}

/// Standard 52 px height single-line input with 1 px hairline border and 2 px navy focus ring.
class AppTextField extends StatelessWidget {
  const AppTextField({
    this.controller,
    this.label,
    this.hintText,
    this.helperText,
    this.errorText,
    this.prefixIcon,
    this.suffix,
    this.prefixText,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.enabled = true,
    this.readOnly = false,
    this.requiredField = false,
    this.autofocus = false,
    this.maxLength,
    this.onTap,
    super.key,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hintText;
  final String? helperText;
  final String? errorText;
  final AppIcons? prefixIcon;
  final Widget? suffix;
  final String? prefixText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  final bool readOnly;
  final bool requiredField;
  final bool autofocus;
  final int? maxLength;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return _FieldChrome(
      label: label,
      helperText: helperText,
      errorText: errorText,
      requiredField: requiredField,
      child: TextField(
        controller: controller,
        enabled: enabled,
        readOnly: readOnly,
        autofocus: autofocus,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        inputFormatters: inputFormatters,
        maxLength: maxLength,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        onTap: onTap,
        style: context.text.body,
        decoration: InputDecoration(
          hintText: hintText,
          prefixText: prefixText,
          prefixStyle: context.text.body.semibold,
          prefixIcon: prefixIcon == null
              ? null
              : Padding(
                  padding: EdgeInsets.symmetric(horizontal: context.space.sm),
                  child: AppIcon(prefixIcon!, size: 18, color: c.inkMuted),
                ),
          prefixIconConstraints: const BoxConstraints(minWidth: 40),
          suffixIcon: suffix,
          errorText: errorText == null ? null : '',
          errorStyle: const TextStyle(height: 0, fontSize: 0),
          counterText: '',
        ),
      ),
    );
  }
}

/// Password field with accessible show/hide toggle.
class AppPasswordField extends StatefulWidget {
  const AppPasswordField({
    this.controller,
    this.label = 'Password',
    this.hintText = 'Enter password',
    this.helperText,
    this.errorText,
    this.onChanged,
    this.onSubmitted,
    this.enabled = true,
    this.requiredField = false,
    super.key,
  });

  final TextEditingController? controller;
  final String label;
  final String hintText;
  final String? helperText;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  final bool requiredField;

  @override
  State<AppPasswordField> createState() => _AppPasswordFieldState();
}

class _AppPasswordFieldState extends State<AppPasswordField> {
  bool _obscured = true;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return _FieldChrome(
      label: widget.label,
      helperText: widget.helperText,
      errorText: widget.errorText,
      requiredField: widget.requiredField,
      child: TextField(
        controller: widget.controller,
        obscureText: _obscured,
        enabled: widget.enabled,
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        style: context.text.body,
        decoration: InputDecoration(
          hintText: widget.hintText,
          prefixIcon: Padding(
            padding: EdgeInsets.symmetric(horizontal: context.space.sm),
            child: AppIcon(AppIcons.lock, size: 18, color: c.inkMuted),
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 40),
          suffixIcon: IconButton(
            tooltip: _obscured ? 'Show password' : 'Hide password',
            onPressed: () => setState(() => _obscured = !_obscured),
            icon: AppIcon(
              _obscured ? AppIcons.eye : AppIcons.eyeOff,
              size: 18,
              color: c.inkMuted,
            ),
          ),
          errorText: widget.errorText == null ? null : '',
          errorStyle: const TextStyle(height: 0, fontSize: 0),
        ),
      ),
    );
  }
}

/// Indian mobile phone input with locked +91 prefix and 10-digit formatter.
class AppPhoneField extends StatelessWidget {
  const AppPhoneField({
    this.controller,
    this.label = 'Mobile number',
    this.hintText = '98765 43210',
    this.helperText,
    this.errorText,
    this.onChanged,
    this.enabled = true,
    this.requiredField = false,
    super.key,
  });

  final TextEditingController? controller;
  final String label;
  final String hintText;
  final String? helperText;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final bool requiredField;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return _FieldChrome(
      label: label,
      helperText: helperText,
      errorText: errorText,
      requiredField: requiredField,
      child: TextField(
        controller: controller,
        enabled: enabled,
        keyboardType: TextInputType.phone,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(10),
        ],
        onChanged: onChanged,
        style: context.text.body.tabular,
        decoration: InputDecoration(
          hintText: hintText,
          prefixIcon: Container(
            padding: EdgeInsets.symmetric(horizontal: context.space.sm),
            margin: EdgeInsets.only(right: context.space.xs),
            decoration: BoxDecoration(
              border: Border(right: BorderSide(color: c.line)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(AppIcons.phone, size: 16, color: c.inkMuted),
                SizedBox(width: context.space.xs),
                Text(
                  '+91',
                  style: context.text.body.semibold.tabular,
                ),
              ],
            ),
          ),
          errorText: errorText == null ? null : '',
          errorStyle: const TextStyle(height: 0, fontSize: 0),
        ),
      ),
    );
  }
}

/// Multi-line editorial textarea.
class AppTextArea extends StatelessWidget {
  const AppTextArea({
    this.controller,
    this.label,
    this.hintText,
    this.helperText,
    this.errorText,
    this.minLines = 3,
    this.maxLines = 6,
    this.maxLength,
    this.onChanged,
    this.enabled = true,
    this.requiredField = false,
    super.key,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hintText;
  final String? helperText;
  final String? errorText;
  final int minLines;
  final int maxLines;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final bool requiredField;

  @override
  Widget build(BuildContext context) {
    return _FieldChrome(
      label: label,
      helperText: helperText,
      errorText: errorText,
      requiredField: requiredField,
      child: TextField(
        controller: controller,
        enabled: enabled,
        minLines: minLines,
        maxLines: maxLines,
        maxLength: maxLength,
        onChanged: onChanged,
        style: context.text.body,
        decoration: InputDecoration(
          hintText: hintText,
          alignLabelWithHint: true,
          contentPadding: EdgeInsets.all(context.space.md),
          errorText: errorText == null ? null : '',
          errorStyle: const TextStyle(height: 0, fontSize: 0),
        ),
      ),
    );
  }
}

/// Currency input with ₹ prefix and integer paise output.
class AppCurrencyField extends StatefulWidget {
  const AppCurrencyField({
    this.initialPaise,
    this.label,
    this.hintText = '0',
    this.helperText,
    this.errorText,
    this.suffixText,
    this.onChangedPaise,
    this.enabled = true,
    this.requiredField = false,
    super.key,
  });

  final int? initialPaise;
  final String? label;
  final String hintText;
  final String? helperText;
  final String? errorText;
  final String? suffixText;
  final ValueChanged<int>? onChangedPaise;
  final bool enabled;
  final bool requiredField;

  @override
  State<AppCurrencyField> createState() => _AppCurrencyFieldState();
}

class _AppCurrencyFieldState extends State<AppCurrencyField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  int? _lastEmittedPaise;

  String _formatPaiseText(int? paise) =>
      paise == null ? '' : (paise ~/ 100).toString();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: _formatPaiseText(widget.initialPaise),
    );
    _focusNode = FocusNode();
  }

  @override
  void didUpdateWidget(covariant AppCurrencyField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialPaise != widget.initialPaise) {
      final isEchoFromUserEdit =
          _focusNode.hasFocus && _lastEmittedPaise == widget.initialPaise;
      if (!isEchoFromUserEdit) {
        _lastEmittedPaise = null;
        final nextText = _formatPaiseText(widget.initialPaise);
        if (_controller.text != nextText) {
          _controller.value = TextEditingValue(
            text: nextText,
            selection: TextSelection.collapsed(offset: nextText.length),
          );
        }
      }
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return _FieldChrome(
      label: widget.label,
      helperText: widget.helperText,
      errorText: widget.errorText,
      requiredField: widget.requiredField,
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        enabled: widget.enabled,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: context.text.body.tabular,
        onChanged: (raw) {
          final rupees = int.tryParse(raw.isEmpty ? '0' : raw) ?? 0;
          final paise = rupees * 100;
          _lastEmittedPaise = paise;
          widget.onChangedPaise?.call(paise);
        },
        decoration: InputDecoration(
          hintText: widget.hintText,
          prefixIcon: Padding(
            padding: EdgeInsets.symmetric(horizontal: context.space.sm),
            child: AppIcon(AppIcons.rupee, size: 16, color: c.inkMuted),
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 36),
          suffixIcon: widget.suffixText == null
              ? null
              : Padding(
                  padding: EdgeInsets.symmetric(horizontal: context.space.sm),
                  child: Text(
                    widget.suffixText!,
                    style: context.text.caption.semibold
                        .withColor(c.saffronInk),
                  ),
                ),
          suffixIconConstraints:
              widget.suffixText == null ? null : const BoxConstraints(),
          errorText: widget.errorText == null ? null : '',
          errorStyle: const TextStyle(height: 0, fontSize: 0),
        ),
      ),
    );
  }
}

/// Search field with optional filter button & active-filter badge.
class AppSearchField extends StatelessWidget {
  const AppSearchField({
    this.controller,
    this.hintText = 'Search venues, capacity, or campus halls',
    this.onChanged,
    this.onFilterTap,
    this.activeFilterCount = 0,
    this.onClear,
    super.key,
  });

  final TextEditingController? controller;
  final String hintText;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onFilterTap;
  final int activeFilterCount;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final r = context.radii;

    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: context.text.body,
      decoration: InputDecoration(
        hintText: hintText,
        prefixIcon: Padding(
          padding: EdgeInsets.symmetric(horizontal: s.sm),
          child: AppIcon(AppIcons.search, size: 18, color: c.inkMuted),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 40),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (controller != null && controller!.text.isNotEmpty)
              IconButton(
                tooltip: 'Clear search',
                onPressed: () {
                  controller!.clear();
                  onChanged?.call('');
                  onClear?.call();
                },
                icon: AppIcon(AppIcons.close, size: 16, color: c.inkMuted),
              ),
            if (onFilterTap != null)
              Padding(
                padding: EdgeInsets.only(right: s.xs),
                child: InkWell(
                  onTap: onFilterTap,
                  borderRadius: r.smBorder,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: s.sm,
                      vertical: s.xs,
                    ),
                    decoration: BoxDecoration(
                      color: activeFilterCount > 0 ? c.navy900 : c.ivory100,
                      borderRadius: r.smBorder,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppIcon(
                          AppIcons.sliders,
                          size: 16,
                          color: activeFilterCount > 0 ? c.onNavy : c.ink,
                        ),
                        if (activeFilterCount > 0) ...[
                          SizedBox(width: s.xxs),
                          Text(
                            '$activeFilterCount',
                            style: context.text.caption.tabular
                                .withColor(c.brass500),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Typed dropdown matching input styling.
class AppDropdown<T> extends StatelessWidget {
  const AppDropdown({
    required this.items,
    required this.value,
    required this.onChanged,
    required this.itemLabel,
    this.label,
    this.hintText = 'Select an option',
    this.helperText,
    this.errorText,
    this.enabled = true,
    this.requiredField = false,
    super.key,
  });

  final List<T> items;
  final T? value;
  final ValueChanged<T?>? onChanged;
  final String Function(T item) itemLabel;
  final String? label;
  final String hintText;
  final String? helperText;
  final String? errorText;
  final bool enabled;
  final bool requiredField;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return _FieldChrome(
      label: label,
      helperText: helperText,
      errorText: errorText,
      requiredField: requiredField,
      child: DropdownButtonFormField<T>(
        initialValue: value,
        onChanged: enabled ? onChanged : null,
        isExpanded: true,
        icon: AppIcon(AppIcons.chevronDown, size: 18, color: c.inkMuted),
        dropdownColor: c.surfaceRaised,
        style: context.text.body,
        decoration: InputDecoration(
          hintText: hintText,
          errorText: errorText == null ? null : '',
          errorStyle: const TextStyle(height: 0, fontSize: 0),
        ),
        items: [
          for (final item in items)
            DropdownMenuItem<T>(
              value: item,
              child: Text(
                itemLabel(item),
                overflow: TextOverflow.ellipsis,
                style: context.text.body,
              ),
            ),
        ],
      ),
    );
  }
}

/// Date picker field displaying formatted IST date.
class AppDateField extends StatelessWidget {
  const AppDateField({
    required this.value,
    required this.onChanged,
    this.label,
    this.firstDate,
    this.lastDate,
    this.hintText = 'Choose date',
    this.errorText,
    this.enabled = true,
    super.key,
  });

  final DateTime? value;
  final ValueChanged<DateTime> onChanged;
  final String? label;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String hintText;
  final String? errorText;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = value == null ? '' : formatDateIst(value!, includeYear: true);

    return AppTextField(
      label: label,
      hintText: hintText,
      errorText: errorText,
      readOnly: true,
      enabled: enabled,
      controller: TextEditingController(text: text),
      prefixIcon: AppIcons.calendar,
      suffix: Padding(
        padding: EdgeInsets.only(right: context.space.sm),
        child: AppIcon(AppIcons.chevronDown, size: 16, color: c.inkMuted),
      ),
      onTap: !enabled
          ? null
          : () async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: context,
                initialDate: value ?? now,
                firstDate: firstDate ?? now.subtract(const Duration(days: 365)),
                lastDate: lastDate ?? now.add(const Duration(days: 365)),
              );
              if (picked != null) {
                onChanged(picked);
              }
            },
    );
  }
}

/// Time picker field displaying clean 12-hour IST time.
class AppTimeField extends StatelessWidget {
  const AppTimeField({
    required this.value,
    required this.onChanged,
    this.label,
    this.hintText = 'Choose time',
    this.errorText,
    this.enabled = true,
    super.key,
  });

  final TimeOfDay? value;
  final ValueChanged<TimeOfDay> onChanged;
  final String? label;
  final String hintText;
  final String? errorText;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = value == null ? '' : _formatTimeOfDay(value!);

    return AppTextField(
      label: label,
      hintText: hintText,
      errorText: errorText,
      readOnly: true,
      enabled: enabled,
      controller: TextEditingController(text: text),
      prefixIcon: AppIcons.clock,
      suffix: Padding(
        padding: EdgeInsets.only(right: context.space.sm),
        child: AppIcon(AppIcons.chevronDown, size: 16, color: c.inkMuted),
      ),
      onTap: !enabled
          ? null
          : () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: value ?? const TimeOfDay(hour: 9, minute: 0),
              );
              if (picked != null) {
                onChanged(picked);
              }
            },
    );
  }

  String _formatTimeOfDay(TimeOfDay t) {
    final hour = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final min = t.minute.toString().padLeft(2, '0');
    final period = t.period == DayPeriod.am ? 'am' : 'pm';
    return '$hour:$min $period IST';
  }
}

/// Six-box OTP input with auto-advance, paste handling, shake on error, and 30 s resend timer.
class AppOtpInput extends StatefulWidget {
  const AppOtpInput({
    required this.onCompleted,
    this.length = 6,
    this.errorText,
    this.resendSeconds = 30,
    this.onResend,
    this.onChanged,
    super.key,
  });

  final ValueChanged<String> onCompleted;
  final int length;
  final String? errorText;
  final int resendSeconds;
  final VoidCallback? onResend;
  final ValueChanged<String>? onChanged;

  @override
  State<AppOtpInput> createState() => _AppOtpInputState();
}

class _AppOtpInputState extends State<AppOtpInput>
    with SingleTickerProviderStateMixin {
  late final List<TextEditingController> _controllers;
  late final List<FocusNode> _focusNodes;
  late final AnimationController _shakeController;
  Timer? _timer;
  int _secondsRemaining = 0;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(widget.length, (_) => TextEditingController());
    _focusNodes = List.generate(widget.length, (_) => FocusNode());
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _startResendTimer();
  }

  @override
  void didUpdateWidget(covariant AppOtpInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.errorText != null &&
        widget.errorText != oldWidget.errorText &&
        !context.motionPrefs.reduceMotion) {
      _shakeController.forward(from: 0);
    }
  }

  void _startResendTimer() {
    _timer?.cancel();
    setState(() => _secondsRemaining = widget.resendSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining <= 1) {
        timer.cancel();
        setState(() => _secondsRemaining = 0);
      } else {
        setState(() => _secondsRemaining -= 1);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _shakeController.dispose();
    for (final c in _controllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  String get _currentCode => _controllers.map((c) => c.text).join();

  void _handleInput(int index, String value) {
    final digits = value.replaceAll(RegExp('[^0-9]'), '');
    if (digits.length > 1) {
      // Handle full paste
      for (var i = 0; i < widget.length; i++) {
        _controllers[i].text = i < digits.length ? digits[i] : '';
      }
      final nextIndex = digits.length.clamp(0, widget.length - 1);
      _focusNodes[nextIndex].requestFocus();
    } else if (digits.length == 1) {
      _controllers[index].text = digits;
      if (index + 1 < widget.length) {
        _focusNodes[index + 1].requestFocus();
      } else {
        _focusNodes[index].unfocus();
      }
    } else {
      _controllers[index].text = '';
      if (index > 0) {
        _focusNodes[index - 1].requestFocus();
      }
    }

    final code = _currentCode;
    setState(() {});
    widget.onChanged?.call(code);
    if (code.length == widget.length) {
      widget.onCompleted(code);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final r = context.radii;
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _shakeController,
          builder: (context, child) {
            final v = _shakeController.value;
            final dx = v == 0 || v == 1
                ? 0.0
                : 8.0 *
                    (v < 0.25
                        ? 1
                        : v < 0.5
                            ? -1
                            : v < 0.75
                                ? 0.6
                                : -0.4);
            return Transform.translate(offset: Offset(dx, 0), child: child);
          },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < widget.length; i++) ...[
                Builder(
                  builder: (context) {
                    final isFilled = _controllers[i].text.isNotEmpty;
                    return SizedBox(
                      width: 48,
                      height: 56,
                      child: TextField(
                        controller: _controllers[i],
                        focusNode: _focusNodes[i],
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        style: t.h2.tabular.withColor(c.ink),
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onChanged: (v) => _handleInput(i, v),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: isFilled ? c.saffron100 : c.surface,
                          contentPadding: EdgeInsets.zero,
                          enabledBorder: OutlineInputBorder(
                            borderRadius: r.smBorder,
                            borderSide: BorderSide(
                              color: hasError
                                  ? c.danger
                                  : (isFilled ? c.saffron400 : c.line),
                              width: isFilled ? 1.5 : 1.0,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: r.smBorder,
                            borderSide: BorderSide(
                              color: hasError ? c.danger : c.focusRing,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        if (hasError) ...[
          SizedBox(height: s.xs),
          Row(
            children: [
              AppIcon(AppIcons.alert, size: 14, color: c.danger),
              SizedBox(width: s.xxs),
              Expanded(
                child: Text(
                  widget.errorText!,
                  style: t.caption.withColor(c.danger),
                ),
              ),
            ],
          ),
        ],
        if (widget.onResend != null) ...[
          SizedBox(height: s.sm),
          if (_secondsRemaining > 0)
            Text(
              'Resend code in ${_secondsRemaining}s',
              style: t.caption.tabular,
            )
          else
            TextButton(
              onPressed: () {
                _startResendTimer();
                widget.onResend?.call();
              },
              child: const Text('Resend verification code'),
            ),
        ],
      ],
    );
  }
}
