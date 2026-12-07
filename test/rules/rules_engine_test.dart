import 'dart:convert';

import 'package:appcheck_kit/appcheck_kit.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

RuleContext ctx({
  String version = '1.5.0',
  int build = 15,
  String? os = '14',
  String? country,
  String installId = 'install-a',
  DateTime? now,
}) => RuleContext(
  installedVersion: version,
  installedBuild: build,
  now: now ?? DateTime.utc(2026, 6, 1),
  osVersion: os,
  countryCode: country,
  installId: installId,
  localeTag: 'ar-AE',
);

void main() {
  group('RulesEngine precedence', () {
    const rules = PlatformRules(minimumVersion: '1.2.0', latestVersion: '2.0.0');

    test('up to date', () {
      final d = RulesEngine.evaluate(rules, ctx(version: '2.0.0'));
      expect(d.reason, StatusReason.upToDate);
      expect(d.updateAvailable, isFalse);
    });

    test('below latest = optional update', () {
      final d = RulesEngine.evaluate(rules, ctx(version: '1.5.0'));
      expect(d.reason, StatusReason.newVersionAvailable);
      expect(d.updateAvailable, isTrue);
      expect(d.updateRequired, isFalse);
    });

    test('below minimum = required; minimum beats latest', () {
      final d = RulesEngine.evaluate(rules, ctx(version: '1.1.9'));
      expect(d.reason, StatusReason.mustUpdate);
      expect(d.updateAvailable, isTrue);
      expect(d.updateRequired, isTrue);
    });

    test('min build is honoured independently of the version name', () {
      final d = RulesEngine.evaluate(const PlatformRules(minimumBuild: 20), ctx(build: 15));
      expect(d.reason, StatusReason.mustUpdate);
    });

    test('a blocked version is required even when above minimum and latest', () {
      const r = PlatformRules(latestVersion: '1.5.0', blockedVersions: ['1.5.0']);
      final d = RulesEngine.evaluate(r, ctx(version: '1.5.0'));
      expect(d.reason, StatusReason.versionBlocked);
      expect(d.updateRequired, isTrue);
    });

    test('blocked prefix and blocked build', () {
      expect(RulesEngine.isBlocked(const PlatformRules(blockedVersions: ['1.5.*']), '1.5.3', 0), isTrue);
      expect(RulesEngine.isBlocked(const PlatformRules(blockedVersions: ['1.5.*']), '1.6.0', 0), isFalse);
      expect(RulesEngine.isBlocked(const PlatformRules(blockedBuilds: [15]), '9.9.9', 15), isTrue);
    });

    test('old OS: no prompt (cannot install), even below minimum', () {
      const r = PlatformRules(minimumVersion: '2.0.0', minimumOs: '15');
      final d = RulesEngine.evaluate(r, ctx(version: '1.0.0', os: '13'));
      expect(d.reason, StatusReason.osTooOld);
      expect(d.updateAvailable, isFalse);
    });

    test('blocked version beats old OS (kill switch)', () {
      const r = PlatformRules(blockedVersions: ['1.0.0'], minimumOs: '15');
      expect(RulesEngine.evaluate(r, ctx(version: '1.0.0', os: '13')).reason, StatusReason.versionBlocked);
    });

    test('time window and countries', () {
      final r = PlatformRules(
        latestVersion: '9.0.0',
        availableFrom: DateTime.utc(2026, 7, 1),
        countries: const ['QA', 'AE'],
      );
      expect(RulesEngine.evaluate(r, ctx(now: DateTime.utc(2026, 6, 30))).reason, StatusReason.upToDate);
      expect(RulesEngine.evaluate(r, ctx(now: DateTime.utc(2026, 7, 2), country: 'IN')).reason, StatusReason.upToDate);
      expect(
        RulesEngine.evaluate(r, ctx(now: DateTime.utc(2026, 7, 2), country: 'qa')).reason,
        StatusReason.newVersionAvailable,
      );
      expect(
        RulesEngine.evaluate(r, ctx(now: DateTime.utc(2026, 7, 2))).reason,
        StatusReason.newVersionAvailable,
        reason: 'unknown country is not excluded',
      );
      final ended = PlatformRules(latestVersion: '9.0.0', availableUntil: DateTime.utc(2026, 1, 1));
      expect(RulesEngine.evaluate(ended, ctx()).reason, StatusReason.upToDate);
    });

    test('release notes follow the locale with fallbacks', () {
      const r = PlatformRules(latestVersion: '9.0.0', releaseNotes: {'en': 'Hello', 'ar': 'مرحبا'});
      expect(RulesEngine.evaluate(r, ctx()).releaseNotes, 'مرحبا');
      expect(r.releaseNotesFor('fr-FR'), 'Hello');
    });
  });

  group('rollout', () {
    test('0% excludes everyone, 100% includes everyone', () {
      for (final id in ['a', 'b', 'c', 'd']) {
        expect(
          RulesEngine.evaluate(
            const PlatformRules(latestVersion: '9.0.0', rolloutPercent: 0),
            ctx(installId: id),
          ).reason,
          StatusReason.notInRollout,
        );
        expect(
          RulesEngine.evaluate(
            const PlatformRules(latestVersion: '9.0.0', rolloutPercent: 100),
            ctx(installId: id),
          ).reason,
          StatusReason.newVersionAvailable,
        );
      }
    });

    test('50% splits installs roughly in half and is stable per install', () {
      const r = PlatformRules(latestVersion: '9.0.0', rolloutPercent: 50);
      var included = 0;
      for (var i = 0; i < 2000; i++) {
        if (RulesEngine.evaluate(r, ctx(installId: 'id-$i')).reason == StatusReason.newVersionAvailable) included++;
      }
      expect(included, inInclusiveRange(900, 1100));
      final first = RulesEngine.evaluate(r, ctx(installId: 'stable')).reason;
      expect(RulesEngine.evaluate(r, ctx(installId: 'stable')).reason, first);
    });

    test('rollout never applies to required updates', () {
      const r = PlatformRules(minimumVersion: '2.0.0', rolloutPercent: 0);
      expect(RulesEngine.evaluate(r, ctx(version: '1.0.0')).reason, StatusReason.mustUpdate);
    });
  });

  group('UpdateRules parsing', () {
    test('a complete rules file', () {
      final json = jsonDecode('''
      {"rules_version":1,"future_key":true,"platforms":{
        "android":{"app_id":"com.demo","minimum_version":"1.2.0","minimum_build":12,
                   "latest_version":"2.0.0","latest_build":20},
        "android:huawei":{"latest_version":"2.1.0","store":"appGallery","store_id":"C123",
          "blocked_versions":["1.0.0"],"blocked_builds":["7"],"rollout_percent":"25","minimum_os":"8.0",
          "release_notes":{"en_US":"Fixes"},"available_from":"2026-01-01T00:00:00Z","countries":["qa"],
          "remind_every_hours":12, "unknown":1},
        "ios":{"store_id":"123","minimum_version":"1.0.0"}}}
      ''');
      final rules = UpdateRules.fromJson(json).valueOrNull!;
      expect(rules.rulesVersion, 1);
      final android = rules.rulesFor(AppPlatform.android)!;
      expect(android.appId, 'com.demo');
      expect(android.minimumBuild, 12);
      expect(rules.rulesFor(AppPlatform.ios)!.storeId, '123');
      expect(rules.rulesFor(AppPlatform.web), isNull);

      expect(rules.rulesFor(AppPlatform.android, flavor: 'HUAWEI')!.latestVersion, '2.1.0');
      expect(rules.rulesFor(AppPlatform.android, flavor: 'google')!.latestVersion, '2.0.0');
      final h = rules.rulesFor(AppPlatform.android, flavor: 'huawei')!;
      expect(h.blockedBuilds, [7]);
      expect(h.rolloutPercent, 25);
      expect(h.releaseNotes, {'en-US': 'Fixes'});
      expect(h.countries, ['QA']);
      expect(h.remindEvery, const Duration(hours: 12));
      expect(
        UpdateRules.fromJson(rules.toJson()).valueOrNull!.rulesFor(AppPlatform.android, flavor: 'huawei')!.toJson(),
        h.toJson(),
      );
    });

    test('broken rules files are ParseFailures, never exceptions', () {
      expect(UpdateRules.fromJson('x').failureOrNull, isA<ParseFailure>());
      expect(UpdateRules.fromJson({'platforms': 1}).failureOrNull, isA<ParseFailure>());
      expect(
        UpdateRules.fromJson({
          'platforms': {'android': 'x'},
        }).failureOrNull,
        isA<ParseFailure>(),
      );
      expect(
        UpdateRules.fromJson({
          'platforms': {
            'android': {'rollout_percent': 101},
          },
        }).failureOrNull,
        isA<ParseFailure>(),
      );
    });
  });

  group('RulesSignatureVerifier', () {
    late SimpleKeyPair keyPair;
    late String publicKey;
    setUp(() async {
      keyPair = await Ed25519().newKeyPairFromSeed(List.filled(32, 7));
      publicKey = base64.encode((await keyPair.extractPublicKey()).bytes);
    });

    Future<Map<String, String>> sign(String payload, {SimpleKeyPair? key}) async {
      final bytes = utf8.encode(payload);
      final sig = await Ed25519().sign(bytes, keyPair: key ?? keyPair);
      return {'payload': base64.encode(bytes), 'signature': base64.encode(sig.bytes)};
    }

    test('valid envelope returns the payload', () async {
      final r = await RulesSignatureVerifier(publicKeyBase64: publicKey).verifyEnvelope(await sign('{"platforms":{}}'));
      expect(r.valueOrNull, '{"platforms":{}}');
    });

    test('tampered payload, wrong key and unsigned rules are rejected', () async {
      final verifier = RulesSignatureVerifier(publicKeyBase64: publicKey);
      final envelope = await sign('{"a":1}');
      envelope['payload'] = base64.encode(utf8.encode('{"a":2}'));
      expect((await verifier.verifyEnvelope(envelope)).failureOrNull, isA<ParseFailure>());

      final other = await Ed25519().newKeyPairFromSeed(List.filled(32, 9));
      expect((await verifier.verifyEnvelope(await sign('{"a":1}', key: other))).failureOrNull, isA<ParseFailure>());

      expect((await verifier.verifyEnvelope({'platforms': <String, Object?>{}})).failureOrNull, isA<ParseFailure>());
    });
  });
}
