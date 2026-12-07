// Native contract for appcheck_kit (Android + iOS/macOS only).
// Windows, Linux and Web are implemented in pure Dart and do not use this file.
//
// After editing, regenerate with:
//   dart run pigeon --input pigeon/messages.dart
// and commit the generated files. CI fails if they are stale.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartPackageName: 'appcheck_kit',
    dartOut: 'lib/src/platform/generated/messages.g.dart',
    kotlinOut: 'android/src/main/kotlin/com/devamitkumartiwari/appcheck_kit/generated/Messages.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.devamitkumartiwari.appcheck_kit.generated'),
    swiftOut: 'darwin/appcheck_kit/Sources/appcheck_kit/Generated/Messages.g.swift',
  ),
)
// ---------------------------------------------------------------------------
// This app
// ---------------------------------------------------------------------------
/// The running app.
class AppInfoMsg {
  AppInfoMsg({
    required this.appId,
    required this.appName,
    required this.version,
    required this.buildNumber,
    required this.osVersion,
  });

  /// Android package name / Apple bundle identifier.
  String appId;
  String appName;

  /// versionName / CFBundleShortVersionString.
  String version;

  /// versionCode / CFBundleVersion.
  String buildNumber;

  /// OS version string, e.g. "14" (Android release) or "17.4" (iOS).
  String osVersion;
  int? installedAtMs;
  int? updatedAtMs;
}

/// Where the running app was installed from.
class InstallOriginMsg {
  InstallOriginMsg();

  /// Android installer package (e.g. com.android.vending). Null when unknown.
  String? installerPackage;

  /// Android API 30+: the package that started the install.
  String? initiatingPackage;

  /// Apple only: "appStore", "testFlight", "simulator" or "debug".
  String? appleEnvironment;
}

// ---------------------------------------------------------------------------
// Apps on the device
// ---------------------------------------------------------------------------

class DeviceAppMsg {
  DeviceAppMsg({required this.id});

  /// Android package name, or on Apple platforms the URL scheme that was checked.
  String id;
  String? name;
  String? versionName;
  int? versionCode;
  bool? isSystemApp;
  bool? isEnabled;
  Uint8List? icon;
  String? installerPackage;
  int? installedAtMs;
  int? updatedAtMs;
  int? targetSdk;
}

// ---------------------------------------------------------------------------
// Google Play updates (Android only)
// ---------------------------------------------------------------------------

class PlayUpdateMsg {
  PlayUpdateMsg({
    required this.availability,
    required this.canUpdateNow,
    required this.canDownloadInBackground,
    required this.downloadStage,
    required this.packageName,
    required this.priority,
    required this.bytesDownloaded,
    required this.totalBytes,
  });

  /// Raw Play availability value (0..3).
  int availability;
  bool canUpdateNow;

  /// Raw Play precondition values that block an update-now flow.
  List<int>? updateNowBlockers;
  bool canDownloadInBackground;
  List<int>? backgroundDownloadBlockers;
  int? availableVersionCode;

  /// Raw Play install status value.
  int downloadStage;
  String packageName;
  int? daysSinceRelease;
  int priority;
  int bytesDownloaded;
  int totalBytes;
}

/// One progress event of a background download.
class PlayDownloadMsg {
  PlayDownloadMsg({
    required this.stage,
    required this.bytesDownloaded,
    required this.totalBytes,
    required this.errorCode,
  });

  int stage;
  int bytesDownloaded;
  int totalBytes;
  int errorCode;
}

enum PlayFlowResultMsg { accepted, declined, failed }

/// Debug-only: runs the Play flow on Play's test manager.
class PlaySimulationMsg {
  PlaySimulationMsg({
    required this.availableVersionCode,
    required this.priority,
    required this.userDeclines,
    required this.downloadFails,
  });

  int availableVersionCode;
  int priority;
  int? daysSinceRelease;

  /// The simulated user taps "No thanks".
  bool userDeclines;

  /// The simulated download fails.
  bool downloadFails;
}

// ---------------------------------------------------------------------------
// Huawei AppGallery updates (Android only, needs `appcheck_kit.huawei=true`)
// ---------------------------------------------------------------------------

/// What AppGallery (through HMS Core) says about the running app.
class AppGalleryUpdateMsg {
  AppGalleryUpdateMsg({required this.status});

  /// Raw HMS status: 7 = update available, 3 = up to date, anything else is an error.
  int status;
  String? versionName;
  int? versionCode;
  String? releaseNotes;

  /// The release is marked "force update" in AppGallery Connect.
  bool? isRequired;
  String? failReason;
}

// ---------------------------------------------------------------------------
// Host API
// ---------------------------------------------------------------------------

@HostApi()
abstract class AppCheckHostApi {
  AppInfoMsg readAppInfo();

  InstallOriginMsg readInstallOrigin();

  /// Android: [id] is a package name. Apple: [id] is a URL scheme such as `fb://`.
  /// Returns null when the app is not installed / the scheme cannot be opened.
  DeviceAppMsg? findApp(String id);

  /// Android only.
  @async
  List<DeviceAppMsg> listApps(bool withIcons, bool includeSystemApps);

  /// Opens an app by package name (Android) or URL scheme (Apple).
  @async
  bool openApp(String id);

  /// Opens any URL (store deep links, web pages).
  @async
  bool openUrl(String url);

  /// Apple only: the schemes listed under LSApplicationQueriesSchemes.
  List<String> declaredUrlSchemes();

  // Google Play (Android only) ---------------------------------------------

  @async
  PlayUpdateMsg playCheckForUpdate();

  @async
  PlayFlowResultMsg playUpdateNow();

  @async
  PlayFlowResultMsg playDownloadInBackground();

  @async
  void playInstallDownloaded();

  /// Debug only: switches to Play's test manager (null restores the real one).
  void playSimulate(PlaySimulationMsg? simulation);

  // Huawei AppGallery (Android only) ---------------------------------------

  /// False unless Huawei support is switched on and HMS Core is usable.
  bool appGalleryIsAvailable();

  @async
  AppGalleryUpdateMsg appGalleryCheckForUpdate();

  /// Shows AppGallery's own update dialog for the release found by the last check.
  /// Returns false when there is nothing to show.
  @async
  bool appGalleryShowUpdateDialog(bool requireUpdate);
}

@EventChannelApi()
abstract class AppCheckEventApi {
  PlayDownloadMsg playDownloads();
}
