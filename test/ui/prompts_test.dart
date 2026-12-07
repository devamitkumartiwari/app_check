import 'package:appcheck_kit/appcheck_kit.dart';
import 'package:appcheck_kit/testing.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoLocalizations, DefaultCupertinoLocalizations;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const soft = UpdateStatus(
  updateAvailable: true,
  updateRequired: false,
  reason: StatusReason.newVersionAvailable,
  installedVersion: '1.0.0',
  latestVersion: '2.0.0',
  releaseNotes: 'Faster startup',
  storeUrl: 'https://play.google.com/store/apps/details?id=com.example.app',
  store: 'googlePlay',
  appId: 'com.example.app',
);

const required = UpdateStatus(
  updateAvailable: true,
  updateRequired: true,
  reason: StatusReason.mustUpdate,
  installedVersion: '1.0.0',
  minimumVersion: '2.0.0',
  storeUrl: 'https://play.google.com/store/apps/details?id=com.example.app',
  store: 'googlePlay',
  appId: 'com.example.app',
);

late FakeAppCheckPlatform platform;
late AppCheck appCheck;
late List<AppCheckEvent> events;

Widget host({required Widget Function(BuildContext) onPressed, Locale? locale, double textScale = 1}) => MaterialApp(
  locale: locale,
  supportedLocales: const [Locale('en'), Locale('ar')],
  localizationsDelegates: const [_AnyMaterialLocalizations(), _AnyWidgetsLocalizations(), _AnyCupertinoLocalizations()],
  home: MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
    child: Scaffold(
      body: Builder(builder: (c) => Center(child: onPressed(c))),
    ),
  ),
);

