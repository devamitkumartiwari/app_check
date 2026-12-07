import 'dart:async';

import '../core/app_platform.dart';
import '../features/app_gallery/app_gallery_models.dart';
import '../features/app_info/app_info.dart';
import '../features/install_source/install_source.dart';
import '../features/device_apps/device_app.dart';
import '../features/google_play/google_play_models.dart';
import 'appcheck_kit_platform.dart';
import 'generated/messages.g.dart';

/// Android + iOS/macOS implementation backed by the generated Pigeon API.
final class PigeonAppCheckPlatform extends AppCheckPlatform {
  PigeonAppCheckPlatform({AppCheckHostApi? api}) : _api = api ?? AppCheckHostApi();

  final AppCheckHostApi _api;
  Stream<PlayDownload>? _downloads;

  @override
  Future<AppInfo> readAppInfo() async {
    final m = await _api.readAppInfo();
    return AppInfo(
      packageName: m.appId,
      appName: m.appName,
      version: m.version,
      buildNumber: m.buildNumber,
      osVersion: m.osVersion,
      installedAt: _time(m.installedAtMs),
      updatedAt: _time(m.updatedAtMs),
    );
  }

  @override
  Future<InstallOrigin> readInstallOrigin() async {
    final m = await _api.readInstallOrigin();
    final p = platform;
    final source = p.isApple
        ? InstallSource.fromAppleEnvironment(m.appleEnvironment, isMac: p == AppPlatform.macos)
        : InstallSource.fromAndroidInstaller(m.installerPackage);
    return InstallOrigin(
      source: source,
      installerPackage: m.installerPackage,
      initiatingPackage: m.initiatingPackage,
      appleEnvironment: m.appleEnvironment,
    );
  }

  @override
  Future<DeviceApp?> findApp(String id) async {
    final m = await _api.findApp(id);
    return m == null ? null : _app(m);
  }

  @override
  Future<List<DeviceApp>> listApps({required bool withIcons, required bool includeSystemApps}) async => [
    for (final m in await _api.listApps(withIcons, includeSystemApps)) _app(m),
  ];

  @override
  Future<bool> openApp(String id) => _api.openApp(id);

  @override
  Future<bool> openUrl(String url) => _api.openUrl(url);

  @override
  Future<List<String>?> declaredUrlSchemes() async => platform.isApple ? await _api.declaredUrlSchemes() : null;

  @override
  Future<PlayUpdate> playCheckForUpdate() async {
    final m = await _api.playCheckForUpdate();
    return PlayUpdate(
      availability: PlayAvailability.fromValue(m.availability),
      canUpdateNow: m.canUpdateNow,
      canDownloadInBackground: m.canDownloadInBackground,
      updateNowBlockers: List.unmodifiable(m.updateNowBlockers ?? const []),
      backgroundDownloadBlockers: List.unmodifiable(m.backgroundDownloadBlockers ?? const []),
      availableVersionCode: m.availableVersionCode,
      downloadStage: DownloadStage.fromValue(m.downloadStage),
      packageName: m.packageName,
      daysSinceRelease: m.daysSinceRelease,
      priority: m.priority,
      bytesDownloaded: m.bytesDownloaded,
      totalBytes: m.totalBytes,
    );
  }

  @override
  Future<PlayFlowResult> playUpdateNow() async => _flowResult(await _api.playUpdateNow());

  @override
  Future<PlayFlowResult> playDownloadInBackground() async => _flowResult(await _api.playDownloadInBackground());

  @override
  Future<void> playInstallDownloaded() => _api.playInstallDownloaded();

  @override
  Future<void> playSimulate(PlaySimulation? simulation) => _api.playSimulate(
    simulation == null
        ? null
        : PlaySimulationMsg(
            availableVersionCode: simulation.availableVersionCode,
            priority: simulation.priority,
            daysSinceRelease: simulation.daysSinceRelease,
            userDeclines: simulation.userDeclines,
            downloadFails: simulation.downloadFails,
          ),
  );

  @override
  Stream<PlayDownload> playDownloads() => _downloads ??= platform == AppPlatform.android
      ? _playDownloadEvents()
            .map(
              (m) => PlayDownload(
                stage: DownloadStage.fromValue(m.stage),
                bytesDownloaded: m.bytesDownloaded,
                totalBytes: m.totalBytes,
                errorCode: m.errorCode,
              ),
            )
            .asBroadcastStream()
      : const Stream.empty();

  @override
  Future<bool> appGalleryIsAvailable() async => platform == AppPlatform.android && await _api.appGalleryIsAvailable();

  @override
  Future<AppGalleryUpdate> appGalleryCheckForUpdate() async {
    final m = await _api.appGalleryCheckForUpdate();
    return AppGalleryUpdate(
      status: m.status,
      versionName: m.versionName,
      versionCode: m.versionCode,
      releaseNotes: m.releaseNotes,
      isRequired: m.isRequired ?? false,
      failReason: m.failReason,
    );
  }

  @override
  Future<bool> appGalleryShowUpdateDialog({required bool requireUpdate}) =>
      _api.appGalleryShowUpdateDialog(requireUpdate);

  static PlayFlowResult _flowResult(PlayFlowResultMsg m) => switch (m) {
    PlayFlowResultMsg.accepted => PlayFlowResult.accepted,
    PlayFlowResultMsg.declined => PlayFlowResult.declined,
    PlayFlowResultMsg.failed => PlayFlowResult.failed,
  };

  static DeviceApp _app(DeviceAppMsg m) => DeviceApp(
    packageName: m.id,
    appName: m.name,
    versionName: m.versionName,
    versionCode: m.versionCode,
    isSystemApp: m.isSystemApp,
    isEnabled: m.isEnabled,
    icon: m.icon,
    installerPackage: m.installerPackage,
    installedAt: _time(m.installedAtMs),
    updatedAt: _time(m.updatedAtMs),
    targetSdk: m.targetSdk,
  );

  static DateTime? _time(int? ms) => ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
}

/// The generated event-channel function, kept in one place.
Stream<PlayDownloadMsg> _playDownloadEvents() => playDownloads();
