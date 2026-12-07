import 'dart:developer' as developer;

enum AppCheckLogLevel { debug, info, warning, error }

/// One log line emitted by appcheck_kit. Messages never contain query strings or personal data.
final class AppCheckLogRecord {
  const AppCheckLogRecord(this.level, this.message, {this.error, this.stackTrace});

  final AppCheckLogLevel level;
  final String message;
  final Object? error;
  final StackTrace? stackTrace;

  @override
  String toString() => '[appcheck_kit] ${level.name}: $message${error == null ? '' : ' ($error)'}';
}

typedef AppCheckLogSink = void Function(AppCheckLogRecord record);

/// Internal logger. Silent unless [enabled] or a [sink] is set.
final class AppCheckLogger {
  AppCheckLogger({this.enabled = false, this.sink, this.minLevel = AppCheckLogLevel.debug});

  bool enabled;
  AppCheckLogSink? sink;
  AppCheckLogLevel minLevel;

  void debug(String message) => _log(AppCheckLogLevel.debug, message);
  void info(String message) => _log(AppCheckLogLevel.info, message);
  void warning(String message, [Object? error, StackTrace? stackTrace]) =>
      _log(AppCheckLogLevel.warning, message, error, stackTrace);
  void error(String message, [Object? error, StackTrace? stackTrace]) =>
      _log(AppCheckLogLevel.error, message, error, stackTrace);

  void _log(AppCheckLogLevel level, String message, [Object? error, StackTrace? stackTrace]) {
    if (level.index < minLevel.index) return;
    final record = AppCheckLogRecord(level, message, error: error, stackTrace: stackTrace);
    final s = sink;
    if (s != null) {
      s(record);
    } else if (enabled) {
      developer.log(
        message,
        name: 'appcheck_kit',
        level: 500 + level.index * 200,
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Removes the query string and fragment so tokens or user ids never reach logs.
  static String redactUrl(Uri uri) {
    if (!uri.hasQuery && !uri.hasFragment && uri.userInfo.isEmpty) return uri.toString();
    return Uri(
      scheme: uri.scheme.isEmpty ? null : uri.scheme,
      host: uri.hasAuthority ? uri.host : null,
      port: uri.hasPort ? uri.port : null,
      path: uri.path,
    ).toString();
  }
}
