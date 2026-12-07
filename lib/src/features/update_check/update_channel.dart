import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

import '../../core/app_platform.dart';
import '../../core/app_version.dart';
import '../../core/http_fetch.dart';
import '../../core/result.dart';
import '../../platform/appcheck_kit_platform.dart';
import '../../platform/platform_guard.dart';
import '../app_info/app_info.dart';
import '../install_source/install_source.dart';
import '../google_play/google_play_models.dart';
import '../rules/rules_engine.dart';
import '../rules/update_rules.dart';
import '../store_lookup/stores_api.dart';
import '../store_lookup/store_type.dart';
import '../store_lookup/store_urls.dart';
import 'update_status.dart';
import 'check_options.dart';
import 'update_source.dart';

/// Everything a channel may need for one check.
@immutable
final class UpdateContext {
  const UpdateContext({
    required this.info,
    required this.installOrigin,
    required this.platform,
    required this.options,
    required this.installId,
    required this.now,
    required this.native,
    required this.httpClient,
    required this.stores,
  });

  final AppInfo info;
  final InstallOrigin installOrigin;
  final AppPlatform platform;
  final CheckOptions options;
  final String installId;
  final DateTime now;
  final AppCheckPlatform native;
  final http.Client httpClient;
  final StoresApi stores;

  RuleContext get ruleContext => RuleContext(
    installedVersion: info.version,
    installedBuild: info.buildNumberInt,
    now: now,
    osVersion: info.osVersion,
    countryCode: options.countryCode,
    installId: installId,
    localeTag: options.locale,
  );
}

/// One way of answering "should this app update?". Add your own (e.g. the Huawei
/// add-on) with `AppCheck.addChannel`.
abstract interface class UpdateChannel {
  /// Stable id shown in `CheckDetails.channel`, e.g. `googlePlay`.
  String get id;

  /// Whether the channel applies to this device/install. Only consulted for
  /// `UpdateSource.auto()`.
  bool appliesTo(UpdateContext context);

  Future<AppCheckResult<UpdateStatus>> evaluate(UpdateContext context);
}

UpdateStatus _base(UpdateContext ctx) => UpdateStatus(
  updateAvailable: false,
  updateRequired: false,
  reason: StatusReason.upToDate,
  installedVersion: ctx.info.version,
  installedBuild: ctx.info.buildNumberInt,
  appId: ctx.info.packageName,
);

/// Update rules you publish yourself (URL, asset, string or your own loader).
final class RulesChannel implements UpdateChannel {
  RulesChannel(this.source, {this._bundle});

  final RulesSource source;
  final AssetBundle? _bundle;

  @override
  String get id => 'rules';

  @override
  bool appliesTo(UpdateContext context) => true;

  @override
  Future<AppCheckResult<UpdateStatus>> evaluate(UpdateContext ctx) async {
    final config = await _load(ctx);
    if (config is AppCheckError<UpdateRules>) return AppCheckError(config.failure);
    final rules = (config as AppCheckSuccess<UpdateRules>).value.rulesFor(ctx.platform, flavor: ctx.options.flavor);
    if (rules == null) {
      return AppCheckError(PlatformUnsupportedFailure('The config has no entry for ${ctx.platform.name}'));
    }
    final appId = rules.appId ?? ctx.info.packageName;
    var status = RulesEngine.evaluate(rules, ctx.ruleContext).copyWith(appId: appId, storeId: rules.storeId);
    if (status.storeUrl == null) {
      final store =
          StoreType.tryParse(rules.store) ??
          StoreType.defaultFor(ctx.platform, installOrigin: ctx.installOrigin.source);
      if (store != null) {
        final links = StoreUrls.forStore(
          store,
          packageName: appId,
          storeId: rules.storeId,
          countryCode: ctx.options.countryCode,
        );
        status = status.copyWith(storeUrl: links?.web, store: store.name);
      }
    }
    return AppCheckSuccess(status);
  }

  Future<AppCheckResult<UpdateRules>> _load(UpdateContext ctx) async {
    final AppCheckResult<String> text;
    switch (source) {
      case RulesLoaderSource(:final load):
        try {
          return await load();
        } on Object catch (e, st) {
          return AppCheckError(UnknownFailure('The rules loader threw', cause: e, stackTrace: st));
        }
      case JsonSource(:final json):
        text = AppCheckSuccess(json);
      case AssetSource(:final path):
        try {
          text = AppCheckSuccess(await (_bundle ?? rootBundle).loadString(path, cache: false));
        } on Object catch (e, st) {
          return AppCheckError(NotFoundFailure('Asset $path could not be loaded', cause: e, stackTrace: st));
        }
      case UrlSource(:final url, :final headers):
        final uri = Uri.tryParse(url);
        if (uri == null || !(uri.scheme == 'https' || (uri.scheme == 'http' && ctx.options.allowInsecureHttp))) {
          return AppCheckError(InvalidArgumentFailure('The rules URL must be https (got "${uri?.scheme ?? url}")'));
        }
        text = await fetchText(ctx.httpClient, uri, timeout: ctx.options.requestTimeout, headers: headers);
    }
    if (text is AppCheckError<String>) return AppCheckError(text.failure);
    final Object? decoded;
    try {
      decoded = jsonDecode((text as AppCheckSuccess<String>).value);
    } on FormatException catch (e, st) {
      return AppCheckError(ParseFailure('The update rules are not valid JSON', cause: e, stackTrace: st));
    }
    final verifier = ctx.options.signatureVerifier;
    if (verifier == null) return UpdateRules.fromJson(decoded);
    final payload = await verifier.verifyEnvelope(decoded);
    if (payload is AppCheckError<String>) return AppCheckError(payload.failure);
    try {
      return UpdateRules.fromJson(jsonDecode((payload as AppCheckSuccess<String>).value));
    } on FormatException catch (e, st) {
      return AppCheckError(ParseFailure('Signed payload is not valid JSON', cause: e, stackTrace: st));
    }
  }
}

