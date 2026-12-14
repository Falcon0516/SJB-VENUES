import 'package:flutter/widgets.dart';

/// Reference to a bundled texture, surface, pattern, or overlay asset in `design_system`.
@immutable
class AppDecorAsset {
  const AppDecorAsset({
    required this.fullPath,
    required this.cardPath,
  });

  final String fullPath;
  final String cardPath;

  static const String package = 'design_system';

  AssetImage fullImage() => AssetImage(fullPath, package: package);
  AssetImage cardImage() => AssetImage(cardPath, package: package);
}

/// All 48 architectural textures, surfaces, patterns, and daylight overlays from A06 assets.
abstract final class AppDecorAssets {
  // Brand architectural plates
  static const AppDecorAsset textureIvoryPaper = AppDecorAsset(
    fullPath: 'assets/brand/texture_ivory_paper.webp',
    cardPath: 'assets/brand/texture_ivory_paper@card.webp',
  );
  static const AppDecorAsset textureNavyLinen = AppDecorAsset(
    fullPath: 'assets/brand/texture_navy_linen.webp',
    cardPath: 'assets/brand/texture_navy_linen@card.webp',
  );
  static const AppDecorAsset brassRuleDetail = AppDecorAsset(
    fullPath: 'assets/brand/brass_rule_detail.webp',
    cardPath: 'assets/brand/brass_rule_detail@card.webp',
  );
  static const AppDecorAsset archLightOnWall = AppDecorAsset(
    fullPath: 'assets/brand/arch_light_on_wall.webp',
    cardPath: 'assets/brand/arch_light_on_wall@card.webp',
  );
  static const AppDecorAsset stoneWallNavy = AppDecorAsset(
    fullPath: 'assets/brand/stone_wall_navy.webp',
    cardPath: 'assets/brand/stone_wall_navy@card.webp',
  );
  static const AppDecorAsset customiserBlueprintThumb = AppDecorAsset(
    fullPath: 'assets/brand/customiser_blueprint_thumb.webp',
    cardPath: 'assets/brand/customiser_blueprint_thumb@card.webp',
  );

  // Tactile surfaces
  static const AppDecorAsset brassBrushed = AppDecorAsset(
    fullPath: 'assets/decor/surfaces/brass_brushed.webp',
    cardPath: 'assets/decor/surfaces/brass_brushed@card.webp',
  );
  static const AppDecorAsset ivoryPlaster = AppDecorAsset(
    fullPath: 'assets/decor/surfaces/ivory_plaster.webp',
    cardPath: 'assets/decor/surfaces/ivory_plaster@card.webp',
  );
  static const AppDecorAsset linenIvory = AppDecorAsset(
    fullPath: 'assets/decor/surfaces/linen_ivory.webp',
    cardPath: 'assets/decor/surfaces/linen_ivory@card.webp',
  );
  static const AppDecorAsset navyPlaster = AppDecorAsset(
    fullPath: 'assets/decor/surfaces/navy_plaster.webp',
    cardPath: 'assets/decor/surfaces/navy_plaster@card.webp',
  );
  static const AppDecorAsset navyStoneHoned = AppDecorAsset(
    fullPath: 'assets/decor/surfaces/navy_stone_honed.webp',
    cardPath: 'assets/decor/surfaces/navy_stone_honed@card.webp',
  );
  static const AppDecorAsset navyWoolFelt = AppDecorAsset(
    fullPath: 'assets/decor/surfaces/navy_wool_felt.webp',
    cardPath: 'assets/decor/surfaces/navy_wool_felt@card.webp',
  );
  static const AppDecorAsset travertinePale = AppDecorAsset(
    fullPath: 'assets/decor/surfaces/travertine_pale.webp',
    cardPath: 'assets/decor/surfaces/travertine_pale@card.webp',
  );
  static const AppDecorAsset walnutVeneer = AppDecorAsset(
    fullPath: 'assets/decor/surfaces/walnut_veneer.webp',
    cardPath: 'assets/decor/surfaces/walnut_veneer@card.webp',
  );
  static const AppDecorAsset warmLimestoneMatte = AppDecorAsset(
    fullPath: 'assets/decor/surfaces/warm_limestone_matte.webp',
    cardPath: 'assets/decor/surfaces/warm_limestone_matte@card.webp',
  );
  static const AppDecorAsset navyAnodisedMatte = AppDecorAsset(
    fullPath: 'assets/decor/surfaces/navy_anodised_matte.webp',
    cardPath: 'assets/decor/surfaces/navy_anodised_matte@card.webp',
  );
  static const AppDecorAsset champagneBrassSatin = AppDecorAsset(
    fullPath: 'assets/decor/surfaces/champagne_brass_satin.webp',
    cardPath: 'assets/decor/surfaces/champagne_brass_satin@card.webp',
  );

