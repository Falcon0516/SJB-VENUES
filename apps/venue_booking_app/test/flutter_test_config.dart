import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Directory? _findDesignSystemFontsDir() {
  final candidates = [
    Directory('packages/design_system/assets/fonts'),
    Directory('../../packages/design_system/assets/fonts'),
  ];
  for (final dir in candidates) {
    if (dir.existsSync()) return dir;
  }
  return null;
}

Future<void> _loadFontFamily(
  Directory fontsDir,
  String familyName,
  List<String> fileNames,
) async {
  final loader = FontLoader(familyName);
  var loadedAny = false;
  for (final fileName in fileNames) {
    final file = File('${fontsDir.path}/$fileName');
    if (file.existsSync()) {
      final bytes = await file.readAsBytes();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
      loadedAny = true;
    }
  }
  if (loadedAny) {
    await loader.load();
  }
}

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fontsDir = _findDesignSystemFontsDir();
  if (fontsDir != null) {
    const interFiles = [
      'Inter-Regular.ttf',
      'Inter-Italic.ttf',
      'Inter-Medium.ttf',
      'Inter-SemiBold.ttf',
      'Inter-Bold.ttf',
    ];
    const frauncesFiles = ['Fraunces-Variable.ttf'];

    await Future.wait([
      _loadFontFamily(fontsDir, 'packages/design_system/Inter', interFiles),
      _loadFontFamily(fontsDir, 'Inter', interFiles),
      _loadFontFamily(
        fontsDir,
        'packages/design_system/Fraunces',
        frauncesFiles,
      ),
      _loadFontFamily(fontsDir, 'Fraunces', frauncesFiles),
    ]);
  }
  await testMain();
}
