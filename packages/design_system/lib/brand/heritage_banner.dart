import 'dart:math' as math;

import 'package:design_system/brand/heritage_banner_artwork.dart';
import 'package:design_system/brand/heritage_models.dart';
import 'package:design_system/brand/heritage_sheet.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/colors.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

enum HeritageVariant { full, compact, mini, print }

/// Descriptor for one circular mark in coded Heritage Banner variants
/// (`compact`, `mini`, `print`).
@immutable
class HeritageMark {
  const HeritageMark(
    this.image,
    this.label, {
    this.isEmblem = false,
    this.svgAssetPath,
    this.package = 'design_system',
  });

  factory HeritageMark.fromSlot(HeritageSlot slot) {
    return HeritageMark(
      slot.toImageProvider(),
      slot.displayName,
      isEmblem: slot.isEmblem,
      svgAssetPath: slot.isSvg ? slot.resolvedFile : null,
      package: slot.package,
    );
  }

  final ImageProvider image;
  final String label;
  final bool isEmblem;
  final String? svgAssetPath;
  final String? package;

  static List<HeritageMark> fromContent(HeritageContent content) {
    return content.orderedMarks
        .map(HeritageMark.fromSlot)
        .toList(growable: false);
  }
}

/// One circular Heritage medallion (identical anatomy across portraits and emblem).
///
/// Portraits and emblem images are never tinted, filtered, tilted, or scaled
/// asymmetrically — only the surrounding saffron ring animates when enabled.
class HeritageMedallion extends StatefulWidget {
  const HeritageMedallion({
    required this.image,
    required this.semanticLabel,
    this.size = 96,
    this.isEmblem = false,
    this.svgAssetPath,
    this.package = 'design_system',
    this.reveal,
    this.idleRotate = true,
    this.isPrint = false,
    this.onTap,
    super.key,
  });

  final ImageProvider image;
  final String semanticLabel;
  final double size;
  final bool isEmblem;
  final String? svgAssetPath;
  final String? package;
  final Animation<double>? reveal;
  final bool idleRotate;
  final bool isPrint;
  final VoidCallback? onTap;

  @override
  State<HeritageMedallion> createState() => _HeritageMedallionState();
}

class _HeritageMedallionState extends State<HeritageMedallion>
    with SingleTickerProviderStateMixin {
  late final AnimationController _idle = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncIdle();
  }

  @override
  void didUpdateWidget(covariant HeritageMedallion oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncIdle();
  }

  void _syncIdle() {
    final loop = widget.idleRotate &&
        !widget.isPrint &&
        !context.motionPrefs.disableLoops;
    if (loop) {
      if (!_idle.isAnimating) {
        _idle.repeat();
      }
    } else if (_idle.isAnimating) {
      _idle.stop();
    }
  }

  @override
  void dispose() {
    _idle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = widget.size;
    final ring = (s * 0.045).clamp(2.0, 4.5);
    final gap = s <= 40 ? 1.5 : 2.0;
    final reveal = widget.reveal ?? const AlwaysStoppedAnimation<double>(1);

    Widget buildDiscImage() {
      if (widget.svgAssetPath != null) {
        return SvgPicture.asset(
          widget.svgAssetPath!,
          package: widget.package,
          fit: widget.isEmblem ? BoxFit.contain : BoxFit.cover,
        );
      }
      return Image(
        image: widget.image,
        fit: widget.isEmblem ? BoxFit.contain : BoxFit.cover,
        filterQuality: FilterQuality.high,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => ColoredBox(
          color: widget.isEmblem ? Colors.white : c.surface,
        ),
      );
    }

    Widget medallion = RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge(<Listenable>[reveal, _idle]),
        builder: (_, child) {
          final rVal = reveal.value.clamp(0.0, 1.0);
          return Opacity(
            opacity: Curves.easeOut.transform(rVal),
            child: Transform.scale(
              scale: 0.92 + 0.08 * rVal,
              child: SizedBox.square(
                dimension: s,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (!widget.isPrint)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: c.saffron400.withValues(
                                alpha: c.isDark ? 0.35 : 0.28,
                              ),
                              blurRadius: c.isDark ? 28 : 24,
                              offset: Offset(0, c.isDark ? 0 : 6),
                            ),
                          ],
                        ),
                      ),
                    CustomPaint(
                      painter: _MedallionRingPainter(
                        thickness: ring,
                        draw: rVal,
                        spin: widget.isPrint ? 0 : _idle.value * 2 * math.pi,
                        isDark: c.isDark,
                        isPrint: widget.isPrint,
                        printColor: c.saffron600,
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.all(ring + gap),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: widget.isEmblem
                              ? Colors.white
                              : (widget.isPrint ? Colors.white : c.surface),
                          border: Border.all(
                            color: c.saffron300.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(
                            widget.isEmblem ? s * 0.10 : 1.5,
                          ),
                          child: ClipOval(child: child),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
        child: buildDiscImage(),
      ),
    );

    if (widget.onTap != null) {
      medallion = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: medallion,
      );
    }

    return Semantics(
      label: widget.semanticLabel,
      image: true,
      button: widget.onTap != null,
      child: ExcludeSemantics(child: medallion),
    );
  }
}

