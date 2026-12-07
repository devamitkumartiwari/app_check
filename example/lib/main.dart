import 'dart:async';
import 'dart:convert';

import 'package:app_check/app_check.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  // Verbose logging in the demo only; the default is quiet.
  AppCheck.instance.logger.enabled = kDebugMode;
  runApp(const ExampleApp());
}

final _navigatorKey = GlobalKey<NavigatorState>();

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'app_check example',
      navigatorKey: _navigatorKey,
      theme: ThemeData(colorSchemeSeed: Colors.teal),
      darkTheme: ThemeData(colorSchemeSeed: Colors.teal, brightness: Brightness.dark),
      // UpdateWatcher checks on launch and on resume, and shows the prompt itself.
      builder: (context, child) => UpdateWatcher(
        navigatorKey: _navigatorKey,
        source: const UpdateSource.auto(rules: UpdateSource.asset('assets/update_rules.json')),
        child: child!,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final AppCheck _appCheck = AppCheck.instance;
  final List<String> _events = [];
  StreamSubscription<AppCheckEvent>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = _appCheck.events.listen((e) {
      if (mounted) setState(() => _events.insert(0, e.runtimeType.toString()));
    });
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  void _open(String title, Widget page) {
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text(title)),
            body: page,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('app_check')),
      body: ListView(
        children: [
          ListTile(
            key: const Key('nav.info'),
            leading: const Icon(Icons.info_outline),
            title: const Text('This app'),
            subtitle: const Text('Version and where it was installed from'),
            onTap: () => _open('This app', AppInfoPage(appCheck: _appCheck)),
          ),
          ListTile(
            key: const Key('nav.check'),
            leading: const Icon(Icons.system_update),
            title: const Text('Update check'),
            subtitle: const Text('Check, details and prompts'),
            onTap: () => _open('Update check', UpdateCheckPage(appCheck: _appCheck)),
          ),
          ListTile(
            leading: const Icon(Icons.storefront),
            title: const Text('Store versions'),
            subtitle: const Text('Published version in App Store, Play, RuStore…'),
            onTap: () => _open('Store versions', StoreVersionsPage(appCheck: _appCheck)),
          ),
          ListTile(
            leading: const Icon(Icons.apps),
            title: const Text('Device apps'),
            subtitle: const Text('Is it installed, open it, list apps'),
            onTap: () => _open('Device apps', DeviceAppsPage(appCheck: _appCheck)),
          ),
          if (defaultTargetPlatform == TargetPlatform.android && !kIsWeb)
            ListTile(
              leading: const Icon(Icons.shop),
              title: const Text('Google Play updates'),
              subtitle: const Text('Real flow, or a simulation in debug builds'),
              onTap: () => _open('Google Play updates', GooglePlayPage(appCheck: _appCheck)),
            ),
          if (defaultTargetPlatform == TargetPlatform.android && !kIsWeb)
            ListTile(
              leading: const Icon(Icons.store_mall_directory_outlined),
              title: const Text('Huawei AppGallery'),
              subtitle: const Text('Needs app_check.huawei=true in android/gradle.properties'),
              onTap: () => _open('Huawei AppGallery', AppGalleryPage(appCheck: _appCheck)),
            ),
          const Divider(),
          const ListTile(title: Text('Events')),
          for (final e in _events.take(20)) ListTile(dense: true, title: Text(e)),
        ],
      ),
    );
  }
}

String _describe<T>(AppCheckResult<T> r, String Function(T) ok) => r.fold(ok, (f) => '${f.code}: ${f.message}');

class _Output extends StatelessWidget {
  const _Output(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: SelectableText(text, style: const TextStyle(fontFamily: 'monospace')),
  );
}

// ------------------------------------------------------------------ app info

class AppInfoPage extends StatefulWidget {
  const AppInfoPage({super.key, required this.appCheck});
  final AppCheck appCheck;

  @override
  State<AppInfoPage> createState() => _AppInfoPageState();
}

class _AppInfoPageState extends State<AppInfoPage> {
  String _text = 'Loading…';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final info = await widget.appCheck.appInfo();
    final source = await widget.appCheck.installOrigin();
    final updatedFrom = await widget.appCheck.previousVersionAfterUpdate();
    if (!mounted) return;
    setState(() {
      _text = [
        _describe(
          info,
          (i) =>
              'app id: ${i.packageName}\nname: ${i.appName}\nversion: ${i.version}+${i.buildNumber}\nos: ${i.osVersion}',
        ),
        _describe(source, (s) => 'installed from: ${s.source.name} (installer: ${s.installerPackage ?? '-'})'),
        'previous version: ${updatedFrom ?? '-'}',
      ].join('\n\n');
    });
  }

  @override
  Widget build(BuildContext context) => _Output(_text);
}

// -------------------------------------------------------------- update check

class UpdateCheckPage extends StatefulWidget {
  const UpdateCheckPage({super.key, required this.appCheck});
  final AppCheck appCheck;

  @override
  State<UpdateCheckPage> createState() => _UpdateCheckPageState();
}

class _UpdateCheckPageState extends State<UpdateCheckPage> {
  UpdateStatus? _status;
  bool _busy = false;

