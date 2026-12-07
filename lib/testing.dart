/// Test doubles for appcheck_kit. Import from your tests:
/// `import 'package:appcheck_kit/testing.dart';`
library;

import 'dart:async';

import 'src/core/app_platform.dart';
import 'src/core/clock.dart';
import 'src/core/result.dart';
import 'src/features/app_gallery/app_gallery_models.dart';
import 'src/features/app_info/app_info.dart';
import 'src/features/install_source/install_source.dart';
import 'src/features/device_apps/device_app.dart';
import 'src/features/google_play/google_play_models.dart';
import 'src/features/store_lookup/store_provider.dart';
import 'src/features/store_lookup/store_type.dart';
import 'src/platform/appcheck_kit_platform.dart';

export 'src/core/kv_store.dart' show InMemoryKeyValueStore;

/// A clock you move by hand.
final class FakeClock implements Clock {
  FakeClock([DateTime? start]) : _now = start ?? DateTime.utc(2026, 1, 1, 12);

  DateTime _now;

  @override
  DateTime now() => _now;

  void advance(Duration d) => _now = _now.add(d);

  set time(DateTime value) => _now = value;
}

/// Scriptable platform. Every field can be changed between calls; set an `*Error`
/// to make the call throw it (e.g. a `PlatformException`).
final class FakeAppCheckPlatform extends AppCheckPlatform {
  FakeAppCheckPlatform({
    this.fakePlatform = AppPlatform.android,
    AppInfo? appInfo,
    this.installOrigin = const InstallOrigin(source: InstallSource.googlePlay, installerPackage: 'com.android.vending'),
    Map<String, DeviceApp>? installedApps,
  }) : appInfo =
           appInfo ??
           const AppInfo(
             packageName: 'com.example.app',
             appName: 'Example',
             version: '1.0.0',
             buildNumber: '1',
             osVersion: '14',
           ),
       installedApps = installedApps ?? {};

  AppPlatform fakePlatform;
  AppInfo appInfo;
  InstallOrigin installOrigin;
  Map<String, DeviceApp> installedApps;
  List<String>? declaredSchemes;

  PlayUpdate? playUpdate;
  PlayFlowResult updateNowResult = PlayFlowResult.accepted;
  PlayFlowResult backgroundResult = PlayFlowResult.accepted;
  PlaySimulation? playSimulation;

  bool appGalleryAvailable = false;
  AppGalleryUpdate? appGalleryUpdate;

  /// `requireUpdate` of every AppGallery dialog shown, in order.
  final List<bool> appGalleryDialogs = [];

  Object? appInfoError;
  Object? playError;

  /// URLs passed to [openUrl], in order.
  final List<String> openedUrls = [];

  /// URLs [openUrl] reports as failing.
  final Set<String> failingUrls = {};

  int installDownloadedCalls = 0;
  int appInfoCalls = 0;

  final StreamController<PlayDownload> downloadController = StreamController.broadcast();

  /// Closes [downloadController].
  Future<void> dispose() => downloadController.close();

  @override
  AppPlatform get platform => fakePlatform;

  @override
  Future<AppInfo> readAppInfo() async {
    appInfoCalls++;
    if (appInfoError != null) throw appInfoError!;
    return appInfo;
  }

  @override
  Future<InstallOrigin> readInstallOrigin() async => installOrigin;

  @override
  Future<DeviceApp?> findApp(String id) async => installedApps[id];

  @override
  Future<List<DeviceApp>> listApps({required bool withIcons, required bool includeSystemApps}) async => [
    for (final a in installedApps.values)
      if (includeSystemApps || a.isSystemApp != true) a,
  ];

  @override
  Future<bool> openApp(String id) async => installedApps.containsKey(id);

  @override
  Future<bool> openUrl(String url) async {
    openedUrls.add(url);
    return !failingUrls.contains(url);
  }

  @override
  Future<List<String>?> declaredUrlSchemes() async => declaredSchemes;

  @override
  Future<PlayUpdate> playCheckForUpdate() async {
    if (playError != null) throw playError!;
    final info = playUpdate;
    if (info == null) throw UnsupportedError('No fake Play update info set');
    return info;
  }

  @override
  Future<PlayFlowResult> playUpdateNow() async => updateNowResult;

  @override
  Future<PlayFlowResult> playDownloadInBackground() async => backgroundResult;

  @override
  Future<void> playInstallDownloaded() async => installDownloadedCalls++;

  @override
  Future<void> playSimulate(PlaySimulation? simulation) async => playSimulation = simulation;

  @override
  Stream<PlayDownload> playDownloads() => downloadController.stream;

  @override
  Future<bool> appGalleryIsAvailable() async => appGalleryAvailable;

  @override
  Future<AppGalleryUpdate> appGalleryCheckForUpdate() async {
    final update = appGalleryUpdate;
    if (update == null) throw UnsupportedError('No fake AppGallery update set');
    return update;
  }

  @override
  Future<bool> appGalleryShowUpdateDialog({required bool requireUpdate}) async {
    appGalleryDialogs.add(requireUpdate);
    return appGalleryUpdate?.isAvailable ?? false;
  }
}

/// A store provider returning canned results.
final class FakeStoreProvider implements StoreProvider {
  FakeStoreProvider(this.store, this.result, {this.delay = Duration.zero});

  @override
  final StoreType store;
  AppCheckResult<StoreListing> result;
  Duration delay;
  final List<StoreQuery> queries = [];

  @override
  Future<AppCheckResult<StoreListing>> fetch(StoreQuery query, StoreContext context) async {
    queries.add(query);
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return result;
  }
}
