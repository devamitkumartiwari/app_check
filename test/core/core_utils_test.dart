import 'dart:async';

import 'package:appcheck_kit/appcheck_kit.dart';
import 'package:appcheck_kit/src/core/single_flight.dart';
import 'package:appcheck_kit/src/core/ttl_cache.dart';
import 'package:appcheck_kit/testing.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppCheckResult', () {
    test('map / fold / getOrElse', () {
      const ok = AppCheckResult<int>.success(2);
      const err = AppCheckResult<int>.error(NetworkFailure('down'));
      expect(ok.map((v) => v * 2).valueOrNull, 4);
      expect(err.map((v) => v * 2).failureOrNull, isA<NetworkFailure>());
      expect(err.getOrElse((_) => -1), -1);
      expect(ok.fold((v) => 'v$v', (f) => f.code), 'v2');
      expect(err.fold((v) => 'v$v', (f) => f.code), 'network');
    });

    test('exhaustive switch over failures compiles and maps to reasons', () {
      const failures = <AppCheckFailure>[
        NetworkFailure('a'),
        TimeoutFailure('b'),
        ParseFailure('c'),
        NotFoundFailure('d'),
        StoreUnavailableFailure('e'),
        NotInstalledFromStoreFailure('f'),
        PlatformUnsupportedFailure('g'),
        PermissionFailure('h'),
        InvalidArgumentFailure('i'),
        UnknownFailure('j'),
      ];
      for (final f in failures) {
        expect(StatusReason.fromFailure(f).isError, isTrue, reason: f.code);
      }
    });
  });

  group('TtlCache', () {
    test('expires entries', () {
      final clock = FakeClock();
      final cache = TtlCache<String>(clock: clock)..put('k', 'v', const Duration(minutes: 10));
      expect(cache.get('k'), 'v');
      clock.advance(const Duration(minutes: 10));
      expect(cache.get('k'), isNull);
    });

    test('zero ttl disables caching', () {
      final cache = TtlCache<String>(clock: FakeClock())..put('k', 'v', Duration.zero);
      expect(cache.get('k'), isNull);
    });
  });

  group('SingleFlight', () {
    test('shares one run between concurrent callers', () async {
      final flight = SingleFlight<int>();
      var runs = 0;
      final gate = Completer<void>();
      Future<int> task() async {
        runs++;
        await gate.future;
        return 7;
      }

      final a = flight.run('x', task);
      final b = flight.run('x', task);
      expect(flight.isRunning('x'), isTrue);
      gate.complete();
      expect(await Future.wait([a, b]), [7, 7]);
      expect(runs, 1);
      expect(flight.isRunning('x'), isFalse);
    });
  });

  group('guardPlatform', () {
    test('maps native error codes', () async {
      Future<AppCheckFailure?> run(String code) async =>
          (await guardPlatform<int>('op', () async => throw PlatformException(code: code))).failureOrNull;
      expect(await run(NativeErrorCodes.notFromStore), isA<NotInstalledFromStoreFailure>());
      expect(await run(NativeErrorCodes.notFound), isA<NotFoundFailure>());
      expect(await run(NativeErrorCodes.storeUnavailable), isA<StoreUnavailableFailure>());
      expect(await run('SOMETHING_ELSE'), isA<UnknownFailure>());
    });

    test('maps missing plugin and unsupported errors', () async {
      final a = await guardPlatform<int>('op', () async => throw MissingPluginException());
      final b = await guardPlatform<int>('op', () async => throw UnsupportedError('nope'));
      final c = await guardPlatform<int>('op', () async => throw TimeoutException('slow'));
      expect(a.failureOrNull, isA<PlatformUnsupportedFailure>());
      expect(b.failureOrNull, isA<PlatformUnsupportedFailure>());
      expect(c.failureOrNull, isA<TimeoutFailure>());
    });
  });

  test('logger redacts query texts and fragments', () {
    expect(
      AppCheckLogger.redactUrl(Uri.parse('https://example.com/config.json?token=secret#x')),
      'https://example.com/config.json',
    );
    expect(AppCheckLogger.redactUrl(Uri.parse('https://example.com/a')), 'https://example.com/a');
  });

  group('InstallSource mapping', () {
    test('android installers', () {
      expect(InstallSource.fromAndroidInstaller('com.android.vending'), InstallSource.googlePlay);
      expect(InstallSource.fromAndroidInstaller('com.huawei.appmarket'), InstallSource.huaweiAppGallery);
      expect(InstallSource.fromAndroidInstaller(null), InstallSource.none);
      expect(InstallSource.fromAndroidInstaller('com.google.android.packageinstaller'), InstallSource.sideload);
      expect(InstallSource.fromAndroidInstaller('x.y.z'), InstallSource.unknown);
    });

    test('apple environments', () {
      expect(InstallSource.fromAppleEnvironment('appStore', isMac: false), InstallSource.appStore);
      expect(InstallSource.fromAppleEnvironment('appStore', isMac: true), InstallSource.macAppStore);
      expect(InstallSource.fromAppleEnvironment('testFlight', isMac: false), InstallSource.testFlight);
    });

    test('default store follows the install source, then the platform', () {
      expect(
        StoreType.defaultFor(AppPlatform.android, installOrigin: InstallSource.huaweiAppGallery),
        StoreType.appGallery,
      );
      expect(StoreType.defaultFor(AppPlatform.android), StoreType.googlePlay);
      expect(StoreType.defaultFor(AppPlatform.ios), StoreType.appStore);
      expect(StoreType.defaultFor(AppPlatform.linux), isNull);
    });
  });
}
