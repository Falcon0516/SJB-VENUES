import 'dart:async';
import 'package:flutter/foundation.dart';

/// Simple trailing-edge debouncer for search inputs and live quote previews.
class Debouncer {
  Debouncer({this.delay = const Duration(milliseconds: 280)});

  final Duration delay;
  Timer? _timer;
  VoidCallback? _pending;

  bool get isActive => _timer?.isActive ?? false;

  void call(VoidCallback action) {
    _timer?.cancel();
    _pending = action;
    _timer = Timer(delay, () {
      final callback = _pending;
      _pending = null;
      callback?.call();
    });
  }

  void flush() {
    final callback = _pending;
    cancel();
    callback?.call();
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    _pending = null;
  }

  void dispose() => cancel();
}
