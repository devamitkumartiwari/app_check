import '../../../core/http_fetch.dart';
import '../../../core/result.dart';
import '../store_provider.dart';
import '../store_type.dart';
import 'json_ld.dart';

/// VK RuStore: `SoftwareApplication.softwareVersion` from the listing's JSON-LD.
/// The locale is ignored.
final class RuStoreProvider implements StoreProvider {
  const RuStoreProvider();

  @override
  StoreType get store => StoreType.ruStore;

  @override
  Future<AppCheckResult<StoreListing>> fetch(StoreQuery query, StoreContext context) async {
    final uri = Uri.https('www.rustore.ru', '/catalog/app/${query.appId}');
    final body = await fetchText(context.client, uri, timeout: context.timeout, logger: context.logger);
    return switch (body) {
      AppCheckSuccess<String>(:final value) => parse(value, packageName: query.appId),
      AppCheckError<String>(:final failure) => AppCheckError(failure),
    };
  }

  /// Visible for tests.
  static AppCheckResult<StoreListing> parse(String html, {required String packageName}) {
    final apps = softwareApplicationsFromJsonLd(html);
    for (final app in apps) {
      final version = '${app['softwareVersion'] ?? ''}'.trim();
      if (version.isEmpty) continue;
      return AppCheckSuccess(
        StoreListing(
          version: version,
          storeUrl: 'https://www.rustore.ru/catalog/app/$packageName',
          appName: app['name'] as String?,
          lastUpdated: DateTime.tryParse('${app['dateModified'] ?? ''}'),
        ),
      );
    }
    return AppCheckError(
      ParseFailure(
        apps.isEmpty
            ? 'RuStore page for $packageName has no SoftwareApplication JSON-LD'
            : 'RuStore page for $packageName has no softwareVersion',
      ),
    );
  }
}
