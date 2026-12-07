import 'package:meta/meta.dart';

import '../../core/app_platform.dart';
import '../../core/result.dart';

/// Newest `rules_version` this release understands. Newer files still load; unknown
/// keys are ignored.
const int kRulesFormatVersion = 1;

/// Your update rules, usually a JSON file you host.
///
/// ```json
/// {
///   "rules_version": 1,
///   "platforms": {
///     "android": {
///       "minimum_version": "2.0.0",
///       "latest_version": "2.3.1",
///       "blocked_versions": ["2.1.0", "1.*"],
///       "rollout_percent": 25,
///       "release_notes": { "en": "Faster transfers" }
///     },
///     "android:huawei": { "latest_version": "2.3.0", "store": "appGallery" },
///     "ios": { "store_id": "123456789", "latest_version": "2.3.1" }
///   }
/// }
/// ```
///
/// Every key of a platform block is optional:
///
/// | Key | Meaning |
/// |---|---|
/// | `minimum_version`, `minimum_build` | Below this the user **must** update |
/// | `latest_version`, `latest_build` | Below this an **optional** update is offered |
/// | `blocked_versions`, `blocked_builds` | These versions must update now (`"1.*"` matches a prefix) |
/// | `rollout_percent` | 0–100: share of installs that see the optional update |
/// | `minimum_os` | Devices below this OS version can't install the update; no prompt |
/// | `release_notes` | A string, or `{ "en": "…", "ar": "…" }` |
/// | `store_url`, `store`, `store_id`, `app_id` | Where to send the user |
/// | `available_from`, `available_until` | ISO-8601 time window |
/// | `countries` | ISO country codes; empty means everywhere |
/// | `remind_every_hours` | Minimum gap between two optional-update prompts |
///
/// A block keyed `"<platform>:<flavor>"` (e.g. `"android:huawei"`) replaces the plain
/// platform block when `CheckOptions.flavor` matches.
@immutable
final class UpdateRules {
  const UpdateRules({required this.platforms, this.rulesVersion = kRulesFormatVersion});

  final int rulesVersion;

  /// Keyed by `android`, `ios`, … or `android:huawei` for flavors.
  final Map<String, PlatformRules> platforms;

  /// Rules for [platform], preferring the `"<platform>:<flavor>"` block when [flavor] is set.
  PlatformRules? rulesFor(AppPlatform platform, {String? flavor}) {
    if (flavor != null && flavor.isNotEmpty) {
      final flavored = platforms['${platform.name}:${flavor.toLowerCase()}'];
      if (flavored != null) return flavored;
    }
    return platforms[platform.name];
  }

  /// Parses a decoded JSON map. Never throws.
  static AppCheckResult<UpdateRules> fromJson(Object? json) {
    try {
      if (json is! Map) {
        return const AppCheckError(ParseFailure('The rules file must be a JSON object'));
      }
      final rawPlatforms = json['platforms'];
      if (rawPlatforms is! Map) {
        return const AppCheckError(ParseFailure('The rules file has no "platforms" object'));
      }
      final platforms = <String, PlatformRules>{};
      for (final entry in rawPlatforms.entries) {
        final value = entry.value;
        if (value is! Map) {
          return AppCheckError(ParseFailure('platforms.${entry.key} must be an object'));
        }
        final rules = PlatformRules._fromJson(Map<String, Object?>.from(value), '${entry.key}');
        if (rules is AppCheckError<PlatformRules>) return AppCheckError(rules.failure);
        platforms['${entry.key}'.toLowerCase()] = (rules as AppCheckSuccess<PlatformRules>).value;
      }
      return AppCheckSuccess(
        UpdateRules(
          rulesVersion: _int(json['rules_version']) ?? kRulesFormatVersion,
          platforms: Map.unmodifiable(platforms),
        ),
      );
    } on Object catch (e, st) {
      return AppCheckError(ParseFailure('Invalid rules file: $e', cause: e, stackTrace: st));
    }
  }

  Map<String, Object?> toJson() => {
    'rules_version': rulesVersion,
    'platforms': {for (final e in platforms.entries) e.key: e.value.toJson()},
  };
}

/// Update rules for one platform (or platform flavor).
@immutable
final class PlatformRules {
  const PlatformRules({
    this.appId,
    this.storeId,
    this.minimumVersion,
    this.minimumBuild,
    this.latestVersion,
    this.latestBuild,
    this.blockedVersions = const [],
    this.blockedBuilds = const [],
    this.rolloutPercent,
    this.minimumOs,
    this.releaseNotes = const {},
    this.storeUrl,
    this.store,
    this.availableFrom,
    this.availableUntil,
    this.countries = const [],
    this.remindEvery,
  });

  /// Android package name or Apple bundle id, when it differs from the running app.
  final String? appId;

  /// Store listing id: App Store numeric id, Microsoft Store product id, AppGallery id.
  final String? storeId;

  /// Below this version the user must update.
  final String? minimumVersion;
  final int? minimumBuild;

