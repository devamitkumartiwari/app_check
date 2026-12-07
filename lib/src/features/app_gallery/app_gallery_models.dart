import 'package:meta/meta.dart';

/// What Huawei AppGallery says about the running app.
@immutable
final class AppGalleryUpdate {
  const AppGalleryUpdate({
    required this.status,
    this.versionName,
    this.versionCode,
    this.releaseNotes,
    this.isRequired = false,
    this.failReason,
  });

  /// HMS status meaning "a newer release is published".
  static const statusUpdateAvailable = 7;

  /// HMS status meaning "the installed release is the latest".
  static const statusUpToDate = 3;

  /// Raw HMS status, see [statusUpdateAvailable] and [statusUpToDate].
  final int status;
  final String? versionName;
  final int? versionCode;
  final String? releaseNotes;

  /// The release is marked "force update" in AppGallery Connect.
  final bool isRequired;
  final String? failReason;

  /// True when AppGallery has a newer release.
  bool get isAvailable => status == statusUpdateAvailable;

  @override
  bool operator ==(Object other) =>
      other is AppGalleryUpdate &&
      other.status == status &&
      other.versionName == versionName &&
      other.versionCode == versionCode &&
      other.releaseNotes == releaseNotes &&
      other.isRequired == isRequired &&
      other.failReason == failReason;

  @override
  int get hashCode => Object.hash(status, versionName, versionCode, releaseNotes, isRequired, failReason);

  @override
  String toString() => 'AppGalleryUpdate(status: $status, version: $versionName ($versionCode), required: $isRequired)';
}
