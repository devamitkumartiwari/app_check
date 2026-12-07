import '../../features/app_info/app_info.dart';

Future<AppInfo> readDesktopPackageInfo() => Future.error(UnsupportedError('Desktop package info needs dart:io'));

Future<bool> openDesktopUrl(String url) => Future.error(UnsupportedError('Desktop URL opening needs dart:io'));
