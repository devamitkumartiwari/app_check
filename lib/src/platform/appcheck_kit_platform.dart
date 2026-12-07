import 'dart:async';

import '../core/app_platform.dart';
import '../features/app_info/app_info.dart';
import '../features/install_source/install_source.dart';
import '../features/device_apps/device_app.dart';
import '../features/app_gallery/app_gallery_models.dart';
import '../features/google_play/google_play_models.dart';
import 'pigeon_appcheck_kit_platform.dart';

/// Platform boundary of appcheck_kit. Android and Apple use [PigeonAppCheckPlatform];
/// Windows, Linux and Web register pure-Dart implementations.
///
/// Implementations may throw; the public API converts every exception into an
/// `AppCheckFailure`. Unsupported operations throw [UnsupportedError].
abstract base class AppCheckPlatform {
  AppCheckPlatform();

  /// The active implementation. Replace it in tests with `FakeAppCheckPlatform`.
  static AppCheckPlatform instance = PigeonAppCheckPlatform();

  /// The platform this implementation runs on.
  AppPlatform get platform => AppPlatform.current;

  Future<AppInfo> readAppInfo();

  Future<InstallOrigin> readInstallOrigin() async => const InstallOrigin(source: InstallSource.unknown);

  Future<DeviceApp?> findApp(String id) => _unsupported('findApp');

  Future<List<DeviceApp>> listApps({required bool withIcons, required bool includeSystemApps}) =>
      _unsupported('listApps');

  Future<bool> openApp(String id) => openUrl(id);

  Future<bool> openUrl(String url);

  /// Apple only: schemes declared in `LSApplicationQueriesSchemes`. Null elsewhere.
  Future<List<String>?> declaredUrlSchemes() async => null;

  Future<PlayUpdate> playCheckForUpdate() => _unsupported('playCheckForUpdate');

  Future<PlayFlowResult> playUpdateNow() => _unsupported('playUpdateNow');

  Future<PlayFlowResult> playDownloadInBackground() => _unsupported('playDownloadInBackground');

  Future<void> playInstallDownloaded() => _unsupported('playInstallDownloaded');

  Future<void> playSimulate(PlaySimulation? simulation) => _unsupported('playSimulate');

  Stream<PlayDownload> playDownloads() => const Stream.empty();

  /// False unless Huawei support is on (Android, `appcheck_kit.huawei=true`) and HMS Core works.
  Future<bool> appGalleryIsAvailable() async => false;

  Future<AppGalleryUpdate> appGalleryCheckForUpdate() => _unsupported('appGalleryCheckForUpdate');

  Future<bool> appGalleryShowUpdateDialog({required bool requireUpdate}) => _unsupported('appGalleryShowUpdateDialog');

  Future<T> _unsupported<T>(String operation) =>
      Future.error(UnsupportedError('$operation is not supported on ${platform.name}'));
}
