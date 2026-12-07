import 'package:app_check/app_check.dart';
import 'package:app_check/testing.dart';
import 'package:app_check_example/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('home lists the feature screens', (tester) async {
    AppCheck.instance = AppCheck(platform: FakeAppCheckPlatform(), keyValueStore: InMemoryKeyValueStore());
    await tester.pumpWidget(const ExampleApp());
    await tester.pump();
    expect(find.byKey(const Key('nav.info')), findsOneWidget);
    expect(find.byKey(const Key('nav.check')), findsOneWidget);
  });
}
