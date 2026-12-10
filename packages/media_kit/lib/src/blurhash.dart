import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Pure-Dart BlurHash decoder producing an RGBA [ui.Image] placeholder without native dependencies.
abstract final class BlurHashDecoder {
  static const String _chars =
      r'0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz#$%*+,-.:;=?@[]^_{|}~';

  static int _decode83(String str) {
    var value = 0;
    for (var i = 0; i < str.length; i++) {
      final idx = _chars.indexOf(str[i]);
      if (idx < 0) throw const FormatException('Invalid BlurHash character');
      value = value * 83 + idx;
    }
    return value;
  }

  static double _srgbToLinear(int value) {
    final v = value / 255.0;
    if (v <= 0.04045) return v / 12.92;
    return math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  }

  static int _linearToSrgb(double value) {
    final v = value.clamp(0.0, 1.0);
    if (v <= 0.0031308) return (v * 12.92 * 255.0 + 0.5).round();
    return ((1.055 * math.pow(v, 1.0 / 2.4) - 0.055) * 255.0 + 0.5).round();
  }

  static double _signPow(double val, double exp) {
    final res = math.pow(val.abs(), exp).toDouble();
    return val < 0 ? -res : res;
  }

  static List<double> _decodeDc(int value) {
    final r = value >> 16;
    final g = (value >> 8) & 255;
    final b = value & 255;
    return [_srgbToLinear(r), _srgbToLinear(g), _srgbToLinear(b)];
  }

  static List<double> _decodeAc(int value, double maxVal) {
    final quantR = value ~/ (19 * 19);
    final quantG = (value ~/ 19) % 19;
    final quantB = value % 19;
    return [
      _signPow((quantR - 9) / 9.0, 2) * maxVal,
      _signPow((quantG - 9) / 9.0, 2) * maxVal,
      _signPow((quantB - 9) / 9.0, 2) * maxVal,
    ];
  }

  static Uint8List? decodeRgba(
    String blurHash, {
    int width = 32,
    int height = 24,
  }) {
    if (blurHash.length < 6) return null;
    try {
      final sizeFlag = _decode83(blurHash[0]);
      final numY = (sizeFlag ~/ 9) + 1;
      final numX = (sizeFlag % 9) + 1;
      if (blurHash.length != 4 + 2 * numX * numY) return null;

      final quantMaxVal = _decode83(blurHash[1]);
      final maxVal = (quantMaxVal + 1) / 166.0;

      final colors = List<List<double>>.filled(numX * numY, const [0, 0, 0]);
      colors[0] = _decodeDc(_decode83(blurHash.substring(2, 6)));
      for (var i = 1; i < colors.length; i++) {
        final slice = blurHash.substring(4 + i * 2, 6 + i * 2);
        colors[i] = _decodeAc(_decode83(slice), maxVal);
      }

      final bytes = Uint8List(width * height * 4);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          var r = 0.0;
          var g = 0.0;
          var b = 0.0;
          for (var j = 0; j < numY; j++) {
            final cosY = math.cos((math.pi * y * j) / height);
            for (var i = 0; i < numX; i++) {
              final basis = math.cos((math.pi * x * i) / width) * cosY;
              final c = colors[i + j * numX];
              r += c[0] * basis;
              g += c[1] * basis;
              b += c[2] * basis;
            }
          }
          final offset = (y * width + x) * 4;
          bytes[offset] = _linearToSrgb(r);
          bytes[offset + 1] = _linearToSrgb(g);
          bytes[offset + 2] = _linearToSrgb(b);
          bytes[offset + 3] = 255;
        }
      }
      return bytes;
    } catch (_) {
      return null;
    }
  }

  static Future<ui.Image?> decodeImage(
    String blurHash, {
    int width = 32,
    int height = 24,
  }) async {
    final rgba = decodeRgba(blurHash, width: width, height: height);
    if (rgba == null) return null;
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      width,
      height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }
}

class BlurHashPlaceholder extends StatefulWidget {
  const BlurHashPlaceholder({
    required this.hash,
    this.fit = BoxFit.cover,
    this.fallbackColor,
    super.key,
  });

  final String? hash;
  final BoxFit fit;
  final Color? fallbackColor;

  @override
  State<BlurHashPlaceholder> createState() => _BlurHashPlaceholderState();
}

class _BlurHashPlaceholderState extends State<BlurHashPlaceholder> {
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void didUpdateWidget(covariant BlurHashPlaceholder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hash != widget.hash) {
      _decode();
    }
  }

  Future<void> _decode() async {
    final h = widget.hash;
    if (h == null || h.isEmpty) return;
    final decoded = await BlurHashDecoder.decodeImage(h);
    if (mounted && decoded != null) {
      setState(() => _image = decoded);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_image == null) {
      return widget.fallbackColor == null
          ? const SizedBox.expand()
          : ColoredBox(color: widget.fallbackColor!);
    }
    return RawImage(
      image: _image,
      fit: widget.fit,
      width: double.infinity,
      height: double.infinity,
    );
  }
}
