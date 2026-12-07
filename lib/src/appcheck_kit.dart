import 'dart:async';

import 'package:flutter/services.dart' show AssetBundle;
import 'package:http/http.dart' as http;

import 'core/app_platform.dart';
import 'core/clock.dart';
import 'core/events.dart';
import 'core/kv_store.dart';
import 'core/logger.dart';
import 'core/result.dart';
import 'features/app_gallery/app_gallery_api.dart';
import 'features/app_info/app_info.dart';
import 'features/update_check/check_options.dart';
import 'features/update_check/prompt_memory.dart';
import 'features/update_check/update_channel.dart';
import 'features/update_check/update_checker.dart';
import 'features/update_check/update_source.dart';
import 'features/update_check/update_status.dart';
import 'features/device_apps/device_apps_api.dart';
import 'features/google_play/google_play_api.dart';
import 'features/google_play/google_play_models.dart';
import 'features/install_source/install_source.dart';
import 'features/store_lookup/providers/apk_pure_provider.dart';
import 'features/store_lookup/providers/app_gallery_provider.dart';
import 'features/store_lookup/providers/app_store_provider.dart';
import 'features/store_lookup/providers/google_play_provider.dart';
import 'features/store_lookup/providers/ru_store_provider.dart';
import 'features/store_lookup/store_provider.dart';
import 'features/store_lookup/store_type.dart';
import 'features/store_lookup/store_urls.dart';
import 'features/store_lookup/stores_api.dart';
import 'platform/appcheck_kit_platform.dart';
import 'platform/platform_guard.dart';

/// How [AppCheck.installUpdate] installs an update when Google Play can do it in-app.
enum InstallMethod {
  /// "Update now" for required updates, a background download otherwise.
  /// Falls back to the store page when Play cannot run the flow.
  automatic,

  /// Google Play's full-screen "update now" flow.
  updateNow,

  /// Google Play downloads in the background; call
  /// [AppCheck.installDownloadedUpdate] once the download is finished.
  background,

  /// Always open the store page.
  storePage,
}

/// Everything appcheck_kit does, from one place.
///
/// ```dart
/// final status = await AppCheck.instance.checkForUpdate(
///   source: UpdateSource.auto(rules: UpdateSource.url('https://example.com/update_rules.json')),
/// );
/// if (status.updateAvailable) await AppCheck.instance.installUpdate(status);
/// ```
///
/// Feature areas: [deviceApps] (other apps on the device), [stores] (published
/// versions), [googlePlay] (Google Play in-app updates) and [appGallery] (Huawei
/// AppGallery updates). Nothing here throws: problems come back as values.
final class AppCheck {
  AppCheck({
    AppCheckPlatform? platform,
    http.Client? httpClient,
    KeyValueStore? keyValueStore,
    Clock clock = const SystemClock(),
    AppCheckLogger? logger,
    AssetBundle? bundle,
    this.defaultOptions = const CheckOptions(),
  }) : _platformOverride = platform,
       httpClient = httpClient ?? http.Client(),
       clock = clock,
       logger = logger ?? AppCheckLogger(),
       storeProviders = StoreProviderRegistry(const [
         GooglePlayProvider(),
         AppStoreProvider(),
         AppStoreProvider(store: StoreType.macAppStore),
         RuStoreProvider(),
         ApkPureProvider(),
       ]) {
    storeProviders.register(AppGalleryProvider(platform: () => _native));
    promptMemory = PromptMemory(store: keyValueStore ?? SharedPreferencesKeyValueStore(), clock: clock);
    deviceApps = DeviceAppsApi(platform: () => _native, logger: this.logger);
    googlePlay = GooglePlayApi(platform: () => _native);
    appGallery = AppGalleryApi(platform: () => _native);
    stores = StoresApi(
      platform: () => _native,
      registry: storeProviders,
      context: () => StoreContext(
        client: this.httpClient,
        timeout: defaultOptions.requestTimeout,
        logger: this.logger,
        clock: this.clock,
      ),
    );
    _checker = UpdateChecker(
      platform: () => _native,
      httpClient: this.httpClient,
      clock: clock,
      state: promptMemory,
      stores: stores,
      logger: this.logger,
      extraChannels: () => List.unmodifiable(_channels),
      bundle: bundle,
    );
  }

  static AppCheck? _instance;

  /// The shared instance, with default dependencies.
  static AppCheck get instance => _instance ??= AppCheck();

  /// Replaces [instance] (in tests, or to use your own dependencies app-wide).
  static set instance(AppCheck value) => _instance = value;

  final AppCheckPlatform? _platformOverride;
  final http.Client httpClient;
  final Clock clock;
  final AppCheckLogger logger;

  /// Used by every check that passes no options.
  final CheckOptions defaultOptions;

  /// Store version lookups. Add your own with [addStore].
  final StoreProviderRegistry storeProviders;

