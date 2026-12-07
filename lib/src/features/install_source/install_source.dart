import 'package:meta/meta.dart';

/// Where the running app was installed from.
enum InstallSource {
  googlePlay,
  huaweiAppGallery,
  samsungGalaxyStore,
  ruStore,
  amazonAppstore,
  xiaomiGetApps,
  oppoAppMarket,
  vivoAppStore,
  apkPure,

  /// Installed by tapping an APK (package installer UI).
  sideload,

  /// No installer recorded: usually `adb install` or `flutter run`.
  none,

  appStore,
  testFlight,
  macAppStore,

  /// Apple debug / development-signed build.
  debug,
  simulator,

  unknown;

  /// True for a public store listing (updates can come from it).
  bool get isStore => switch (this) {
    googlePlay ||
    huaweiAppGallery ||
    samsungGalaxyStore ||
    ruStore ||
    amazonAppstore ||
    xiaomiGetApps ||
    oppoAppMarket ||
    vivoAppStore ||
    apkPure ||
    appStore ||
    macAppStore => true,
    _ => false,
  };

  /// Maps an Android installer package name.
  static InstallSource fromAndroidInstaller(String? installer) {
    if (installer == null || installer.isEmpty) return none;
    return _androidInstallers[installer] ?? unknown;
  }

  /// Maps the native Apple environment string. [isMac] selects the Mac App Store.
  static InstallSource fromAppleEnvironment(String? environment, {required bool isMac}) => switch (environment) {
    'appStore' => isMac ? macAppStore : appStore,
    'testFlight' => testFlight,
    'simulator' => simulator,
    'debug' => debug,
    _ => unknown,
  };

  static const Map<String, InstallSource> _androidInstallers = {
    'com.android.vending': googlePlay,
    'com.google.android.feedback': googlePlay,
    'com.huawei.appmarket': huaweiAppGallery,
    'com.sec.android.app.samsungapps': samsungGalaxyStore,
    'ru.vk.store': ruStore,
    'com.amazon.venezia': amazonAppstore,
    'com.xiaomi.market': xiaomiGetApps,
    'com.xiaomi.mipicks': xiaomiGetApps,
    'com.heytap.market': oppoAppMarket,
    'com.oppo.market': oppoAppMarket,
    'com.bbk.appstore': vivoAppStore,
    'com.apkpure.aegon': apkPure,
    'com.google.android.packageinstaller': sideload,
    'com.android.packageinstaller': sideload,
    'com.samsung.android.packageinstaller': sideload,
    'com.miui.packageinstaller': sideload,
  };
}

/// Install source plus the raw native values it was derived from.
@immutable
final class InstallOrigin {
  const InstallOrigin({required this.source, this.installerPackage, this.initiatingPackage, this.appleEnvironment});

  final InstallSource source;

  /// Android installer package, if any.
  final String? installerPackage;

  /// Android 11+: the package that initiated the install.
  final String? initiatingPackage;

  /// Apple: `appStore`, `testFlight`, `simulator` or `debug`.
  final String? appleEnvironment;

  @override
  bool operator ==(Object other) =>
      other is InstallOrigin &&
      other.source == source &&
      other.installerPackage == installerPackage &&
      other.initiatingPackage == initiatingPackage &&
      other.appleEnvironment == appleEnvironment;

  @override
  int get hashCode => Object.hash(source, installerPackage, initiatingPackage, appleEnvironment);

  @override
  String toString() => 'InstallOrigin(${source.name}, installer: $installerPackage)';
}
