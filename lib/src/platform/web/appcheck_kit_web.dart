import 'dart:convert';

import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

import '../../features/app_info/app_info.dart';
import '../appcheck_kit_platform.dart';

/// Web implementation: version from the `version.json` Flutter emits next to
/// `index.html`, URLs opened with `window.open`.
final class AppCheckWeb extends AppCheckPlatform {
  AppCheckWeb({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Called by Flutter's generated web plugin registrant.
  static void registerWith(Registrar registrar) => AppCheckPlatform.instance = AppCheckWeb();

  @override
  Future<AppInfo> readAppInfo() async {
    final base = Uri.parse(web.window.document.baseURI);
    // Cache-buster: a stale service-worker copy would hide a new deployment.
    final uri = base
        .resolve('version.json')
        .replace(queryParameters: {'cachebuster': DateTime.now().millisecondsSinceEpoch.toString()});
    final response = await _client.get(uri);
    if (response.statusCode != 200) {
      throw UnsupportedError('version.json not found (HTTP ${response.statusCode})');
    }
    final map = jsonDecode(response.body) as Map<String, Object?>;
    return AppInfo(
      packageName: (map['package_name'] as String?) ?? '',
      appName: (map['app_name'] as String?) ?? '',
      version: (map['version'] as String?) ?? '',
      buildNumber: (map['build_number'] as String?) ?? '',
      osVersion: web.window.navigator.userAgent,
    );
  }

  @override
  Future<bool> openUrl(String url) async {
    final opened = web.window.open(url, '_blank');
    return opened != null;
  }
}