  /// What is remembered between launches ("remind me later", ignored versions, …).
  late final PromptMemory promptMemory;

  /// Other apps on the device.
  late final DeviceAppsApi deviceApps;

  /// Published versions in app stores.
  late final StoresApi stores;

  /// Google Play in-app updates (Android).
  late final GooglePlayApi googlePlay;

  /// Huawei AppGallery updates (Android, opt-in).
  late final AppGalleryApi appGallery;

  late final UpdateChecker _checker;

  final List<UpdateChannel> _channels = [];
  final StreamController<AppCheckEvent> _events = StreamController.broadcast();
  StreamSubscription<PlayDownload>? _downloadSub;
  bool _previousVersionChecked = false;

  AppCheckPlatform get _native => _platformOverride ?? AppCheckPlatform.instance;

  /// Everything that happens, for analytics or logs. Contains no personal data.
  Stream<AppCheckEvent> get events => _events.stream;

  /// The platform this app runs on.
  AppPlatform get platform => _native.platform;

  // ---------------------------------------------------------------------------
  // This app
  // ---------------------------------------------------------------------------

  /// Name, id, version and build of the running app.
  Future<AppCheckResult<AppInfo>> appInfo() => guardPlatform('readAppInfo', _native.readAppInfo);

  /// Where the running app was installed from (Play, AppGallery, TestFlight, sideload…).
  Future<AppCheckResult<InstallOrigin>> installOrigin() =>
      guardPlatform('readInstallOrigin', _native.readInstallOrigin);

  // ---------------------------------------------------------------------------
  // Checking for updates
  // ---------------------------------------------------------------------------

  /// Checks whether this app should be updated. Never throws: look at
  /// [UpdateStatus.reason] to see why an answer is what it is.
  Future<UpdateStatus> checkForUpdate({UpdateSource source = const UpdateSource.auto(), CheckOptions? options}) async {
    unawaited(_detectPreviousVersion());
    final status = await _checker.check(source, options ?? defaultOptions);
    _emit(CheckCompletedEvent(clock.now(), status));
    return status;
  }

  /// True while a check for [source] is running.
  bool isChecking([UpdateSource source = const UpdateSource.auto()]) => _checker.isRunning(source);

  /// Makes every check return [status] until called again with null. Handy to
  /// preview your prompts without publishing a release.
  // ignore: use_setters_to_change_properties
  void previewUpdate(UpdateStatus? status) => _checker.previewUpdate = status;

  // ---------------------------------------------------------------------------
  // Installing
  // ---------------------------------------------------------------------------

  /// Installs the update the best way available:
  /// - Google Play in-app updates, when the status came from Google Play
  ///   ("update now" for required updates, a background download otherwise);
  /// - AppGallery's own update dialog, when the status came from AppGallery;
  /// - otherwise the store page (app link first, web page as fallback).
  Future<AppCheckResult<void>> installUpdate(
    UpdateStatus status, {
    InstallMethod method = InstallMethod.automatic,
  }) async {
    _emit(UpdateAcceptedEvent(clock.now(), status));
    final play = status.playUpdate;
    if (play != null && play.isAvailable && method != InstallMethod.storePage) {
      final updateNow = switch (method) {
        InstallMethod.updateNow => true,
        InstallMethod.background => false,
        _ => status.updateRequired || !play.canDownloadInBackground,
      };
      if (updateNow && play.canUpdateNow) {
        final r = await googlePlay.updateNow();
        if (r.valueOrNull == PlayFlowResult.accepted || r.valueOrNull == PlayFlowResult.declined) {
          return _voidResult(r);
        }
      } else if (!updateNow && play.canDownloadInBackground) {
        _listenToDownload();
        final r = await googlePlay.downloadInBackground();
        if (r.isSuccess) return _voidResult(r);
      }
      logger.info('Google Play could not run the update; opening the store page');
    }
    if (status.details.channel == 'appGallery' && method != InstallMethod.storePage) {
      final shown = await appGallery.showUpdateDialog(requireUpdate: status.updateRequired);
      if (shown.valueOrNull ?? false) return const AppCheckSuccess(null);
    }
    final opened = await openStorePage(status: status);
    if (opened is AppCheckError<void>) _emit(UpdateFailedEvent(clock.now(), opened.failure));
    return opened;
  }

