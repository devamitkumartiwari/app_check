import 'dart:convert';
import 'dart:io';

import '../../features/app_info/app_info.dart';
import 'windows_version_info.dart';

Future<AppInfo> readDesktopPackageInfo() async {
  final exe = File(Platform.resolvedExecutable);
  final exeName = exe.uri.pathSegments.last;
  final baseName = exeName.toLowerCase().endsWith('.exe') ? exeName.substring(0, exeName.length - 4) : exeName;

  if (Platform.isWindows) {
    final info = readWindowsVersionInfo(exe.path);
    if (info != null) {
      return AppInfo(
        packageName: info.internalName ?? baseName,
        appName: info.productName ?? baseName,
        version: info.version,
        buildNumber: info.buildNumber,
        osVersion: Platform.operatingSystemVersion,
      );
    }
  }

  // Linux bundle (and a fallback for Windows): data/flutter_assets/version.json.
  final versionJson = File(
    '${exe.parent.path}${Platform.pathSeparator}data'
    '${Platform.pathSeparator}flutter_assets${Platform.pathSeparator}version.json',
  );
  if (await versionJson.exists()) {
    final map = jsonDecode(await versionJson.readAsString()) as Map<String, Object?>;
    return AppInfo(
      packageName: (map['package_name'] as String?) ?? baseName,
      appName: (map['app_name'] as String?) ?? baseName,
      version: (map['version'] as String?) ?? '',
      buildNumber: (map['build_number'] as String?) ?? '',
      osVersion: Platform.operatingSystemVersion,
    );
  }
  throw UnsupportedError('Could not read the app version for ${Platform.operatingSystem}');
}

Future<bool> openDesktopUrl(String url) async {
  final ProcessResult result;
  if (Platform.isWindows) {
    // rundll32 avoids cmd.exe quoting issues with & in URLs.
    result = await Process.run('rundll32', ['url.dll,FileProtocolHandler', url]);
  } else if (Platform.isLinux) {
    result = await Process.run('xdg-open', [url]);
  } else if (Platform.isMacOS) {
    result = await Process.run('open', [url]);
  } else {
    throw UnsupportedError('openUrl is not supported on ${Platform.operatingSystem}');
  }
  return result.exitCode == 0;
}
