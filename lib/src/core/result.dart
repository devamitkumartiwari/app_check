import 'package:meta/meta.dart';

/// Why an appcheck_kit operation did not produce a value.
///
/// The public API never throws: every failure is returned as one of these.
/// Use an exhaustive `switch` to handle each case.
@immutable
sealed class AppCheckFailure {
  const AppCheckFailure(this.message, {this.cause, this.stackTrace});

  /// Human-readable description, safe to log (contains no PII).
  final String message;

  /// The underlying error, if any.
  final Object? cause;
  final StackTrace? stackTrace;

  /// Short machine-friendly name, e.g. `network`.
  String get code;

  @override
  String toString() => 'AppCheckFailure.$code: $message';

  @override
  bool operator ==(Object other) =>
      other is AppCheckFailure && other.runtimeType == runtimeType && other.message == message;

  @override
  int get hashCode => Object.hash(runtimeType, message);
}

/// The request could not reach the server or got a non-success status.
final class NetworkFailure extends AppCheckFailure {
  const NetworkFailure(super.message, {this.statusCode, super.cause, super.stackTrace});

  /// HTTP status, when a response was received.
  final int? statusCode;

  @override
  String get code => 'network';
}

/// The operation exceeded its per-request timeout or overall deadline.
final class TimeoutFailure extends AppCheckFailure {
  const TimeoutFailure(super.message, {super.cause, super.stackTrace});

  @override
  String get code => 'timeout';
}

/// A response or config was received but could not be understood.
final class ParseFailure extends AppCheckFailure {
  const ParseFailure(super.message, {super.cause, super.stackTrace});

  @override
  String get code => 'parse';
}

/// The app, listing or platform entry does not exist.
final class NotFoundFailure extends AppCheckFailure {
  const NotFoundFailure(super.message, {super.cause, super.stackTrace});

  @override
  String get code => 'notFound';
}

/// The store / update service is not available on this device
/// (e.g. no Play Store, no HMS Core).
final class StoreUnavailableFailure extends AppCheckFailure {
  const StoreUnavailableFailure(super.message, {super.cause, super.stackTrace});

  @override
  String get code => 'storeUnavailable';
}

/// The running build was not installed from the store the operation needs
/// (e.g. Play In-App Updates on a sideloaded or debug build).
final class NotInstalledFromStoreFailure extends AppCheckFailure {
  const NotInstalledFromStoreFailure(super.message, {super.cause, super.stackTrace});

  @override
  String get code => 'notInstalledFromStore';
}

/// The operation is not supported on the current platform.
final class PlatformUnsupportedFailure extends AppCheckFailure {
  const PlatformUnsupportedFailure(super.message, {super.cause, super.stackTrace});

  @override
  String get code => 'platformUnsupported';
}

/// A permission or platform declaration is missing
/// (e.g. `<queries>` on Android, `LSApplicationQueriesSchemes` on iOS).
final class PermissionFailure extends AppCheckFailure {
  const PermissionFailure(super.message, {super.cause, super.stackTrace});

  @override
  String get code => 'permission';
}

/// The input to the call was invalid (e.g. an App Store locale without a country).
final class InvalidArgumentFailure extends AppCheckFailure {
  const InvalidArgumentFailure(super.message, {super.cause, super.stackTrace});

  @override
  String get code => 'invalidArgument';
}

/// Anything else.
final class UnknownFailure extends AppCheckFailure {
  const UnknownFailure(super.message, {super.cause, super.stackTrace});

  @override
  String get code => 'unknown';
}

/// The outcome of an appcheck_kit operation: either [AppCheckSuccess] or [AppCheckError].
@immutable
sealed class AppCheckResult<T> {
  const AppCheckResult();

  /// Wraps [value] in a success.
  const factory AppCheckResult.success(T value) = AppCheckSuccess<T>;

  /// Wraps [failure] in an error.
  const factory AppCheckResult.error(AppCheckFailure failure) = AppCheckError<T>;

  bool get isSuccess => this is AppCheckSuccess<T>;
  bool get isError => this is AppCheckError<T>;

  /// The value, or null on error.
  T? get valueOrNull => switch (this) {
    AppCheckSuccess<T>(:final value) => value,
    AppCheckError<T>() => null,
  };

  /// The failure, or null on success.
  AppCheckFailure? get failureOrNull => switch (this) {
    AppCheckSuccess<T>() => null,
    AppCheckError<T>(:final failure) => failure,
  };

  /// Returns the value or [fallback] on error.
  T getOrElse(T Function(AppCheckFailure failure) fallback) => switch (this) {
    AppCheckSuccess<T>(:final value) => value,
    AppCheckError<T>(:final failure) => fallback(failure),
  };

  R fold<R>(R Function(T value) onSuccess, R Function(AppCheckFailure failure) onError) => switch (this) {
    AppCheckSuccess<T>(:final value) => onSuccess(value),
    AppCheckError<T>(:final failure) => onError(failure),
  };

  AppCheckResult<R> map<R>(R Function(T value) transform) => switch (this) {
    AppCheckSuccess<T>(:final value) => AppCheckSuccess<R>(transform(value)),
    AppCheckError<T>(:final failure) => AppCheckError<R>(failure),
  };

  Future<AppCheckResult<R>> then<R>(Future<AppCheckResult<R>> Function(T value) next) async => switch (this) {
    AppCheckSuccess<T>(:final value) => await next(value),
    AppCheckError<T>(:final failure) => AppCheckError<R>(failure),
  };
}

final class AppCheckSuccess<T> extends AppCheckResult<T> {
  const AppCheckSuccess(this.value);

  final T value;

  @override
  bool operator ==(Object other) => other is AppCheckSuccess<T> && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'AppCheckSuccess($value)';
}

final class AppCheckError<T> extends AppCheckResult<T> {
  const AppCheckError(this.failure);

  final AppCheckFailure failure;

  @override
  bool operator ==(Object other) => other is AppCheckError<T> && other.failure == failure;

  @override
  int get hashCode => failure.hashCode;

  @override
  String toString() => 'AppCheckError($failure)';
}
