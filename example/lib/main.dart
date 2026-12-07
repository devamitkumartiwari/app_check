import 'dart:async';
import 'dart:convert';

import 'package:appcheck_kit/appcheck_kit.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  // Verbose logging in the demo only; the default is quiet.
  AppCheck.instance.logger.enabled = kDebugMode;
  runApp(const ExampleApp());
}

final _navigatorKey = GlobalKey<NavigatorState>();

bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

// ===================================================================== theme

const _brand = Color(0xFF4F46E5); // indigo, matches the app icon
const _brandLight = Color(0xFF2563EB);
const _success = Color(0xFF16A34A);
const _warning = Color(0xFFF59E0B);

ThemeData _theme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: _brand, brightness: brightness);
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(backgroundColor: scheme.surface, surfaceTintColor: Colors.transparent),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
  );
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'App Check',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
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

// ====================================================================== home

class _Feature {
  const _Feature(this.key, this.title, this.subtitle, this.icon, this.color, this.page);
  final String key;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final Widget Function(AppCheck) page;
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final AppCheck _appCheck = AppCheck.instance;
  final List<(DateTime, AppCheckEvent)> _events = [];
  StreamSubscription<AppCheckEvent>? _sub;
  AppInfo? _info;

  List<_Feature> get _features => [
    _Feature(
      'nav.info',
      'This app',
      'Version & install origin',
      Icons.badge_outlined,
      const Color(0xFF0EA5E9),
      (a) => AppInfoPage(appCheck: a),
    ),
    _Feature(
      'nav.check',
      'Update check',
      'Check, details, prompts',
      Icons.system_update_alt_rounded,
      _brand,
      (a) => UpdateCheckPage(appCheck: a),
    ),
    _Feature(
      'nav.stores',
      'Store versions',
      'App Store, Play, RuStore…',
      Icons.storefront_outlined,
      const Color(0xFFEC4899),
      (a) => StoreVersionsPage(appCheck: a),
    ),
    _Feature(
      'nav.apps',
      'Device apps',
      'Installed? Open? List',
      Icons.apps_rounded,
      const Color(0xFF14B8A6),
      (a) => DeviceAppsPage(appCheck: a),
    ),
    if (_isAndroid) ...[
      _Feature(
        'nav.play',
        'Google Play',
        'In-app updates & simulation',
        Icons.shop_outlined,
        _success,
        (a) => GooglePlayPage(appCheck: a),
      ),
      _Feature(
        'nav.huawei',
        'AppGallery',
        'Huawei HMS updates',
        Icons.store_mall_directory_outlined,
        const Color(0xFFEF4444),
        (a) => AppGalleryPage(appCheck: a),
      ),
    ],
  ];

  @override
  void initState() {
    super.initState();
    _sub = _appCheck.events.listen((e) {
      if (mounted) setState(() => _events.insert(0, (DateTime.now(), e)));
    });
    unawaited(
      _appCheck.appInfo().then((r) {
        if (mounted) setState(() => _info = r.valueOrNull);
      }),
    );
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  void _open(_Feature f) {
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _FeatureScaffold(feature: f, child: f.page(_appCheck)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final features = _features;
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _Hero(info: _info, onCheck: () => _open(features[1])),
          ),
          const SliverToBoxAdapter(child: _SectionTitle('Explore')),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: _TileGrid(
                children: [for (final f in features) _FeatureTile(feature: f, onTap: () => _open(f))],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _SectionTitle(
              'Live events',
              trailing: _events.isEmpty
                  ? null
                  : TextButton(onPressed: () => setState(_events.clear), child: const Text('Clear')),
            ),
          ),
          if (_events.isEmpty)
            const SliverToBoxAdapter(
              child: _EmptyHint(icon: Icons.bolt_outlined, text: 'Checks, prompts and downloads show up here'),
            )
          else
            SliverList.builder(
              itemCount: _events.length.clamp(0, 30),
              itemBuilder: (_, i) => _EventTile(time: _events[i].$1, event: _events[i].$2),
            ),
          SliverToBoxAdapter(child: SizedBox(height: 32 + MediaQuery.paddingOf(context).bottom)),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.info, required this.onCheck});
  final AppInfo? info;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_brandLight, _brand, Color(0xFF7C3AED)],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      padding: EdgeInsets.fromLTRB(24, MediaQuery.paddingOf(context).top + 20, 24, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.verified_rounded, color: Colors.white, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'appcheck_kit',
                      style: text.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      'Keep users on the latest version',
                      style: text.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: 0.8)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),
          Text('Installed version', style: text.labelLarge?.copyWith(color: Colors.white.withValues(alpha: 0.75))),
          const SizedBox(height: 2),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Text(
              info == null ? '…' : 'v${info!.version}',
              key: ValueKey(info?.version),
              style: text.displaySmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800, height: 1.1),
            ),
          ),
          if (info != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _GlassChip(icon: Icons.tag, label: 'build ${info!.buildNumber}'),
                _GlassChip(icon: Icons.phone_android_rounded, label: info!.osVersion),
              ],
            ),
          ],
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onCheck,
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: _brand),
              icon: const Icon(Icons.search_rounded),
              label: const Text('Check for updates'),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassChip extends StatelessWidget {
  const _GlassChip({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: Colors.white),
        const SizedBox(width: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 200),
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ),
      ],
    ),
  );
}

