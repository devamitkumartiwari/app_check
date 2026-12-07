import '../../../core/result.dart';
import '../../../platform/appcheck_kit_platform.dart';
import '../../../platform/platform_guard.dart';
import '../../app_gallery/app_gallery_api.dart';
import '../store_provider.dart';
import '../store_type.dart';
import '../store_urls.dart';

/// AppGallery version lookup through HMS Core (needs `appcheck_kit.huawei=true`).
///
/// HMS only answers for the running app, so another app id returns an
/// [InvalidArgumentFailure].
final class AppGalleryProvider implements StoreProvider {
  AppGalleryProvider({required this._platform});

  final AppCheckPlatform Function() _platform;

  @override
  StoreType get store => StoreType.appGallery;

  @override
  Future<AppCheckResult<StoreListing>> fetch(StoreQuery query, StoreContext context) async {
    final platform = _platform();
    final own = (await guardPlatform('readAppInfo', platform.readAppInfo)).valueOrNull;
    if (own == null || own.packageName != query.appId) {
      return const AppCheckError(InvalidArgumentFailure('AppGallery can only be asked about the running app'));
    }
    final result = await AppGalleryApi(platform: () => platform).checkForUpdate();
    if (result case AppCheckError(:final failure)) return AppCheckError(failure);
    final update = result.valueOrNull!;
    final version = update.isAvailable ? update.versionName : own.version;
    if (version == null || version.isEmpty) return const AppCheckError(ParseFailure('AppGallery returned no version'));
    return AppCheckSuccess(
      StoreListing(
        version: version,
        storeUrl: StoreUrls.forStore(StoreType.appGallery, packageName: own.packageName, storeId: query.storeId)!.web,
        releaseNotes: update.releaseNotes,
        storeId: query.storeId,
      ),
    );
  }
}