  // Architectural patterns
  static const AppDecorAsset archReliefIvory = AppDecorAsset(
    fullPath: 'assets/decor/patterns/arch_relief_ivory.webp',
    cardPath: 'assets/decor/patterns/arch_relief_ivory@card.webp',
  );
  static const AppDecorAsset archReliefNavy = AppDecorAsset(
    fullPath: 'assets/decor/patterns/arch_relief_navy.webp',
    cardPath: 'assets/decor/patterns/arch_relief_navy@card.webp',
  );
  static const AppDecorAsset hairlineGridIvory = AppDecorAsset(
    fullPath: 'assets/decor/patterns/hairline_grid_ivory.webp',
    cardPath: 'assets/decor/patterns/hairline_grid_ivory@card.webp',
  );
  static const AppDecorAsset hairlineGridNavy = AppDecorAsset(
    fullPath: 'assets/decor/patterns/hairline_grid_navy.webp',
    cardPath: 'assets/decor/patterns/hairline_grid_navy@card.webp',
  );
  static const AppDecorAsset jaliLatticeShadow = AppDecorAsset(
    fullPath: 'assets/decor/patterns/jali_lattice_shadow.webp',
    cardPath: 'assets/decor/patterns/jali_lattice_shadow@card.webp',
  );

  // Window light & shadow overlays
  static const AppDecorAsset colonnadeShadow = AppDecorAsset(
    fullPath: 'assets/decor/overlays/colonnade_shadow.webp',
    cardPath: 'assets/decor/overlays/colonnade_shadow@card.webp',
  );
  static const AppDecorAsset palmLeafShadow = AppDecorAsset(
    fullPath: 'assets/decor/overlays/palm_leaf_shadow.webp',
    cardPath: 'assets/decor/overlays/palm_leaf_shadow@card.webp',
  );
  static const AppDecorAsset paperFibre = AppDecorAsset(
    fullPath: 'assets/decor/overlays/paper_fibre.webp',
    cardPath: 'assets/decor/overlays/paper_fibre@card.webp',
  );
  static const AppDecorAsset vignetteDust = AppDecorAsset(
    fullPath: 'assets/decor/overlays/vignette_dust.webp',
    cardPath: 'assets/decor/overlays/vignette_dust@card.webp',
  );
  static const AppDecorAsset windowArchLight = AppDecorAsset(
    fullPath: 'assets/decor/overlays/window_arch_light.webp',
    cardPath: 'assets/decor/overlays/window_arch_light@card.webp',
  );
  static const AppDecorAsset windowGridLight = AppDecorAsset(
    fullPath: 'assets/decor/overlays/window_grid_light.webp',
    cardPath: 'assets/decor/overlays/window_grid_light@card.webp',
  );

