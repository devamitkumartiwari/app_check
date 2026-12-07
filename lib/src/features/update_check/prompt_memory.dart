import 'dart:convert';
import 'dart:math';

import 'package:meta/meta.dart';

import '../../core/app_version.dart';
import '../../core/clock.dart';
import '../../core/kv_store.dart';

/// A required update, remembered so it still applies when a later check fails (offline).
@immutable
final class SavedRequirement {
  const SavedRequirement({
    required this.recordedAt,
    this.minimumVersion,
    this.minimumBuild,
    this.blockedVersion,
    this.blockedBuild,
    this.storeUrl,
    this.latestVersion,
  });

  final DateTime recordedAt;
  final String? minimumVersion;
  final int? minimumBuild;

  /// The installed version that was blocked (kill switch).
  final String? blockedVersion;
  final int? blockedBuild;
  final String? storeUrl;
  final String? latestVersion;

  /// True while [version]/[build] still violates the recorded requirement.
  bool appliesTo(String version, int build) {
    if (blockedVersion != null &&
        AppVersion.parse(blockedVersion!) == AppVersion.parse(version) &&
        (blockedBuild == null || blockedBuild == build)) {
      return true;
    }
    if (blockedBuild != null && blockedVersion == null && blockedBuild == build) return true;
    if (minimumVersion != null &&
        minimumVersion!.isNotEmpty &&
        AppVersion.parse(version) < AppVersion.parse(minimumVersion!)) {
      return true;
    }
    if ((minimumBuild ?? 0) > 0 && build > 0 && build < minimumBuild!) return true;
    return false;
  }

  Map<String, Object?> toJson() => {
    'recorded_at': recordedAt.toUtc().toIso8601String(),
    'minimum_version': ?minimumVersion,
    'minimum_build': ?minimumBuild,
    'blocked_version': ?blockedVersion,
    'blocked_build': ?blockedBuild,
    'store_url': ?storeUrl,
    'latest_version': ?latestVersion,
  };

  static SavedRequirement? fromJson(Object? json) {
    if (json is! Map) return null;
    final at = DateTime.tryParse('${json['recorded_at']}');
    if (at == null) return null;
    return SavedRequirement(
      recordedAt: at,
      minimumVersion: json['minimum_version'] as String?,
      minimumBuild: (json['minimum_build'] as num?)?.toInt(),
      blockedVersion: json['blocked_version'] as String?,
      blockedBuild: (json['blocked_build'] as num?)?.toInt(),
      storeUrl: json['store_url'] as String?,
      latestVersion: json['latest_version'] as String?,
    );
  }
}

/// What appcheck_kit remembers between launches: "remind me later", ignored versions, when a
/// prompt was last shown, a required update, the install id and the last seen version.
/// Survives clock changes: impossible future timestamps are dropped instead of hiding
/// prompts forever.
final class PromptMemory {
  PromptMemory({required this.store, required this.clock, Random? random}) : _random = random ?? Random.secure();

  final KeyValueStore store;
  final Clock clock;
  final Random _random;

  /// Longest "remind me later" accepted. Anything later is treated as a clock change.
  static const longestRemindLater = Duration(days: 366);

  static const _kRemindAfter = 'remind_after';
  static const _kIgnoredVersions = 'ignored_versions';
  static const _kLastPromptShown = 'last_prompt_shown';
  static const _kRequiredUpdate = 'required_update';
  static const _kInstallId = 'install_id';
  static const _kLastSeenVersion = 'last_seen_version';

  // Remind me later ---------------------------------------------------------

  Future<void> remindLater(Duration duration) async {
    final d = duration > longestRemindLater ? longestRemindLater : duration;
    await store.write(_kRemindAfter, clock.now().add(d).toUtc().toIso8601String());
  }

  Future<DateTime?> remindAfter() async {
    final raw = await store.read(_kRemindAfter);
    final until = raw == null ? null : DateTime.tryParse(raw);
    if (until == null) return null;
    final now = clock.now();
    if (!until.isAfter(now)) return null;
    if (until.isAfter(now.add(longestRemindLater))) {
      // The clock was moved back: drop it rather than hide prompts for years.
      await store.delete(_kRemindAfter);
      return null;
    }
    return until;
  }

  Future<bool> isWaitingToRemind() async => await remindAfter() != null;

  /// Clears "remind me later", ignored versions and the last-prompt time.
  Future<void> cancelRemindLater() async {
    await store.delete(_kRemindAfter);
    await store.delete(_kIgnoredVersions);
    await store.delete(_kLastPromptShown);
  }

  // Ignored versions --------------------------------------------------------

  Future<void> ignoreVersion(String version) async {
    final list = await ignoredVersions();
    final normalized = AppVersion.parse(version).normalized;
    if (!list.contains(normalized)) {
      await store.write(_kIgnoredVersions, jsonEncode([...list, normalized]));
    }
  }

  Future<bool> isVersionIgnored(String version) async =>
      (await ignoredVersions()).contains(AppVersion.parse(version).normalized);

  Future<List<String>> ignoredVersions() async {
    final raw = await store.read(_kIgnoredVersions);
    if (raw == null) return const [];
    try {
      return [for (final v in jsonDecode(raw) as List) '$v'];
    } on Object {
      return const [];
    }
  }

  // Last prompt --------------------------------------------------------------

  Future<void> recordPromptShown() => store.write(_kLastPromptShown, clock.now().toUtc().toIso8601String());

  Future<DateTime?> lastPromptAt() async {
    final raw = await store.read(_kLastPromptShown);
    final at = raw == null ? null : DateTime.tryParse(raw);
    if (at == null) return null;
    if (at.isAfter(clock.now().add(const Duration(minutes: 5)))) {
      await store.delete(_kLastPromptShown);
      return null;
    }
    return at;
  }

  // Required update ---------------------------------------------------------

  Future<void> saveRequirement(SavedRequirement value) => store.write(_kRequiredUpdate, jsonEncode(value.toJson()));

  Future<SavedRequirement?> savedRequirement() async {
    final raw = await store.read(_kRequiredUpdate);
    if (raw == null) return null;
    try {
      return SavedRequirement.fromJson(jsonDecode(raw));
    } on Object {
      return null;
    }
  }

  Future<void> forgetRequirement() => store.delete(_kRequiredUpdate);

  // Install id ---------------------------------------------------------------

  /// Random, local, resettable id used only for rollout bucketing.
  Future<String> installId() async {
    final existing = await store.read(_kInstallId);
    if (existing != null && existing.isNotEmpty) return existing;
    final id = List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    await store.write(_kInstallId, id);
    return id;
  }

  Future<void> resetInstallId() => store.delete(_kInstallId);

  // Last seen version -----------------------------------------------------

  Future<String?> lastSeenVersion() => store.read(_kLastSeenVersion);

  Future<void> setLastSeenVersion(String version) => store.write(_kLastSeenVersion, version);
}
