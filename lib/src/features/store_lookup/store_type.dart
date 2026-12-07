import '../../core/app_platform.dart';
import '../install_source/install_source.dart';

/// App stores appcheck_kit can look up and/or open.
enum StoreType {
  googlePlay,
  appStore,
  macAppStore,
  appGallery,
  ruStore,
  apkPure,
  samsungGalaxyStore,
  microsoftStore;

  /// The store the running app most likely came from / should update from.
  static StoreType? defaultFor(AppPlatform platform, {InstallSource? installOrigin}) {
    final fromInstall = switch (installOrigin) {
      InstallSource.googlePlay => googlePlay,
      InstallSource.huaweiAppGallery => appGallery,
      InstallSource.ruStore => ruStore,
      InstallSource.apkPure => apkPure,
      InstallSource.samsungGalaxyStore => samsungGalaxyStore,
      InstallSource.appStore || InstallSource.testFlight => appStore,
      InstallSource.macAppStore => macAppStore,
      _ => null,
    };
    if (fromInstall != null && fromInstall.platforms.contains(platform)) return fromInstall;
    return switch (platform) {
      AppPlatform.android => googlePlay,
      AppPlatform.ios => appStore,
      AppPlatform.macos => macAppStore,
      AppPlatform.windows => microsoftStore,
      _ => null,
    };
  }

  /// Platforms whose apps this store distributes.
  Set<AppPlatform> get platforms => switch (this) {
    appStore => const {AppPlatform.ios},
    macAppStore => const {AppPlatform.macos},
    microsoftStore => const {AppPlatform.windows},
    _ => const {AppPlatform.android},
  };

  static StoreType? tryParse(String? name) {
    if (name == null) return null;
    final key = name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    for (final s in values) {
      if (s.name.toLowerCase() == key) return s;
    }
    return switch (key) {
      'play' || 'playstore' || 'googleplaystore' => googlePlay,
      'itunes' || 'ios' || 'applestore' => appStore,
      'huawei' || 'huaweiappgallery' => appGallery,
      'rustorevk' || 'vkrustore' => ruStore,
      'galaxystore' || 'samsung' => samsungGalaxyStore,
      'windows' || 'msstore' => microsoftStore,
      _ => null,
    };
  }
}
