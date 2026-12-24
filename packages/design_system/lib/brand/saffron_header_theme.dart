import 'dart:math' as math;

import 'package:design_system/brand/heritage_banner.dart';
import 'package:design_system/icons/app_icons.dart';
import 'package:design_system/theme/app_theme.dart';
import 'package:design_system/tokens/typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Single-place theme tokens & gradient builders for the institutional SJBIT
/// Light Saffron header band matching the main college website aesthetic
/// (clean sunlit ivory-saffron ground, warm saffron title, refined hairlines).
abstract final class SjbSaffronHeaderTokens {
  static const Color saffronBurnt = Color(0xFFFFF6EA); // soft warm saffron left-mid
  static const Color saffron = Color(0xFFFFF0DC); // luminous light saffron mid
  static const Color marigold = Color(0xFFFFE6C8); // gentle warm saffron right
  static const Color brandSaffron = Color(0xFFB84710); // WCAG AA title orange on light saffron
  static const Color brandSaffronAccent = Color(0xFFE06324); // college website accent orange
  static const Color brandSaffronSoft = Color(0xFFF5A258); // light saffron hairline accent
  static const Color ink = Color(0xFF1E242B); // crisp refined charcoal
  static const Color inkMuted = Color(0xFF4A423A); // warm slate subtitle
  static const Color maroon = Color(0xFF8E2414); // sacred invocation tone
  static const Color cream = Color(0xFFFFFFFF); // clean luminous white

  static const Color inkChip = Color(0xF5FFFFFF); // translucent crisp white pill
  static const Color chipBorder = Color(0xFFEED0AE); // warm light-saffron hairline
  static const Color chipForeground = Color(0xFF1E242B);
  static const Color chipIconAccent = Color(0xFFC84E14);
  static const Color bottomLeftMaroonGlowColor = Color(0x1AF28D38); // subtle warm blush
  static const Color creamGlowColor = Color(0x99FFFFFF); // bright airy center halo
  static const Color topEdgeHairline = Color(0xFFF2D5B3); // refined warm divider
  static const Color textShadowWhite = Color(0x99FFFFFF); // crisp light edge
  static const Color ringShadowNavy = Color(0x248A4514); // soft warm drop shadow
  static const Color searchShadowNavy = Color(0x1F8A4514); // soft warm pill shadow
  static const Color sidebarSurface = Color(0xFFFFFAF3); // elegant light saffron sidebar
  static const Color sidebarActiveFill = Color(0xFFFDE8CF); // soft active nav pill
  static const Color sidebarBorder = Color(0xFFF0DAC0); // subtle warm seam divider

  /// Base 112-deg linear gradient: sunlit ivory -> soft light saffron -> warm blush.
  static const LinearGradient bandBaseGradient = LinearGradient(
    begin: Alignment(-1, -0.35),
    end: Alignment(1, 0.35),
    colors: <Color>[Color(0xFFFFFDF9), saffronBurnt, marigold],
    stops: <double>[0, 0.45, 1],
  );

  /// Subtle bottom-left warm saffron depth tint.
  static const RadialGradient bottomLeftMaroonRadial = RadialGradient(
    center: Alignment.bottomLeft,
    radius: 0.95,
    colors: <Color>[bottomLeftMaroonGlowColor, Color(0x00F28D38)],
    stops: <double>[0, 0.65],
  );

  /// Airy center-right white halo highlighting the college title block.
  static const RadialGradient centerCreamRadial = RadialGradient(
    center: Alignment(0.10, 0),
    radius: 1.15,
    colors: <Color>[creamGlowColor, Color(0x00FFFFFF)],
    stops: <double>[0, 0.85],
    transform: _BandEllipticalTransform(widthFraction: 0.72),
  );

  /// Bottom 3 px refined light-saffron -> signature saffron -> light-saffron accent bar.
  static const LinearGradient bottomInkMaroonGradient = LinearGradient(
    colors: <Color>[brandSaffronSoft, brandSaffronAccent, brandSaffronSoft],
  );

