import 'package:flutter/material.dart';

/// Resolves a `/api/v1`-relative path against [baseUrl], avoiding duplicate
/// `/api/v1/api/v1` prefixes when `baseUrl` already ends with `/api/v1`.
String resolveV1Path(String baseUrl, String v1RelativePath) {
  final base = baseUrl.replaceFirst(RegExp(r'/+$'), '');
  final clean =
      v1RelativePath.startsWith('/') ? v1RelativePath : '/$v1RelativePath';
  if (base.endsWith('/api/v1')) {
    return clean;
  }
  return '/api/v1$clean';
}

/// Builds a user-scoped SharedPreferences cache key isolated under `renter_<userId>`.
String renterCacheKey(String baseKey, String? userId) {
  final trimmed = userId?.trim();
  if (trimmed != null && trimmed.isNotEmpty) {
    return '${baseKey}_renter_$trimmed';
  }
  return '${baseKey}_renter_guest';
}

/// Converts backend CMS `body_html` into clean readable plain text.
String htmlToPlainText(String raw) {
  if (raw.trim().isEmpty) return '';
  var text = raw
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<li\b[^>]*>', caseSensitive: false), '\n• ')
      .replaceAll(RegExp('</li>', caseSensitive: false), '')
      .replaceAll(
        RegExp('</(p|div|h[1-6]|ul|ol|blockquote|tr)>', caseSensitive: false),
        '\n\n',
      )
      .replaceAll(RegExp('<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&#x27;', "'");
  text = text.replaceAll(RegExp(r'[ \t]+\n'), '\n');
  text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return text.trim();
}

/// Formats backend `faqs` CMS `groups` (`title` + `items[{q, a}]`) into structured text.
String formatCmsFaqGroups(List<dynamic> groups) {
  final buffer = StringBuffer();
  for (final group in groups) {
    if (group is! Map) continue;
    final title = (group['title'] ?? '').toString().trim();
    final items = group['items'];
    if (items is! List || items.isEmpty) continue;
    if (buffer.isNotEmpty) buffer.writeln('\n');
    if (title.isNotEmpty) {
      buffer.writeln(title);
    }
    var idx = 1;
    for (final item in items) {
      if (item is! Map) continue;
      final q = htmlToPlainText((item['q'] ?? item['question'] ?? '').toString());
      final a = htmlToPlainText((item['a'] ?? item['answer'] ?? '').toString());
      if (q.isEmpty && a.isEmpty) continue;
      if (idx > 1) buffer.writeln();
      if (q.isNotEmpty) buffer.writeln('$idx. $q');
      if (a.isNotEmpty) buffer.writeln('   $a');
      idx++;
    }
  }
  return buffer.toString().trim();
}

String _formatHoursThreshold(int hours) {
  if (hours >= 24 && hours % 24 == 0) {
    final days = hours ~/ 24;
    return days == 1 ? '24 hours' : '$days days';
  }
  return hours == 1 ? '1 hour' : '$hours hours';
}

/// Formats backend `cancellation.tiers` or `cancellation_override` maps into ordered display rows.
List<({String window, String refund})> formatCancellationTierRows(
  List<Map<String, dynamic>> rawTiers,
) {
  if (rawTiers.isEmpty) return const [];

  final parsed = <({int minHours, int refundPercent, String? customLabel})>[];
  for (final tier in rawTiers) {
    final rawHours = tier['min_hours_before'] ?? tier['hours_before'];
    final rawRefund = tier['refund_percent'];
    if (rawHours is! num || rawRefund is! num) continue;
    final customLabel = (tier['label'] ?? tier['window'])?.toString().trim();
    parsed.add((
      minHours: rawHours.toInt(),
      refundPercent: rawRefund.toInt().clamp(0, 100),
      customLabel:
          customLabel != null && customLabel.isNotEmpty ? customLabel : null,
    ),);
  }
  if (parsed.isEmpty) return const [];

  parsed.sort((a, b) => b.minHours.compareTo(a.minHours));
  final rows = <({String window, String refund})>[];
  for (var i = 0; i < parsed.length; i++) {
    final current = parsed[i];
    final String window;
    if (current.customLabel != null) {
      window = current.customLabel!;
    } else if (i == 0) {
      window =
          '${_formatHoursThreshold(current.minHours)} or more before start';
    } else {
      final upper = parsed[i - 1].minHours;
      if (current.minHours <= 0) {
        window = 'Under ${_formatHoursThreshold(upper)} before start';
      } else {
        window =
            '${_formatHoursThreshold(current.minHours)} to ${_formatHoursThreshold(upper)} before start';
      }
    }
    final refund = current.refundPercent <= 0
        ? 'No rental refund'
        : '${current.refundPercent}% rental refund';
    rows.add((window: window, refund: refund));
  }
  return rows;
}

/// Formats cancellation tiers into multi-line plain text for CMS policy viewers.
String formatCancellationTiersText(List<Map<String, dynamic>> rawTiers) {
  final rows = formatCancellationTierRows(rawTiers);
  if (rows.isEmpty) return '';
  return rows.map((r) => '• ${r.window}: ${r.refund}.').join('\n');
}

/// Parses a `#RRGGBB` or `#AARRGGBB` hex string safely into a [Color].
Color? parseHexColor(String? raw) {
  if (raw == null) return null;
  final hex = raw.trim().replaceFirst('#', '');
  if (hex.length == 6) {
    final rgb = int.tryParse(hex, radix: 16);
    if (rgb == null) return null;
    return Color.fromARGB(255, (rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255);
  }
  if (hex.length == 8) {
    final argb = int.tryParse(hex, radix: 16);
    if (argb == null) return null;
    return Color.fromARGB(
      (argb >> 24) & 255,
      (argb >> 16) & 255,
      (argb >> 8) & 255,
      argb & 255,
    );
  }
  return null;
}