class _MedallionRingPainter extends CustomPainter {
  const _MedallionRingPainter({
    required this.thickness,
    required this.draw,
    required this.spin,
    required this.isDark,
    required this.isPrint,
    required this.printColor,
  });

  final double thickness;
  final double draw;
  final double spin;
  final bool isDark;
  final bool isPrint;
  final Color printColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (draw <= 0) return;
    final rect = (Offset.zero & size).deflate(thickness / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.round;

    if (isPrint) {
      paint.color = printColor;
    } else {
      final colors = isDark
          ? <Color>[
              const Color(0xB3FF9A3D),
              const Color(0xB3F26A1B),
              const Color(0xB3FF9A3D),
            ]
          : AppColors.gradHeritageRing.colors;
      paint.shader = SweepGradient(
        colors: colors,
        transform: GradientRotation(spin),
      ).createShader(rect);
    }

    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * draw.clamp(0.0, 1.0),
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_MedallionRingPainter oldDelegate) =>
      oldDelegate.draw != draw ||
      oldDelegate.spin != spin ||
      oldDelegate.thickness != thickness ||
      oldDelegate.isDark != isDark ||
      oldDelegate.isPrint != isPrint ||
      oldDelegate.printColor != printColor;
}

/// Institutional SJBIT Heritage Banner.
///
/// Order is strictly `heritage_1 -> heritage_2 -> heritage_3 -> college_emblem`
/// and wrapped in [Directionality] LTR so RTL locales never mirror the marks.
///
/// - [HeritageVariant.full] delegates to [HeritageBannerArtwork] (UIUX §4.8).
/// - [HeritageVariant.compact] renders the 4 coded medallions in one straight row.
/// - [HeritageVariant.mini] renders the college emblem (④) only.
/// - [HeritageVariant.print] renders the print-safe flat-`saffron600` strip.
class HeritageBanner extends StatelessWidget {
  const HeritageBanner({
    this.marks,
    this.variant = HeritageVariant.full,
    this.reveals,
    this.showAddress = true,
    this.forceDark,
    this.showKannada = false,
    this.onTap,
    super.key,
  });

  final List<HeritageMark>? marks;
  final HeritageVariant variant;
  final List<Animation<double>>? reveals;
  final bool showAddress;
  final bool? forceDark;
  final bool showKannada;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (variant == HeritageVariant.full) {
      return HeritageBannerArtwork(forceDark: forceDark);
    }

    final effectiveMarks =
        marks ?? HeritageMark.fromContent(HeritageContent.of(context));
    assert(
      effectiveMarks.length >= 4 && effectiveMarks.length <= 5,
      'Order must be: portrait1, portrait2, portrait3, college_emblem[, silver_jubilee_25]',
    );

    final effectiveOnTap =
        onTap ?? () => HeritageSheet.show(context, showKannada: showKannada);

    final size = switch (variant) {
      HeritageVariant.compact => 36.0,
      HeritageVariant.mini => 32.0,
      HeritageVariant.print => 28.0,
      HeritageVariant.full => 96.0,
    };

    Widget buildMedallion(
      int i, {
      bool isPrint = false,
      double? overrideSize,
    }) {
      return HeritageMedallion(
        image: effectiveMarks[i].image,
        semanticLabel: effectiveMarks[i].label,
        size: overrideSize ?? size,
        isEmblem: effectiveMarks[i].isEmblem,
        svgAssetPath: effectiveMarks[i].svgAssetPath,
        package: effectiveMarks[i].package,
        reveal: reveals != null && i < reveals!.length ? reveals![i] : null,
        idleRotate: !isPrint && variant != HeritageVariant.mini,
        isPrint: isPrint,
        onTap: isPrint ? null : effectiveOnTap,
      );
    }

