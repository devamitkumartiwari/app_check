import 'package:meta/meta.dart';

import '../../core/result.dart';
import '../google_play/google_play_models.dart';

/// Why a check ended the way it did.
enum StatusReason {
  /// The installed version is fine.
  upToDate,

  /// The installed version is below `minimum_version`. The user must update.
  mustUpdate,

  /// A newer version exists. Updating is optional.
  newVersionAvailable,

  /// The installed version is on the `blocked_versions` list. The user must update.
  versionBlocked,

  /// A newer version exists, but this install is outside `rollout_percent`.
  notInRollout,

  /// The device OS is older than `minimum_os`, so it cannot install the update.
  osTooOld,

  /// An optional update is hidden because the user chose "Later".
  remindLater,

  /// An optional update is hidden because the user chose "Ignore this version".
  versionIgnored,

  /// The request failed (no connection, server error).
  offline,

  /// The request took too long.
  timedOut,

  /// The rules file or store answer could not be read.
  invalidData,

  /// The app is not listed in the store (yet).
  notListed,

  /// Nothing can check for updates on this platform.
  unsupportedPlatform,

  /// The store or update service is not available on this device.
  storeUnavailable,

  /// This build was not installed from the store (e.g. a debug or sideloaded build).
  notFromStore;

  /// True when the check itself failed. No prompt is shown.
  bool get isError => switch (this) {
    offline || timedOut || invalidData || notListed || unsupportedPlatform || storeUnavailable || notFromStore => true,
    _ => false,
  };

  static StatusReason fromFailure(AppCheckFailure f) => switch (f) {
    NetworkFailure() => offline,
    TimeoutFailure() => timedOut,
    ParseFailure() || InvalidArgumentFailure() => invalidData,
    NotFoundFailure() => notListed,
    PlatformUnsupportedFailure() => unsupportedPlatform,
    StoreUnavailableFailure() || PermissionFailure() => storeUnavailable,
    NotInstalledFromStoreFailure() => notFromStore,
    UnknownFailure() => offline,
  };

  static StatusReason? tryParse(String? name) {
    for (final r in values) {
      if (r.name == name) return r;
    }
    return null;
  }
}

/// One update source that was asked during a check.
@immutable
final class ChannelAttempt {
  const ChannelAttempt({required this.channel, required this.elapsed, this.failure});

  final String channel;
  final Duration elapsed;

  /// Null when the source answered.
  final AppCheckFailure? failure;

  bool get succeeded => failure == null;

  Map<String, Object?> toJson() => {
    'channel': channel,
    'elapsed_ms': elapsed.inMilliseconds,
    if (failure != null) 'failure': failure!.code,
    if (failure != null) 'message': failure!.message,
  };

  @override
  String toString() => '$channel(${elapsed.inMilliseconds}ms${failure == null ? '' : ', ${failure!.code}'})';
}

/// How a check was answered: which source answered, how long each took, what failed.
@immutable
final class CheckDetails {
  const CheckDetails({
    this.channel,
    this.attempts = const [],
    this.fromCache = false,
    this.fromSavedRequirement = false,
    this.isPreview = false,
  });

  /// The source that answered: `rules`, `googlePlay`, `store:appStore`, …
  final String? channel;
  final List<ChannelAttempt> attempts;

  /// Answered from the in-memory cache.
  final bool fromCache;

  /// No source answered (e.g. offline), but a required update seen earlier is still enforced.
  final bool fromSavedRequirement;

  /// Produced by `AppCheck.previewUpdate`.
  final bool isPreview;

  CheckDetails copyWith({bool? fromCache, bool? fromSavedRequirement}) => CheckDetails(
    channel: channel,
    attempts: attempts,
    fromCache: fromCache ?? this.fromCache,
    fromSavedRequirement: fromSavedRequirement ?? this.fromSavedRequirement,
    isPreview: isPreview,
  );

  Map<String, Object?> toJson() => {
    if (channel != null) 'channel': channel,
    'attempts': [for (final a in attempts) a.toJson()],
    'from_cache': fromCache,
    'from_saved_requirement': fromSavedRequirement,
    'is_preview': isPreview,
  };

  @override
  String toString() =>
      'CheckDetails(channel: $channel, attempts: $attempts, cache: $fromCache, saved: $fromSavedRequirement)';
}

/// The answer to "is there an update for this app?". Never thrown: problems are
/// reported through [reason] and [failure].
@immutable
final class UpdateStatus {
  const UpdateStatus({
    required this.updateAvailable,
    required this.updateRequired,
    required this.reason,
    this.installedVersion = '',
    this.installedBuild = 0,
    this.minimumVersion = '',
    this.minimumBuild = 0,
    this.latestVersion,
    this.latestBuild,
    this.appId,
    this.storeId,
    this.storeUrl,
    this.store,
    this.releaseNotes,
    this.playUpdate,
    this.failure,
    this.remindEvery,
    this.details = const CheckDetails(),
  });

  /// A failed check: no prompt should be shown.
  const UpdateStatus.error(StatusReason errorReason, {this.failure, this.details = const CheckDetails()})
    : updateAvailable = false,
      updateRequired = false,
      reason = errorReason,
      installedVersion = '',
      installedBuild = 0,
      minimumVersion = '',
      minimumBuild = 0,
      latestVersion = null,
      latestBuild = null,
      appId = null,
      storeId = null,
      storeUrl = null,
      store = null,
      releaseNotes = null,
      playUpdate = null,
      remindEvery = null;

  /// True when the user should see an update prompt.
  final bool updateAvailable;

