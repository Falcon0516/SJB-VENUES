import 'dart:io';

/// Static token-discipline checker (prompt 10 §1 & prompt 02 §12).
///
/// Fails if Dart files outside `packages/design_system` (and tests/generated code)
/// contain raw `Color(0x`, `Colors.` material swatches, raw `TextStyle(fontSize`,
/// or `Duration(milliseconds:` in UI widgets.
void main() {
  final root = Directory.current;
  final targets = ['packages', 'apps']
      .map((dir) => Directory('${root.path}/$dir'))
      .where((d) => d.existsSync());

  final rules = <String, RegExp>{
    'raw hex Color(0x...)': RegExp(r'Color\s*\(\s*0x'),
    'raw Material Colors.*': RegExp(r'\bColors\.(?!transparent\b)[a-zA-Z]+'),
    'raw TextStyle(fontSize: ...)': RegExp(r'TextStyle\s*\([^)]*fontSize\s*:'),
    'raw UI Duration(milliseconds: ...)':
        RegExp(r'Duration\s*\(\s*milliseconds\s*:'),
  };

  final violations = <String>[];

  for (final dir in targets) {
    for (final entity in dir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final p = entity.path.replaceAll(r'\', '/');
      // Allow inside design_system itself (except gallery should also respect tokens)
      if (p.contains('/packages/design_system/lib/') ||
          p.contains('/packages/design_system/tool/') ||
          p.contains('/packages/core/') ||
          p.contains('/packages/api_client/') ||
          p.contains('/packages/auth/') ||
          p.contains('/test/') ||
          p.endsWith('.g.dart') ||
          p.endsWith('.freezed.dart')) {
        continue;
      }

      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('//')) continue;
        for (final entry in rules.entries) {
          if (entry.value.hasMatch(line)) {
            violations.add('${entity.path}:${i + 1}: ${entry.key} -> ${line.trim()}');
          }
        }
      }
    }
  }

  if (violations.isEmpty) {
    stdout.writeln('Token check passed: 0 violations outside design_system.');
    exit(0);
  }

  stderr.writeln('Token discipline violations found (${violations.length}):');
  for (final v in violations) {
    stderr.writeln('  $v');
  }
  exit(1);
}
