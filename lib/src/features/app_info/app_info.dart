import 'package:meta/meta.dart';

import '../../core/app_version.dart';

/// Identity and version of the running app, read natively (no package_info_plus needed).
@immutable
final class AppInfo {
  const AppInfo({
    required this.packageName,
    required this.appName,
    required this.version,
    required this.buildNumber,
    this.osVersion = '',
    this.installedAt,
    this.updatedAt,
  });

  /// Android package name, Apple bundle id, Windows internal name, web/linux package_name.
  final String packageName;
  final String appName;

  /// Version name, e.g. `1.4.0`.
  final String version;

  /// Build number / versionCode as text, e.g. `42`.
  final String buildNumber;

  /// OS version, e.g. `14` or `17.4`. Empty when unknown.
  final String osVersion;
  final DateTime? installedAt;
  final DateTime? updatedAt;

  AppVersion get appVersion => AppVersion.parse(version);

  /// [buildNumber] as an int, or 0 when not numeric.
  int get buildNumberInt => int.tryParse(buildNumber.trim()) ?? 0;

  AppInfo copyWith({String? packageName, String? appName, String? version, String? buildNumber, String? osVersion}) =>
      AppInfo(
        packageName: packageName ?? this.packageName,
        appName: appName ?? this.appName,
        version: version ?? this.version,
        buildNumber: buildNumber ?? this.buildNumber,
        osVersion: osVersion ?? this.osVersion,
        installedAt: installedAt,
        updatedAt: updatedAt,
      );

  @override
  bool operator ==(Object other) =>
      other is AppInfo &&
      other.packageName == packageName &&
      other.appName == appName &&
      other.version == version &&
      other.buildNumber == buildNumber &&
      other.osVersion == osVersion &&
      other.installedAt == installedAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(packageName, appName, version, buildNumber, osVersion, installedAt, updatedAt);

  @override
  String toString() => 'AppInfo($packageName $version+$buildNumber)';
}
