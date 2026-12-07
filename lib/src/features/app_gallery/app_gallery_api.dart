import '../../core/app_platform.dart';
import '../../core/result.dart';
import '../../platform/appcheck_kit_platform.dart';
import '../../platform/platform_guard.dart';
import 'app_gallery_models.dart';

/// `AppCheck.instance.appGallery`: Huawei AppGallery updates through HMS Core.
///
/// Android only, and off by default. Switch it on with one line in your app's
/// `android/gradle.properties`:
///
/// ```properties
/// appcheck_kit.huawei=true
/// ```
///
/// While it is off, [isAvailable] is false and the other calls return a failure.
final class AppGalleryApi {
  AppGalleryApi({required this._platform});

  final AppCheckPlatform Function() _platform;

  /// True when Huawei support is on and HMS Core works on this device.
  Future<bool> isAvailable() async {
    final p = _platform();
    if (p.platform != AppPlatform.android) return false;
    return (await guardPlatform('appGalleryIsAvailable', p.appGalleryIsAvailable)).getOrElse((_) => false);
  }

  /// Asks AppGallery whether a newer release of the running app is published.
  Future<AppCheckResult<AppGalleryUpdate>> checkForUpdate() async {
    final p = _platform();
    if (p.platform != AppPlatform.android) {
      return const AppCheckError(PlatformUnsupportedFailure('AppGallery updates are only available on Android'));
    }
    if (!await isAvailable()) {
      return const AppCheckError(
        NotInstalledFromStoreFailure('AppGallery is not available (HMS Core missing, or appcheck_kit.huawei is off)'),
      );
    }
    final r = await guardPlatform('appGalleryCheckForUpdate', p.appGalleryCheckForUpdate);
    if (r case AppCheckError(:final failure)) return AppCheckError(failure);
    final update = r.valueOrNull!;
    if (update.status == AppGalleryUpdate.statusUpdateAvailable || update.status == AppGalleryUpdate.statusUpToDate) {
      return AppCheckSuccess(update);
    }
    return AppCheckError(
      StoreUnavailableFailure('AppGallery check failed (status ${update.status}): ${update.failReason ?? '-'}'),
    );
  }

  /// Shows AppGallery's own update dialog for the release found by the last
  /// [checkForUpdate]. Returns false when there was nothing to show.
  Future<AppCheckResult<bool>> showUpdateDialog({bool requireUpdate = false}) => guardPlatform(
    'appGalleryShowUpdateDialog',
    () => _platform().appGalleryShowUpdateDialog(requireUpdate: requireUpdate),
  );
}
