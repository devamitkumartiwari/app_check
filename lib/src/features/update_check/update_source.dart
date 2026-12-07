import 'package:meta/meta.dart';

import '../../core/result.dart';
import '../rules/update_rules.dart';
import '../store_lookup/store_type.dart';
import 'update_status.dart';

/// Where an update check gets its answer.
@immutable
sealed class UpdateSource {
  const UpdateSource();

  /// Picks the best answer automatically: your [rules] first (when given), then the
  /// device's store (Google Play on Play installs, AppGallery on AppGallery installs
  /// when Huawei support is on), then a store version lookup.
  const factory UpdateSource.auto({UpdateSource? rules}) = AutoSource;

  /// Update rules (JSON) served over HTTPS.
  const factory UpdateSource.url(String url, {Map<String, String> headers}) = UrlSource;

  /// Update rules (JSON) bundled as a Flutter asset.
  const factory UpdateSource.asset(String path) = AssetSource;

  /// Update rules (JSON) given as a string.
  const factory UpdateSource.json(String json) = JsonSource;

  /// Update rules loaded by your own code (Firebase Remote Config, your API client, …).
  const factory UpdateSource.rulesLoader(String id, Future<AppCheckResult<UpdateRules>> Function() load) =
      RulesLoaderSource;

  /// Compares with the version published in a store. With [requireUpdate], any newer
  /// store version is treated as required.
  const factory UpdateSource.store({StoreType? store, String? storeId, String? appId, bool requireUpdate}) =
      StoreSource;

  /// Google Play's own update check (Android, Play installs).
  const factory UpdateSource.googlePlay() = GooglePlaySource;

  /// Huawei AppGallery's own update check (Android, needs `appcheck_kit.huawei=true`).
  const factory UpdateSource.appGallery() = AppGallerySource;

  /// Your own check function.
  const factory UpdateSource.callback(String id, Future<UpdateStatus> Function() check) = CallbackSource;

  /// Identifies the source in the cache.
  String get cacheKey;
}

final class AutoSource extends UpdateSource {
  const AutoSource({this.rules});

  final UpdateSource? rules;

  @override
  String get cacheKey => 'auto|${rules?.cacheKey ?? ''}';
}

/// Sources of update rules share this base.
sealed class RulesSource extends UpdateSource {
  const RulesSource();
}

final class UrlSource extends RulesSource {
  const UrlSource(this.url, {this.headers = const {}});

  final String url;
  final Map<String, String> headers;

  @override
  String get cacheKey => 'url|$url';
}

final class AssetSource extends RulesSource {
  const AssetSource(this.path);

  final String path;

  @override
  String get cacheKey => 'asset|$path';
}

final class JsonSource extends RulesSource {
  const JsonSource(this.json);

  final String json;

  @override
  String get cacheKey => 'json|${json.hashCode}';
}

final class RulesLoaderSource extends RulesSource {
  const RulesLoaderSource(this.id, this.load);

  final String id;
  final Future<AppCheckResult<UpdateRules>> Function() load;

  @override
  String get cacheKey => 'loader|$id';
}

final class StoreSource extends UpdateSource {
  const StoreSource({this.store, this.storeId, this.appId, this.requireUpdate = false});

  final StoreType? store;
  final String? storeId;
  final String? appId;
  final bool requireUpdate;

  @override
  String get cacheKey => 'store|${store?.name}|$storeId|$appId|$requireUpdate';
}

final class GooglePlaySource extends UpdateSource {
  const GooglePlaySource();

  @override
  String get cacheKey => 'play';
}

final class AppGallerySource extends UpdateSource {
  const AppGallerySource();

  @override
  String get cacheKey => 'appGallery';
}

final class CallbackSource extends UpdateSource {
  const CallbackSource(this.id, this.check);

  final String id;
  final Future<UpdateStatus> Function() check;

  @override
  String get cacheKey => 'callback|$id';
}