  /// Below this version an optional update is offered.
  final String? latestVersion;
  final int? latestBuild;

  /// Versions that must update now. A `*` suffix matches a prefix (`"1.*"`).
  final List<String> blockedVersions;
  final List<int> blockedBuilds;

  /// 0–100: share of installs that see the optional update.
  final int? rolloutPercent;

  /// Devices below this OS version cannot install the update; no prompt is shown.
  final String? minimumOs;

  /// Locale → notes. A plain string is stored under `""` (all locales).
  final Map<String, String> releaseNotes;
  final String? storeUrl;

  /// Store name for this block, e.g. `appGallery` (see `StoreType`).
  final String? store;
  final DateTime? availableFrom;
  final DateTime? availableUntil;

  /// Upper-case ISO country codes. Empty means everywhere.
  final List<String> countries;

  /// Minimum time between two optional-update prompts.
  final Duration? remindEvery;

  /// Release notes for [localeTag] (`ar-AE`, then `ar`, then `en`, then `""`).
  String? releaseNotesFor(String? localeTag) {
    if (releaseNotes.isEmpty) return null;
    final tag = (localeTag ?? '').replaceAll('_', '-');
    final language = tag.split('-').first;
    for (final key in [tag, language, 'en', '']) {
      final v = releaseNotes[key];
      if (v != null && v.trim().isNotEmpty) return v;
    }
    return releaseNotes.values.first;
  }

  static AppCheckResult<PlatformRules> _fromJson(Map<String, Object?> j, String key) {
    final rollout = _int(j['rollout_percent']);
    if (rollout != null && (rollout < 0 || rollout > 100)) {
      return AppCheckError(ParseFailure('platforms.$key.rollout_percent must be 0–100'));
    }
    final notes = j['release_notes'];
    final hours = _num(j['remind_every_hours']);
    return AppCheckSuccess(
      PlatformRules(
        appId: _string(j['app_id']),
        storeId: _string(j['store_id']),
        minimumVersion: _string(j['minimum_version']),
        minimumBuild: _int(j['minimum_build']),
        latestVersion: _string(j['latest_version']),
        latestBuild: _int(j['latest_build']),
        blockedVersions: List.unmodifiable(_list(j['blocked_versions']).map((e) => '$e')),
        blockedBuilds: List.unmodifiable(_list(j['blocked_builds']).map(_int).whereType<int>()),
        rolloutPercent: rollout,
        minimumOs: _string(j['minimum_os']),
        releaseNotes: Map.unmodifiable(switch (notes) {
          final String s => {'': s},
          final Map<Object?, Object?> m => {
            for (final e in m.entries)
              if (e.value is String) '${e.key}'.replaceAll('_', '-'): e.value! as String,
          },
          _ => const <String, String>{},
        }),
        storeUrl: _string(j['store_url']),
        store: _string(j['store']),
        availableFrom: _date(j['available_from']),
        availableUntil: _date(j['available_until']),
        countries: List.unmodifiable(_list(j['countries']).map((e) => '$e'.trim().toUpperCase())),
        remindEvery: hours == null ? null : Duration(minutes: (hours * 60).round()),
      ),
    );
  }

  Map<String, Object?> toJson() => {
    if (appId != null) 'app_id': appId,
    if (storeId != null) 'store_id': storeId,
    if (minimumVersion != null) 'minimum_version': minimumVersion,
    if (minimumBuild != null) 'minimum_build': minimumBuild,
    if (latestVersion != null) 'latest_version': latestVersion,
    if (latestBuild != null) 'latest_build': latestBuild,
    if (blockedVersions.isNotEmpty) 'blocked_versions': blockedVersions,
    if (blockedBuilds.isNotEmpty) 'blocked_builds': blockedBuilds,
    if (rolloutPercent != null) 'rollout_percent': rolloutPercent,
    if (minimumOs != null) 'minimum_os': minimumOs,
    if (releaseNotes.isNotEmpty) 'release_notes': releaseNotes,
    if (storeUrl != null) 'store_url': storeUrl,
    if (store != null) 'store': store,
    if (availableFrom != null) 'available_from': availableFrom!.toUtc().toIso8601String(),
    if (availableUntil != null) 'available_until': availableUntil!.toUtc().toIso8601String(),
    if (countries.isNotEmpty) 'countries': countries,
    if (remindEvery != null) 'remind_every_hours': remindEvery!.inMinutes / 60,
  };
}

String? _string(Object? v) {
  if (v == null) return null;
  final s = '$v'.trim();
  return s.isEmpty ? null : s;
}

int? _int(Object? v) => switch (v) {
  final int i => i,
  final double d => d.toInt(),
  final String s => int.tryParse(s.trim()),
  _ => null,
};

num? _num(Object? v) => switch (v) {
  final num n => n,
  final String s => num.tryParse(s.trim()),
  _ => null,
};

List<Object?> _list(Object? v) => v is List ? v : const [];

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v.trim()) : null;
