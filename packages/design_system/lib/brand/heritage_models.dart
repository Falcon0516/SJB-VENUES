import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Resolved banner artwork variant from `assets/heritage/heritage.json`.
@immutable
class HeritageBannerVariant {
  const HeritageBannerVariant({
    required this.file,
    required this.width,
    required this.height,
    this.master,
    this.package = 'design_system',
  });

  final String file;
  final int width;
  final int height;
  final String? master;
  final String? package;

  double get aspectRatio => width / height;

  ImageProvider get imageProvider => AssetImage(file, package: package);
}

/// One circular mark slot in the canonical SJBIT Heritage order.
@immutable
class HeritageSlot {
  const HeritageSlot({
    required this.id,
    required this.file,
    required this.finalFile,
    required this.resolvedFile,
    required this.isProvisional,
    required this.semanticLabel,
    this.name = '',
    this.designation = '',
    this.nameKn,
    this.positionInBanner,
    this.focal = const Alignment(0, -0.3),
    this.isEmblem = false,
    this.package = 'design_system',
  });

  final String id;
  final String file;
  final String finalFile;
  final String resolvedFile;
  final bool isProvisional;
  final String semanticLabel;
  final String name;
  final String designation;
  final String? nameKn;
  final String? positionInBanner;
  final Alignment focal;
  final bool isEmblem;
  final String? package;

  bool get isSvg => resolvedFile.toLowerCase().endsWith('.svg');

  bool get hasConfirmedName =>
      name.isNotEmpty && !name.toUpperCase().startsWith('TODO');

  String get displayName => hasConfirmedName ? name : semanticLabel;

  String? get displayDesignation =>
      designation.isNotEmpty && !designation.toUpperCase().startsWith('TODO')
          ? designation
          : null;

  String? get displayKannadaName => nameKn != null &&
          nameKn!.isNotEmpty &&
          !nameKn!.toUpperCase().startsWith('TODO')
      ? nameKn
      : null;

  ImageProvider toImageProvider() => AssetImage(resolvedFile, package: package);
}

/// Institutional heritage metadata & asset paths loaded from `heritage.json`.
///
/// Order invariant: `heritage_1 -> heritage_2 -> heritage_3 -> college_emblem`.
@immutable
class HeritageContent {
  const HeritageContent({
    required this.order,
    required this.slots,
    required this.emblem,
    required this.desktopLight,
    required this.desktopDark,
    required this.mobileLight,
    required this.mobileDark,
    required this.desktopMinContainerWidth,
    required this.bannerSemanticLabel,
    required this.provisional,
    this.silverJubilee = _defaultSilverJubilee,
  });

