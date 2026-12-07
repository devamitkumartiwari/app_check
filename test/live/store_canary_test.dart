@Tags(['live'])
library;

import 'package:appcheck_kit/appcheck_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

/// Weekly canary against real listings (store-canary.yml). A failure here means a
/// store changed its page or API and a provider needs updating.
void main() {
  final client = http.Client();
  final context = StoreContext(client: client, timeout: const Duration(seconds: 20), logger: AppCheckLogger());
  tearDownAll(client.close);

  Future<StoreListing> fetch(StoreProvider p, String pkg, String locale) async {
    final r = await p.fetch(StoreQuery(appId: pkg, locale: locale), context);
    return r.fold((v) => v, (f) => fail('${p.store.name}: ${f.code} ${f.message}'));
  }

  test('App Store (iTunes lookup)', () async {
    final l = await fetch(const AppStoreProvider(), 'net.whatsapp.WhatsApp', 'us');
    expect(l.version, matches(RegExp(r'^\d+(\.\d+)+')));
  });

  test('RuStore (JSON-LD)', () async {
    final l = await fetch(const RuStoreProvider(), 'ru.sberbankmobile', 'ru');
    expect(l.version, matches(RegExp(r'^\d+(\.\d+)+')));
  });

  test('Google Play still hides the version (expected ParseFailure)', () async {
    final r = await const GooglePlayProvider().fetch(const StoreQuery(appId: 'com.whatsapp', locale: 'en-US'), context);
    // If this starts succeeding, Play publishes versions again: revisit the docs.
    expect(r.failureOrNull, isA<ParseFailure>());
  });
}
