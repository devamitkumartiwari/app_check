import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show AssetBundle;
import 'package:http/http.dart' as http;

import '../../core/clock.dart';
import '../../core/logger.dart';
import '../../core/result.dart';
import '../../core/single_flight.dart';
import '../../core/ttl_cache.dart';
import '../../platform/appcheck_kit_platform.dart';
import '../../platform/platform_guard.dart';
import '../app_gallery/app_gallery_channel.dart';
import '../app_info/app_info.dart';
import '../install_source/install_source.dart';
import '../store_lookup/stores_api.dart';
import 'prompt_memory.dart';
import 'update_channel.dart';
import 'update_status.dart';
import 'check_options.dart';
import 'update_source.dart';

/// Turns an [UpdateSource] + [CheckOptions] into an [UpdateStatus]:
///
/// 1. read the installed app and where it was installed from
/// 2. ask each channel in turn until one answers, all within one overall timeout
/// 3. remember required updates (so offline launches stay blocked)
/// 4. apply "remind me later", ignored versions and `remind_every_hours` to optional updates
///
/// Concurrent checks for the same source share one run. Never throws.
final class UpdateChecker {
  UpdateChecker({
    required this._platform,
    required this.httpClient,
    required this.clock,
    required this.state,
    required this.stores,
    required this.logger,
    required this._extraChannels,
    this.bundle,
  }) : _cache = TtlCache(clock: clock);

  final AppCheckPlatform Function() _platform;
  final http.Client httpClient;
  final Clock clock;
  final PromptMemory state;
  final StoresApi stores;
  final AppCheckLogger logger;
  final AssetBundle? bundle;
  final List<UpdateChannel> Function() _extraChannels;
  final TtlCache<UpdateStatus> _cache;
  final SingleFlight<UpdateStatus> _flight = SingleFlight();

  /// While set, every check returns this status (to preview prompts).
  UpdateStatus? previewUpdate;

  void clearCachedResults() => _cache.clear();

  /// Drops one cached result. [key] is `UpdateSource.cacheKey`.
  void clearCachedResult(String key) => _cache.invalidate(key);

  Iterable<String> get cachedKeys => _cache.keys;

  bool isRunning(UpdateSource source) => _flight.isRunning(source.cacheKey);

  Future<UpdateStatus> check(UpdateSource source, CheckOptions options) {
    final override = previewUpdate;
    if (override != null) {
      return Future.value(override.copyWith(details: const CheckDetails(channel: 'preview', isPreview: true)));
    }
    return _flight.run(source.cacheKey, () async {
      try {
        return await _check(source, options);
      } on Object catch (e, st) {
        // Defensive: the pipeline is designed not to throw.
        logger.error('Unexpected error during the update check', e, st);
        return UpdateStatus.error(
          StatusReason.offline,
          failure: UnknownFailure('$e', cause: e, stackTrace: st),
        );
      }
    });
  }

  Future<UpdateStatus> _check(UpdateSource source, CheckOptions options) async {
    final previousLoggerState = logger.enabled;
    if (options.verboseLogs) logger.enabled = true;
    try {
      final native = _platform();
      final platform = options.platform ?? native.platform;

      final infoResult = await guardPlatform<AppInfo>('readAppInfo', native.readAppInfo);
      if (infoResult is AppCheckError<AppInfo>) {
        logger.warning('App info unavailable', infoResult.failure);
        return UpdateStatus.error(StatusReason.fromFailure(infoResult.failure), failure: infoResult.failure);
      }
      final info = (infoResult as AppCheckSuccess<AppInfo>).value;

      final cached = options.skipCache ? null : _cache.get(source.cacheKey);
      UpdateStatus raw;
      if (cached != null) {
        raw = cached.copyWith(details: cached.details.copyWith(fromCache: true));
      } else {
        final installOrigin =
            (await guardPlatform('readInstallOrigin', native.readInstallOrigin)).valueOrNull ??
            const InstallOrigin(source: InstallSource.unknown);
        final ctx = UpdateContext(
          info: info,
          installOrigin: installOrigin,
          platform: platform,
          options: options,
          installId: await state.installId(),
          now: clock.now(),
          native: native,
          httpClient: httpClient,
          stores: stores,
        );
        raw = await _runChain(_channelsFor(source, ctx), ctx);
        if (!raw.isError) _cache.put(source.cacheKey, raw, options.cacheFor);
      }
      return await _applyState(raw, info, options);
    } finally {
      logger.enabled = previousLoggerState;
    }
  }

  List<UpdateChannel> _channelsFor(UpdateSource source, UpdateContext ctx) {
    final extras = _extraChannels();
    return switch (source) {
      final RulesSource s => [RulesChannel(s, bundle: bundle)],
      final StoreSource s => [StoreChannel(s)],
      GooglePlaySource() => [const GooglePlayChannel(includeUnverifiedInstalls: true)],
      AppGallerySource() => [const AppGalleryChannel(includeUnverifiedInstalls: true)],
      final CallbackSource s => [CallbackChannel(s)],
      AutoSource(:final rules) => [
        if (rules is RulesSource) RulesChannel(rules, bundle: bundle),
        if (rules is CallbackSource) CallbackChannel(rules),
        if (rules is StoreSource) StoreChannel(rules),
        ...extras.where((c) => c.appliesTo(ctx)),
        if (const GooglePlayChannel(includeUnverifiedInstalls: kDebugMode).appliesTo(ctx))
          const GooglePlayChannel(includeUnverifiedInstalls: kDebugMode),
        if (const AppGalleryChannel().appliesTo(ctx)) const AppGalleryChannel(),
        if (const StoreChannel().appliesTo(ctx)) const StoreChannel(),
      ],
    };
  }