/// Feature tiles: two columns on phones, more on wide screens. Safe at zero width (first frame).
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      const gap = 12.0;
      final columns = (c.maxWidth / 240).ceil().clamp(2, 6);
      final w = ((c.maxWidth - gap * (columns - 1)) / columns).clamp(0.0, double.infinity);
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [for (final t in children) SizedBox(width: w, height: 148, child: t)],
      );
    },
  );
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({required this.feature, required this.onTap});
  final _Feature feature;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      key: Key(feature.key),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Hero(
                tag: feature.key,
                child: _IconBadge(icon: feature.icon, color: feature.color),
              ),
              const Spacer(),
              Text(
                feature.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Flexible(
                flex: 2,
                child: Text(
                  feature.subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({super.key, required this.icon, required this.color, this.size = 44});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(size * 0.32)),
    child: Icon(icon, color: color, size: size * 0.55),
  );
}

class _EventTile extends StatelessWidget {
  const _EventTile({required this.time, required this.event});
  final DateTime time;
  final AppCheckEvent event;

  static (IconData, Color) _look(AppCheckEvent e) => switch (e) {
    CheckCompletedEvent() => (Icons.task_alt_rounded, _brand),
    PromptShownEvent() => (Icons.campaign_outlined, const Color(0xFF0EA5E9)),
    UpdateAcceptedEvent() => (Icons.thumb_up_alt_outlined, _success),
    UpdateDeclinedEvent() => (Icons.close_rounded, const Color(0xFF64748B)),
    RemindLaterEvent() => (Icons.snooze_rounded, _warning),
    VersionIgnoredEvent() => (Icons.visibility_off_outlined, const Color(0xFF64748B)),
    UpdateFailedEvent() => (Icons.error_outline_rounded, const Color(0xFFEF4444)),
    DownloadEvent() => (Icons.download_rounded, const Color(0xFF14B8A6)),
    AppUpdatedEvent() => (Icons.celebration_outlined, _success),
  };

  @override
  Widget build(BuildContext context) {
    final (icon, color) = _look(event);
    final name = event.runtimeType.toString().replaceAll('Event', '');
    final label = name.replaceAllMapped(RegExp('(?<=[a-z])([A-Z])'), (m) => ' ${m[1]!.toLowerCase()}');
    final t =
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:'
        '${time.second.toString().padLeft(2, '0')}';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
      leading: _IconBadge(icon: icon, color: color, size: 36),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: Text(t, style: Theme.of(context).textTheme.labelSmall),
    );
  }
}

// ============================================================= shared pieces

class _FeatureScaffold extends StatelessWidget {
  const _FeatureScaffold({required this.feature, required this.child});
  final _Feature feature;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      titleSpacing: 0,
      title: Row(
        children: [
          Hero(
            tag: feature.key,
            child: _IconBadge(icon: feature.icon, color: feature.color, size: 36),
          ),
          const SizedBox(width: 12),
          Text(feature.title, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    ),
    body: child,
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 24, 16, 12),
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        ),
        ?trailing,
      ],
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, this.subtitle});
  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle!, style: text.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ],
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView.separated(
    padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
    itemCount: children.length,
    separatorBuilder: (_, _) => const SizedBox(height: 16),
    itemBuilder: (_, i) => children[i],
  );
}

