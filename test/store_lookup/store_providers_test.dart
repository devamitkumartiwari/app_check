import 'dart:convert';
import 'dart:io';

import 'package:appcheck_kit/appcheck_kit.dart';
import 'package:appcheck_kit/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Fixtures in test/fixtures were captured from the live stores in December 2026
/// (trimmed to the relevant script / fields). `synthetic_*` files are marked as such.
String fixture(String path) => File('test/fixtures/$path').readAsStringSync();

StoreContext ctx(http.Client client) =>
    StoreContext(client: client, timeout: const Duration(seconds: 2), logger: AppCheckLogger(), clock: FakeClock());

void main() {
  group('AppStoreProvider', () {
    const query = StoreQuery(appId: 'net.whatsapp.WhatsApp', locale: 'en-US');

    test('parses a real lookup response', () {
      final r = AppStoreProvider.parse(fixture('app_store/whatsapp_us.json'), query: query, country: 'US');
      final listing = r.valueOrNull!;
      expect(listing.version, '26.47.74');
      expect(listing.storeId, '310633997');
      expect(listing.minimumOsVersion, '15.5');
      expect(listing.storeUrl, 'https://apps.apple.com/us/app/whatsapp/id310633997');
      expect(listing.releaseNotes, isNotEmpty);
    });

    test('empty results = not found in that storefront', () {
      final r = AppStoreProvider.parse(fixture('app_store/empty.json'), query: query, country: 'AE');
      expect(r.failureOrNull, isA<NotFoundFailure>());
      expect(r.failureOrNull!.message, contains('AE'));
    });

    test('builds the request from the locale region and adds a cache buster', () async {
      late Uri requested;
      final client = MockClient((req) async {
        requested = req.url;
        return http.Response(fixture('app_store/whatsapp_us.json'), 200);
      });
      final r = await const AppStoreProvider().fetch(
        const StoreQuery(appId: 'net.whatsapp.WhatsApp', locale: 'ar_AE'),
        ctx(client),
      );
      expect(r.isSuccess, isTrue);
      expect(requested.queryParameters['country'], 'ae');
      expect(requested.queryParameters['bundleId'], 'net.whatsapp.WhatsApp');
      expect(requested.queryParameters, contains('_cb'));
    });

    test('a store id is used instead of the bundle id', () async {
      late Uri requested;
      final client = MockClient((req) async {
        requested = req.url;
        return http.Response(fixture('app_store/whatsapp_us.json'), 200);
      });
      await const AppStoreProvider().fetch(
        const StoreQuery(appId: 'x', storeId: 'id310633997', locale: 'us'),
        ctx(client),
      );
      expect(requested.queryParameters['id'], '310633997');
      expect(requested.queryParameters.containsKey('bundleId'), isFalse);
    });

    test('a bare language never reaches the network', () async {
      var called = false;
      final client = MockClient((_) async {
        called = true;
        return http.Response('{}', 200);
      });
      final r = await const AppStoreProvider().fetch(const StoreQuery(appId: 'x', locale: 'en'), ctx(client));
      expect(r.failureOrNull, isA<InvalidArgumentFailure>());
      expect(called, isFalse);
    });

    test('HTTP 400 explains the storefront problem', () async {
      final client = MockClient((_) async => http.Response('bad', 400));
      final r = await const AppStoreProvider().fetch(const StoreQuery(appId: 'x', locale: 'en-US'), ctx(client));
      expect(r.failureOrNull, isA<InvalidArgumentFailure>());
    });

    test('timeouts become TimeoutFailure', () async {
      final client = MockClient((_) async {
        await Future<void>.delayed(const Duration(seconds: 5));
        return http.Response('{}', 200);
      });
      final r = await const AppStoreProvider().fetch(
        const StoreQuery(appId: 'x', locale: 'en-US'),
        StoreContext(client: client, timeout: const Duration(milliseconds: 50), logger: AppCheckLogger()),
      );
      expect(r.failureOrNull, isA<TimeoutFailure>());
    });
  });

  group('GooglePlayProvider', () {
    test('real 2026 pages do not publish the version → explicit ParseFailure', () {
      for (final f in ['google_play/whatsapp_no_version.html', 'google_play/telegram_no_version.html']) {
        final pkg = f.contains('whatsapp') ? 'com.whatsapp' : 'org.telegram.messenger';
        final r = GooglePlayProvider.parse(fixture(f), packageName: pkg);
        expect(r.failureOrNull, isA<ParseFailure>(), reason: f);
        expect(r.failureOrNull!.message, contains('UpdateSource.googlePlay'));
      }
    });

    test('reads ds:5 [1][2][140][0][0][0] when present (synthetic, legacy layout)', () {
      final r = GooglePlayProvider.parse(
        fixture('google_play/synthetic_with_version.html'),
        packageName: 'org.telegram.messenger',
      );
      final listing = r.valueOrNull!;
      expect(listing.version, '12.4.1');
      expect(listing.appName, 'Telegram');
      expect(listing.lastUpdated, isNotNull);
      expect(listing.storeUrl, 'https://play.google.com/store/apps/details?id=org.telegram.messenger');
    });

    test('rejects a page that belongs to another package', () {
      final r = GooglePlayProvider.parse(fixture('google_play/synthetic_with_version.html'), packageName: 'com.other');
      expect(r.failureOrNull, isA<ParseFailure>());
    });

    test('"Varies with device" is not a version', () {
      const html = '<script>x=[[["Varies with device"]],[[[33]]</script>';
      expect(GooglePlayProvider.parse(html, packageName: 'a.b').failureOrNull, isA<ParseFailure>());
    });

    test('404 = not found; the fallback provider is used when the page has no version', () async {
      final notFound = await const GooglePlayProvider().fetch(
        const StoreQuery(appId: 'a.b', locale: 'en-US'),
        ctx(MockClient((_) async => http.Response('', 404))),
      );
      expect(notFound.failureOrNull, isA<NotFoundFailure>());

      final fallback = FakeStoreProvider(
        StoreType.googlePlay,
        const AppCheckSuccess(StoreListing(version: '9.9.9', storeUrl: 'https://x')),
      );
      final r = await GooglePlayProvider(fallback: fallback).fetch(
        const StoreQuery(appId: 'com.whatsapp', locale: 'en-US'),
        ctx(MockClient((_) async => http.Response(fixture('google_play/whatsapp_no_version.html'), 200))),
      );
      expect(r.valueOrNull?.version, '9.9.9');
      expect(fallback.queries, hasLength(1));
    });

    test('sends hl and gl', () async {
      late Uri requested;
      await const GooglePlayProvider().fetch(
        const StoreQuery(appId: 'a.b', locale: 'ar_AE'),
        ctx(
          MockClient((req) async {
            requested = req.url;
            return http.Response('', 404);
          }),
        ),
      );
      expect(requested.queryParameters, {'id': 'a.b', 'hl': 'ar-AE', 'gl': 'AE'});
    });
  });

  group('RuStoreProvider', () {
    test('parses softwareVersion from real JSON-LD', () {
      final r = RuStoreProvider.parse(fixture('ru_store/sberbank.html'), packageName: 'ru.sberbankmobile');
      expect(r.valueOrNull?.version, '17.15.0');
      expect(r.valueOrNull?.lastUpdated, isNotNull);
    });

    test('missing JSON-LD is a ParseFailure', () {
      expect(RuStoreProvider.parse('<html></html>', packageName: 'a').failureOrNull, isA<ParseFailure>());
    });
  });

  group('ApkPureProvider', () {
    test('reads JSON-LD, data attributes and microdata', () {
      final ld =
          '<script type="application/ld+json">${jsonEncode({'@type': 'MobileApplication', 'softwareVersion': '2.3.4'})}</script>';
      expect(ApkPureProvider.parse(ld, packageName: 'a').valueOrNull?.version, '2.3.4');
      expect(
        ApkPureProvider.parse('<div data-dt-version="5.6.7"></div>', packageName: 'a').valueOrNull?.version,
        '5.6.7',
      );
      expect(
        ApkPureProvider.parse('<span itemprop="softwareVersion"> 8.0.1 </span>', packageName: 'a').valueOrNull?.version,
        '8.0.1',
      );
    });

    test('an empty or whitespace version is an error', () {
      expect(
        ApkPureProvider.parse('<div data-dt-version="  "></div>', packageName: 'a').failureOrNull,
        isA<ParseFailure>(),
      );
    });
  });

  group('StoresApi', () {
    late FakeAppCheckPlatform platform;
    late AppCheck appCheck;

    setUp(() {
      platform = FakeAppCheckPlatform();
      appCheck = AppCheck(platform: platform, keyValueStore: InMemoryKeyValueStore(), clock: FakeClock());
    });

    test('isNewer compares with the installed version', () async {
      appCheck.addStore(
        FakeStoreProvider(StoreType.googlePlay, const AppCheckSuccess(StoreListing(version: '1.2.0', storeUrl: 'u'))),
      );
      final r = (await appCheck.stores.latestRelease()).valueOrNull!;
      expect(r.installedVersion, '1.0.0');
      expect(r.isNewer, isTrue);
      expect(r.store, StoreType.googlePlay);
    });

    test('reads nothing from the device when app id and version are given', () async {
      appCheck.addStore(
        FakeStoreProvider(StoreType.appStore, const AppCheckSuccess(StoreListing(version: '1.0.0', storeUrl: 'u'))),
      );
      final r = await appCheck.stores.latestRelease(appId: 'a.b', installedVersion: '1.0', store: StoreType.appStore);
      expect(r.valueOrNull?.isNewer, isFalse, reason: '1.0 == 1.0.0');
      expect(platform.appInfoCalls, 0);
    });

    test('picks the store from the install source', () async {
      platform.installOrigin = const InstallOrigin(source: InstallSource.ruStore);
      final fake = FakeStoreProvider(
        StoreType.ruStore,
        const AppCheckSuccess(StoreListing(version: '2.0.0', storeUrl: 'u')),
      );
      appCheck.addStore(fake);
      expect((await appCheck.stores.latestRelease()).valueOrNull?.store, StoreType.ruStore);
    });

    test('AppGallery answers through HMS when Huawei support is on', () async {
      platform
        ..appGalleryAvailable = true
        ..appGalleryUpdate = const AppGalleryUpdate(
          status: AppGalleryUpdate.statusUpdateAvailable,
          versionName: '1.4.0',
        );
      final r = await appCheck.stores.latestRelease(store: StoreType.appGallery);
      expect(r.valueOrNull?.storeVersion, '1.4.0');
      expect(r.valueOrNull?.isNewer, isTrue);
    });

    test('AppGallery explains how to switch Huawei support on', () async {
      final r = await appCheck.stores.latestRelease(store: StoreType.appGallery);
      expect(r.failureOrNull, isA<NotInstalledFromStoreFailure>());
      expect(r.failureOrNull!.message, contains('appcheck_kit.huawei'));
    });

    test('AppGallery only answers for the running app', () async {
      platform.appGalleryAvailable = true;
      final r = await appCheck.stores.latestRelease(store: StoreType.appGallery, appId: 'other.app');
      expect(r.failureOrNull, isA<InvalidArgumentFailure>());
    });
  });
}
