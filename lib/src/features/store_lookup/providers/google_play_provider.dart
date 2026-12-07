import 'dart:convert';

import 'package:meta/meta.dart';

import '../../../core/http_fetch.dart';
import '../../../core/result.dart';
import '../locale_resolver.dart';
import '../store_provider.dart';
import '../store_type.dart';

/// Google Play web listing.
///
/// **Best effort.** Play has no public version API. This provider reads the listing's
/// structured page data (`ds:5`, path `[1][2][140][0][0][0]`). As of late 2026 Google no
/// longer fills that field for most listings ("varies with device" or hidden), in which
/// case this returns a [ParseFailure]. On Android prefer Play In-App Updates or a remote
/// config; `AppCheck.check()` does that automatically. Pass a [fallback] provider (for
/// example your own backend) to be tried when the page has no version.
@experimental
final class GooglePlayProvider implements StoreProvider {
  const GooglePlayProvider({this.fallback});

  /// Tried when the page has no parsable version.
  final StoreProvider? fallback;

  @override
  StoreType get store => StoreType.googlePlay;

  @override
  Future<AppCheckResult<StoreListing>> fetch(StoreQuery query, StoreContext context) async {
    final locale = LocaleResolver.forGooglePlay(query.locale);
    final uri = Uri.https('play.google.com', '/store/apps/details', {
      'id': query.appId,
      'hl': locale.tag,
      if (locale.region != null) 'gl': locale.region!,
    });
    final body = await fetchText(context.client, uri, timeout: context.timeout, logger: context.logger);
    final AppCheckResult<StoreListing> primary = switch (body) {
      AppCheckSuccess<String>(:final value) => parse(value, packageName: query.appId),
      AppCheckError<String>(:final failure) => AppCheckError(failure),
    };
    final fb = fallback;
    if (primary.isSuccess || fb == null || primary.failureOrNull is NotFoundFailure) return primary;
    context.logger.info('Google Play page had no version; trying fallback provider');
    final second = await fb.fetch(query, context);
    if (second.isSuccess) return second;
    return AppCheckError(
      ParseFailure(
        'Google Play: ${primary.failureOrNull!.message}; fallback: ${second.failureOrNull!.message}',
        cause: second.failureOrNull!.cause,
        stackTrace: second.failureOrNull!.stackTrace,
      ),
    );
  }

  /// Parses a Play listing page. Visible for tests.
  static AppCheckResult<StoreListing> parse(String html, {required String packageName}) {
    final storeUrl = 'https://play.google.com/store/apps/details?id=$packageName';
    final data = _ds5(html);
    String? version;
    String? appName;
    String? notes;
    DateTime? updated;
    if (data != null) {
      final listedPackage = _at(data, [1, 2, 77, 0]);
      if (listedPackage is String && listedPackage != packageName) {
        return AppCheckError(ParseFailure('Google Play returned the listing of $listedPackage, not $packageName'));
      }
      final v = _at(data, [1, 2, 140, 0, 0, 0]);
      if (v is String) version = v.trim();
      final name = _at(data, [1, 2, 0, 0]);
      if (name is String) appName = name;
      final n = _at(data, [1, 2, 144, 1, 1]);
      if (n is String) notes = _htmlToText(n);
      final seconds = _at(data, [1, 2, 145, 0, 1, 0]);
      if (seconds is int) updated = DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
    }
    // Legacy layout: `[[["1.2.3"]],[[[33]]` (version followed by min SDK).
    version ??= RegExp(r'\[\[\["([^"\[\]]+)"\](?:,\[\])?\],\[\[\[\d+\]\]').firstMatch(html)?.group(1)?.trim();

    if (version == null || version.isEmpty) {
      return AppCheckError(
        ParseFailure(
          'Google Play does not publish the version of $packageName on its web listing; '
          'use Google Play updates (UpdateSource.googlePlay) or update rules',
        ),
      );
    }
    if (!RegExp(r'\d').hasMatch(version)) {
      return AppCheckError(ParseFailure('Google Play lists the version of $packageName as "$version"'));
    }
    return AppCheckSuccess(
      StoreListing(version: version, storeUrl: storeUrl, releaseNotes: notes, lastUpdated: updated, appName: appName),
    );
  }

  static List<Object?>? _ds5(String html) {
    final start = html.indexOf("AF_initDataCallback({key: 'ds:5'");
    if (start < 0) return null;
    final dataStart = html.indexOf('data:', start);
    final dataEnd = html.indexOf(', sideChannel:', dataStart);
    if (dataStart < 0 || dataEnd < 0) return null;
    try {
      final decoded = jsonDecode(html.substring(dataStart + 5, dataEnd));
      return decoded is List ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  static Object? _at(Object? node, List<int> path) {
    var current = node;
    for (final i in path) {
      if (current is! List || i >= current.length) return null;
      current = current[i];
    }
    return current;
  }

  static String _htmlToText(String s) => s
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .trim();
}