/// A result card: success / failure tint, a headline and key-value rows.
class _Result {
  const _Result.ok(this.title, [this.rows = const []]) : ok = true;
  const _Result.error(this.title, [this.rows = const []]) : ok = false;
  final bool ok;
  final String title;
  final List<(String, String)> rows;

  static _Result of<T>(AppCheckResult<T> r, _Result Function(T) ok) =>
      r.fold(ok, (f) => _Result.error(f.message, [('code', f.code)]));
}

class _ResultCard extends StatelessWidget {
  const _ResultCard(this.result);
  final _Result? result;

  @override
  Widget build(BuildContext context) {
    final r = result;
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      child: r == null
          ? const SizedBox(width: double.infinity)
          : Container(
              margin: const EdgeInsets.only(top: 16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: (r.ok ? _success : Theme.of(context).colorScheme.error).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        r.ok ? Icons.check_circle_rounded : Icons.error_rounded,
                        color: r.ok ? _success : Theme.of(context).colorScheme.error,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(r.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                  if (r.rows.isNotEmpty) const SizedBox(height: 12),
                  for (final (k, v) in r.rows) _KeyValue(k, v),
                ],
              ),
            ),
    );
  }
}

class _KeyValue extends StatelessWidget {
  const _KeyValue(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)),
        ),
        Expanded(
          child: SelectableText(value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        ),
      ],
    ),
  );
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: TextStyle(color: color)),
          ),
        ],
      ),
    );
  }
}

/// Runs an async action and shows a spinner in the button meanwhile.
class _AsyncButton extends StatefulWidget {
  const _AsyncButton({super.key, required this.label, required this.icon, required this.onPressed, this.tonal = false});
  final String label;
  final IconData icon;
  final Future<void> Function()? onPressed;
  final bool tonal;

  @override
  State<_AsyncButton> createState() => _AsyncButtonState();
}

class _AsyncButtonState extends State<_AsyncButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final icon = _busy
        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5))
        : Icon(widget.icon);
    final onPressed = widget.onPressed == null || _busy ? null : _run;
    return widget.tonal
        ? FilledButton.tonalIcon(onPressed: onPressed, icon: icon, label: Text(widget.label))
        : FilledButton.icon(onPressed: onPressed, icon: icon, label: Text(widget.label));
  }
}

class _ButtonGrid extends StatelessWidget {
  const _ButtonGrid({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final w = ((c.maxWidth - 12) / 2).clamp(0.0, double.infinity);
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [for (final b in children) SizedBox(width: w, child: b)],
      );
    },
  );
}

// ================================================================== app info

class AppInfoPage extends StatefulWidget {
  const AppInfoPage({super.key, required this.appCheck});
  final AppCheck appCheck;

  @override
  State<AppInfoPage> createState() => _AppInfoPageState();
}

