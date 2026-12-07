import '../../core/app_platform.dart';
import '../../core/result.dart';
import '../update_check/update_channel.dart';
import '../update_check/update_status.dart';
import '../install_source/install_source.dart';
import '../store_lookup/store_type.dart';
import '../store_lookup/store_urls.dart';
import 'app_gallery_api.dart';
import 'app_gallery_models.dart';

/// Asks Huawei AppGallery (through HMS Core). Used by `UpdateSource.auto()` for apps
/// installed from AppGallery, and, with [includeUnverifiedInstalls], for debug builds.
final class AppGalleryChannel implements UpdateChannel {
  const AppGalleryChannel({this.includeUnverifiedInstalls = false});

  final bool includeUnverifiedInstalls;

  @override
  String get id => 'appGallery';

  @override
  bool appliesTo(UpdateContext context) {
    if (context.platform != AppPlatform.android) return false;
    final source = context.installOrigin.source;
    return source == InstallSource.huaweiAppGallery || (includeUnverifiedInstalls && !source.isStore);
  }

  @override
  Future<AppCheckResult<UpdateStatus>> evaluate(UpdateContext context) async {
    final result = await AppGalleryApi(platform: () => context.native).checkForUpdate();
    return result.map((update) => fromAppGalleryUpdate(update, context));
  }

  /// Turns AppGallery's answer into a status. Visible for tests.
  static UpdateStatus fromAppGalleryUpdate(AppGalleryUpdate update, UpdateContext context) {
    final appId = context.info.packageName;
    final base = UpdateStatus(
      updateAvailable: false,
      updateRequired: false,
      reason: StatusReason.upToDate,
      installedVersion: context.info.version,
      installedBuild: context.info.buildNumberInt,
      appId: appId,
      store: StoreType.appGallery.name,
      storeUrl: StoreUrls.forStore(StoreType.appGallery, packageName: appId)?.web,
    );
    final newer =
        update.isAvailable && (update.versionCode == null || update.versionCode! > context.info.buildNumberInt);
    if (!newer) {
      return base.copyWith(latestVersion: update.versionName ?? context.info.version, latestBuild: update.versionCode);
    }
    return base.copyWith(
      updateAvailable: true,
      updateRequired: update.isRequired,
      reason: update.isRequired ? StatusReason.mustUpdate : StatusReason.newVersionAvailable,
      latestVersion: update.versionName,
      latestBuild: update.versionCode,
      minimumVersion: update.isRequired ? update.versionName : null,
      releaseNotes: update.releaseNotes,
    );
  }
}
