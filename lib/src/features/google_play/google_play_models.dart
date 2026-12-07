import 'package:meta/meta.dart';

/// Whether Google Play has a newer version for this install.
enum PlayAvailability {
  unknown(0),
  none(1),
  available(2),

  /// An update-now flow was started earlier and should be shown again.
  inProgress(3);

  const PlayAvailability(this.value);
  final int value;

  static PlayAvailability fromValue(int value) => values.firstWhere((e) => e.value == value, orElse: () => unknown);
}

/// Where a Google Play download currently is.
enum DownloadStage {
  unknown(0),
  pending(1),
  downloading(2),
  installing(3),
  installed(4),
  failed(5),
  canceled(6),

  /// Downloaded and waiting for `installDownloaded()`.
  downloaded(11);

  const DownloadStage(this.value);
  final int value;

  static DownloadStage fromValue(int value) => values.firstWhere((e) => e.value == value, orElse: () => unknown);

  /// True once the download ended, successfully or not.
  bool get isFinished => this == installed || this == failed || this == canceled;
}

/// What the user did in Google Play's update screen.
enum PlayFlowResult {
  /// The user accepted. After "update now" this may never arrive because the app restarts.
  accepted,

  /// The user declined or closed the screen.
  declined,

  /// Something else stopped the update.
  failed,
}

/// What Google Play knows about an update for this app.
@immutable
final class PlayUpdate {
  const PlayUpdate({
    required this.availability,
    required this.canUpdateNow,
    required this.canDownloadInBackground,
    required this.downloadStage,
    required this.packageName,
    required this.priority,
    this.updateNowBlockers = const [],
    this.backgroundDownloadBlockers = const [],
    this.availableVersionCode,
    this.daysSinceRelease,
    this.bytesDownloaded = 0,
    this.totalBytes = 0,
  });

  final PlayAvailability availability;

  /// The full-screen "update now" flow is allowed.
  final bool canUpdateNow;

  /// The background download flow is allowed.
  final bool canDownloadInBackground;

  /// Raw Play precondition codes that block "update now" (empty when allowed).
  final List<int> updateNowBlockers;

  /// Raw Play precondition codes that block a background download (empty when allowed).
  final List<int> backgroundDownloadBlockers;

  /// versionCode of the update on Google Play.
  final int? availableVersionCode;
  final DownloadStage downloadStage;
  final String packageName;

  /// Days since Google Play on this device learned about the update.
  final int? daysSinceRelease;

  /// 0..5, set when publishing through the Play Developer API.
  final int priority;
  final int bytesDownloaded;
  final int totalBytes;

  bool get isAvailable => availability == PlayAvailability.available || availability == PlayAvailability.inProgress;

  @override
  bool operator ==(Object other) =>
      other is PlayUpdate &&
      other.availability == availability &&
      other.canUpdateNow == canUpdateNow &&
      other.canDownloadInBackground == canDownloadInBackground &&
      _listEq(other.updateNowBlockers, updateNowBlockers) &&
      _listEq(other.backgroundDownloadBlockers, backgroundDownloadBlockers) &&
      other.availableVersionCode == availableVersionCode &&
      other.downloadStage == downloadStage &&
      other.packageName == packageName &&
      other.daysSinceRelease == daysSinceRelease &&
      other.priority == priority &&
      other.bytesDownloaded == bytesDownloaded &&
      other.totalBytes == totalBytes;

  @override
  int get hashCode => Object.hash(
    availability,
    canUpdateNow,
    canDownloadInBackground,
    Object.hashAll(updateNowBlockers),
    Object.hashAll(backgroundDownloadBlockers),
    availableVersionCode,
    downloadStage,
    packageName,
    daysSinceRelease,
    priority,
    bytesDownloaded,
    totalBytes,
  );

  @override
  String toString() =>
      'PlayUpdate(${availability.name}, code: $availableVersionCode, '
      'priority: $priority, days: $daysSinceRelease)';
}

/// Progress of a background download.
@immutable
final class PlayDownload {
  const PlayDownload({required this.stage, this.bytesDownloaded = 0, this.totalBytes = 0, this.errorCode = 0});

  final DownloadStage stage;
  final int bytesDownloaded;
  final int totalBytes;

  /// Play install error code (0 = no error).
  final int errorCode;

  /// 0.0–1.0, or null when the size is unknown.
  double? get progress => totalBytes > 0 ? (bytesDownloaded / totalBytes).clamp(0.0, 1.0) : null;

  @override
  bool operator ==(Object other) =>
      other is PlayDownload &&
      other.stage == stage &&
      other.bytesDownloaded == bytesDownloaded &&
      other.totalBytes == totalBytes &&
      other.errorCode == errorCode;

  @override
  int get hashCode => Object.hash(stage, bytesDownloaded, totalBytes, errorCode);

  @override
  String toString() => 'PlayDownload(${stage.name}, $bytesDownloaded/$totalBytes)';
}

/// Debug only: runs Google Play's real update screens on Play's test manager, so you
/// can try the whole flow on a local build. Refused in release builds.
@immutable
final class PlaySimulation {
  const PlaySimulation({
    required this.availableVersionCode,
    this.priority = 0,
    this.daysSinceRelease,
    this.userDeclines = false,
    this.downloadFails = false,
  });

  final int availableVersionCode;
  final int priority;
  final int? daysSinceRelease;

  /// The simulated user taps "No thanks".
  final bool userDeclines;

  /// The simulated download fails.
  final bool downloadFails;
}

bool _listEq(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
