import 'package:appcheck_kit/appcheck_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LocaleResolver.forAppStore', () {
    String? region(String raw) => LocaleResolver.forAppStore(raw).valueOrNull?.region;
    AppCheckFailure? failure(String raw) => LocaleResolver.forAppStore(raw).failureOrNull;

    test('language-region picks the region storefront', () {
      expect(region('en-US'), 'US');
      expect(region('ar-AE'), 'AE');
      expect(region('zh-Hant-TW'), 'TW');
    });

    test('a bare two-letter value is a country (ar = Argentina)', () {
      expect(region('us'), 'US');
      expect(region('ae'), 'AE');
      expect(region('ar'), 'AR');
      expect(region('ru'), 'RU');
    });

    test('underscores, case and whitespace are normalized', () {
      expect(region('en_AE'), 'AE');
      expect(region('  EN-ae '), 'AE');
      expect(LocaleResolver.forAppStore('zh_hant_tw').valueOrNull?.tag, 'zh-Hant-TW');
    });

    test('a bare language is rejected, with guidance', () {
      final f = failure('en');
      expect(f, isA<InvalidArgumentFailure>());
      expect(f!.message, contains('en-US'));
    });

    test('script without country, numeric regions and extensions are rejected', () {
      expect(failure('zh-Hant'), isA<InvalidArgumentFailure>());
      expect(failure('es-419'), isA<InvalidArgumentFailure>());
      expect(failure('en-US-u-ca-gregory'), isA<InvalidArgumentFailure>());
      expect(failure('en-XX'), isA<InvalidArgumentFailure>());
      expect(failure(''), isA<InvalidArgumentFailure>());
    });
  });

  group('LocaleResolver.forGooglePlay', () {
    test('keeps the full locale for hl and extracts gl', () {
      final l = LocaleResolver.forGooglePlay('en_us');
      expect(l.tag, 'en-US');
      expect(l.region, 'US');
      expect(LocaleResolver.forGooglePlay('zh-hant-tw').tag, 'zh-Hant-TW');
    });

    test('passes other forms through', () {
      expect(LocaleResolver.forGooglePlay('es-419').tag, 'es-419');
      expect(LocaleResolver.forGooglePlay('en').region, isNull);
    });
  });
}