  /// Crisp light elevated pill decoration for header chips (bell, avatar, quick-jump, role, live).
  static BoxDecoration navyChipDecoration(BorderRadius borderRadius) {
    return BoxDecoration(
      color: inkChip,
      borderRadius: borderRadius,
      border: Border.all(color: chipBorder),
      boxShadow: const <BoxShadow>[
        BoxShadow(
          color: Color(0x148A4514),
          blurRadius: 8,
          offset: Offset(0, 2),
        ),
      ],
    );
  }
}

class _BandEllipticalTransform extends GradientTransform {
  const _BandEllipticalTransform({required this.widthFraction});

  final double widthFraction;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    if (bounds.isEmpty) return null;
    final sx = (bounds.width * widthFraction) / bounds.shortestSide;
    final sy = (bounds.height * 1.25) / bounds.shortestSide;
    final cx = bounds.center.dx;
    final cy = bounds.center.dy;
    return Matrix4.translationValues(cx, cy, 0)
      ..multiply(Matrix4.diagonal3Values(sx, sy, 1))
      ..multiply(Matrix4.translationValues(-cx, -cy, 0));
  }
}

/// Renders the layered Saffron gradient band background plus the bottom
/// 1 px translucent white hairline over the 3 px navy-maroon-navy edge.
class SjbSaffronHeaderBand extends StatelessWidget {
  const SjbSaffronHeaderBand({
    required this.child,
    this.showLeftSeamDivider = false,
    this.expand = true,
    super.key,
  });

  final Widget child;
  final bool showLeftSeamDivider;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: SjbSaffronHeaderTokens.bandBaseGradient,
        border: showLeftSeamDivider
            ? const Border(
                left: BorderSide(
                  color: SjbSaffronHeaderTokens.sidebarBorder,
                  width: 1,
                ),
              )
            : null,
      ),
      child: Stack(
        fit: expand ? StackFit.expand : StackFit.loose,
        children: [
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: SjbSaffronHeaderTokens.bottomLeftMaroonRadial,
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: SjbSaffronHeaderTokens.centerCreamRadial,
                ),
              ),
            ),
          ),
          child,
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 1,
                    child: ColoredBox(
                      color: SjbSaffronHeaderTokens.topEdgeHairline,
                    ),
                  ),
                  SizedBox(
                    width: double.infinity,
                    height: 3,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient:
                            SjbSaffronHeaderTokens.bottomInkMaroonGradient,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Immutable item combining portrait/seal artwork, full honorific name,
/// and institutional designation in canonical header display order.
@immutable
class SjbHeritageHeaderItem {
  const SjbHeritageHeaderItem({
    required this.id,
    required this.assetPath,
    required this.name,
    required this.designation,
    this.isEmblem = false,
  });

  final String id;
  final String assetPath;
  final String name;
  final String designation;
  final bool isEmblem;
}

/// Ordered left-to-right items for the SJBIT institutional header row across
/// Venue Hub and Staff Console at every viewport:
/// 1. Bal Gangadhar Nath Mahaswamiji
/// 2. Nirmalanandanatha Mahaswamiji
/// 3. Prakashnath Swamiji (the Swamiji in white)
/// 4. SJB Institute of Technology seal
/// 5. SJBIT Silver Jubilee – 25 Years of Excellence (2026)
const List<SjbHeritageHeaderItem> kSjbHeritageHeaderItems =
    <SjbHeritageHeaderItem>[
  SjbHeritageHeaderItem(
    id: 'balagangadharanatha',
    assetPath: 'assets/heritage/provisional/heritage_1.webp',
    name:
        'Bhairavaikya Jagadguru Padmabhushana Sri Sri Sri Dr. Balagangadharanatha Mahaswamiji',
    designation:
        '71st Pontiff, Sri Adichunchanagiri Mahasamsthana Math · Founder President, Sri Adichunchanagiri Shikshana Trust®',
  ),
  SjbHeritageHeaderItem(
    id: 'nirmalanandanatha',
    assetPath: 'assets/heritage/provisional/heritage_3.webp',
    name: 'Jagadguru Sri Sri Sri Dr. Nirmalanandanatha Mahaswamiji',
    designation:
        '72nd Pontiff, Sri Adichunchanagiri Mahasamsthana Math · President, Sri Adichunchanagiri Shikshana Trust®',
  ),
  SjbHeritageHeaderItem(
    id: 'prakashnath',
    assetPath: 'assets/heritage/provisional/heritage_2.webp',
    name: 'Revered Sri Sri Dr. Prakashnath Swamiji',
    designation: 'Managing Director, BGS & SJB Group of Institutions',
  ),
  SjbHeritageHeaderItem(
    id: 'sjbit_emblem',
    assetPath: 'assets/heritage/provisional/college_emblem.webp',
    name: 'SJB Institute of Technology',
    designation: 'Sri Adichunchanagiri Shikshana Trust®',
    isEmblem: true,
  ),
  SjbHeritageHeaderItem(
    id: 'silver_jubilee_25',
    assetPath: 'assets/heritage/provisional/silver_jubilee_25.webp',
    name: 'SJBIT Silver Jubilee – 25 Years of Excellence',
    designation:
        '25 Years of Excellence in Education · Silver Jubilee Year 2026',
    isEmblem: true,
  ),
];

/// Opens the centered accessible click-to-enlarge portrait/seal modal viewer.
Future<void> showSjbHeritageViewerDialog({
  required BuildContext context,
  required SjbHeritageHeaderItem item,
  FocusNode? restoreFocusNode,
}) async {
  final c = context.colors;
  final m = context.motion;
  final reduceMotion = context.motionPrefs.reduceMotion;

  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: c.navy950.withValues(alpha: 0.78),
    transitionDuration:
        reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return _SjbHeritageViewerDialog(item: item);
    },
    transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
      if (reduceMotion) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: m.curveEmphasizedDecel,
        reverseCurve: m.curveEmphasizedAccel,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );

  if (restoreFocusNode != null &&
      restoreFocusNode.context != null &&
      restoreFocusNode.canRequestFocus) {
    restoreFocusNode.requestFocus();
  }
}