    return Directionality(
      textDirection: TextDirection.ltr,
      child: switch (variant) {
        HeritageVariant.mini => buildMedallion(3),
        HeritageVariant.compact => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < effectiveMarks.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                buildMedallion(i),
              ],
            ],
          ),
        HeritageVariant.print => LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 460) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < effectiveMarks.length; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          buildMedallion(i, isPrint: true, overrideSize: 24),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    _HeritageCenterText(
                      showAddress: showAddress,
                      showKannada: showKannada,
                      isPrint: true,
                    ),
                  ],
                );
              }
              return ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 72),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    buildMedallion(0, isPrint: true),
                    const SizedBox(width: 6),
                    buildMedallion(1, isPrint: true),
                    const SizedBox(width: 12),
                    Flexible(
                      child: _HeritageCenterText(
                        showAddress: showAddress,
                        showKannada: showKannada,
                        isPrint: true,
                      ),
                    ),
                    const SizedBox(width: 12),
                    buildMedallion(2, isPrint: true),
                    const SizedBox(width: 6),
                    buildMedallion(3, isPrint: true),
                    if (effectiveMarks.length > 4) ...[
                      const SizedBox(width: 6),
                      buildMedallion(4, isPrint: true),
                    ],
                  ],
                ),
              );
            },
          ),
        HeritageVariant.full => const SizedBox.shrink(),
      },
    );
  }
}

class _HeritageCenterText extends StatelessWidget {
  const _HeritageCenterText({
    required this.showAddress,
    required this.showKannada,
    this.isPrint = false,
  });

  final bool showAddress;
  final bool showKannada;
  final bool isPrint;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final onDark = !isPrint && context.isOnDarkSurface;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          showKannada ? '‖ ಜೈ ಶ್ರೀ ಗುರುದೇವ ‖' : '‖ Jai Sri Gurudev ‖',
          textAlign: TextAlign.center,
          style: (showKannada ? t.brandInvocation.kannada : t.brandInvocation)
              .withColor(c.sacredRed),
        ),
        const SizedBox(height: 2),
        Text(
          showKannada
              ? 'ಶ್ರೀ ಆದಿಚುಂಚನಗಿರಿ ಶಿಕ್ಷಣ ಟ್ರಸ್ಟ್ ®'
              : 'Sri Adichunchanagiri Shikshana Trust ®',
          textAlign: TextAlign.center,
          style: (showKannada ? t.brandTrust.kannada : t.brandTrust)
              .withColor(onDark ? c.onNavy : c.ink),
        ),
        const SizedBox(height: 2),
        Text(
          showKannada
              ? 'ಎಸ್.ಜೆ.ಬಿ. ತಾಂತ್ರಿಕ ಮಹಾವಿದ್ಯಾಲಯ'
              : 'SJB INSTITUTE OF TECHNOLOGY',
          textAlign: TextAlign.center,
          style: (showKannada ? t.brandTitle.kannada : t.brandTitle)
              .withColor(onDark ? c.onNavy : c.royal),
        ),
        if (showAddress) ...[
          const SizedBox(height: 2),
          Text(
            'Kengeri, Bengaluru – 560 060 · Autonomous · NAAC A+',
            textAlign: TextAlign.center,
            style: t.caption.withColor(onDark ? c.onNavyMuted : c.inkMuted),
          ),
        ],
        const SizedBox(height: 6),
        SizedBox(
          width: 200,
          height: 8,
          child: CustomPaint(
            painter: _DiamondHairlinePainter(
              isPrint: isPrint,
              flatColor: c.saffron600,
            ),
          ),
        ),
      ],
    );
  }
}

class _DiamondHairlinePainter extends CustomPainter {
  const _DiamondHairlinePainter({
    required this.isPrint,
    required this.flatColor,
  });

  final bool isPrint;
  final Color flatColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final lineRect = Rect.fromLTWH(0, cy - 0.75, size.width, 1.5);
    final paint = Paint()..style = PaintingStyle.fill;
    if (isPrint) {
      paint.color = flatColor;
    } else {
      paint.shader = AppColors.gradGoldHairline.createShader(lineRect);
    }
    canvas.drawRect(lineRect, paint);

    const stops = <double>[0.25, 0.5, 0.75];
    for (final stop in stops) {
      final cx = size.width * stop;
      final r = stop == 0.5 ? 3.5 : 2.5;
      final diamond = Path()
        ..moveTo(cx, cy - r)
        ..lineTo(cx + r, cy)
        ..lineTo(cx, cy + r)
        ..lineTo(cx - r, cy)
        ..close();
      canvas.drawPath(diamond, paint);
    }
  }

  @override
  bool shouldRepaint(_DiamondHairlinePainter oldDelegate) =>
      oldDelegate.isPrint != isPrint || oldDelegate.flatColor != flatColor;
}