  // Saffron Atrium backdrops, tiles, and illustrations (G01–G07)
  static const AppDecorAsset atriumDawnLandscape = AppDecorAsset(
    fullPath: 'assets/decor/atrium/G01_atrium_dawn_16x9.webp',
    cardPath: 'assets/decor/atrium/G01_atrium_dawn_16x9.webp',
  );
  static const AppDecorAsset atriumDawnPortrait = AppDecorAsset(
    fullPath: 'assets/decor/atrium/G02_atrium_dawn_9x16.webp',
    cardPath: 'assets/decor/atrium/G02_atrium_dawn_9x16.webp',
  );
  static const AppDecorAsset jaliLightTile = AppDecorAsset(
    fullPath: 'assets/decor/atrium/G03_jali_light_tile_1024.webp',
    cardPath: 'assets/decor/atrium/G03_jali_light_tile_1024.webp',
  );
  static const AppDecorAsset navyPlasterTile = AppDecorAsset(
    fullPath: 'assets/decor/atrium/G04_navy_plaster_tile_1024.webp',
    cardPath: 'assets/decor/atrium/G04_navy_plaster_tile_1024.webp',
  );
  static const AppDecorAsset saffronSatinTile = AppDecorAsset(
    fullPath: 'assets/decor/atrium/G05_saffron_satin_tile_1024.webp',
    cardPath: 'assets/decor/atrium/G05_saffron_satin_tile_1024.webp',
  );
  static const AppDecorAsset diyaIllustrationLight128 = AppDecorAsset(
    fullPath: 'assets/decor/atrium/G06_diya_line_128.png',
    cardPath: 'assets/decor/atrium/G06_diya_line_128.png',
  );
  static const AppDecorAsset diyaIllustrationLight512 = AppDecorAsset(
    fullPath: 'assets/decor/atrium/G06_diya_line_512.png',
    cardPath: 'assets/decor/atrium/G06_diya_line_512.png',
  );
  static const AppDecorAsset diyaIllustrationDark128 = AppDecorAsset(
    fullPath: 'assets/decor/atrium/G06_diya_line_dark_128.png',
    cardPath: 'assets/decor/atrium/G06_diya_line_dark_128.png',
  );
  static const AppDecorAsset diyaIllustrationDark512 = AppDecorAsset(
    fullPath: 'assets/decor/atrium/G06_diya_line_dark_512.png',
    cardPath: 'assets/decor/atrium/G06_diya_line_dark_512.png',
  );
  static const AppDecorAsset archPlateA = AppDecorAsset(
    fullPath: 'assets/decor/atrium/G07_arch_plate_a.webp',
    cardPath: 'assets/decor/atrium/G07_arch_plate_a.webp',
  );
  static const AppDecorAsset archPlateB = AppDecorAsset(
    fullPath: 'assets/decor/atrium/G07_arch_plate_b.webp',
    cardPath: 'assets/decor/atrium/G07_arch_plate_b.webp',
  );
  static const AppDecorAsset archPlateC = AppDecorAsset(
    fullPath: 'assets/decor/atrium/G07_arch_plate_c.webp',
    cardPath: 'assets/decor/atrium/G07_arch_plate_c.webp',
  );

  static const int defaultSplashFrameCount = 120;

  static String splashPortraitFramePath(
    int frameNumber, {
    bool packagePrefixed = false,
  }) {
    final padded = frameNumber.clamp(1, 999).toString().padLeft(3, '0');
    final prefix = packagePrefixed ? 'packages/${AppDecorAsset.package}/' : '';
    return '${prefix}assets/splash/frames_portrait/frame_$padded.webp';
  }

  static String splashLandscapeFramePath(
    int frameNumber, {
    bool packagePrefixed = false,
  }) {
    final padded = frameNumber.clamp(1, 999).toString().padLeft(3, '0');
    final prefix = packagePrefixed ? 'packages/${AppDecorAsset.package}/' : '';
    return '${prefix}assets/splash/frames_landscape/frame_$padded.webp';
  }

  static List<String> splashFramePaths({
    required bool isLandscape,
    int frameCount = defaultSplashFrameCount,
    bool packagePrefixed = true,
  }) {
    return List<String>.generate(
      frameCount,
      (i) => isLandscape
          ? splashLandscapeFramePath(i + 1, packagePrefixed: packagePrefixed)
          : splashPortraitFramePath(i + 1, packagePrefixed: packagePrefixed),
    );
  }

  static const List<AppDecorAsset> defaultSplashPlates = [
    stoneWallNavy,
    archLightOnWall,
    navyStoneHoned,
    brassRuleDetail,
    textureNavyLinen,
    navyPlaster,
  ];
}
