import 'package:meta/meta.dart';

import '../../../core/http_fetch.dart';
import '../../../core/result.dart';
import '../store_provider.dart';
import '../store_type.dart';
import 'json_ld.dart';

/// ApkPure listing. **Best effort**: ApkPure sits behind bot protection that may refuse
/// automated requests (then a [NetworkFailure] is returned). The locale is ignored.
/// An empty or whitespace-only version is a [ParseFailure].
@experimental
final class ApkPureProvider implements StoreProvider {
  const ApkPureProvider();

  @override
  StoreType get store => StoreType.apkPure;

  @override
  Future<AppCheckResult<StoreListing>> fetch(StoreQuery query, StoreContext context) async {
    // ApkPure routes by the last path segment; the slug is free text.
    final uri = Uri.https('apkpure.com', '/${query.appId}/${query.appId}');
    final body = await fetchText(context.client, uri, timeout: context.timeout, logger: context.logger);
    return switch (body) {
      AppCheckSuccess<String>(:final value) => parse(value, packageName: query.appId),
      AppCheckError<String>(:final failure) => AppCheckError(failure),
    };
  }

  /// Visible for tests.
  static AppCheckResult<StoreListing> parse(String html, {required String packageName}) {
    String? version;
    for (final app in softwareApplicationsFromJsonLd(html)) {
      final v = '${app['softwareVersion'] ?? ''}'.trim();
      if (v.isNotEmpty) {
        version = v;
        break;
      }
    }
    version ??= RegExp(r'data-dt-version="([^"]*)"').firstMatch(html)?.group(1)?.trim();
    version ??= RegExp(r'itemprop="softwareVersion"[^>]*>\s*([^<\s][^<]*?)\s*<').firstMatch(html)?.group(1)?.trim();
    if (version == null || version.isEmpty) {
      return AppCheckError(ParseFailure('ApkPure page for $packageName has no version'));
    }
    return AppCheckSuccess(StoreListing(version: version, storeUrl: 'https://apkpure.com/$packageName/$packageName'));
  }
}
