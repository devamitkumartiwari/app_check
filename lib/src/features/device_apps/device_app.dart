import 'package:flutter/foundation.dart';

/// An app found on the device.
///
/// On Android every field may be filled. On iOS/macOS the OS only reveals whether a
/// URL scheme can be opened, so [packageName] holds that scheme and the rest is null.
@immutable
final class DeviceApp {
  const DeviceApp({
    required this.packageName,
    this.appName,
    this.versionName,
    this.versionCode,
    this.isSystemApp,
    this.isEnabled,
    this.icon,
    this.installerPackage,
    this.installedAt,
    this.updatedAt,
    this.targetSdk,
  });

  /// Android package name, or the checked URL scheme on Apple platforms.
  final String packageName;
  final String? appName;
  final String? versionName;
  final int? versionCode;
  final bool? isSystemApp;
  final bool? isEnabled;

  /// PNG bytes of the launcher icon (Android, when requested).
  final Uint8List? icon;

  /// Android: which store/installer installed it.
  final String? installerPackage;
  final DateTime? installedAt;
  final DateTime? updatedAt;
  final int? targetSdk;

  @override
  bool operator ==(Object other) =>
      other is DeviceApp &&
      other.packageName == packageName &&
      other.appName == appName &&
      other.versionName == versionName &&
      other.versionCode == versionCode &&
      other.isSystemApp == isSystemApp &&
      other.isEnabled == isEnabled &&
      listEquals(other.icon, icon) &&
      other.installerPackage == installerPackage &&
      other.installedAt == installedAt &&
      other.updatedAt == updatedAt &&
      other.targetSdk == targetSdk;

  @override
  int get hashCode => Object.hash(
    packageName,
    appName,
    versionName,
    versionCode,
    isSystemApp,
    isEnabled,
    icon == null ? null : Object.hashAll(icon!),
    installerPackage,
    installedAt,
    updatedAt,
    targetSdk,
  );

  @override
  String toString() => 'DeviceApp($packageName${versionName == null ? '' : ' $versionName'})';
}
