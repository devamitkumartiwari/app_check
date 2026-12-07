import 'package:meta/meta.dart';

import '../../core/app_platform.dart';
import '../rules/signature_verifier.dart';

/// How Google Play's `priority` and `daysSinceRelease` decide between required and optional.
@immutable
final class PlayPriorityRules {
  const PlayPriorityRules({
    this.requiredFromPriority = 4,
    this.suggestedFromPriority = 0,
    this.requiredAfterDays,
    this.suggestedAfterDays,
  });

  /// Play priority (0–5) from which the update is required ("update now").
  final int requiredFromPriority;

  /// Play priority from which an optional update is suggested (background download).
  final int suggestedFromPriority;

  /// Make the update required once it has been out this many days.
  final int? requiredAfterDays;

  /// Suggest the update only once it has been out this many days.
  final int? suggestedAfterDays;

  @override
  bool operator ==(Object other) =>
      other is PlayPriorityRules &&
      other.requiredFromPriority == requiredFromPriority &&
      other.suggestedFromPriority == suggestedFromPriority &&
      other.requiredAfterDays == requiredAfterDays &&
      other.suggestedAfterDays == suggestedAfterDays;

  @override
  int get hashCode => Object.hash(requiredFromPriority, suggestedFromPriority, requiredAfterDays, suggestedAfterDays);
}

/// Settings of an update check.
@immutable
final class CheckOptions {
  const CheckOptions({
    this.platform,
    this.cacheFor = const Duration(minutes: 10),
    this.skipCache = false,
    this.requestTimeout = const Duration(seconds: 8),
    this.overallTimeout = const Duration(seconds: 15),
    this.verboseLogs = false,
    this.remindLaterDuration,
    this.honorRemindLater = true,
    this.flavor,
    this.countryCode,
    this.locale = 'en-US',
    this.playPriority = const PlayPriorityRules(),
    this.signatureVerifier,
    this.allowInsecureHttp = false,
    this.rememberRequiredUpdates = true,
  });

  /// Overrides the detected platform (testing, or reading another platform's rules).
  final AppPlatform? platform;

  /// How long a result is reused. Zero disables the cache.
  final Duration cacheFor;

  /// Ignore the cache for this call.
  final bool skipCache;

  /// Timeout of each HTTP request.
  final Duration requestTimeout;

  /// Upper bound for the whole check, including fallbacks.
  final Duration overallTimeout;

  /// Log steps and failures through `dart:developer`.
  final bool verboseLogs;

  /// Default remindLater applied when the user taps "Later".
  final Duration? remindLaterDuration;

  /// Respect "remind me later", ignored versions and `remind_every_hours` for optional
  /// updates. Required updates are always shown.
  final bool honorRemindLater;

  /// Selects `"<platform>:<flavor>"` config entries (e.g. `huawei`).
  final String? flavor;

  /// ISO country for `country_allowlist` rules.
  final String? countryCode;

  /// Store locale (e.g. `en-US`; App Store needs a country) and release-notes language.
  final String locale;
  final PlayPriorityRules playPriority;

  /// When set, update rules must be signed (see `RulesSignatureVerifier`).
  final RulesSignatureVerifier? signatureVerifier;

  /// Allow `http://` config URLs (never do this in production).
  final bool allowInsecureHttp;

  /// Remember a required update so it still applies when a later check fails (offline).
  final bool rememberRequiredUpdates;

  CheckOptions copyWith({
    AppPlatform? platform,
    Duration? cacheFor,
    bool? skipCache,
    Duration? requestTimeout,
    Duration? overallTimeout,
    bool? verboseLogs,
    Duration? remindLaterDuration,
    bool? honorRemindLater,
    String? flavor,
    String? countryCode,
    String? locale,
    PlayPriorityRules? playPriority,
    RulesSignatureVerifier? signatureVerifier,
    bool? allowInsecureHttp,
    bool? rememberRequiredUpdates,
  }) => CheckOptions(
    platform: platform ?? this.platform,
    cacheFor: cacheFor ?? this.cacheFor,
    skipCache: skipCache ?? this.skipCache,
    requestTimeout: requestTimeout ?? this.requestTimeout,
    overallTimeout: overallTimeout ?? this.overallTimeout,
    verboseLogs: verboseLogs ?? this.verboseLogs,
    remindLaterDuration: remindLaterDuration ?? this.remindLaterDuration,
    honorRemindLater: honorRemindLater ?? this.honorRemindLater,
    flavor: flavor ?? this.flavor,
    countryCode: countryCode ?? this.countryCode,
    locale: locale ?? this.locale,
    playPriority: playPriority ?? this.playPriority,
    signatureVerifier: signatureVerifier ?? this.signatureVerifier,
    allowInsecureHttp: allowInsecureHttp ?? this.allowInsecureHttp,
    rememberRequiredUpdates: rememberRequiredUpdates ?? this.rememberRequiredUpdates,
  );

  @override
  bool operator ==(Object other) =>
      other is CheckOptions &&
      other.platform == platform &&
      other.cacheFor == cacheFor &&
      other.skipCache == skipCache &&
      other.requestTimeout == requestTimeout &&
      other.overallTimeout == overallTimeout &&
      other.verboseLogs == verboseLogs &&
      other.remindLaterDuration == remindLaterDuration &&
      other.honorRemindLater == honorRemindLater &&
      other.flavor == flavor &&
      other.countryCode == countryCode &&
      other.locale == locale &&
      other.playPriority == playPriority &&
      other.signatureVerifier == signatureVerifier &&
      other.allowInsecureHttp == allowInsecureHttp &&
      other.rememberRequiredUpdates == rememberRequiredUpdates;

  @override
  int get hashCode => Object.hash(
    platform,
    cacheFor,
    skipCache,
    requestTimeout,
    overallTimeout,
    verboseLogs,
    remindLaterDuration,
    honorRemindLater,
    flavor,
    countryCode,
    locale,
    playPriority,
    signatureVerifier,
    allowInsecureHttp,
    rememberRequiredUpdates,
  );
}
