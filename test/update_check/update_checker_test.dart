import 'dart:async';
import 'dart:convert';

import 'package:appcheck_kit/appcheck_kit.dart';
import 'package:appcheck_kit/testing.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const configUrl = 'https://config.example.com/update.json';

String config({String min = '1.0.0', String latest = '1.0.0', Map<String, Object?> extra = const {}}) => jsonEncode({
  'platforms': {
    'android': {'minimum_version': min, 'latest_version': latest, ...extra},
  },
});

/// Test harness: a fake platform, an in-memory store, a scripted HTTP server.
final class Harness {
  Harness({String version = '1.0.0'}) {
    platform = FakeAppCheckPlatform(
      appInfo: AppInfo(
        packageName: 'com.example.app',
        appName: 'Ex',
        version: version,
        buildNumber: '10',
        osVersion: '14',
      ),
    );
    appCheck = AppCheck(
      platform: platform,
      httpClient: MockClient((req) async {
        requests++;
        return respond(req);
      }),
      keyValueStore: kv,
      clock: clock,
    );
  }

  late final FakeAppCheckPlatform platform;
  late final AppCheck appCheck;
  final kv = InMemoryKeyValueStore();
  final clock = FakeClock();
  int requests = 0;
  Future<http.Response> Function(http.Request) respond = (_) async => http.Response(config(), 200);

  Future<UpdateStatus> check({CheckOptions options = const CheckOptions(cacheFor: Duration.zero)}) =>
      appCheck.checkForUpdate(source: const UpdateSource.url(configUrl), options: options);

  /// Restart the app with the same persisted storage.
  AppCheck restart({String? version}) => AppCheck(
    platform: platform..appInfo = version == null ? platform.appInfo : platform.appInfo.copyWith(version: version),
    httpClient: MockClient((req) async => respond(req)),
    keyValueStore: kv,
    clock: clock,
  );
}

