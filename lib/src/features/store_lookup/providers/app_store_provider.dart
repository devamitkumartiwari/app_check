import 'dart:convert';

import '../../../core/http_fetch.dart';
import '../../../core/result.dart';
import '../locale_resolver.dart';
import '../store_provider.dart';
import '../store_type.dart';

/// Apple App Store / Mac App Store through the public iTunes Lookup API.
///
/// The storefront comes from the locale's region (see [LocaleResolver.forAppStore]).
/// A cache-busting parameter is added because the lookup CDN can serve stale versions
/// for hours after a release.
final class AppStoreProvider implements StoreProvider {
  const AppStoreProvider({this.store = StoreType.appStore});

  @override
  final StoreType store;

  @override
  Future<AppCheckResult<StoreListing>> fetch(StoreQuery query, StoreContext context) async {
    final locale = LocaleResolver.forAppStore(query.locale);
    if (locale is AppCheckError<StoreLocale>) return AppCheckError(locale.failure);
    final country = (locale as AppCheckSuccess<StoreLocale>).value.region!;

    final id = query.storeId?.replaceFirst(RegExp('^id', caseSensitive: false), '');
    final uri = Uri.https('itunes.apple.com', '/lookup', {
      if (id != null && id.isNotEmpty) 'id': id else 'bundleId': query.appId,
      'country': country.toLowerCase(),
      '_cb': '${context.clock.now().millisecondsSinceEpoch}',
    });
    final body = await fetchText(
      context.client,
      uri,
      timeout: context.timeout,
      headers: const {},
      logger: context.logger,
    );
    if (body is AppCheckError<String>) {
      final f = body.failure;
      if (f is NetworkFailure && f.statusCode == 400) {
        return AppCheckError(
          InvalidArgumentFailure(
            'App Store rejected storefront "$country" (locale "${query.locale}"); check the country code',
          ),
        );
      }
      return AppCheckError(f);
    }
    return parse((body as AppCheckSuccess<String>).value, query: query, country: country);
  }

  /// Parses an iTunes Lookup response. Visible for tests.
  static AppCheckResult<StoreListing> parse(String body, {required StoreQuery query, required String country}) {
    try {
      final json = jsonDecode(body);
      if (json is! Map) return const AppCheckError(ParseFailure('App Store response is not an object'));
      final results = json['results'];
      if (results is! List || results.isEmpty) {
        return AppCheckError(
          NotFoundFailure('${query.appId} was not found in the ${country.toUpperCase()} App Store storefront'),
        );
      }
      final r = results.first;
      if (r is! Map) return const AppCheckError(ParseFailure('App Store result is not an object'));
      final version = (r['version'] as String?)?.trim() ?? '';
      if (version.isEmpty) {
        return const AppCheckError(ParseFailure('App Store result has no version'));
      }
      final url = (r['trackViewUrl'] as String?) ?? '';
      return AppCheckSuccess(
        StoreListing(
          version: version,
          storeUrl: url.replaceFirst(RegExp(r'\?uo=\d+$'), ''),
          releaseNotes: r['releaseNotes'] as String?,
          minimumOsVersion: r['minimumOsVersion'] as String?,
          storeId: r['trackId']?.toString(),
          lastUpdated: DateTime.tryParse((r['currentVersionReleaseDate'] as String?) ?? ''),
          appName: r['trackName'] as String?,
        ),
      );
    } on Object catch (e, st) {
      return AppCheckError(ParseFailure('App Store response could not be parsed', cause: e, stackTrace: st));
    }
  }
}