  factory HeritageContent.fromJson(
    Map<String, dynamic> json, {
    Set<String> availableAssets = const <String>{},
  }) {
    final rawOrder = (json['order'] as List<dynamic>? ?? canonicalOrder)
        .map((e) => e.toString())
        .toList(growable: false);
    if (!listEquals(rawOrder, canonicalOrder) &&
        !listEquals(rawOrder, legacyOrder)) {
      throw FormatException(
        'Heritage order must be $canonicalOrder, got $rawOrder',
      );
    }

    final banner = json['banner'] as Map<String, dynamic>? ?? const {};
    final variants = banner['variants'] as Map<String, dynamic>? ?? const {};
    final desktopMap = variants['desktop'] as Map<String, dynamic>? ?? const {};
    final mobileMap = variants['mobile'] as Map<String, dynamic>? ?? const {};

    HeritageBannerVariant parseVariant(
      Map<String, dynamic> map,
      HeritageBannerVariant fallbackVariant,
    ) {
      final fileRaw = map['file']?.toString();
      final masterRaw = map['master']?.toString();
      final sizeList = map['size'] as List<dynamic>?;
      final w = sizeList != null && sizeList.isNotEmpty
          ? (sizeList[0] as num).toInt()
          : fallbackVariant.width;
      final h = sizeList != null && sizeList.length > 1
          ? (sizeList[1] as num).toInt()
          : fallbackVariant.height;
      return HeritageBannerVariant(
        file: fileRaw != null
            ? _normalizeHeritagePath(fileRaw)
            : fallbackVariant.file,
        master: masterRaw != null
            ? _normalizeHeritagePath(masterRaw)
            : fallbackVariant.master,
        width: w,
        height: h,
      );
    }

    HeritageSlot parseSlot(
      Map<String, dynamic> map, {
      required bool isEmblem,
    }) {
      final id = map['id']?.toString() ?? '';
      final prov = _normalizeHeritagePath(map['file']?.toString() ?? '');
      final fin = _normalizeHeritagePath(map['final_file']?.toString() ?? '');
      final hasFinal = fin.isNotEmpty &&
          (availableAssets.contains(fin) ||
              availableAssets.contains('packages/design_system/$fin'));
      final resolved = hasFinal ? fin : prov;
      final focalRaw = map['focal'] as List<dynamic>?;
      final focal = focalRaw != null && focalRaw.length >= 2
          ? Alignment(
              ((focalRaw[0] as num).toDouble() * 2) - 1,
              ((focalRaw[1] as num).toDouble() * 2) - 1,
            )
          : const Alignment(0, -0.3);

      return HeritageSlot(
        id: id,
        file: prov,
        finalFile: fin,
        resolvedFile: resolved,
        isProvisional: !hasFinal,
        semanticLabel: map['semanticLabel']?.toString() ?? id,
        name: map['name']?.toString() ?? '',
        designation: map['designation']?.toString() ?? '',
        nameKn: map['name_kn']?.toString(),
        positionInBanner: map['position_in_banner']?.toString(),
        focal: focal,
        isEmblem: isEmblem,
      );
    }

    final rawSlots = (json['slots'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((s) => parseSlot(s, isEmblem: false))
        .toList(growable: false);
    final rawEmblem = json['emblem'] as Map<String, dynamic>?;
    final emblem = rawEmblem != null
        ? parseSlot(rawEmblem, isEmblem: true)
        : fallback.emblem;
    final rawSilverJubilee = json['silver_jubilee'] as Map<String, dynamic>?;
    final silverJubilee = rawSilverJubilee != null
        ? parseSlot(rawSilverJubilee, isEmblem: true)
        : _defaultSilverJubilee;

    final parsedSlots = rawSlots.length == 3 ? rawSlots : fallback.slots;
    final parsedIds = <String>[
      ...parsedSlots.map((s) => s.id),
      emblem.id,
      silverJubilee.id,
    ];
    if (!listEquals(parsedIds, canonicalOrder)) {
      throw FormatException(
        'Heritage slot order must match $canonicalOrder, got $parsedIds',
      );
    }

    final anyProvisional = parsedSlots.any((s) => s.isProvisional) ||
        emblem.isProvisional ||
        silverJubilee.isProvisional;

    return HeritageContent(
      order: canonicalOrder,
      slots: parsedSlots,
      emblem: emblem,
      silverJubilee: silverJubilee,
      desktopLight: parseVariant(
        desktopMap['light'] as Map<String, dynamic>? ?? const {},
        fallback.desktopLight,
      ),
      desktopDark: parseVariant(
        desktopMap['dark'] as Map<String, dynamic>? ?? const {},
        fallback.desktopDark,
      ),
      mobileLight: parseVariant(
        mobileMap['light'] as Map<String, dynamic>? ?? const {},
        fallback.mobileLight,
      ),
      mobileDark: parseVariant(
        mobileMap['dark'] as Map<String, dynamic>? ?? const {},
        fallback.mobileDark,
      ),
      desktopMinContainerWidth:
          (banner['desktop_min_container_width'] as num?)?.toDouble() ?? 720,
      bannerSemanticLabel:
          banner['semanticLabel']?.toString() ?? fallback.bannerSemanticLabel,
      provisional: anyProvisional,
    );
  }

  static const List<String> legacyOrder = <String>[
    'heritage_1',
    'heritage_2',
    'heritage_3',
    'college_emblem',
  ];

  static const List<String> canonicalOrder = <String>[
    'heritage_1',
    'heritage_2',
    'heritage_3',
    'college_emblem',
    'silver_jubilee_25',
  ];

  static const HeritageSlot _defaultSilverJubilee = HeritageSlot(
    id: 'silver_jubilee_25',
    file: '${_heritageAssetRoot}provisional/silver_jubilee_25.webp',
    finalFile: '${_heritageAssetRoot}final/silver_jubilee_25.webp',
    resolvedFile: '${_heritageAssetRoot}provisional/silver_jubilee_25.webp',
    isProvisional: true,
    positionInBanner: 'header row, right of college emblem',
    name: 'SJBIT Silver Jubilee – 25 Years of Excellence',
    designation: '25 Years of Excellence in Education · Silver Jubilee Year 2026',
    nameKn: 'ಎಸ್.ಜೆ.ಬಿ. ತಾಂತ್ರಿಕ ಮಹಾವಿದ್ಯಾಲಯ ರಜತ ಮಹೋತ್ಸವ – 25 ವರ್ಷಗಳ ಶ್ರೇಷ್ಠತೆ',
    semanticLabel: 'SJB Institute of Technology 25 Years Silver Jubilee 2026 logo',
    isEmblem: true,
  );

  static const String _heritageAssetRoot = 'assets/heritage/';
  static const String _jsonRelativePath = 'assets/heritage/heritage.json';
  static const String _jsonPackagedPath =
      'packages/design_system/assets/heritage/heritage.json';

  static const HeritageContent fallback = HeritageContent(
    order: canonicalOrder,
    slots: <HeritageSlot>[
      HeritageSlot(
        id: 'heritage_1',
        file: '${_heritageAssetRoot}provisional/heritage_1.webp',
        finalFile: '${_heritageAssetRoot}final/heritage_1.webp',
        resolvedFile: '${_heritageAssetRoot}provisional/heritage_1.webp',
        isProvisional: true,
        positionInBanner: 'left column, top',
        name:
            'Bhairavaikya Jagadguru Padmabhushana Sri Sri Sri Dr. Balagangadharanatha Mahaswamiji',
        designation:
            '71st Pontiff, Sri Adichunchanagiri Mahasamsthana Math · Founder President, Sri Adichunchanagiri Shikshana Trust®',
        nameKn:
            'ಭೈರವೈಕ್ಯ ಜಗದ್ಗುರು ಪದ್ಮಭೂಷಣ ಶ್ರೀ ಶ್ರೀ ಶ್ರೀ ಡಾ. ಬಾಲಗಂಗಾಧರನಾಥ ಮಹಾಸ್ವಾಮೀಜಿ',
        semanticLabel:
            'Bhairavaikya Jagadguru Padmabhushana Sri Sri Sri Dr. Balagangadharanatha Mahaswamiji',
      ),
      HeritageSlot(
        id: 'heritage_2',
        file: '${_heritageAssetRoot}provisional/heritage_3.webp',
        finalFile: '${_heritageAssetRoot}final/heritage_3.webp',
        resolvedFile: '${_heritageAssetRoot}provisional/heritage_3.webp',
        isProvisional: true,
        positionInBanner: 'right column, top',
        name: 'Jagadguru Sri Sri Sri Dr. Nirmalanandanatha Mahaswamiji',
        designation:
            '72nd Pontiff, Sri Adichunchanagiri Mahasamsthana Math · President, Sri Adichunchanagiri Shikshana Trust®',
        nameKn: 'ಜಗದ್ಗುರು ಶ್ರೀ ಶ್ರೀ ಶ್ರೀ ಡಾ. ನಿರ್ಮಲಾನಂದನಾಥ ಮಹಾಸ್ವಾಮೀಜಿ',
        semanticLabel:
            'Jagadguru Sri Sri Sri Dr. Nirmalanandanatha Mahaswamiji',
      ),
      HeritageSlot(
        id: 'heritage_3',
        file: '${_heritageAssetRoot}provisional/heritage_2.webp',
        finalFile: '${_heritageAssetRoot}final/heritage_2.webp',
        resolvedFile: '${_heritageAssetRoot}provisional/heritage_2.webp',
        isProvisional: true,
        positionInBanner: 'left column, bottom',
        name: 'Revered Sri Sri Dr. Prakashnath Swamiji',
        designation: 'Managing Director, BGS & SJB Group of Institutions',
        nameKn: 'ಪೂಜ್ಯ ಶ್ರೀ ಶ್ರೀ ಡಾ. ಪ್ರಕಾಶನಾಥ ಸ್ವಾಮೀಜಿ',
        semanticLabel: 'Revered Sri Sri Dr. Prakashnath Swamiji',
      ),
    ],
    emblem: HeritageSlot(
      id: 'college_emblem',
      file: '${_heritageAssetRoot}provisional/college_emblem.webp',
      finalFile: '${_heritageAssetRoot}final/college_emblem.svg',
      resolvedFile: '${_heritageAssetRoot}provisional/college_emblem.webp',
      isProvisional: true,
      positionInBanner: 'right column, bottom',
      semanticLabel: 'SJB Institute of Technology emblem',
      isEmblem: true,
    ),
    desktopLight: HeritageBannerVariant(
      file: '${_heritageAssetRoot}banner/heritage_laptop_light.webp',
      master: '${_heritageAssetRoot}banner/heritage_laptop_light.png',
      width: 2880,
      height: 560,
    ),
    desktopDark: HeritageBannerVariant(
      file: '${_heritageAssetRoot}banner/heritage_laptop_dark.webp',
      master: '${_heritageAssetRoot}banner/heritage_laptop_dark.png',
      width: 2880,
      height: 560,
    ),
    mobileLight: HeritageBannerVariant(
      file: '${_heritageAssetRoot}banner/heritage_mobile_light.webp',
      master: '${_heritageAssetRoot}banner/heritage_mobile_light.png',
      width: 1170,
      height: 450,
    ),
    mobileDark: HeritageBannerVariant(
      file: '${_heritageAssetRoot}banner/heritage_mobile_dark.webp',
      master: '${_heritageAssetRoot}banner/heritage_mobile_dark.png',
      width: 1170,
      height: 450,
    ),
    desktopMinContainerWidth: 720,
    bannerSemanticLabel:
        'SJB Institute of Technology, Sri Adichunchanagiri Shikshana Trust, Kengeri, Bengaluru 560 060. Jai Sri Gurudev.',
    provisional: true,
  );

  final List<String> order;
  final List<HeritageSlot> slots;
  final HeritageSlot emblem;
  final HeritageSlot silverJubilee;
  final HeritageBannerVariant desktopLight;
  final HeritageBannerVariant desktopDark;
  final HeritageBannerVariant mobileLight;
  final HeritageBannerVariant mobileDark;
  final double desktopMinContainerWidth;
  final String bannerSemanticLabel;
  final bool provisional;

  /// All five circular marks in strict canonical order:
  /// `heritage_1 -> heritage_2 -> heritage_3 -> college_emblem -> silver_jubilee_25`.
  List<HeritageSlot> get orderedMarks =>
      <HeritageSlot>[...slots, emblem, silverJubilee];

  HeritageBannerVariant bannerVariant({
    required bool desktop,
    required bool dark,
  }) {
    if (desktop) {
      return dark ? desktopDark : desktopLight;
    }
    return dark ? mobileDark : mobileLight;
  }

  static HeritageContent of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<HeritageScope>();
    return scope?.content ?? fallback;
  }

  /// Loads `assets/heritage/heritage.json` from the asset bundle and prefers
  /// `final/` assets automatically when bundled.
  static Future<HeritageContent> load({AssetBundle? bundle}) async {
    final effectiveBundle = bundle ?? rootBundle;
    String? rawJson;
    for (final candidate in const [_jsonPackagedPath, _jsonRelativePath]) {
      try {
        rawJson = await effectiveBundle.loadString(candidate);
        if (rawJson.isNotEmpty) break;
      } catch (_) {
        // Try next candidate path.
      }
    }
    if (rawJson == null || rawJson.isEmpty) {
      _warnIfProvisional(fallback);
      return fallback;
    }

    var availableAssets = const <String>{};
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(effectiveBundle);
      availableAssets = manifest.listAssets().toSet();
    } catch (_) {
      // Manifest unavailable in some test bundles; provisional files used.
    }

    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    final content =
        HeritageContent.fromJson(decoded, availableAssets: availableAssets);
    _warnIfProvisional(content);
    return content;
  }