class _SjbHeritageViewerDialog extends StatelessWidget {
  const _SjbHeritageViewerDialog({required this.item});

  final SjbHeritageHeaderItem item;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final viewport = MediaQuery.sizeOf(context);
    final widthCap = viewport.width <= 640 ? 0.92 : 0.90;
    final side = math.min(
      math.min(viewport.width * widthCap, viewport.height * 0.80),
      560,
    ).toDouble();
    final cornerRadius = BorderRadius.circular(24);
    final photoBacking = item.isEmblem || item.id == 'balagangadharanatha'
        ? Colors.white
        : c.navy950;
    const creamText = Color(0xFFFFF8F0);

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: item.name,
      child: FocusScope(
        autofocus: true,
        child: CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                Navigator.of(context).maybePop(),
          },
          child: Center(
            child: Material(
              type: MaterialType.transparency,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: viewport.width * widthCap,
                  maxHeight: viewport.height * 0.80,
                ),
                child: SizedBox.square(
                  dimension: side,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.navy900,
                      borderRadius: cornerRadius,
                      border: Border.all(
                        color: c.saffron400,
                        width: 1.5,
                      ),
                      boxShadow: context.elevation.e3,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(22.5),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ColoredBox(
                            color: photoBacking,
                            child: Padding(
                              padding: item.isEmblem
                                  ? EdgeInsets.all(s.lg)
                                  : EdgeInsets.zero,
                              child: Image.asset(
                                item.assetPath,
                                package: 'design_system',
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.high,
                              ),
                            ),
                          ),
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    c.navy950.withValues(alpha: 0.78),
                                    c.navy950.withValues(alpha: 0.96),
                                  ],
                                  stops: const [0, 0.32, 1],
                                ),
                              ),
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  s.lg,
                                  s.xl,
                                  s.lg,
                                  s.lg,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.name,
                                      softWrap: true,
                                      style: t.h3.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: creamText,
                                        height: 1.25,
                                      ),
                                    ),
                                    SizedBox(height: s.xxs),
                                    Text(
                                      item.designation,
                                      softWrap: true,
                                      style: t.body.copyWith(
                                        color: const Color(0xFFD6CBBB),
                                        height: 1.35,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: s.sm,
                            right: s.sm,
                            child: Semantics(
                              button: true,
                              label: 'Close',
                              child: Material(
                                color: c.navy950.withValues(alpha: 0.86),
                                shape: CircleBorder(
                                  side: BorderSide(
                                    color: c.saffron400.withValues(alpha: 0.80),
                                  ),
                                ),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: () => Navigator.of(context).pop(),
                                  child: const Tooltip(
                                    message: 'Close',
                                    child: SizedBox(
                                      width: 48,
                                      height: 48,
                                      child: Center(
                                        child: AppIcon(
                                          AppIcons.close,
                                          size: 20,
                                          color: creamText,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Clickable 4 circular heritage logos rendered strictly from
/// [kSjbHeritageHeaderItems] in left-to-right order at every viewport.
/// Wrapped with an outer 3 px cream ring and soft deep-navy elevation shadow.
class SjbHeritageLogosRow extends StatefulWidget {
  const SjbHeritageLogosRow({
    required this.logoSize,
    this.focusNodes,
    super.key,
  });

  final double logoSize;
  final List<FocusNode>? focusNodes;

  @override
  State<SjbHeritageLogosRow> createState() => _SjbHeritageLogosRowState();
}

class _SjbHeritageLogosRowState extends State<SjbHeritageLogosRow> {
  List<FocusNode>? _ownedFocusNodes;

  List<FocusNode> get _effectiveFocusNodes =>
      widget.focusNodes ??
      (_ownedFocusNodes ??= List<FocusNode>.generate(
        kSjbHeritageHeaderItems.length,
        (i) => FocusNode(
          debugLabel: 'sjb_heritage_${kSjbHeritageHeaderItems[i].id}',
        ),
      ));

  @override
  void dispose() {
    if (_ownedFocusNodes != null) {
      for (final node in _ownedFocusNodes!) {
        node.dispose();
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logoGap = (widget.logoSize * 0.14).clamp(5.0, 10.0);
    final nodes = _effectiveFocusNodes;

    return Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(
        height: widget.logoSize,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < kSjbHeritageHeaderItems.length; i++) ...[
              if (i > 0) SizedBox(width: logoGap),
              _SjbHeritageLogoButton(
                item: kSjbHeritageHeaderItems[i],
                size: widget.logoSize,
                focusNode: nodes[i],
                onPressed: () => showSjbHeritageViewerDialog(
                  context: context,
                  item: kSjbHeritageHeaderItems[i],
                  restoreFocusNode: nodes[i],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Live selectable three-line display serif institutional lockup styled
/// after the main SJBIT college website on a luminous light saffron header.
class SjbHeritageTitleLockup extends StatelessWidget {
  const SjbHeritageTitleLockup({
    this.allowMobileTwoLineTitle = false,
    super.key,
  });

  static const String line1Text = '|| Jai Sri Gurudev ||';
  static const String line2Text = 'Sri Adichunchanagiri Shikshana Trust ®';
  static const String line3Text = 'SJB INSTITUTE OF TECHNOLOGY';
  static const String line4Text =
      'AN AUTONOMOUS INSTITUTE UNDER VISVESVARAYA TECHNOLOGICAL UNIVERSITY';

  final bool allowMobileTwoLineTitle;

  @override
  Widget build(BuildContext context) {
    const crispShadows = <Shadow>[
      Shadow(
        color: SjbSaffronHeaderTokens.textShadowWhite,
        offset: Offset(0, 0.5),
      ),
    ];

    TextStyle serifStyle({
      required double fontSize,
      required Color color,
      required FontWeight weight,
      double variationWeight = 700,
      double letterSpacing = 0,
    }) {
      return TextStyle(
        fontFamily: AppTypography.serifFontFamily,
        package: AppTypography.fontPackage,
        fontFamilyFallback: const <String>[
          AppTypography.packagedKannadaSerifFontFamily,
          AppTypography.packagedKannadaSansFontFamily,
        ],
        fontSize: fontSize,
        height: 1.04,
        fontWeight: weight,
        fontVariations:
            AppTypography.frauncesVariations(144, weight: variationWeight),
        color: color,
        letterSpacing: letterSpacing,
        shadows: crispShadows,
      );
    }

    TextStyle sansStyle({
      required double fontSize,
      required Color color,
      required FontWeight weight,
      double letterSpacing = 0.6,
    }) {
      return TextStyle(
        fontFamily: AppTypography.packagedSansFontFamily,
        package: AppTypography.fontPackage,
        fontFamilyFallback: const <String>[
          AppTypography.packagedKannadaSansFontFamily,
        ],
        fontSize: fontSize,
        height: 1.05,
        fontWeight: weight,
        color: color,
        letterSpacing: letterSpacing,
      );
    }

    return Semantics(
      container: true,
      label:
          'SJB Institute of Technology, Sri Adichunchanagiri Shikshana Trust',
      child: SelectionArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth.clamp(1.0, 2000.0);
            final splitTitle = allowMobileTwoLineTitle && (maxWidth / 17.5) < 14;

            return Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 16,
                  child: _SjbFluidLineFit(
                    child: Text(
                      line1Text,
                      maxLines: 1,
                      softWrap: false,
                      textAlign: TextAlign.center,
                      style: sansStyle(
                        fontSize: 13,
                        color: SjbSaffronHeaderTokens.maroon,
                        weight: FontWeight.w600,
                        letterSpacing: 2.2,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  flex: 22,
                  child: _SjbFluidLineFit(
                    child: Text(
                      line2Text,
                      maxLines: 1,
                      softWrap: false,
                      textAlign: TextAlign.center,
                      style: serifStyle(
                        fontSize: 18,
                        color: SjbSaffronHeaderTokens.ink,
                        weight: FontWeight.w600,
                        variationWeight: 600,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ),
                ),
                if (splitTitle) ...[
                  Expanded(
                    flex: 24,
                    child: _SjbFluidLineFit(
                      child: Text(
                        'SJB INSTITUTE OF',
                        maxLines: 1,
                        softWrap: false,
                        textAlign: TextAlign.center,
                        style: serifStyle(
                          fontSize: 28,
                          color: SjbSaffronHeaderTokens.brandSaffron,
                          weight: FontWeight.w800,
                          variationWeight: 800,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 24,
                    child: _SjbFluidLineFit(
                      child: Text(
                        'TECHNOLOGY',
                        maxLines: 1,
                        softWrap: false,
                        textAlign: TextAlign.center,
                        style: serifStyle(
                          fontSize: 28,
                          color: SjbSaffronHeaderTokens.brandSaffron,
                          weight: FontWeight.w800,
                          variationWeight: 800,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ),
                  ),
                ] else
                  Expanded(
                    flex: 44,
                    child: _SjbFluidLineFit(
                      child: Text(
                        line3Text,
                        maxLines: 1,
                        softWrap: false,
                        textAlign: TextAlign.center,
                        style: serifStyle(
                          fontSize: 34,
                          color: SjbSaffronHeaderTokens.brandSaffron,
                          weight: FontWeight.w800,
                          variationWeight: 800,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  flex: 14,
                  child: _SjbFluidLineFit(
                    child: Text(
                      line4Text,
                      maxLines: 1,
                      softWrap: false,
                      textAlign: TextAlign.center,
                      style: sansStyle(
                        fontSize: 10.5,
                        color: SjbSaffronHeaderTokens.inkMuted,
                        weight: FontWeight.w600,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SjbFluidLineFit extends StatelessWidget {
  const _SjbFluidLineFit({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FittedBox(
        child: child,
      ),
    );
  }
}

class _SjbHeritageLogoButton extends StatelessWidget {
  const _SjbHeritageLogoButton({
    required this.item,
    required this.size,
    required this.focusNode,
    required this.onPressed,
  });

  final SjbHeritageHeaderItem item;
  final double size;
  final FocusNode focusNode;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final innerSize = math.max<double>(12, size - 6);
    return Semantics(
      button: true,
      label: item.name,
      child: Tooltip(
        message: item.name,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: SjbSaffronHeaderTokens.cream,
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: SjbSaffronHeaderTokens.ringShadowNavy,
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            shape: const CircleBorder(
              side: BorderSide(
                color: SjbSaffronHeaderTokens.chipBorder,
                width: 1.5,
              ),
            ),
            child: InkWell(
              focusNode: focusNode,
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: ExcludeSemantics(
                  child: HeritageMedallion(
                    image: AssetImage(item.assetPath, package: 'design_system'),
                    semanticLabel: item.name,
                    size: innerSize,
                    isEmblem: item.isEmblem,
                    idleRotate: false,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