Future<void> open(
  WidgetTester tester,
  UpdateStatus d, {
  PromptStyle style = PromptStyle.dialog,
  PromptOptions options = const PromptOptions(),
  Locale? locale,
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    host(
      locale: locale,
      textScale: textScale,
      onPressed: (c) => ElevatedButton(
        key: const Key('open'),
        onPressed: () => UpdatePrompt.show(c, status: d, style: style, options: options, appCheck: appCheck),
        child: const Text('open'),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open')));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    UpdatePrompt.debugReset();
    platform = FakeAppCheckPlatform();
    appCheck = AppCheck(platform: platform, keyValueStore: InMemoryKeyValueStore(), clock: FakeClock());
    events = [];
    appCheck.events.listen(events.add);
  });

  group('dialog', () {
    testWidgets('optional: shows texts, notes and all actions; Later reminds later', (tester) async {
      await open(
        tester,
        soft,
        options: const PromptOptions(allowIgnoreVersion: true, remindLaterDuration: Duration(days: 2)),
      );
      expect(find.text('Update available'), findsOneWidget);
      expect(find.textContaining('2.0.0'), findsOneWidget);
      expect(find.text('Faster startup'), findsOneWidget);
      expect(find.byKey(const Key('appcheck_kit.ignore')), findsOneWidget);
      await tester.tap(find.byKey(const Key('appcheck_kit.later')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(await appCheck.isWaitingToRemind(), isTrue);
      expect(events.whereType<PromptShownEvent>(), hasLength(1));
      expect(events.whereType<UpdateDeclinedEvent>(), hasLength(1));
      expect(UpdatePrompt.isShowing, isFalse);
    });

    testWidgets('ignore remembers the target version', (tester) async {
      await open(tester, soft, options: const PromptOptions(allowIgnoreVersion: true));
      await tester.tap(find.byKey(const Key('appcheck_kit.ignore')));
      await tester.pumpAndSettle();
      expect(await appCheck.isVersionIgnored('2.0.0'), isTrue);
    });

    testWidgets('update opens the store (deep link first) and closes an optional prompt', (tester) async {
      await open(tester, soft);
      await tester.tap(find.byKey(const Key('appcheck_kit.update')));
      await tester.pumpAndSettle();
      expect(platform.openedUrls.first, 'market://details?id=com.example.app');
      expect(find.byType(AlertDialog), findsNothing);
      expect(events.whereType<UpdateAcceptedEvent>(), hasLength(1));
    });

    testWidgets('required: no Later/Ignore, back and barrier do not dismiss, stays after Update', (tester) async {
      await open(tester, required, options: const PromptOptions(allowIgnoreVersion: true));
      expect(find.text('Update required'), findsOneWidget);
      expect(find.byKey(const Key('appcheck_kit.later')), findsNothing);
      expect(find.byKey(const Key('appcheck_kit.ignore')), findsNothing);

      await tester.tapAt(const Offset(5, 5)); // barrier
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);

      final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
      await navigator.maybePop();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.tap(find.byKey(const Key('appcheck_kit.update')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(platform.openedUrls, isNotEmpty);
    });

    testWidgets('custom onUpdate replaces the default action', (tester) async {
      var called = 0;
      await open(tester, soft, options: PromptOptions(onUpdate: () => called++));
      await tester.tap(find.byKey(const Key('appcheck_kit.update')));
      await tester.pumpAndSettle();
      expect(called, 1);
      expect(platform.openedUrls, isEmpty);
    });

    testWidgets('adaptive dialog is Cupertino on iOS', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await open(tester, soft, options: const PromptOptions(adaptive: true));
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Update available'), findsOneWidget);
        await tester.tap(find.byKey(const Key('appcheck_kit.later')));
        await tester.pumpAndSettle();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('only one prompt at a time', (tester) async {
      await open(tester, soft);
      await tester.tap(find.byKey(const Key('open')), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(events.whereType<PromptShownEvent>(), hasLength(1));
    });

    testWidgets('statuses without an update show nothing', (tester) async {
      await open(
        tester,
        const UpdateStatus(updateAvailable: false, updateRequired: false, reason: StatusReason.upToDate),
      );
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('custom texts and theme builder', (tester) async {
      await open(
        tester,
        soft,
        options: PromptOptions(
          theme: PromptTheme(
            dialogBuilder: (c, d, actions) => AlertDialog(
              title: const Text('Custom'),
              actions: [
                TextButton(key: const Key('custom.update'), onPressed: actions.update, child: const Text('Go')),
              ],
            ),
          ),
        ),
      );
      expect(find.text('Custom'), findsOneWidget);
      await tester.tap(find.byKey(const Key('custom.update')));
      await tester.pumpAndSettle();
      expect(platform.openedUrls, isNotEmpty);
    });
  });

  group('other styles', () {
    testWidgets('sheet: required cannot be dragged or tapped away', (tester) async {
      await open(tester, required, style: PromptStyle.sheet);
      expect(find.text('Update required'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Update required'), findsOneWidget);
    });

    testWidgets('full screen: optional has Later, required has no back', (tester) async {
      await open(tester, soft, style: PromptStyle.fullScreen);
      expect(find.byType(UpdateScreen), findsOneWidget);
      await tester.tap(find.byKey(const Key('appcheck_kit.later')));
      await tester.pumpAndSettle();
      expect(find.byType(UpdateScreen), findsNothing);

      UpdatePrompt.debugReset();
      await open(tester, required, style: PromptStyle.fullScreen);
      expect(find.byType(BackButton), findsNothing);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
      await navigator.maybePop();
      await tester.pumpAndSettle();
      expect(find.byType(UpdateScreen), findsOneWidget);
    });

    testWidgets('banner: closes with remind later; required falls back to full screen', (tester) async {
      await open(
        tester,
        soft,
        style: PromptStyle.banner,
        options: const PromptOptions(remindLaterDuration: Duration(hours: 1)),
      );
      expect(find.byType(UpdateBanner), findsOneWidget);
      await tester.tap(find.byKey(const Key('appcheck_kit.later')));
      await tester.pumpAndSettle();
      expect(find.byType(UpdateBanner), findsNothing);
      expect(await appCheck.isWaitingToRemind(), isTrue);

      UpdatePrompt.debugReset();
      await open(tester, required, style: PromptStyle.banner);
      expect(find.byType(UpdateScreen), findsOneWidget);
    });
  });

  group('localization and accessibility', () {
    testWidgets('Arabic texts render right-to-left', (tester) async {
      await open(tester, soft, locale: const Locale('ar'));
      expect(find.text('يتوفر تحديث'), findsOneWidget);
      expect(Directionality.of(tester.element(find.text('يتوفر تحديث'))), TextDirection.rtl);
    });

    for (final style in PromptStyle.values) {
      testWidgets('${style.name} renders at 2x text scale without overflow', (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await open(tester, soft, style: style, textScale: 2);
        expect(tester.takeException(), isNull);
      });
    }

    test('version placeholder is removed cleanly when unknown', () {
      expect(PromptTexts.format('Update to {version} to continue.', null), 'Update to to continue.');
      expect(PromptTexts.format('A new version {version} is available.', null), 'A new version is available.');
      expect(PromptTexts.forLanguage('xx'), PromptTexts.en);
    });
  });

  group('UpdateWatcher', () {
    testWidgets('checks after the first frame and prompts', (tester) async {
      UpdateStatus? seen;
      await tester.pumpWidget(
        MaterialApp(
          home: UpdateWatcher(
            appCheck: appCheck,
            checkWith: () async => soft,
            onStatus: (d) => seen = d,
            child: const Scaffold(body: Text('home')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(seen?.reason, StatusReason.newVersionAvailable);
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('resume while a prompt is open does not stack another; throttle respected', (tester) async {
      var checks = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: UpdateWatcher(
            appCheck: appCheck,
            resumeThrottle: Duration.zero,
            checkWith: () async {
              checks++;
              return required;
            },
            child: const Scaffold(body: Text('home')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(checks, 1, reason: 'a prompt is showing, so the resume check is skipped');
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('banner style renders inside the watcher', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: UpdateWatcher(
            appCheck: appCheck,
            style: PromptStyle.banner,
            checkWith: () async => soft,
            child: const Scaffold(body: Text('home')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(UpdateBanner), findsOneWidget);
      expect(find.text('home'), findsOneWidget);
      await tester.tap(find.byKey(const Key('appcheck_kit.later')));
      await tester.pumpAndSettle();
      expect(find.byType(UpdateBanner), findsNothing);
    });

    testWidgets('download banner shows progress and restart', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: UpdateWatcher(
            appCheck: appCheck,
            checkWith: () async =>
                const UpdateStatus(updateAvailable: false, updateRequired: false, reason: StatusReason.upToDate),
            child: const Scaffold(body: Text('home')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      appCheck.emit(
        DownloadEvent(
          DateTime.now(),
          const PlayDownload(stage: DownloadStage.downloading, bytesDownloaded: 5, totalBytes: 10),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      appCheck.emit(DownloadEvent(DateTime.now(), const PlayDownload(stage: DownloadStage.downloaded)));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byKey(const Key('appcheck_kit.restart')));
      await tester.pump();
      expect(platform.installDownloadedCalls, 1);
    });
  });
}

/// Test-only delegates that accept any locale (the default ones only support English)
/// and report RTL for Arabic, like flutter_localizations does.
final class _AnyMaterialLocalizations extends LocalizationsDelegate<MaterialLocalizations> {
  const _AnyMaterialLocalizations();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) => DefaultMaterialLocalizations.load(locale);

  @override
  bool shouldReload(_AnyMaterialLocalizations old) => false;
}

final class _AnyWidgetsLocalizations extends LocalizationsDelegate<WidgetsLocalizations> {
  const _AnyWidgetsLocalizations();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<WidgetsLocalizations> load(Locale locale) => SynchronousFuture(
    locale.languageCode == 'ar' ? const _RtlWidgetsLocalizations() : const DefaultWidgetsLocalizations(),
  );

  @override
  bool shouldReload(_AnyWidgetsLocalizations old) => false;
}

final class _RtlWidgetsLocalizations extends DefaultWidgetsLocalizations {
  const _RtlWidgetsLocalizations();

  @override
  TextDirection get textDirection => TextDirection.rtl;
}

final class _AnyCupertinoLocalizations extends LocalizationsDelegate<CupertinoLocalizations> {
  const _AnyCupertinoLocalizations();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<CupertinoLocalizations> load(Locale locale) => DefaultCupertinoLocalizations.load(locale);

  @override
  bool shouldReload(_AnyCupertinoLocalizations old) => false;
}