  Future<void> _run(Future<UpdateStatus> Function() check) async {
    setState(() => _busy = true);
    final d = await check();
    if (!mounted) return;
    setState(() {
      _status = d;
      _busy = false;
    });
  }

  Future<void> _preview(PromptStyle style, {required bool required}) async {
    final status = UpdateStatus(
      updateAvailable: true,
      updateRequired: required,
      reason: required ? StatusReason.mustUpdate : StatusReason.newVersionAvailable,
      installedVersion: '1.0.0',
      latestVersion: '2.0.0',
      minimumVersion: required ? '2.0.0' : '',
      releaseNotes: '• Preview release notes',
      storeUrl: 'https://github.com/devamitkumartiwari/app_check',
    );
    await UpdatePrompt.show(context, status: status, style: style);
  }

  @override
  Widget build(BuildContext context) {
    final d = _status;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              key: const Key('check.asset'),
              onPressed: _busy
                  ? null
                  : () => _run(
                      () => widget.appCheck.checkForUpdate(
                        source: const UpdateSource.asset('assets/update_rules.json'),
                        options: const CheckOptions(skipCache: true),
                      ),
                    ),
              child: const Text('Update rules (asset)'),
            ),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () => _run(() => widget.appCheck.checkForUpdate(options: const CheckOptions(skipCache: true))),
              child: const Text('Auto'),
            ),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () => _run(
                      () => widget.appCheck.checkForUpdate(
                        source: const UpdateSource.store(),
                        options: const CheckOptions(skipCache: true),
                      ),
                    ),
              child: const Text('Store'),
            ),
          ],
        ),
        if (_busy) const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator()),
        if (d != null) ...[
          _Output(const JsonEncoder.withIndent('  ').convert(d.toJson())),
          if (d.updateAvailable)
            FilledButton.tonal(
              onPressed: () => UpdatePrompt.show(context, status: d),
              child: const Text('Show the prompt for this status'),
            ),
        ],
        const Divider(height: 32),
        const Text('Preview a prompt'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final style in PromptStyle.values) ...[
              OutlinedButton(
                onPressed: () => _preview(style, required: false),
                child: Text('${style.name} (optional)'),
              ),
              OutlinedButton(onPressed: () => _preview(style, required: true), child: Text('${style.name} (required)')),
            ],
          ],
        ),
        const Divider(height: 32),
        Wrap(
          spacing: 8,
          children: [
            TextButton(onPressed: widget.appCheck.cancelRemindLater, child: const Text('Clear remind later')),
            TextButton(onPressed: widget.appCheck.clearCachedResults, child: const Text('Clear cache')),
          ],
        ),
      ],
    );
  }
}

// ------------------------------------------------------------ store versions

class StoreVersionsPage extends StatefulWidget {
  const StoreVersionsPage({super.key, required this.appCheck});
  final AppCheck appCheck;

  @override
  State<StoreVersionsPage> createState() => _StoreVersionsPageState();
}

class _StoreVersionsPageState extends State<StoreVersionsPage> {
  final _id = TextEditingController(text: 'net.whatsapp.WhatsApp');
  final _locale = TextEditingController(text: 'us');
  StoreType _store = StoreType.appStore;
  String _text = '';

  @override
  void dispose() {
    _id.dispose();
    _locale.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    setState(() => _text = 'Asking the store…');
    final r = await widget.appCheck.stores.latestRelease(
      store: _store,
      appId: _id.text.trim(),
      locale: _locale.text.trim(),
      installedVersion: '0.0.1',
    );
    if (!mounted) return;
    setState(() {
      _text = _describe(
        r,
        (l) => 'store: ${l.store.name}\nversion: ${l.storeVersion}\nnewer: ${l.isNewer}\nurl: ${l.storeUrl}',
      );
    });
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      DropdownButton<StoreType>(
        value: _store,
        isExpanded: true,
        items: [for (final s in StoreType.values) DropdownMenuItem(value: s, child: Text(s.name))],
        onChanged: (s) => setState(() => _store = s ?? _store),
      ),
      TextField(
        controller: _id,
        decoration: const InputDecoration(labelText: 'App id (package name / bundle id)'),
      ),
      TextField(
        controller: _locale,
        decoration: const InputDecoration(labelText: 'Locale / country'),
      ),
      const SizedBox(height: 16),
      FilledButton(onPressed: _lookup, child: const Text('Ask the store')),
      _Output(_text),
    ],
  );
}

// --------------------------------------------------------------- device apps

class DeviceAppsPage extends StatefulWidget {
  const DeviceAppsPage({super.key, required this.appCheck});
  final AppCheck appCheck;

  @override
  State<DeviceAppsPage> createState() => _DeviceAppsPageState();
}

class _DeviceAppsPageState extends State<DeviceAppsPage> {
  final _uri = TextEditingController(
    text: defaultTargetPlatform == TargetPlatform.android ? 'com.android.chrome' : 'https://',
  );
  String _text = '';
  List<DeviceApp> _apps = const [];

