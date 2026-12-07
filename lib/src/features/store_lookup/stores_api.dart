import 'package:meta/meta.dart';

import '../../core/app_version.dart';
import '../../core/result.dart';
import '../../platform/appcheck_kit_platform.dart';
import '../../platform/platform_guard.dart';
import '../app_info/app_info.dart';
import 'store_provider.dart';
import 'store_type.dart';

/// What a store says about the latest published version of an app.
@immutable
final class StoreRelease {
  const StoreRelease({
    required this.installedVersion,
    required this.storeVersion,
    required this.storeUrl,
    required this.store,
    this.releaseNotes,
    this.minimumOsVersion,
    this.storeId,
    this.lastUpdated,
  });

  /// The version installed on this device.
  final String installedVersion;

  /// The version published in the store.
  final String storeVersion;

  /// Link to the store listing.
  final String storeUrl;

  /// The store that answered.
  final StoreType store;

  /// "What's new" text, when the store provides it.
  final String? releaseNotes;

  /// Lowest OS version the store build supports, when known.
  final String? minimumOsVersion;

  /// Store listing id (for example the App Store numeric id).
  final String? storeId;

  /// When the listing was last updated, when known.
  final DateTime? lastUpdated;

  /// True when [storeVersion] is newer than [installedVersion].
  bool get isNewer => AppVersion.isNewer(storeVersion, installedVersion);

  @override
  bool operator ==(Object other) =>
      other is StoreRelease &&
      other.installedVersion == installedVersion &&
      other.storeVersion == storeVersion &&
      other.storeUrl == storeUrl &&
      other.store == store &&
      other.releaseNotes == releaseNotes &&
      other.minimumOsVersion == minimumOsVersion &&
      other.storeId == storeId &&
      other.lastUpdated == lastUpdated;

  @override
  int get hashCode => Object.hash(
    installedVersion,
    storeVersion,
    storeUrl,
    store,
    releaseNotes,
    minimumOsVersion,
    storeId,
    lastUpdated,
  );

  @override
  String toString() => 'StoreRelease(${store.name}: $installedVersion → $storeVersion, isNewer: $isNewer)';
}

/// `AppCheck.instance.stores`: asks a store which version is published.
final class StoresApi {
  StoresApi({required this._platform, required this.registry, required this._context});

  final AppCheckPlatform Function() _platform;
  final StoreContext Function() _context;
  final StoreProviderRegistry registry;

  /// The latest release of an app in a store. Never throws.
  ///
  /// Everything is optional:
  /// - [store] defaults to the store the app was installed from, else the platform's main store.
  /// - [appId] (Android package / Apple bundle id) defaults to the running app.
  /// - [storeId] is the store listing id, needed by some stores (App Store numeric id, AppGallery `C…`).
  /// - [locale] picks the storefront: `en-US`, `ar_AE`, or an App Store country such as `us`.
  /// - [installedVersion] defaults to the running app's version.
  ///
  /// When both [appId] and [installedVersion] are given, nothing is read from the device.
  Future<AppCheckResult<StoreRelease>> latestRelease({
    StoreType? store,
    String? appId,
    String? storeId,
    String locale = 'en-US',
    String? installedVersion,
  }) async {
    final platform = _platform();
    var id = appId;
    var installed = installedVersion;
    if (id == null || installed == null) {
      final info = await guardPlatform<AppInfo>('readAppInfo', platform.readAppInfo);
      if (info is AppCheckError<AppInfo>) return AppCheckError(info.failure);
      final value = (info as AppCheckSuccess<AppInfo>).value;
      id ??= value.packageName;
      installed ??= value.version;
    }
    var target = store;
    if (target == null) {
      final origin = await guardPlatform('readInstallOrigin', platform.readInstallOrigin);
      target = StoreType.defaultFor(platform.platform, installOrigin: origin.valueOrNull?.source);
    }
    if (target == null) {
      return AppCheckError(PlatformUnsupportedFailure('No default store on ${platform.platform.name}; pass a store'));
    }
    final provider = registry[target];
    if (provider == null) {
      return AppCheckError(
        StoreUnavailableFailure(
          'No version lookup for ${target.name}'
          '${target == StoreType.appGallery ? ' (set appcheck_kit.huawei=true, or use update rules)' : ''}',
        ),
      );
    }
    if (id.trim().isEmpty) {
      return const AppCheckError(InvalidArgumentFailure('appId is empty'));
    }
    final listing = await provider.fetch(StoreQuery(appId: id, storeId: storeId, locale: locale), _context());
    final installedNow = installed;
    final answeredBy = target;
    return listing.map(
      (l) => StoreRelease(
        installedVersion: installedNow,
        storeVersion: l.version,
        storeUrl: l.storeUrl,
        store: answeredBy,
        releaseNotes: l.releaseNotes,
        minimumOsVersion: l.minimumOsVersion,
        storeId: l.storeId ?? storeId,
        lastUpdated: l.lastUpdated,
      ),
    );
  }
}
