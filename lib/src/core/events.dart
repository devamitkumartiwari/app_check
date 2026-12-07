import 'package:meta/meta.dart';

import '../features/update_check/update_status.dart';
import '../features/google_play/google_play_models.dart';
import 'result.dart';

/// Everything appcheck_kit does, as a stream for analytics or logging.
/// Contains no PII; forward it to any analytics SDK.
@immutable
sealed class AppCheckEvent {
  const AppCheckEvent(this.at);

  final DateTime at;
}

/// A check finished (also sent when the check failed).
final class CheckCompletedEvent extends AppCheckEvent {
  const CheckCompletedEvent(super.at, this.status);

  final UpdateStatus status;
}

/// A prompt was shown.
final class PromptShownEvent extends AppCheckEvent {
  const PromptShownEvent(super.at, this.status, this.style);

  final UpdateStatus status;

  /// `dialog`, `modal`, `page`, `overlay` or `custom`.
  final String style;
}

/// The user chose to update.
final class UpdateAcceptedEvent extends AppCheckEvent {
  const UpdateAcceptedEvent(super.at, this.status);

  final UpdateStatus status;
}

/// The user postponed an optional update ("Later", or closed the banner).
final class UpdateDeclinedEvent extends AppCheckEvent {
  const UpdateDeclinedEvent(super.at, this.status);

  final UpdateStatus status;
}

final class RemindLaterEvent extends AppCheckEvent {
  const RemindLaterEvent(super.at, this.until);

  final DateTime until;
}

final class VersionIgnoredEvent extends AppCheckEvent {
  const VersionIgnoredEvent(super.at, this.version);

  final String version;
}

/// Starting or completing an update failed.
final class UpdateFailedEvent extends AppCheckEvent {
  const UpdateFailedEvent(super.at, this.failure);

  final AppCheckFailure failure;
}

/// Progress of a Google Play background download.
final class DownloadEvent extends AppCheckEvent {
  const DownloadEvent(super.at, this.download);

  final PlayDownload download;
}

/// First launch after the app was updated.
final class AppUpdatedEvent extends AppCheckEvent {
  const AppUpdatedEvent(super.at, {required this.previousVersion, required this.currentVersion});

  final String previousVersion;
  final String currentVersion;
}
