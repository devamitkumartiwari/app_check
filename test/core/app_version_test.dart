import 'dart:math';

import 'package:appcheck_kit/appcheck_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  bool newer(String a, String b) => AppVersion.isNewer(a, b);

  group('AppVersion comparison', () {
    test('build metadata is ignored', () {
      expect(AppVersion.parse('1.2.3+45') == AppVersion.parse('1.2.3+46'), isTrue);
      expect(newer('1.2.3+99', '1.2.3+1'), isFalse);
    });

    test('trailing zeros are normalized', () {
      expect(AppVersion.parse('1.2') == AppVersion.parse('1.2.0'), isTrue);
      expect(AppVersion.parse('1') == AppVersion.parse('1.0.0.0'), isTrue);
      expect(newer('1.2.0', '1.2'), isFalse);
    });

    test('a release beats a pre-release with the same core', () {
      expect(newer('3.1.0', '3.1.0-dev.1'), isTrue);
      expect(newer('3.1.0-dev.1', '3.1.0'), isFalse);
    });

    test('pre-release tokens compare numerically and per SemVer', () {
      expect(newer('1.0.0-beta.11', '1.0.0-beta.2'), isTrue);
      expect(newer('1.0.0-rc.1', '1.0.0-beta.9'), isTrue);
      expect(newer('1.0.0-alpha.beta', '1.0.0-alpha.1'), isTrue, reason: 'numeric < alphanumeric');
      expect(newer('1.0.0-alpha.1', '1.0.0-alpha'), isTrue, reason: 'more identifiers win');
    });

    test('numeric components compare numerically, not lexically', () {
      expect(newer('1.10.0', '1.9.9'), isTrue);
      expect(newer('2.0', '10.0'), isFalse);
    });

    test('non-numeric current vs numeric new is an update, not the reverse', () {
      expect(newer('1.0.0', 'dev'), isTrue);
      expect(newer('dev', '1.0.0'), isFalse);
      expect(newer('1.0.0', ''), isTrue);
    });

    test('whitespace, a leading v and symbols are tolerated', () {
      expect(AppVersion.parse('  v2.1.0 ') == AppVersion.parse('2.1'), isTrue);
      expect(AppVersion.parse('2.1.0.3') > AppVersion.parse('2.1.0'), isTrue);
      expect(AppVersion.parse('1.0b') < AppVersion.parse('1.0c'), isTrue);
    });

    test('equal or older store version is not an update', () {
      expect(newer('1.0.0', '1.0.0'), isFalse);
      expect(newer('0.9.0', '1.0.0'), isFalse);
    });

    test('accessors', () {
      final v = AppVersion.parse('4.5.6-beta.2+77');
      expect([v.major, v.minor, v.patch], [4, 5, 6]);
      expect(v.isPreRelease, isTrue);
      expect(v.build, '77');
      expect(v.normalized, '4.5.6-beta.2');
      expect(AppVersion.parse('').isEmpty, isTrue);
    });
  });

  group('AppVersion ordering properties', () {
    final rnd = Random(42);
    String randomVersion() {
      final core = List.generate(1 + rnd.nextInt(4), (_) => rnd.nextInt(12)).join('.');
      final pre = rnd.nextInt(3) == 0 ? '-${['alpha', 'beta', 'rc', '1', '2'][rnd.nextInt(5)]}.${rnd.nextInt(4)}' : '';
      final build = rnd.nextBool() ? '+${rnd.nextInt(100)}' : '';
      return '${rnd.nextBool() ? 'v' : ''}$core$pre$build';
    }

    final samples = List.generate(120, (_) => AppVersion.parse(randomVersion()));

    test('antisymmetric and consistent with ==/hashCode', () {
      for (final a in samples) {
        for (final b in samples) {
          expect(a.compareTo(b).sign, -b.compareTo(a).sign, reason: '$a vs $b');
          if (a.compareTo(b) == 0) {
            expect(a == b, isTrue);
            expect(a.hashCode, b.hashCode, reason: '$a / $b');
          }
        }
      }
    });

    test('transitive', () {
      final sorted = [...samples]..sort();
      for (var i = 0; i + 1 < sorted.length; i++) {
        for (var j = i + 1; j < sorted.length; j += 7) {
          expect(sorted[i] <= sorted[j], isTrue, reason: '${sorted[i]} <= ${sorted[j]}');
        }
      }
    });
  });
}
