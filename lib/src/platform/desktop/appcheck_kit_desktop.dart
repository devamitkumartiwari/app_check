import '../../features/app_info/app_info.dart';
import '../appcheck_kit_platform.dart';
import 'desktop_io_stub.dart' if (dart.library.io) 'desktop_io.dart' as io;

/// Pure-Dart implementation for Windows and Linux (no C++ plugin code).
///
/// * Windows: version from the exe's VERSIONINFO resource (written by Flutter from
///   pubspec `version`) via `GetFileVersionInfoW`.
/// * Linux: `data/flutter_assets/version.json` next to the executable.
/// * URLs open with the shell (`start` / `xdg-open`).
final class AppCheckDesktop extends AppCheckPlatform {
  AppCheckDesktop();

  /// Called by Flutter's generated plugin registrant.
  static void registerWith() => AppCheckPlatform.instance = AppCheckDesktop();

  @override
  Future<AppInfo> readAppInfo() => io.readDesktopPackageInfo();

  @override
  Future<bool> openUrl(String url) => io.openDesktopUrl(url);
}