class _AppInfoPageState extends State<AppInfoPage> {
  AppInfo? _info;
  InstallOrigin? _origin;
  String? _previous;
  String? _error;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  String _date(DateTime? d) {
    if (d == null) return '-';
    final l = d.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)}  ${two(l.hour)}:${two(l.minute)}';
  }

  Future<void> _load() async {
    final info = await widget.appCheck.appInfo();
    final origin = await widget.appCheck.installOrigin();
    final previous = await widget.appCheck.previousVersionAfterUpdate();
    if (!mounted) return;
    setState(() {
      _loaded = true;
      _info = info.valueOrNull;
      _origin = origin.valueOrNull;
      _previous = previous;
      _error = info.fold((_) => null, (f) => f.message);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const Center(child: CircularProgressIndicator());
    final i = _info;
    if (i == null) return _EmptyHint(icon: Icons.error_outline, text: _error ?? 'No app info');
    final text = Theme.of(context).textTheme;
    final origin = _origin;
    return _Page(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const _IconBadge(icon: Icons.verified_rounded, color: _brand, size: 64),
                const SizedBox(height: 12),
                Text(i.appName, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('v${i.version} (${i.buildNumber})', style: text.titleMedium?.copyWith(color: _brand)),
                if (origin != null) ...[
                  const SizedBox(height: 12),
                  Chip(avatar: const Icon(Icons.download_done_rounded, size: 18), label: Text(origin.source.name)),
                ],
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Column(
              children: [
                _KeyValue('App id', i.packageName),
                _KeyValue('OS', i.osVersion),
                _KeyValue('Installer', origin?.installerPackage ?? '-'),
                _KeyValue('Installed', _date(i.installedAt)),
                _KeyValue('Updated', _date(i.updatedAt)),
                _KeyValue('Updated from', _previous == null ? '-' : 'v$_previous'),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================== update check

enum _Source { auto, rules, store }

class UpdateCheckPage extends StatefulWidget {
  const UpdateCheckPage({super.key, required this.appCheck});
  final AppCheck appCheck;

  @override
  State<UpdateCheckPage> createState() => _UpdateCheckPageState();
}

class _UpdateCheckPageState extends State<UpdateCheckPage> {
  _Source _source = _Source.auto;
  UpdateStatus? _status;
  bool _required = false;

  Future<void> _run() async {
    const options = CheckOptions(skipCache: true);
    final status = await switch (_source) {
      _Source.auto => widget.appCheck.checkForUpdate(options: options),
      _Source.rules => widget.appCheck.checkForUpdate(
        source: const UpdateSource.asset('assets/update_rules.json'),
        options: options,
      ),
      _Source.store => widget.appCheck.checkForUpdate(source: const UpdateSource.store(), options: options),
    };
    if (mounted) setState(() => _status = status);
  }

  Future<void> _preview(PromptStyle style) async {
    final status = UpdateStatus(
      updateAvailable: true,
      updateRequired: _required,
      reason: _required ? StatusReason.mustUpdate : StatusReason.newVersionAvailable,
      installedVersion: '1.0.0',
      latestVersion: '2.0.0',
      minimumVersion: _required ? '2.0.0' : '',
      releaseNotes: '• A fresh new look\n• Faster checks\n• Bug fixes',
      storeUrl: 'https://github.com/devamitkumartiwari/appcheck_kit',
    );
    await UpdatePrompt.show(context, status: status, style: style);
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  static const _styleIcons = {
    'dialog': Icons.chat_bubble_outline_rounded,
    'sheet': Icons.vertical_align_bottom_rounded,
    'fullScreen': Icons.fullscreen_rounded,
    'banner': Icons.view_day_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return _Page(
      children: [
        _CheckCard(status: _status, source: _source, onSource: (s) => setState(() => _source = s), onCheck: _run),
        _Section(
          title: 'Preview a prompt',
          subtitle: 'Tap a style to see it',
          children: [
            _ButtonGrid(
              children: [
                for (final style in PromptStyle.values)
                  OutlinedButton.icon(
                    onPressed: () => _preview(style),
                    icon: Icon(_styleIcons[style.name] ?? Icons.campaign_outlined),
                    label: Text(style.name),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Required update'),
              value: _required,
              onChanged: (v) => setState(() => _required = v),
            ),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: muted),
              onPressed: () async {
                await widget.appCheck.cancelRemindLater();
                _snack('"Remind later" cleared');
              },
              child: const Text('Clear remind later'),
            ),
            Text('·', style: TextStyle(color: muted)),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: muted),
              onPressed: () {
                widget.appCheck.clearCachedResults();
                _snack('Cache cleared');
              },
              child: const Text('Clear cache'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Source picker, the answer and the check button, in one card.
class _CheckCard extends StatelessWidget {
  const _CheckCard({required this.status, required this.source, required this.onSource, required this.onCheck});
  final UpdateStatus? status;
  final _Source source;
  final ValueChanged<_Source> onSource;
  final Future<void> Function() onCheck;

  @override
  Widget build(BuildContext context) {
    final s = status;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final (color, icon, title) = s == null
        ? (_brand, Icons.search_rounded, 'Ready to check')
        : s.updateRequired
        ? (scheme.error, Icons.priority_high_rounded, 'Update required')
        : s.updateAvailable
        ? (_warning, Icons.upgrade_rounded, 'Update available')
        : s.failure != null
        ? (scheme.outline, Icons.cloud_off_rounded, 'No answer')
        : (_success, Icons.verified_rounded, "You're up to date");

    final latest = s?.latestVersion;
    final line = s == null
        ? 'Pick a source and tap Check now'
        : s.failure != null
        ? s.failure!.message
        : latest == null || latest == s.installedVersion
        ? 'v${s.installedVersion} is the latest'
        : 'v${s.installedVersion}  →  v$latest';
    final via = s?.details.channel;
    final ms = s?.details.attempts.fold<int>(0, (t, a) => t + a.elapsed.inMilliseconds);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: _IconBadge(key: ValueKey(title), icon: icon, color: color, size: 52),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(line, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
                if (s != null)
                  IconButton(
                    tooltip: 'Raw JSON',
                    icon: const Icon(Icons.data_object_rounded),
                    onPressed: () => _showJson(context, s),
                  ),
              ],
            ),
            if (via != null) ...[
              const SizedBox(height: 12),
              Text('via $via · $ms ms', style: text.labelMedium?.copyWith(color: scheme.outline)),
            ],
            const SizedBox(height: 20),
            SegmentedButton<_Source>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: _Source.auto, label: Text('Auto')),
                ButtonSegment(
                  value: _Source.rules,
                  label: Text('Rules', key: Key('check.asset')),
                ),
                ButtonSegment(value: _Source.store, label: Text('Store')),
              ],
              selected: {source},
              onSelectionChanged: (v) => onSource(v.first),
            ),
            const SizedBox(height: 12),
            _AsyncButton(
              key: const Key('check.run'),
              label: 'Check now',
              icon: Icons.search_rounded,
              onPressed: onCheck,
            ),
            if (s != null && s.updateAvailable) ...[
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: () => UpdatePrompt.show(context, status: s),
                icon: const Icon(Icons.campaign_outlined),
                label: const Text('Show the prompt'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static void _showJson(BuildContext context, UpdateStatus s) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          builder: (context, controller) => ListView(
            controller: controller,
            padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.paddingOf(context).bottom),
            children: [
              Text('UpdateStatus', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              SelectableText(
                const JsonEncoder.withIndent('  ').convert(s.toJson()),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================ store versions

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
  _Result? _result;

  @override
  void dispose() {
    _id.dispose();
    _locale.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    final r = await widget.appCheck.stores.latestRelease(
      store: _store,
      appId: _id.text.trim(),
      locale: _locale.text.trim(),
      installedVersion: '0.0.1',
    );
    if (!mounted) return;
    setState(() {
      _result = _Result.of(
        r,
        (l) => _Result.ok('v${l.storeVersion} on ${l.store.name}', [
          ('Newer than 0.0.1', l.isNewer ? 'yes' : 'no'),
          if (l.minimumOsVersion != null) ('Minimum OS', l.minimumOsVersion!),
          ('Link', l.storeUrl),
          if (l.releaseNotes != null) ('Notes', l.releaseNotes!),
        ]),
      );
    });
  }

  @override
  Widget build(BuildContext context) => _Page(
    children: [
      _Section(
        title: 'Ask a store',
        subtitle: 'stores.latestRelease() reads the published version',
        children: [
          DropdownMenu<StoreType>(
            initialSelection: _store,
            expandedInsets: EdgeInsets.zero,
            label: const Text('Store'),
            leadingIcon: const Icon(Icons.storefront_outlined),
            dropdownMenuEntries: [for (final s in StoreType.values) DropdownMenuEntry(value: s, label: s.name)],
            onSelected: (s) => setState(() => _store = s ?? _store),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _id,
            decoration: const InputDecoration(
              labelText: 'App id (package name / bundle id)',
              prefixIcon: Icon(Icons.fingerprint),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _locale,
            decoration: const InputDecoration(labelText: 'Locale / country', prefixIcon: Icon(Icons.public)),
          ),
          const SizedBox(height: 16),
          _AsyncButton(label: 'Ask the store', icon: Icons.travel_explore_rounded, onPressed: _lookup),
          _ResultCard(_result),
        ],
      ),
    ],
  );
}

// =============================================================== device apps

class DeviceAppsPage extends StatefulWidget {
  const DeviceAppsPage({super.key, required this.appCheck});
  final AppCheck appCheck;

  @override
  State<DeviceAppsPage> createState() => _DeviceAppsPageState();
}

class _DeviceAppsPageState extends State<DeviceAppsPage> {
  final _uri = TextEditingController(text: _isAndroid ? 'com.android.chrome' : 'whatsapp://');
  _Result? _result;
  List<DeviceApp>? _apps;
  String _filter = '';

  @override
  void dispose() {
    _uri.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final r = await widget.appCheck.deviceApps.findApp(_uri.text.trim());
    if (!mounted) return;
    setState(() {
      _result = _Result.of(
        r,
        (a) => a == null
            ? const _Result.error('Not installed (or not visible to this app)')
            : _Result.ok('Installed: ${a.appName ?? a.packageName}', [
                ('Package', a.packageName),
                ('Version', a.versionName ?? '-'),
              ]),
      );
    });
  }

  Future<void> _openApp() async {
    final r = await widget.appCheck.deviceApps.openApp(_uri.text.trim());
    if (mounted) setState(() => _result = _Result.of(r, (_) => const _Result.ok('Opened')));
  }

  Future<void> _list() async {
    final r = await widget.appCheck.deviceApps.listApps(withIcons: true);
    if (!mounted) return;
    setState(() {
      _apps = r.valueOrNull ?? const [];
      _result = _Result.of(r, (a) => _Result.ok('${a.length} apps visible to this app'));
    });
  }

  @override
  Widget build(BuildContext context) {
    final apps = (_apps ?? const <DeviceApp>[])
        .where((a) => '${a.appName} ${a.packageName}'.toLowerCase().contains(_filter.toLowerCase()))
        .toList();
    return _Page(
      children: [
        _Section(
          title: 'Find an app',
          subtitle: _isAndroid ? 'By package name' : 'By URL scheme, e.g. whatsapp://',
          children: [
            TextField(
              controller: _uri,
              decoration: const InputDecoration(
                labelText: 'Package name or URL scheme',
                prefixIcon: Icon(Icons.search),
              ),
            ),
            const SizedBox(height: 16),
            _ButtonGrid(
              children: [
                _AsyncButton(label: 'Installed?', icon: Icons.help_outline_rounded, onPressed: _check),
                _AsyncButton(label: 'Open', icon: Icons.open_in_new_rounded, tonal: true, onPressed: _openApp),
              ],
            ),
            _ResultCard(_result),
          ],
        ),
        if (_isAndroid)
          _Section(
            title: 'Apps on this device',
            subtitle: 'Only apps visible to yours; see README on <queries>',
            children: [
              _AsyncButton(label: 'List apps', icon: Icons.apps_rounded, tonal: true, onPressed: _list),
              if (_apps != null) ...[
                const SizedBox(height: 12),
                TextField(
                  decoration: const InputDecoration(hintText: 'Filter', prefixIcon: Icon(Icons.filter_list_rounded)),
                  onChanged: (v) => setState(() => _filter = v),
                ),
                const SizedBox(height: 8),
                for (final a in apps)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: a.icon == null
                          ? const _IconBadge(icon: Icons.android, color: _success, size: 40)
                          : Image.memory(a.icon!, width: 40, height: 40),
                    ),
                    title: Text(a.appName ?? a.packageName, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(a.packageName, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: a.versionName == null ? null : Chip(label: Text(a.versionName!)),
                    onTap: () => widget.appCheck.deviceApps.openApp(a.packageName),
                  ),
              ],
            ],
          ),
      ],
    );
  }
}

// =============================================================== google play

class GooglePlayPage extends StatefulWidget {
  const GooglePlayPage({super.key, required this.appCheck});
  final AppCheck appCheck;

  @override
  State<GooglePlayPage> createState() => _GooglePlayPageState();
}

class _GooglePlayPageState extends State<GooglePlayPage> {
  _Result? _result;
  PlayDownload? _download;
  bool _simulating = false;
  StreamSubscription<PlayDownload>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = widget.appCheck.googlePlay.downloadProgress.listen((d) {
      if (mounted) setState(() => _download = d);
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
      _result = _Result.of(r, (_) => _Result.ok(on ? 'Simulation on' : 'Using real Google Play'));
    });
  }

  Future<void> _show<T>(String title, Future<AppCheckResult<T>> Function() call) async {
    final r = await call();
    if (mounted) setState(() => _result = _Result.of(r, (v) => _Result.ok(title, [('Result', '$v')])));
  }

  @override
  Widget build(BuildContext context) {
    final play = widget.appCheck.googlePlay;
    final d = _download;
    return _Page(
      children: [
        Card(
          child: SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            secondary: const _IconBadge(icon: Icons.science_outlined, color: _warning),
            title: const Text('Simulate an update', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Debug builds, no upload needed'),
            value: _simulating,
            onChanged: _setSimulation,
          ),
        ),
        _Section(
          title: 'In-app updates',
          subtitle: 'googlePlay',
          children: [
            _ButtonGrid(
              children: [
                _AsyncButton(
                  label: 'Check',
                  icon: Icons.search_rounded,
                  onPressed: () => _show('Checked', play.checkForUpdate),
                ),
                _AsyncButton(
                  label: 'Update now',
                  icon: Icons.bolt_rounded,
                  onPressed: () => _show('Update now', play.updateNow),
                ),
                _AsyncButton(
                  label: 'Background',
                  icon: Icons.download_rounded,
                  tonal: true,
                  onPressed: () => _show('Download started', play.downloadInBackground),
                ),
                _AsyncButton(
                  label: 'Install',
                  icon: Icons.install_mobile_rounded,
                  tonal: true,
                  onPressed: () => _show('Install', play.installDownloaded),
                ),
              ],
            ),
            if (d != null) ...[
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text('Download · ${d.stage.name}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  Text('${((d.progress ?? 0) * 100).toStringAsFixed(0)}%'),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(value: d.progress, minHeight: 10),
              ),
            ],
            _ResultCard(_result),
          ],
        ),
      ],
    );
  }
}

// ========================================================= huawei appgallery

class AppGalleryPage extends StatefulWidget {
  const AppGalleryPage({super.key, required this.appCheck});
  final AppCheck appCheck;

  @override
  State<AppGalleryPage> createState() => _AppGalleryPageState();
}

class _AppGalleryPageState extends State<AppGalleryPage> {
  _Result? _result;

  Future<void> _available() async {
    final on = await widget.appCheck.appGallery.isAvailable();
    if (!mounted) return;
    setState(
      () => _result = on
          ? const _Result.ok('AppGallery is available')
          : const _Result.error('Not available', [('Why', 'HMS Core missing, or Huawei support is off')]),
    );
  }

  Future<void> _check() async {
    final r = await widget.appCheck.appGallery.checkForUpdate();
    if (!mounted) return;
    setState(() {
      _result = _Result.of(
        r,
        (u) => _Result.ok(u.isAvailable ? 'Update available' : 'No update', [
          ('Version', '${u.versionName ?? '-'} (${u.versionCode ?? '-'})'),
          ('Required', u.isRequired ? 'yes' : 'no'),
          ('Notes', u.releaseNotes ?? '-'),
        ]),
      );
    });
  }

  Future<void> _dialog() async {
    final r = await widget.appCheck.appGallery.showUpdateDialog();
    if (!mounted) return;
    setState(
      () => _result = _Result.of(
        r,
        (shown) => shown ? const _Result.ok('Dialog shown') : const _Result.error('Nothing to show; check first'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _Page(
    children: [
      Card(
        child: ListTile(
          contentPadding: const EdgeInsets.all(20),
          leading: const _IconBadge(icon: Icons.info_outline_rounded, color: Color(0xFFEF4444)),
          title: const Text('Off by default', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('Turn on with appcheck_kit.huawei=true in android/gradle.properties'),
        ),
      ),
      _Section(
        title: 'AppGallery updates',
        subtitle: 'appGallery',
        children: [
          _ButtonGrid(
            children: [
              _AsyncButton(label: 'Available?', icon: Icons.help_outline_rounded, tonal: true, onPressed: _available),
              _AsyncButton(label: 'Check', icon: Icons.search_rounded, onPressed: _check),
            ],
          ),
          const SizedBox(height: 12),
          _AsyncButton(
            label: 'Show AppGallery dialog',
            icon: Icons.open_in_new_rounded,
            tonal: true,
            onPressed: _dialog,
          ),
          _ResultCard(_result),
        ],
      ),
    ],
  );
}