void main() {
  group('failure modes', () {
    test('offline at launch, no persisted state → error status, the app keeps working', () async {
      final h = Harness()..respond = (_) async => throw http.ClientException('offline');
      final d = await h.check();
      expect(d.reason, StatusReason.offline);
      expect(d.updateAvailable, isFalse);
      expect(d.failure, isA<NetworkFailure>());
      expect(d.details.attempts.single.succeeded, isFalse);
    });

    test('offline after a required update was seen → still blocked', () async {
      final h = Harness(version: '1.0.0')..respond = (_) async => http.Response(config(min: '2.0.0'), 200);
      final online = await h.check();
      expect(online.updateRequired, isTrue);

      h.respond = (_) async => throw http.ClientException('offline');
      final relaunched = h.restart();
      final offline = await relaunched.checkForUpdate(
        source: const UpdateSource.url(configUrl),
        options: const CheckOptions(cacheFor: Duration.zero),
      );
      expect(offline.updateRequired, isTrue);
      expect(offline.reason, StatusReason.mustUpdate);
      expect(offline.minimumVersion, '2.0.0');
      expect(offline.details.fromSavedRequirement, isTrue);
    });

    test('the remembered requirement is cleared once the user has updated', () async {
      final h = Harness(version: '1.0.0')..respond = (_) async => http.Response(config(min: '2.0.0'), 200);
      await h.check();
      h.respond = (_) async => throw http.ClientException('offline');
      final updated = h.restart(version: '2.0.0');
      final d = await updated.checkForUpdate(
        source: const UpdateSource.url(configUrl),
        options: const CheckOptions(cacheFor: Duration.zero),
      );
      expect(d.updateAvailable, isFalse);
      expect(await updated.promptMemory.savedRequirement(), isNull);
    });

    test('a later successful check without a requirement clears it', () async {
      final h = Harness(version: '1.0.0')..respond = (_) async => http.Response(config(min: '2.0.0'), 200);
      await h.check();
      h.respond = (_) async => http.Response(config(min: '0.5.0'), 200);
      await h.check();
      expect(await h.appCheck.promptMemory.savedRequirement(), isNull);
    });

    test('kill switch survives offline launches too', () async {
      final h = Harness(version: '1.3.0')
        ..respond = (_) async => http.Response(
          config(
            extra: {
              'blocked_versions': ['1.3.0'],
            },
          ),
          200,
        );
      expect((await h.check()).reason, StatusReason.versionBlocked);
      h.respond = (_) async => throw http.ClientException('offline');
      final d = await h.restart().checkForUpdate(
        source: const UpdateSource.url(configUrl),
        options: const CheckOptions(cacheFor: Duration.zero),
      );
      expect(d.reason, StatusReason.versionBlocked);
      expect(d.updateRequired, isTrue);
    });

    test('store version lower than installed (dev build) → upToDate, never a downgrade', () async {
      final h = Harness(version: '3.0.0');
      h.appCheck.addStore(
        FakeStoreProvider(StoreType.googlePlay, const AppCheckSuccess(StoreListing(version: '2.9.0', storeUrl: 'u'))),
      );
      final d = await h.appCheck.checkForUpdate(
        source: const UpdateSource.store(),
        options: const CheckOptions(cacheFor: Duration.zero),
      );
      expect(d.reason, StatusReason.upToDate);
      expect(d.updateAvailable, isFalse);
    });

    test('app not listed yet → notFound, no prompt', () async {
      final h = Harness();
      h.appCheck.addStore(FakeStoreProvider(StoreType.googlePlay, const AppCheckError(NotFoundFailure('not listed'))));
      final d = await h.appCheck.checkForUpdate(source: const UpdateSource.store());
      expect(d.reason, StatusReason.notListed);
      expect(d.updateAvailable, isFalse);
    });

    test('Play flow on a sideloaded build → notFromStore, then the store channel answers', () async {
      final h = Harness()
        ..platform.installOrigin = const InstallOrigin(source: InstallSource.googlePlay)
        ..platform.playError = PlatformException(
          code: NativeErrorCodes.notFromStore,
          message: 'ERROR_API_NOT_AVAILABLE',
        );
      h.appCheck.addStore(
        FakeStoreProvider(StoreType.googlePlay, const AppCheckSuccess(StoreListing(version: '1.1.0', storeUrl: 'u'))),
      );
      final d = await h.appCheck.checkForUpdate(options: const CheckOptions(cacheFor: Duration.zero));
      expect(d.reason, StatusReason.newVersionAvailable);
      expect(d.details.channel, 'store');
      expect(d.details.attempts.first.channel, 'googlePlay');
      expect(d.details.attempts.first.failure, isA<NotInstalledFromStoreFailure>());
    });

    test('AppGallery install with Huawei support off → notFromStore, Play never asked', () async {
      final h = Harness()..platform.installOrigin = const InstallOrigin(source: InstallSource.huaweiAppGallery);
      final d = await h.appCheck.checkForUpdate(options: const CheckOptions(cacheFor: Duration.zero));
      expect(d.reason, StatusReason.notFromStore);
      expect(d.details.attempts.map((a) => a.channel), contains('appGallery'));
      expect(d.details.attempts.map((a) => a.channel), isNot(contains('googlePlay')));
    });

    test('a channel you add is used for matching installs', () async {
      final h = Harness()..platform.installOrigin = const InstallOrigin(source: InstallSource.samsungGalaxyStore);
      h.appCheck.addChannel(_StaticChannel('galaxy', InstallSource.samsungGalaxyStore));
      final d = await h.appCheck.checkForUpdate(options: const CheckOptions(cacheFor: Duration.zero));
      expect(d.details.channel, 'galaxy');
      expect(d.updateAvailable, isTrue);
    });

    test('broken JSON → invalidData; a newer rules_version still loads', () async {
      final h = Harness()..respond = (_) async => http.Response('{not json', 200);
      expect((await h.check()).reason, StatusReason.invalidData);
      h.respond = (_) async => http.Response(
        jsonEncode({
          'rules_version': 99,
          'new_thing': [1],
          'platforms': {
            'android': {'latest_version': '2.0.0'},
          },
        }),
        200,
      );
      expect((await h.check()).reason, StatusReason.newVersionAvailable);
    });

    test('platform missing from config → platformUnsupported', () async {
      final h = Harness()
        ..respond = (_) async => http.Response(
          jsonEncode({
            'platforms': {'ios': <String, Object?>{}},
          }),
          200,
        );
      expect((await h.check()).reason, StatusReason.unsupportedPlatform);
    });

    test('http:// config URLs are refused unless allowed', () async {
      final h = Harness();
      final d = await h.appCheck.checkForUpdate(source: const UpdateSource.url('http://insecure.example.com/c.json'));
      expect(d.reason, StatusReason.invalidData);
      expect(d.failure, isA<InvalidArgumentFailure>());
      expect(h.requests, 0);
      final allowed = await h.appCheck.checkForUpdate(
        source: const UpdateSource.url('http://insecure.example.com/c.json'),
        options: const CheckOptions(allowInsecureHttp: true),
      );
      expect(allowed.isError, isFalse);
    });

    test('slow network → overall deadline stops the chain', () async {
      final h = Harness();
      h.appCheck.addStore(
        FakeStoreProvider(
          StoreType.googlePlay,
          const AppCheckSuccess(StoreListing(version: '9.0.0', storeUrl: 'u')),
          delay: const Duration(seconds: 2),
        ),
      );
      final d = await h.appCheck.checkForUpdate(
        source: const UpdateSource.store(),
        options: const CheckOptions(overallTimeout: Duration(milliseconds: 100)),
      );
      expect(d.reason, StatusReason.timedOut);
    });

    test('concurrent checks share one request (single flight)', () async {
      final gate = Completer<void>();
      final h = Harness()
        ..respond = (_) async {
          await gate.future;
          return http.Response(config(latest: '2.0.0'), 200);
        };
      final a = h.check();
      final b = h.check();
      gate.complete();
      final results = await Future.wait([a, b]);
      expect(h.requests, 1);
      expect(results[0], results[1]);
    });

    test('cache: served within the TTL, refetched after it or with skipCache', () async {
      final h = Harness()..respond = (_) async => http.Response(config(latest: '2.0.0'), 200);
      const options = CheckOptions(cacheFor: Duration(minutes: 10));
      await h.check(options: options);
      final cached = await h.check(options: options);
      expect(h.requests, 1);
      expect(cached.details.fromCache, isTrue);
      await h.check(options: options.copyWith(skipCache: true));
      expect(h.requests, 2);
      h.clock.advance(const Duration(minutes: 11));
      await h.check(options: options);
      expect(h.requests, 3);
      h.appCheck.clearCachedResult(const UpdateSource.url(configUrl).cacheKey);
      await h.check(options: options);
      expect(h.requests, 4);
    });

    test('app info failure → error status, no exception', () async {
      final h = Harness()..platform.appInfoError = PlatformException(code: 'boom');
      final d = await h.check();
      expect(d.isError, isTrue);
    });
  });

  group('remind later / ignore / remind_every_hours (optional updates only)', () {
    test('remind later hides optional updates until it expires', () async {
      final h = Harness()..respond = (_) async => http.Response(config(latest: '2.0.0'), 200);
      await h.appCheck.remindLater(const Duration(days: 1));
      expect((await h.check()).reason, StatusReason.remindLater);
      h.clock.advance(const Duration(days: 1, minutes: 1));
      expect((await h.check()).reason, StatusReason.newVersionAvailable);
    });

    test('remindLater survives a restart (persisted)', () async {
      final h = Harness()..respond = (_) async => http.Response(config(latest: '2.0.0'), 200);
      await h.appCheck.remindLater(const Duration(hours: 5));
      expect(await h.restart().isWaitingToRemind(), isTrue);
    });

    test('an ignored version is hidden; a newer one is shown', () async {
      final h = Harness()..respond = (_) async => http.Response(config(latest: '2.0.0'), 200);
      await h.appCheck.ignoreVersion('2.0');
      expect((await h.check()).reason, StatusReason.versionIgnored);
      h.respond = (_) async => http.Response(config(latest: '2.1.0'), 200);
      expect((await h.check()).reason, StatusReason.newVersionAvailable);
    });

    test('required updates are never postponed or ignored', () async {
      final h = Harness()..respond = (_) async => http.Response(config(min: '2.0.0', latest: '2.0.0'), 200);
      await h.appCheck.remindLater(const Duration(days: 30));
      await h.appCheck.ignoreVersion('2.0.0');
      final d = await h.check();
      expect(d.updateAvailable, isTrue);
      expect(d.updateRequired, isTrue);
    });

    test('honorRemindLater: false ignores the state', () async {
      final h = Harness()..respond = (_) async => http.Response(config(latest: '2.0.0'), 200);
      await h.appCheck.remindLater(const Duration(days: 1));
      expect(
        (await h.check(options: const CheckOptions(honorRemindLater: false))).reason,
        StatusReason.newVersionAvailable,
      );
    });

    test('cancelRemindLater clears remind later and ignored versions', () async {
      final h = Harness();
      await h.appCheck.remindLater(const Duration(days: 1));
      await h.appCheck.ignoreVersion('2.0.0');
      await h.appCheck.cancelRemindLater();
      expect(await h.appCheck.isWaitingToRemind(), isFalse);
      expect(await h.appCheck.isVersionIgnored('2.0.0'), isFalse);
    });

    test('clock moved back after snoozing: the remindLater is discarded', () async {
      final h = Harness();
      await h.appCheck.remindLater(const Duration(days: 1));
      h.clock.time = h.clock.now().subtract(const Duration(days: 400));
      expect(await h.appCheck.isWaitingToRemind(), isFalse);
    });

    test('remind_every_hours spaces out optional prompts', () async {
      final h = Harness()
        ..respond = (_) async => http.Response(config(latest: '2.0.0', extra: {'remind_every_hours': 24}), 200);
      expect((await h.check()).reason, StatusReason.newVersionAvailable);
      await h.appCheck.recordPromptShown();
      expect((await h.check()).reason, StatusReason.remindLater);
      h.clock.advance(const Duration(hours: 25));
      expect((await h.check()).reason, StatusReason.newVersionAvailable);
    });
  });

  group('Huawei AppGallery', () {
    Harness huawei({required AppGalleryUpdate update}) {
      final h = Harness()..platform.installOrigin = const InstallOrigin(source: InstallSource.huaweiAppGallery);
      h.platform
        ..appGalleryAvailable = true
        ..appGalleryUpdate = update;
      return h;
    }

    test('an optional AppGallery release', () async {
      final h = huawei(
        update: const AppGalleryUpdate(
          status: AppGalleryUpdate.statusUpdateAvailable,
          versionName: '1.1.0',
          versionCode: 11,
          releaseNotes: 'Fixes',
        ),
      );
      final d = await h.appCheck.checkForUpdate(options: const CheckOptions(cacheFor: Duration.zero));
      expect(d.details.channel, 'appGallery');
      expect(d.updateAvailable, isTrue);
      expect(d.updateRequired, isFalse);
      expect(d.latestVersion, '1.1.0');
      expect(d.releaseNotes, 'Fixes');
      expect(d.store, 'appGallery');
    });

    test('a release marked "force update" is required', () async {
      final h = huawei(
        update: const AppGalleryUpdate(
          status: AppGalleryUpdate.statusUpdateAvailable,
          versionName: '2.0.0',
          versionCode: 20,
          isRequired: true,
        ),
      );
      final d = await h.appCheck.checkForUpdate(options: const CheckOptions(cacheFor: Duration.zero));
      expect(d.reason, StatusReason.mustUpdate);
      expect(d.updateRequired, isTrue);
    });

    test('same build as installed → up to date', () async {
      final h = huawei(
        update: const AppGalleryUpdate(
          status: AppGalleryUpdate.statusUpdateAvailable,
          versionName: '1.0.0',
          versionCode: 10,
        ),
      );
      final d = await h.appCheck.checkForUpdate(options: const CheckOptions(cacheFor: Duration.zero));
      expect(d.updateAvailable, isFalse);
    });

    test('an HMS error status is a failure, never a prompt', () async {
      final h = huawei(update: const AppGalleryUpdate(status: 1, failReason: 'boom'));
      final d = await h.appCheck.appGallery.checkForUpdate();
      expect(d.failureOrNull, isA<StoreUnavailableFailure>());
    });

    test("installUpdate shows AppGallery's own dialog", () async {
      final h = huawei(
        update: const AppGalleryUpdate(
          status: AppGalleryUpdate.statusUpdateAvailable,
          versionName: '2.0.0',
          versionCode: 20,
          isRequired: true,
        ),
      );
      final d = await h.appCheck.checkForUpdate(options: const CheckOptions(cacheFor: Duration.zero));
      final r = await h.appCheck.installUpdate(d);
      expect(r.isSuccess, isTrue);
      expect(h.platform.appGalleryDialogs, [true]);
      expect(h.platform.openedUrls, isEmpty);
    });

    test('not available on iOS', () async {
      final h = Harness()..platform.fakePlatform = AppPlatform.ios;
      expect(await h.appCheck.appGallery.isAvailable(), isFalse);
      expect((await h.appCheck.appGallery.checkForUpdate()).failureOrNull, isA<PlatformUnsupportedFailure>());
    });
  });

  group('Play priority options', () {
    PlayUpdate info({int priority = 0, int? staleness, bool available = true}) => PlayUpdate(
      availability: available ? PlayAvailability.available : PlayAvailability.none,
      canUpdateNow: true,
      canDownloadInBackground: true,
      downloadStage: DownloadStage.unknown,
      packageName: 'com.example.app',
      priority: priority,
      availableVersionCode: 42,
      daysSinceRelease: staleness,
    );

    Future<UpdateStatus> run(PlayUpdate i, {PlayPriorityRules p = const PlayPriorityRules()}) async {
      final h = Harness()..platform.playUpdate = i;
      return h.appCheck.checkForUpdate(
        source: const UpdateSource.googlePlay(),
        options: CheckOptions(playPriority: p),
      );
    }

    test('maps availability, priority and staleness', () async {
      expect((await run(info(available: false))).updateAvailable, isFalse);
      final soft = await run(info(priority: 2));
      expect(soft.reason, StatusReason.newVersionAvailable);
      expect(soft.latestBuild, 42);
      expect(soft.playUpdate, isNotNull);
      expect((await run(info(priority: 4))).updateRequired, isTrue);
      expect(
        (await run(info(priority: 1, staleness: 10), p: const PlayPriorityRules(requiredAfterDays: 7))).updateRequired,
        isTrue,
      );
      expect(
        (await run(info(priority: 1, staleness: 1), p: const PlayPriorityRules(suggestedAfterDays: 3))).updateAvailable,
        isFalse,
      );
    });
  });

  group('sources', () {
    test('asset and raw JSON sources', () async {
      final h = Harness();
      final bundle = _MapBundle({'assets/u.json': config(latest: '2.0.0')});
      final withBundle = AppCheck(
        platform: h.platform,
        keyValueStore: InMemoryKeyValueStore(),
        bundle: bundle,
        clock: FakeClock(),
      );
      Future<StatusReason> reasonFor(UpdateSource source) async =>
          (await withBundle.checkForUpdate(source: source)).reason;
      expect(await reasonFor(const UpdateSource.asset('assets/u.json')), StatusReason.newVersionAvailable);
      expect(await reasonFor(const UpdateSource.asset('assets/missing.json')), StatusReason.notListed);
      expect(await reasonFor(UpdateSource.json(config(latest: '2.0.0'))), StatusReason.newVersionAvailable);
    });

    test('your own rules loader and your own check', () async {
      final h = Harness();
      final d1 = await h.appCheck.checkForUpdate(
        source: UpdateSource.rulesLoader(
          'firebase',
          () async => UpdateRules.fromJson(jsonDecode(config(latest: '5.0.0'))),
        ),
      );
      expect(d1.latestVersion, '5.0.0');
      final d2 = await h.appCheck.checkForUpdate(
        source: UpdateSource.callback(
          'mine',
          () async => const UpdateStatus(
            updateAvailable: true,
            updateRequired: false,
            reason: StatusReason.newVersionAvailable,
          ),
        ),
      );
      expect(d2.details.channel, 'callback:mine');
      final d3 = await h.appCheck.checkForUpdate(
        source: UpdateSource.callback('bad', () async => throw StateError('x')),
      );
      expect(d3.isError, isTrue);
    });

    test('auto: your rules win over the store channels', () async {
      final h = Harness()..respond = (_) async => http.Response(config(latest: '1.0.0'), 200);
      h.platform.playUpdate = const PlayUpdate(
        availability: PlayAvailability.available,
        canUpdateNow: true,
        canDownloadInBackground: true,
        downloadStage: DownloadStage.unknown,
        packageName: 'p',
        priority: 5,
      );
      final d = await h.appCheck.checkForUpdate(source: const UpdateSource.auto(rules: UpdateSource.url(configUrl)));
      expect(d.details.channel, 'rules');
      expect(d.reason, StatusReason.upToDate);
    });

    test('store source forwards ids, locale and requireUpdate', () async {
      final h = Harness()..platform.fakePlatform = AppPlatform.ios;
      final fake = FakeStoreProvider(
        StoreType.appStore,
        const AppCheckSuccess(StoreListing(version: '9.0.0', storeUrl: 'u')),
      );
      h.appCheck.addStore(fake);
      final d = await h.appCheck.checkForUpdate(
        source: const UpdateSource.store(appId: 'com.b', storeId: '123', requireUpdate: true),
        options: const CheckOptions(locale: 'ae'),
      );
      expect(d.updateRequired, isTrue);
      expect(fake.queries.single.appId, 'com.b');
      expect(fake.queries.single.storeId, '123');
      expect(fake.queries.single.locale, 'ae');
    });

    test('flavor selects "<platform>:<flavor>" rules', () async {
      final h = Harness()
        ..respond = (_) async => http.Response(
          jsonEncode({
            'platforms': {
              'android': {'latest_version': '1.0.0'},
              'android:huawei': {'latest_version': '3.0.0', 'store': 'appGallery', 'store_id': 'C1'},
            },
          }),
          200,
        );
      final d = await h.check(
        options: const CheckOptions(flavor: 'huawei', cacheFor: Duration.zero),
      );
      expect(d.latestVersion, '3.0.0');
      expect(d.storeUrl, 'https://appgallery.huawei.com/app/C1');
    });

    test('previewUpdate short-circuits every check', () async {
      final h = Harness();
      h.appCheck.previewUpdate(
        const UpdateStatus(updateAvailable: true, updateRequired: true, reason: StatusReason.mustUpdate),
      );
      final d = await h.check();
      expect(d.updateRequired, isTrue);
      expect(d.details.isPreview, isTrue);
      expect(h.requests, 0);
    });
  });

  test('UpdateStatus JSON round trip', () {
    const d = UpdateStatus(
      updateAvailable: true,
      updateRequired: false,
      reason: StatusReason.newVersionAvailable,
      installedVersion: '1.0.0',
      installedBuild: 3,
      minimumVersion: '0.9.0',
      latestVersion: '2.0.0',
      latestBuild: 20,
      appId: 'com.example.app',
      storeId: '1',
    );
    expect(UpdateStatus.fromJson(jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>), d);
  });
}

final class _StaticChannel implements UpdateChannel {
  _StaticChannel(this.id, this.source);

  @override
  final String id;
  final InstallSource source;

  @override
  bool appliesTo(UpdateContext context) => context.installOrigin.source == source;

  @override
  Future<AppCheckResult<UpdateStatus>> evaluate(UpdateContext context) async => const AppCheckSuccess(
    UpdateStatus(updateAvailable: true, updateRequired: false, reason: StatusReason.newVersionAvailable),
  );
}

final class _MapBundle extends CachingAssetBundle {
  _MapBundle(this.assets);

  final Map<String, String> assets;

  @override
  Future<ByteData> load(String key) async {
    final value = assets[key];
    if (value == null) throw StateError('missing $key');
    return ByteData.sublistView(utf8.encode(value));
  }
}