  /// Opens a store page. Uses the first of: [url], [status], [store] with [appId] /
  /// [storeId], or the store this app was installed from.
  Future<AppCheckResult<void>> openStorePage({
    UpdateStatus? status,
    StoreType? store,
    String? appId,
    String? storeId,
    String? url,
  }) async {
    final candidates = <String>[];
    var target = store ?? StoreType.tryParse(status?.store);
    final id = appId ?? status?.appId ?? (await appInfo()).valueOrNull?.packageName;
    if (target == null) {
      final source = (await installOrigin()).valueOrNull?.source;
      target = StoreType.defaultFor(platform, installOrigin: source);
    }
    if (target != null) {
      final links = StoreUrls.forStore(target, packageName: id, storeId: storeId ?? status?.storeId);
      if (links?.deepLink != null) candidates.add(links!.deepLink!);
      if (url == null && status?.storeUrl == null && links != null) candidates.add(links.web);
    }
    final explicit = url ?? status?.storeUrl;
    if (explicit != null) candidates.add(explicit);
    if (candidates.isEmpty) {
      return const AppCheckError(
        InvalidArgumentFailure('No store page: pass a url, a status with a storeUrl, or a store'),
      );
    }
    for (final candidate in candidates) {
      final opened = await guardPlatform('openUrl', () => _native.openUrl(candidate));
      if (opened.valueOrNull ?? false) return const AppCheckSuccess(null);
    }
    return AppCheckError(StoreUnavailableFailure('None of ${candidates.length} store links could be opened'));
  }

  /// Installs an update Google Play finished downloading in the background (restarts the app).
  Future<AppCheckResult<void>> installDownloadedUpdate() => googlePlay.installDownloaded();

  // ---------------------------------------------------------------------------
  // Remind me later / ignore this version (remembered across restarts)
  // ---------------------------------------------------------------------------

  /// Hides optional update prompts for [duration]. Required updates are never hidden.
  Future<void> remindLater(Duration duration) async {
    await promptMemory.remindLater(duration);
    _emit(RemindLaterEvent(clock.now(), clock.now().add(duration)));
  }

  /// True while a "remind me later" is waiting.
  Future<bool> isWaitingToRemind() => promptMemory.isWaitingToRemind();

  /// Never suggest [version] again. Required updates are still shown.
  Future<void> ignoreVersion(String version) async {
    await promptMemory.ignoreVersion(version);
    _emit(VersionIgnoredEvent(clock.now(), version));
  }

  Future<bool> isVersionIgnored(String version) => promptMemory.isVersionIgnored(version);

  /// Clears "remind me later", ignored versions and the last-prompt time.
  Future<void> cancelRemindLater() => promptMemory.cancelRemindLater();

  /// Records that an optional prompt was shown (used by `remind_every_hours`).
  Future<void> recordPromptShown() => promptMemory.recordPromptShown();

  /// Forgets every cached check result.
  void clearCachedResults() => _checker.clearCachedResults();

  /// Forgets the cached result of one source ([UpdateSource.cacheKey]).
  void clearCachedResult(String key) => _checker.clearCachedResult(key);

  // ---------------------------------------------------------------------------
  // After an update
  // ---------------------------------------------------------------------------

  /// On the first launch after an update, the version the app had before; null
  /// otherwise (and on a fresh install). Use it for "What's new" screens.
  Future<String?> previousVersionAfterUpdate() async {
    final info = (await appInfo()).valueOrNull;
    if (info == null) return null;
    final current = '${info.version}+${info.buildNumber}';
    final previous = await promptMemory.lastSeenVersion();
    if (previous == current) return null;
    await promptMemory.setLastSeenVersion(current);
    if (previous == null) return null;
    _emit(AppUpdatedEvent(clock.now(), previousVersion: previous, currentVersion: current));
    return previous;
  }

  Future<void> _detectPreviousVersion() async {
    if (_previousVersionChecked) return;
    _previousVersionChecked = true;
    await previousVersionAfterUpdate();
  }

  // ---------------------------------------------------------------------------
  // Extending
  // ---------------------------------------------------------------------------

  /// Adds your own update channel to `UpdateSource.auto()`.
  void addChannel(UpdateChannel channel) {
    _channels.removeWhere((c) => c.id == channel.id);
    _channels.add(channel);
  }

  /// Adds a store version lookup, or replaces the one for the same store.
  void addStore(StoreProvider provider) => storeProviders.register(provider);

  /// Sends an event to [events] (used by the prompts).
  void emit(AppCheckEvent event) => _emit(event);

  Future<void> dispose() async {
    await _downloadSub?.cancel();
    await _events.close();
  }

  void _listenToDownload() {
    _downloadSub ??= googlePlay.downloadProgress.listen(
      (s) => _emit(DownloadEvent(clock.now(), s)),
      onError: (Object e, StackTrace st) => logger.warning('Download progress error', e, st),
    );
  }

  void _emit(AppCheckEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  static AppCheckResult<void> _voidResult(AppCheckResult<PlayFlowResult> r) => switch (r) {
    AppCheckSuccess<PlayFlowResult>(value: PlayFlowResult.accepted) => const AppCheckSuccess(null),
    AppCheckSuccess<PlayFlowResult>(value: PlayFlowResult.declined) => const AppCheckError(
      UnknownFailure('The user declined the update'),
    ),
    AppCheckSuccess<PlayFlowResult>() => const AppCheckError(UnknownFailure('The Google Play update failed')),
    AppCheckError<PlayFlowResult>(:final failure) => AppCheckError(failure),
  };
}