  /// True when the app must not be used until it is updated.
  final bool updateRequired;
  final StatusReason reason;
  final String installedVersion;
  final int installedBuild;
  final String minimumVersion;
  final int minimumBuild;
  final String? latestVersion;
  final int? latestBuild;

  /// Android package name or Apple bundle id.
  final String? appId;

  /// Store listing id: App Store numeric id, Microsoft Store product id, AppGallery id.
  final String? storeId;

  /// Where to send the user to update.
  final String? storeUrl;

  /// `StoreType.name` of the store the update comes from, when known.
  final String? store;
  final String? releaseNotes;

  /// Present when Google Play answered the check.
  final PlayUpdate? playUpdate;

  /// The failure behind an error [reason].
  final AppCheckFailure? failure;

  /// Minimum time between two optional-update prompts (from the rules file).
  final Duration? remindEvery;
  final CheckDetails details;

  bool get isError => reason.isError;

  /// The version the user would update to (latest, else minimum).
  String? get targetVersion =>
      (latestVersion?.isNotEmpty ?? false) ? latestVersion : (minimumVersion.isEmpty ? null : minimumVersion);

  UpdateStatus copyWith({
    bool? updateAvailable,
    bool? updateRequired,
    StatusReason? reason,
    String? installedVersion,
    int? installedBuild,
    String? minimumVersion,
    int? minimumBuild,
    String? latestVersion,
    int? latestBuild,
    String? appId,
    String? storeId,
    String? storeUrl,
    String? store,
    String? releaseNotes,
    PlayUpdate? playUpdate,
    AppCheckFailure? failure,
    Duration? remindEvery,
    CheckDetails? details,
  }) => UpdateStatus(
    updateAvailable: updateAvailable ?? this.updateAvailable,
    updateRequired: updateRequired ?? this.updateRequired,
    reason: reason ?? this.reason,
    installedVersion: installedVersion ?? this.installedVersion,
    installedBuild: installedBuild ?? this.installedBuild,
    minimumVersion: minimumVersion ?? this.minimumVersion,
    minimumBuild: minimumBuild ?? this.minimumBuild,
    latestVersion: latestVersion ?? this.latestVersion,
    latestBuild: latestBuild ?? this.latestBuild,
    appId: appId ?? this.appId,
    storeId: storeId ?? this.storeId,
    storeUrl: storeUrl ?? this.storeUrl,
    store: store ?? this.store,
    releaseNotes: releaseNotes ?? this.releaseNotes,
    playUpdate: playUpdate ?? this.playUpdate,
    failure: failure ?? this.failure,
    remindEvery: remindEvery ?? this.remindEvery,
    details: details ?? this.details,
  );

  Map<String, Object?> toJson() => {
    'update_available': updateAvailable,
    'update_required': updateRequired,
    'reason': reason.name,
    'installed_version': installedVersion,
    'installed_build': installedBuild,
    'minimum_version': minimumVersion,
    'minimum_build': minimumBuild,
    if (latestVersion != null) 'latest_version': latestVersion,
    if (latestBuild != null) 'latest_build': latestBuild,
    if (appId != null) 'app_id': appId,
    if (storeId != null) 'store_id': storeId,
    if (storeUrl != null) 'store_url': storeUrl,
    if (store != null) 'store': store,
    if (releaseNotes != null) 'release_notes': releaseNotes,
  };

  factory UpdateStatus.fromJson(Map<String, dynamic> json) => UpdateStatus(
    updateAvailable: json['update_available'] == true,
    updateRequired: json['update_required'] == true,
    reason: StatusReason.tryParse(json['reason'] as String?) ?? StatusReason.upToDate,
    installedVersion: (json['installed_version'] as String?) ?? '',
    installedBuild: (json['installed_build'] as num?)?.toInt() ?? 0,
    minimumVersion: (json['minimum_version'] as String?) ?? '',
    minimumBuild: (json['minimum_build'] as num?)?.toInt() ?? 0,
    latestVersion: json['latest_version'] as String?,
    latestBuild: (json['latest_build'] as num?)?.toInt(),
    appId: json['app_id'] as String?,
    storeId: json['store_id'] as String?,
    storeUrl: json['store_url'] as String?,
    store: json['store'] as String?,
    releaseNotes: json['release_notes'] as String?,
  );

  @override
  bool operator ==(Object other) =>
      other is UpdateStatus &&
      other.updateAvailable == updateAvailable &&
      other.updateRequired == updateRequired &&
      other.reason == reason &&
      other.installedVersion == installedVersion &&
      other.installedBuild == installedBuild &&
      other.minimumVersion == minimumVersion &&
      other.minimumBuild == minimumBuild &&
      other.latestVersion == latestVersion &&
      other.latestBuild == latestBuild &&
      other.appId == appId &&
      other.storeId == storeId &&
      other.storeUrl == storeUrl &&
      other.store == store &&
      other.releaseNotes == releaseNotes &&
      other.playUpdate == playUpdate;

  @override
  int get hashCode => Object.hash(
    updateAvailable,
    updateRequired,
    reason,
    installedVersion,
    installedBuild,
    minimumVersion,
    minimumBuild,
    latestVersion,
    latestBuild,
    appId,
    storeId,
    storeUrl,
    store,
    releaseNotes,
    playUpdate,
  );

  @override
  String toString() =>
      'UpdateStatus(${reason.name}, available: $updateAvailable, required: $updateRequired, '
      'installed: $installedVersion+$installedBuild, latest: $latestVersion, minimum: $minimumVersion)';
}
