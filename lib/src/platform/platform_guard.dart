import 'dart:async';

import 'package:flutter/services.dart';

import '../core/result.dart';

/// Error codes the native side reports through `FlutterError(code, ...)`.
abstract final class NativeErrorCodes {
  static const notFound = 'NOT_FOUND';
  static const notFromStore = 'NOT_FROM_STORE';
  static const storeUnavailable = 'STORE_UNAVAILABLE';
  static const noActivity = 'NO_ACTIVITY';
  static const unsupported = 'UNSUPPORTED';
  static const permission = 'PERMISSION';
  static const invalidArgument = 'INVALID_ARGUMENT';
}

/// Runs a platform call and converts any exception into an [AppCheckResult].
Future<AppCheckResult<T>> guardPlatform<T>(String operation, Future<T> Function() call) async {
  try {
    return AppCheckSuccess(await call());
  } on PlatformException catch (e, st) {
    return AppCheckError(mapPlatformException(operation, e, st));
  } on MissingPluginException catch (e, st) {
    return AppCheckError(
      PlatformUnsupportedFailure('$operation: plugin not available on this platform', cause: e, stackTrace: st),
    );
  } on UnsupportedError catch (e, st) {
    return AppCheckError(PlatformUnsupportedFailure(e.message ?? operation, cause: e, stackTrace: st));
  } on TimeoutException catch (e, st) {
    return AppCheckError(TimeoutFailure('$operation timed out', cause: e, stackTrace: st));
  } on Object catch (e, st) {
    return AppCheckError(UnknownFailure('$operation failed: ${e.runtimeType}', cause: e, stackTrace: st));
  }
}

AppCheckFailure mapPlatformException(String operation, PlatformException e, StackTrace st) {
  final message = '$operation: ${e.message ?? e.code}';
  return switch (e.code) {
    NativeErrorCodes.notFound => NotFoundFailure(message, cause: e, stackTrace: st),
    NativeErrorCodes.notFromStore => NotInstalledFromStoreFailure(message, cause: e, stackTrace: st),
    NativeErrorCodes.storeUnavailable => StoreUnavailableFailure(message, cause: e, stackTrace: st),
    NativeErrorCodes.unsupported => PlatformUnsupportedFailure(message, cause: e, stackTrace: st),
    NativeErrorCodes.permission => PermissionFailure(message, cause: e, stackTrace: st),
    NativeErrorCodes.invalidArgument => InvalidArgumentFailure(message, cause: e, stackTrace: st),
    _ => UnknownFailure(message, cause: e, stackTrace: st),
  };
}
