import 'package:meta/meta.dart';

import '../../core/app_version.dart';
import '../update_check/update_status.dart';
import 'update_rules.dart';

/// Inputs the rules need besides the config itself.
@immutable
final class RuleContext {
  const RuleContext({
    required this.installedVersion,
    required this.installedBuild,
    required this.now,
    this.osVersion,
    this.countryCode,
    this.installId,
    this.localeTag,
  });

  final String installedVersion;
  final int installedBuild;
  final DateTime now;
  final String? osVersion;

  /// Upper-case ISO country (for `countries`). Null = unknown, the list is ignored.
  final String? countryCode;

  /// Random per-install id used for rollout bucketing.
  final String? installId;

  /// Locale used to pick release notes.
  final String? localeTag;
}

/// Applies one platform's [PlatformRules]. The first matching rule wins:
///
/// 1. before `available_from`, after `available_until`, or country not in `countries` → upToDate
/// 2. installed version in `blocked_versions` / `blocked_builds` → versionBlocked (required)
/// 3. device OS below `minimum_os` → osTooOld (no prompt: the device cannot install it)
/// 4. below `minimum_version` / `minimum_build` → mustUpdate (required)
/// 5. below `latest_version` / `latest_build` → newVersionAvailable, or notInRollout outside `rollout_percent`
/// 6. otherwise → upToDate
abstract final class RulesEngine {
  static UpdateStatus evaluate(PlatformRules rules, RuleContext ctx) {
    final installed = AppVersion.parse(ctx.installedVersion);
    UpdateStatus status(StatusReason reason, {bool available = false, bool required = false}) => UpdateStatus(
      updateAvailable: available,
      updateRequired: required,
      reason: reason,
      installedVersion: ctx.installedVersion,
      installedBuild: ctx.installedBuild,
      minimumVersion: rules.minimumVersion ?? '',
      minimumBuild: rules.minimumBuild ?? 0,
      latestVersion: rules.latestVersion,
      latestBuild: rules.latestBuild,
      appId: rules.appId,
      storeId: rules.storeId,
      storeUrl: rules.storeUrl,
      store: rules.store,
      releaseNotes: available ? rules.releaseNotesFor(ctx.localeTag) : null,
      remindEvery: rules.remindEvery,
    );

    // 1. Schedule and audience.
    if (rules.availableFrom != null && ctx.now.isBefore(rules.availableFrom!)) return status(StatusReason.upToDate);
    if (rules.availableUntil != null && !ctx.now.isBefore(rules.availableUntil!)) return status(StatusReason.upToDate);
    final country = ctx.countryCode?.trim().toUpperCase();
    if (rules.countries.isNotEmpty && country != null && country.isNotEmpty && !rules.countries.contains(country)) {
      return status(StatusReason.upToDate);
    }

    // 2. Blocked versions.
    if (isBlocked(rules, ctx.installedVersion, ctx.installedBuild)) {
      return status(StatusReason.versionBlocked, available: true, required: true);
    }

    // 3. Minimum OS of the new release.
    final minOs = rules.minimumOs;
    final os = ctx.osVersion;
    if (minOs != null && os != null && os.isNotEmpty) {
      final osVersion = AppVersion.parse(os);
      if (osVersion.isNumeric && osVersion < AppVersion.parse(minOs)) {
        return status(StatusReason.osTooOld);
      }
    }

    // 4. Minimum version: required.
    final minimumVersion = rules.minimumVersion;
    final belowMinVersion = minimumVersion != null && installed < AppVersion.parse(minimumVersion);
    final minimumBuild = rules.minimumBuild ?? 0;
    final belowMinBuild = minimumBuild > 0 && ctx.installedBuild > 0 && ctx.installedBuild < minimumBuild;
    if (belowMinVersion || belowMinBuild) {
      return status(StatusReason.mustUpdate, available: true, required: true);
    }

    // 5. Latest version: optional.
    final latest = rules.latestVersion;
    final belowLatestVersion = latest != null && installed < AppVersion.parse(latest);
    final latestBuild = rules.latestBuild ?? 0;
    final belowLatestBuild = latestBuild > 0 && ctx.installedBuild > 0 && ctx.installedBuild < latestBuild;
    if (belowLatestVersion || belowLatestBuild) {
      final rollout = rules.rolloutPercent;
      if (rollout != null && rollout < 100) {
        final bucket = rolloutBucket(ctx.installId ?? '', latest ?? '$latestBuild');
        if (bucket >= rollout) return status(StatusReason.notInRollout);
      }
      return status(StatusReason.newVersionAvailable, available: true);
    }

    return status(StatusReason.upToDate);
  }

  /// True when [version]/[build] is on the blocked list. `1.3.*` style prefixes allowed.
  static bool isBlocked(PlatformRules rules, String version, int build) {
    if (build > 0 && rules.blockedBuilds.contains(build)) return true;
    final installed = AppVersion.parse(version);
    for (final pattern in rules.blockedVersions) {
      final p = pattern.trim();
      if (p.isEmpty) continue;
      if (p.endsWith('*')) {
        final prefix = p.substring(0, p.length - 1);
        if (installed.normalized.startsWith(prefix) || version.trim().startsWith(prefix)) return true;
      } else if (AppVersion.parse(p) == installed) {
        return true;
      }
    }
    return false;
  }

  /// Stable 0–99 bucket for an install and release. Re-buckets per release so the same
  /// devices are not always first. FNV-1a 32-bit; no device identifiers involved.
  static int rolloutBucket(String installId, String release) {
    var hash = 0x811c9dc5;
    for (final unit in '$installId|$release'.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash % 100;
  }
}
