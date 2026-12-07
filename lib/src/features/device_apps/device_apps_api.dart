import 'package:flutter/foundation.dart';

import '../../core/app_platform.dart';
import '../../core/logger.dart';
import '../../core/result.dart';
import '../../platform/appcheck_kit_platform.dart';
import '../../platform/platform_guard.dart';
import '../store_lookup/store_type.dart';
import '../store_lookup/store_urls.dart';
import 'device_app.dart';

/// `AppCheck.instance.deviceApps`: other apps on the device.
///
/// An app id is a **package name on Android** (`com.whatsapp`) and a **URL scheme on
/// iOS/macOS** (`whatsapp://`). Android 11+ needs `<queries>` entries (or
/// `QUERY_ALL_PACKAGES`) and iOS needs `LSApplicationQueriesSchemes` entries.
final class DeviceAppsApi {
  DeviceAppsApi({required this._platform, required this.logger});

  final AppCheckPlatform Function() _platform;
  final AppCheckLogger logger;

  /// Details of the app (on Android: version, installer, install and update time,
  /// target SDK), or `null` inside the success when it is not installed.
  Future<AppCheckResult<DeviceApp?>> findApp(String id) async {
    await _warnIfSchemeNotDeclared(id);
    return guardPlatform('findApp', () => _platform().findApp(id));
  }

  /// True when the app is installed. If the check itself fails, the answer is false.
  Future<bool> isInstalled(String id) async => (await findApp(id)).valueOrNull != null;

  /// [isInstalled] for several apps at once.
  Future<Map<String, bool>> areInstalled(Iterable<String> ids) async {
    final entries = await Future.wait(ids.map((id) async => MapEntry(id, await isInstalled(id))));
    return Map.fromEntries(entries);
  }

  /// Android only. All launchable apps, optionally with icons (slower) and system apps.
  /// Needs `QUERY_ALL_PACKAGES` to see every app on Android 11+.
  Future<AppCheckResult<List<DeviceApp>>> listApps({bool withIcons = true, bool includeSystemApps = true}) =>
      guardPlatform('listApps', () => _platform().listApps(withIcons: withIcons, includeSystemApps: includeSystemApps));

  /// Opens the app. A [NotFoundFailure] when it is not installed.
  Future<AppCheckResult<void>> openApp(String id) async {
    final result = await guardPlatform('openApp', () => _platform().openApp(id));
    return switch (result) {
      AppCheckSuccess<bool>(value: true) => const AppCheckSuccess(null),
      AppCheckSuccess<bool>() => AppCheckError(NotFoundFailure('$id could not be opened')),
      AppCheckError<bool>(:final failure) => AppCheckError(failure),
    };
  }

  /// Opens the app, or its store page when it is not installed.
  /// [storeAppId] is its package / bundle id when [id] is a URL scheme.
  Future<AppCheckResult<void>> openOrShowInStore(
    String id, {
    required StoreType store,
    String? storeAppId,
    String? storeId,
  }) async {
    final opened = await openApp(id);
    if (opened.isSuccess) return opened;
    final links = StoreUrls.forStore(store, packageName: storeAppId ?? id, storeId: storeId);
    if (links == null) {
      return AppCheckError(InvalidArgumentFailure('Not enough data to open ${store.name}'));
    }
    for (final url in links.candidates) {
      final opened = await guardPlatform('openUrl', () => _platform().openUrl(url));
      if (opened.valueOrNull ?? false) return const AppCheckSuccess(null);
    }
    return AppCheckError(StoreUnavailableFailure('Could not open ${store.name}'));
  }

  /// iOS/macOS: the schemes in [ids] that are missing from `LSApplicationQueriesSchemes`
  /// (iOS always reports those as "not installed"). Empty on other platforms.
  Future<List<String>> schemesMissingFromInfoPlist(Iterable<String> ids) async {
    final platform = _platform();
    if (!platform.platform.isApple) return const [];
    final declared = (await guardPlatform('declaredUrlSchemes', platform.declaredUrlSchemes)).valueOrNull;
    if (declared == null) return const [];
    final set = declared.map((s) => s.toLowerCase()).toSet();
    return [
      for (final id in ids)
        if (!set.contains(_scheme(id))) id,
    ];
  }

  Future<void> _warnIfSchemeNotDeclared(String id) async {
    if (!kDebugMode || !_platform().platform.isApple) return;
    final missing = await schemesMissingFromInfoPlist([id]);
    if (missing.isNotEmpty) {
      logger.warning(
        '"${_scheme(id)}" is not in LSApplicationQueriesSchemes; iOS will always report it as not installed. '
        'Add it to Info.plist (max 50 schemes).',
      );
    }
  }

  static String _scheme(String id) {
    final i = id.indexOf(':');
    return (i < 0 ? id : id.substring(0, i)).toLowerCase();
  }
}

/// True for platforms where installed-app checks exist.
bool supportsInstalledApps(AppPlatform p) => p == AppPlatform.android || p.isApple;