/// Google Play In-App Updates.
final class GooglePlayChannel implements UpdateChannel {
  const GooglePlayChannel({this.includeUnverifiedInstalls = false});

  /// Also try on builds not installed by Play (debug builds running a Play simulation).
  final bool includeUnverifiedInstalls;

  @override
  String get id => 'googlePlay';

  @override
  bool appliesTo(UpdateContext ctx) {
    if (ctx.platform != AppPlatform.android) return false;
    final source = ctx.installOrigin.source;
    if (source == InstallSource.googlePlay) return true;
    // Debug/sideloaded builds may run a simulation; installs from another store never use Play.
    return includeUnverifiedInstalls && !source.isStore;
  }

  @override
  Future<AppCheckResult<UpdateStatus>> evaluate(UpdateContext ctx) async {
    if (ctx.platform != AppPlatform.android) {
      return const AppCheckError(PlatformUnsupportedFailure('Play In-App Updates are Android only'));
    }
    final result = await guardPlatform('playCheckForUpdate', ctx.native.playCheckForUpdate);
    return result.map((info) => fromPlayUpdate(info, ctx));
  }

  /// Turns Play's answer and the priority rules into a status. Visible for tests.
  static UpdateStatus fromPlayUpdate(PlayUpdate info, UpdateContext ctx) {
    final storeUrl = StoreUrls.forStore(StoreType.googlePlay, packageName: info.packageName)?.web;
    final base = _base(ctx).copyWith(
      latestBuild: info.availableVersionCode,
      storeUrl: storeUrl,
      store: StoreType.googlePlay.name,
      playUpdate: info,
    );
    if (!info.isAvailable) return base;
    final p = ctx.options.playPriority;
    final staleness = info.daysSinceRelease ?? 0;
    final force =
        info.priority >= p.requiredFromPriority || (p.requiredAfterDays != null && staleness >= p.requiredAfterDays!);
    final soft =
        info.priority >= p.suggestedFromPriority &&
        (p.suggestedAfterDays == null || staleness >= p.suggestedAfterDays!);
    if (!force && !soft) return base.copyWith(reason: StatusReason.upToDate);
    return base.copyWith(
      updateAvailable: true,
      updateRequired: force,
      reason: force ? StatusReason.mustUpdate : StatusReason.newVersionAvailable,
      minimumBuild: force ? info.availableVersionCode : null,
    );
  }
}

/// Asks a store which version is published (App Store, Google Play web, RuStore, ApkPure, or one you add).
final class StoreChannel implements UpdateChannel {
  const StoreChannel([this.source = const StoreSource()]);

  final StoreSource source;

  @override
  String get id => 'store';

  @override
  bool appliesTo(UpdateContext ctx) =>
      StoreType.defaultFor(ctx.platform, installOrigin: ctx.installOrigin.source) != null;

  @override
  Future<AppCheckResult<UpdateStatus>> evaluate(UpdateContext ctx) async {
    final lookup = await ctx.stores.latestRelease(
      store: source.store,
      appId: source.appId ?? ctx.info.packageName,
      storeId: source.storeId,
      locale: ctx.options.locale,
      installedVersion: ctx.info.version,
    );
    return lookup.map((r) {
      final base = _base(ctx)
          .copyWith(latestVersion: r.storeVersion, storeUrl: r.storeUrl, store: r.store.name, storeId: r.storeId);
      if (!r.isNewer) return base;
      final minOs = r.minimumOsVersion;
      final os = AppVersion.parse(ctx.info.osVersion);
      if (minOs != null && os.isNumeric && os < AppVersion.parse(minOs)) {
        return base.copyWith(reason: StatusReason.osTooOld);
      }
      return base.copyWith(
        updateAvailable: true,
        updateRequired: source.requireUpdate,
        reason: source.requireUpdate ? StatusReason.mustUpdate : StatusReason.newVersionAvailable,
        minimumVersion: source.requireUpdate ? r.storeVersion : null,
        releaseNotes: r.releaseNotes,
      );
    });
  }
}

/// Runs your own check function.
final class CallbackChannel implements UpdateChannel {
  const CallbackChannel(this.source);

  final CallbackSource source;

  @override
  String get id => 'callback:${source.id}';

  @override
  bool appliesTo(UpdateContext context) => true;

  @override
  Future<AppCheckResult<UpdateStatus>> evaluate(UpdateContext context) async {
    try {
      final d = await source.check();
      if (d.isError) {
        return AppCheckError(d.failure ?? UnknownFailure('Your check returned ${d.reason.name}'));
      }
      return AppCheckSuccess(d);
    } on Object catch (e, st) {
      return AppCheckError(UnknownFailure('Your check threw', cause: e, stackTrace: st));
    }
  }
}