  Future<UpdateStatus> _runChain(List<UpdateChannel> channels, UpdateContext ctx) async {
    final deadline = clock.now().add(ctx.options.overallTimeout);
    final attempts = <ChannelAttempt>[];
    if (channels.isEmpty) {
      const failure = PlatformUnsupportedFailure('No update channel applies to this platform/install');
      return UpdateStatus.error(StatusReason.unsupportedPlatform, failure: failure);
    }
    for (final channel in channels) {
      final remaining = deadline.difference(clock.now());
      if (remaining <= Duration.zero) {
        attempts.add(
          ChannelAttempt(
            channel: channel.id,
            elapsed: Duration.zero,
            failure: const TimeoutFailure('Overall deadline reached before this channel ran'),
          ),
        );
        break;
      }
      final started = clock.now();
      AppCheckResult<UpdateStatus> result;
      try {
        result = await channel.evaluate(ctx).timeout(remaining);
      } on TimeoutException catch (e, st) {
        result = AppCheckError(TimeoutFailure('${channel.id} exceeded the overall deadline', cause: e, stackTrace: st));
      } on Object catch (e, st) {
        result = AppCheckError(UnknownFailure('${channel.id} threw', cause: e, stackTrace: st));
      }
      final elapsed = clock.now().difference(started);
      switch (result) {
        case AppCheckSuccess<UpdateStatus>(:final value):
          attempts.add(ChannelAttempt(channel: channel.id, elapsed: elapsed));
          logger.debug('${channel.id} answered ${value.reason.name}');
          return value.copyWith(
            details: CheckDetails(channel: channel.id, attempts: List.unmodifiable(attempts)),
          );
        case AppCheckError<UpdateStatus>(:final failure):
          attempts.add(ChannelAttempt(channel: channel.id, elapsed: elapsed, failure: failure));
          logger.info('${channel.id} failed: ${failure.message}');
      }
    }
    // Report the first meaningful failure; "not applicable here" failures are expected
    // fallbacks and would hide the real cause.
    final failures = attempts.map((a) => a.failure!).toList();
    final failure = failures.firstWhere(
      (f) => f is! PlatformUnsupportedFailure && f is! NotInstalledFromStoreFailure,
      orElse: () => failures.first,
    );
    return UpdateStatus.error(
      StatusReason.fromFailure(failure),
      failure: failure,
      details: CheckDetails(attempts: List.unmodifiable(attempts)),
    );
  }

  Future<UpdateStatus> _applyState(UpdateStatus raw, AppInfo info, CheckOptions options) async {
    // The check failed (offline?): fall back to a remembered required update.
    if (raw.isError) {
      final saved = await state.savedRequirement();
      if (options.rememberRequiredUpdates && saved != null && saved.appliesTo(info.version, info.buildNumberInt)) {
        logger.info('Check failed; still requiring the update remembered on ${saved.recordedAt}');
        return UpdateStatus(
          updateAvailable: true,
          updateRequired: true,
          reason: saved.blockedVersion != null || saved.blockedBuild != null
              ? StatusReason.versionBlocked
              : StatusReason.mustUpdate,
          installedVersion: info.version,
          installedBuild: info.buildNumberInt,
          minimumVersion: saved.minimumVersion ?? '',
          minimumBuild: saved.minimumBuild ?? 0,
          latestVersion: saved.latestVersion,
          storeUrl: saved.storeUrl,
          appId: info.packageName,
          failure: raw.failure,
          details: raw.details.copyWith(fromSavedRequirement: true),
        );
      }
      if (saved != null && !saved.appliesTo(info.version, info.buildNumberInt)) {
        await state.forgetRequirement();
      }
      return raw;
    }

    // The check succeeded: remember or forget the required update.
    if (raw.updateAvailable && raw.updateRequired) {
      if (options.rememberRequiredUpdates) {
        final blocked = raw.reason == StatusReason.versionBlocked;
        await state.saveRequirement(
          SavedRequirement(
            recordedAt: clock.now(),
            minimumVersion: blocked ? null : (raw.minimumVersion.isEmpty ? null : raw.minimumVersion),
            minimumBuild: blocked ? null : (raw.minimumBuild > 0 ? raw.minimumBuild : null),
            blockedVersion: blocked ? info.version : null,
            blockedBuild: blocked ? info.buildNumberInt : null,
            storeUrl: raw.storeUrl,
            latestVersion: raw.latestVersion,
          ),
        );
      }
      return raw; // Required updates are never postponed or ignored.
    }
    if (!raw.details.fromCache) await state.forgetRequirement();

    if (!raw.updateAvailable || !options.honorRemindLater) return raw;

    final target = raw.targetVersion;
    if (target != null && await state.isVersionIgnored(target)) {
      return raw.copyWith(updateAvailable: false, reason: StatusReason.versionIgnored);
    }
    if (await state.isWaitingToRemind() || await isTooSoonToRemind(raw.remindEvery)) {
      return raw.copyWith(updateAvailable: false, reason: StatusReason.remindLater);
    }
    return raw;
  }

  /// True while the `remind_every_hours` window since the last prompt is still open.
  Future<bool> isTooSoonToRemind(Duration? frequency) async {
    if (frequency == null || frequency <= Duration.zero) return false;
    final last = await state.lastPromptAt();
    return last != null && clock.now().difference(last) < frequency;
  }
}