  @override
  void dispose() {
    _uri.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final r = await widget.appCheck.deviceApps.findApp(_uri.text.trim());
    if (!mounted) return;
    setState(
      () => _text = _describe(r, (a) => a == null ? 'not installed' : 'installed: ${a.appName} ${a.versionName ?? ''}'),
    );
  }

  Future<void> _openApp() async {
    final r = await widget.appCheck.deviceApps.openApp(_uri.text.trim());
    if (mounted) setState(() => _text = _describe(r, (_) => 'opened'));
  }

  Future<void> _list() async {
    final r = await widget.appCheck.deviceApps.listApps(withIcons: true);
    if (!mounted) return;
    setState(() {
      _apps = r.valueOrNull ?? const [];
      _text = _describe(r, (a) => '${a.length} apps (visible to this app; see README on <queries>)');
    });
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      TextField(
        controller: _uri,
        decoration: const InputDecoration(labelText: 'Package name or URL scheme'),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          FilledButton(onPressed: _check, child: const Text('Is installed?')),
          FilledButton(onPressed: _openApp, child: const Text('Open')),
          if (defaultTargetPlatform == TargetPlatform.android)
            FilledButton(onPressed: _list, child: const Text('List apps')),
        ],
      ),
      _Output(_text),
      for (final a in _apps)
        ListTile(
          leading: a.icon == null ? const Icon(Icons.android) : Image.memory(a.icon!, width: 40, height: 40),
          title: Text(a.appName ?? a.packageName),
          subtitle: Text('${a.packageName}  ${a.versionName ?? ''}'),
          onTap: () => widget.appCheck.deviceApps.openApp(a.packageName),
        ),
    ],
  );
}

// ---------------------------------------------------------- google play

class GooglePlayPage extends StatefulWidget {
  const GooglePlayPage({super.key, required this.appCheck});
  final AppCheck appCheck;

  @override
  State<GooglePlayPage> createState() => _GooglePlayPageState();
}

class _GooglePlayPageState extends State<GooglePlayPage> {
  String _text = '';
  bool _simulating = false;
  StreamSubscription<PlayDownload>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = widget.appCheck.googlePlay.downloadProgress.listen((s) {
      if (!mounted) return;
      setState(() => _text = 'download: ${s.stage.name} ${((s.progress ?? 0) * 100).toStringAsFixed(0)}%');
    });
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  Future<void> _setSimulation(bool on) async {
    final r = await widget.appCheck.googlePlay.simulate(
      on ? const PlaySimulation(availableVersionCode: 999, priority: 3) : null,
    );
    if (!mounted) return;
    setState(() {
      _simulating = on && r.isSuccess;
      _text = _describe(r, (_) => on ? 'Simulation on' : 'Real Google Play');
    });
  }

  Future<void> _show<T>(Future<AppCheckResult<T>> Function() call) async {
    final r = await call();
    if (mounted) setState(() => _text = _describe(r, (v) => '$v'));
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      SwitchListTile(
        title: const Text('Simulate an update (debug builds)'),
        value: _simulating,
        onChanged: _setSimulation,
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton(onPressed: () => _show(widget.appCheck.googlePlay.checkForUpdate), child: const Text('Check')),
          FilledButton(onPressed: () => _show(widget.appCheck.googlePlay.updateNow), child: const Text('Update now')),
          FilledButton(
            onPressed: () => _show(widget.appCheck.googlePlay.downloadInBackground),
            child: const Text('Download in background'),
          ),
          FilledButton(
            onPressed: () => _show(widget.appCheck.googlePlay.installDownloaded),
            child: const Text('Install downloaded'),
          ),
        ],
      ),
      _Output(_text),
    ],
  );
}

// ---------------------------------------------------------- huawei appgallery

class AppGalleryPage extends StatefulWidget {
  const AppGalleryPage({super.key, required this.appCheck});
  final AppCheck appCheck;

  @override
  State<AppGalleryPage> createState() => _AppGalleryPageState();
}

class _AppGalleryPageState extends State<AppGalleryPage> {
  String _text = '';

  Future<void> _available() async {
    final on = await widget.appCheck.appGallery.isAvailable();
    if (!mounted) return;
    setState(() => _text = on ? 'AppGallery is available' : 'Not available (HMS Core missing, or support is off)');
  }

  Future<void> _check() async {
    final r = await widget.appCheck.appGallery.checkForUpdate();
    if (!mounted) return;
    setState(
      () => _text = _describe(
        r,
        (u) =>
            'update available: ${u.isAvailable}\nversion: ${u.versionName ?? '-'} (${u.versionCode ?? '-'})\n'
            'required: ${u.isRequired}\nnotes: ${u.releaseNotes ?? '-'}',
      ),
    );
  }

  Future<void> _dialog() async {
    final r = await widget.appCheck.appGallery.showUpdateDialog();
    if (!mounted) return;
    setState(() => _text = _describe(r, (shown) => shown ? 'dialog shown' : 'nothing to show; check first'));
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton(onPressed: _available, child: const Text('Available?')),
          FilledButton(onPressed: _check, child: const Text('Check')),
          FilledButton(onPressed: _dialog, child: const Text('Show AppGallery dialog')),
        ],
      ),
      _Output(_text),
    ],
  );
}