  static String _normalizeHeritagePath(String raw) {
    if (raw.isEmpty) return raw;
    if (raw.startsWith(_heritageAssetRoot)) return raw;
    if (raw.startsWith('packages/design_system/$_heritageAssetRoot')) {
      return raw.replaceFirst('packages/design_system/', '');
    }
    return '$_heritageAssetRoot$raw';
  }

  static void _warnIfProvisional(HeritageContent content) {
    assert(
      () {
        if (content.provisional) {
          debugPrint(
            '[Heritage] Using provisional medallion assets; drop final assets '
            'into packages/design_system/assets/heritage/final/ before release.',
          );
        }
        for (final slot in content.slots) {
          if (!slot.hasConfirmedName) {
            debugPrint(
              '[Heritage] Slot ${slot.id} name/designation is TODO; confirm '
              'with administration in heritage.json.',
            );
          }
        }
        return true;
      }(),
      'Heritage debug check',
    );
  }
}

/// Provides [HeritageContent] synchronously down the widget tree.
class HeritageScope extends InheritedWidget {
  const HeritageScope({
    required this.content,
    required super.child,
    super.key,
  });

  final HeritageContent content;

  @override
  bool updateShouldNotify(HeritageScope oldWidget) =>
      oldWidget.content != content;
}

/// Asynchronous loader that resolves `assets/heritage/heritage.json` and
/// provides [HeritageScope] with [HeritageContent.fallback] initially.
class HeritageProvider extends StatefulWidget {
  const HeritageProvider({
    required this.child,
    this.initialContent,
    this.bundle,
    super.key,
  });

  final Widget child;
  final HeritageContent? initialContent;
  final AssetBundle? bundle;

  @override
  State<HeritageProvider> createState() => _HeritageProviderState();
}

class _HeritageProviderState extends State<HeritageProvider> {
  late HeritageContent _content =
      widget.initialContent ?? HeritageContent.fallback;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final loaded = await HeritageContent.load(bundle: widget.bundle);
    if (mounted) {
      setState(() => _content = loaded);
    }
  }

  @override
  Widget build(BuildContext context) {
    return HeritageScope(
      content: _content,
      child: widget.child,
    );
  }
}
