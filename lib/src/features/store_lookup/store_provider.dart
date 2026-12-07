import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

import '../../core/clock.dart';
import '../../core/logger.dart';
import '../../core/result.dart';
import 'store_type.dart';

/// What to look up.
@immutable
final class StoreQuery {
  const StoreQuery({required this.appId, required this.locale, this.storeId});

  /// Android package name or Apple bundle id.
  final String appId;

  /// Store-specific listing id (App Store track id, AppGallery `C…` id).
  final String? storeId;

  /// Raw locale as passed by the caller; each provider validates it its own way.
  final String locale;
}

/// What a store listing says about the app.
@immutable
final class StoreListing {
  const StoreListing({
    required this.version,
    required this.storeUrl,
    this.releaseNotes,
    this.minimumOsVersion,
    this.storeId,
    this.lastUpdated,
    this.appName,
  });

  final String version;
  final String storeUrl;
  final String? releaseNotes;
  final String? minimumOsVersion;
  final String? storeId;
  final DateTime? lastUpdated;
  final String? appName;

  @override
  bool operator ==(Object other) =>
      other is StoreListing &&
      other.version == version &&
      other.storeUrl == storeUrl &&
      other.releaseNotes == releaseNotes &&
      other.minimumOsVersion == minimumOsVersion &&
      other.storeId == storeId &&
      other.lastUpdated == lastUpdated &&
      other.appName == appName;

  @override
  int get hashCode => Object.hash(version, storeUrl, releaseNotes, minimumOsVersion, storeId, lastUpdated, appName);

  @override
  String toString() => 'StoreListing($version, $storeUrl)';
}

/// Shared dependencies handed to providers.
@immutable
final class StoreContext {
  const StoreContext({
    required this.client,
    required this.timeout,
    required this.logger,
    this.clock = const SystemClock(),
  });

  final http.Client client;
  final Duration timeout;
  final AppCheckLogger logger;
  final Clock clock;
}

/// Looks up the published version of an app in one store.
///
/// Implement this to add a store or to replace a built-in provider
/// (e.g. with your own backend), then `AppCheck.addStore`.
abstract interface class StoreProvider {
  StoreType get store;

  Future<AppCheckResult<StoreListing>> fetch(StoreQuery query, StoreContext context);
}

/// Store → provider map. Later registrations replace earlier ones.
final class StoreProviderRegistry {
  StoreProviderRegistry([Iterable<StoreProvider> providers = const []]) {
    providers.forEach(register);
  }

  final Map<StoreType, StoreProvider> _providers = {};

  void register(StoreProvider provider) => _providers[provider.store] = provider;

  StoreProvider? operator [](StoreType store) => _providers[store];

  Iterable<StoreType> get stores => _providers.keys;
}
