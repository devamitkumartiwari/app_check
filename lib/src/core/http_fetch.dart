import 'dart:async';

import 'package:http/http.dart' as http;

import 'logger.dart';
import 'result.dart';

/// Browser-like headers; some stores serve stripped pages to unknown agents.
const Map<String, String> kDefaultHttpHeaders = {
  'User-Agent':
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36',
  'Accept-Language': 'en-US,en;q=0.9',
};

/// GETs [uri] and returns the body, or a typed failure. Never throws.
///
/// * 404 or 410 → [NotFoundFailure]
/// * any other non-2xx → [NetworkFailure] with the status
/// * timeout → [TimeoutFailure]
Future<AppCheckResult<String>> fetchText(
  http.Client client,
  Uri uri, {
  required Duration timeout,
  Map<String, String> headers = kDefaultHttpHeaders,
  AppCheckLogger? logger,
}) async {
  final safeUrl = AppCheckLogger.redactUrl(uri);
  try {
    logger?.debug('GET $safeUrl');
    final response = await client.get(uri, headers: headers).timeout(timeout);
    final status = response.statusCode;
    if (status == 404 || status == 410) {
      return AppCheckError(NotFoundFailure('$safeUrl returned HTTP $status'));
    }
    if (status < 200 || status >= 300) {
      return AppCheckError(NetworkFailure('$safeUrl returned HTTP $status', statusCode: status));
    }
    return AppCheckSuccess(response.body);
  } on TimeoutException catch (e, st) {
    return AppCheckError(
      TimeoutFailure('$safeUrl timed out after ${timeout.inMilliseconds} ms', cause: e, stackTrace: st),
    );
  } on Object catch (e, st) {
    return AppCheckError(NetworkFailure('$safeUrl failed: ${e.runtimeType}', cause: e, stackTrace: st));
  }
}
