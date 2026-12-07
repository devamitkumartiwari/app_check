import 'store_type.dart';

/// Deep link and web URL of a store listing.
final class StoreLinks {
  const StoreLinks({required this.web, this.deepLink});

  /// Opens the store app directly (preferred).
  final String? deepLink;

  /// Works everywhere, including without the store app.
  final String web;

  /// Deep link first, then web.
  List<String> get candidates => [?deepLink, web];
}

/// Builds store links. [id] is the package name (Android stores), the numeric App Store
/// id, the AppGallery `C…` id, or the Microsoft Store product id.
abstract final class StoreUrls {
  static StoreLinks? forStore(StoreType store, {String? packageName, String? storeId, String? countryCode}) {
    final pkg = packageName?.trim();
    final sid = storeId?.trim();
    switch (store) {
      case StoreType.googlePlay:
        if (pkg == null || pkg.isEmpty) return null;
        return StoreLinks(
          deepLink: 'market://details?id=$pkg',
          web: 'https://play.google.com/store/apps/details?id=$pkg',
        );
      case StoreType.appStore:
      case StoreType.macAppStore:
        if (sid == null || sid.isEmpty) return null;
        final id = sid.toLowerCase().startsWith('id') ? sid.substring(2) : sid;
        final cc = (countryCode == null || countryCode.isEmpty) ? '' : '${countryCode.toLowerCase()}/';
        final scheme = store == StoreType.macAppStore ? 'macappstore' : 'itms-apps';
        return StoreLinks(
          deepLink: '$scheme://apps.apple.com/${cc}app/id$id',
          web: 'https://apps.apple.com/${cc}app/id$id',
        );
      case StoreType.appGallery:
        if (sid != null && sid.isNotEmpty) {
          final id = sid.startsWith('C') ? sid : 'C$sid';
          return StoreLinks(deepLink: 'appmarket://details?appId=$id', web: 'https://appgallery.huawei.com/app/$id');
        }
        if (pkg == null || pkg.isEmpty) return null;
        return StoreLinks(deepLink: 'appmarket://details?id=$pkg', web: 'https://appgallery.huawei.com/#/app/$pkg');
      case StoreType.ruStore:
        if (pkg == null || pkg.isEmpty) return null;
        return StoreLinks(
          deepLink: 'rustore://apps.rustore.ru/app/$pkg',
          web: 'https://www.rustore.ru/catalog/app/$pkg',
        );
      case StoreType.apkPure:
        if (pkg == null || pkg.isEmpty) return null;
        return StoreLinks(web: 'https://apkpure.com/app/$pkg');
      case StoreType.samsungGalaxyStore:
        if (pkg == null || pkg.isEmpty) return null;
        return StoreLinks(
          deepLink: 'samsungapps://ProductDetail/$pkg',
          web: 'https://galaxystore.samsung.com/detail/$pkg',
        );
      case StoreType.microsoftStore:
        if (sid == null || sid.isEmpty) return null;
        return StoreLinks(
          deepLink: 'ms-windows-store://pdp/?productid=$sid',
          web: 'https://apps.microsoft.com/detail/$sid',
        );
    }
  }
}
