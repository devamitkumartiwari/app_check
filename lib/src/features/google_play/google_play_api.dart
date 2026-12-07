import 'package:flutter/foundation.dart';

import '../../core/result.dart';
import '../../platform/appcheck_kit_platform.dart';
import '../../platform/platform_guard.dart';
import 'google_play_models.dart';

/// `AppCheck.instance.googlePlay`: Google Play in-app updates.
///
/// Android only, and only for builds installed from Google Play. Elsewhere every call
/// returns a [PlatformUnsupportedFailure] or [NotInstalledFromStoreFailure].
/// For local testing use [simulate].
final class GooglePlayApi {
  GooglePlayApi({required this._platform});

  final AppCheckPlatform Function() _platform;

  /// Asks Google Play about an update. Call it before [updateNow] or [downloadInBackground].
  Future<AppCheckResult<PlayUpdate>> checkForUpdate() =>
      guardPlatform('playCheckForUpdate', () => _platform().playCheckForUpdate());

  /// Full-screen update handled by Play. The app restarts on success, so
  /// [PlayFlowResult.accepted] may never be delivered.
  Future<AppCheckResult<PlayFlowResult>> updateNow() =>
      guardPlatform('playUpdateNow', () => _platform().playUpdateNow());

  /// Starts a background download. Listen to [downloadProgress]; when the stage is
  /// [DownloadStage.downloaded], call [installDownloaded].
  Future<AppCheckResult<PlayFlowResult>> downloadInBackground() =>
      guardPlatform('playDownloadInBackground', () => _platform().playDownloadInBackground());

  /// Installs the downloaded update (the app restarts).
  Future<AppCheckResult<void>> installDownloaded() =>
      guardPlatform('playInstallDownloaded', () => _platform().playInstallDownloaded());

  /// Progress of a background download.
  Stream<PlayDownload> get downloadProgress => _platform().playDownloads();

  /// Debug builds only: simulates a Google Play update, so the whole flow (including
  /// Play's own screens) can be tried without uploading a release. Pass null to stop.
  Future<AppCheckResult<void>> simulate(PlaySimulation? simulation) async {
    if (kReleaseMode) {
      return const AppCheckError(PlatformUnsupportedFailure('Play update simulation is disabled in release builds'));
    }
    return guardPlatform('playSimulate', () => _platform().playSimulate(simulation));
  }
}
