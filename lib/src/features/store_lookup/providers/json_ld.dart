import 'dart:convert';

/// Extracts every schema.org `SoftwareApplication` object from the page's JSON-LD.
List<Map<String, Object?>> softwareApplicationsFromJsonLd(String html) {
  final found = <Map<String, Object?>>[];
  final scripts = RegExp(
    r'<script[^>]*type="application/ld\+json"[^>]*>(.*?)</script>',
    dotAll: true,
    caseSensitive: false,
  ).allMatches(html);
  void visit(Object? node) {
    if (node is Map) {
      final type = node['@type'];
      final isApp =
          type == 'SoftwareApplication' ||
          type == 'MobileApplication' ||
          (type is List && (type.contains('SoftwareApplication') || type.contains('MobileApplication')));
      if (isApp) found.add(Map<String, Object?>.from(node));
      node.values.forEach(visit);
    } else if (node is List) {
      node.forEach(visit);
    }
  }

  for (final m in scripts) {
    try {
      visit(jsonDecode(m.group(1)!.trim()));
    } on FormatException {
      // Ignore malformed blocks; other blocks may still be valid.
    }
  }
  return found;
}
