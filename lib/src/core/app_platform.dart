import 'package:flutter/foundation.dart';

/// Platforms appcheck_kit knows about. Also the keys of the `platforms` map in update rules.
enum AppPlatform {
  android,
  ios,
  macos,
  windows,
  linux,
  web,
  fuchsia;

  /// The platform the app is running on.
  static AppPlatform get current {
    if (kIsWeb) return AppPlatform.web;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => AppPlatform.android,
      TargetPlatform.iOS => AppPlatform.ios,
      TargetPlatform.macOS => AppPlatform.macos,
      TargetPlatform.windows => AppPlatform.windows,
      TargetPlatform.linux => AppPlatform.linux,
      TargetPlatform.fuchsia => AppPlatform.fuchsia,
    };
  }

  /// Apple platforms share the darwin implementation.
  bool get isApple => this == ios || this == macos;

  static AppPlatform? tryParse(String name) {
    final key = name.trim().toLowerCase();
    for (final p in values) {
      if (p.name == key) return p;
    }
    return null;
  }
}
