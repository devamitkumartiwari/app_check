import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../appcheck_kit.dart';
import '../update_check/update_status.dart';
import '../update_check/check_options.dart';
import '../update_check/update_source.dart';
import 'update_prompt.dart';

/// Wrap part of your app with it: it checks for updates and shows the prompt for you.
///
/// Place it **below** your `MaterialApp`/`Navigator` (e.g. around `home:`), or pass
/// the app's [navigatorKey] when wrapping from `MaterialApp.builder`.
///
/// * checks once after the first frame and, with [recheckOnResume], when the app returns
///   to the foreground (throttled by [resumeThrottle]; skipped while a prompt or check is
///   active, so returning from the store never stacks a second prompt)
/// * required updates cannot be dismissed (back button and barrier are disabled)
/// * shows Google Play background-download progress when [showDownloadProgress] is true
class UpdateWatcher extends StatefulWidget {
  const UpdateWatcher({
    super.key,
    required this.child,
    this.source = const UpdateSource.auto(),
    this.checkOptions,
    this.style = PromptStyle.dialog,
    this.recheckOnResume = true,
    this.resumeThrottle = const Duration(seconds: 30),
    this.promptOptions = const PromptOptions(),
    this.onStatus,
    this.checkWith,
    this.appCheck,
    this.navigatorKey,
    this.showDownloadProgress = true,
  });

  final Widget child;
  final UpdateSource source;

  /// Options of each check; `AppCheck.defaultOptions` when null.
  final CheckOptions? checkOptions;
  final PromptStyle style;
  final bool recheckOnResume;

  /// Minimum time between two automatic checks.
  final Duration resumeThrottle;

  /// Texts, theme, "remind me later", "ignore this version" and callbacks of the prompt.
  final PromptOptions promptOptions;

  /// Called after every completed check.
  final ValueChanged<UpdateStatus>? onStatus;

  /// Your own check, used instead of [source].
  final Future<UpdateStatus> Function()? checkWith;
  final AppCheck? appCheck;
  final GlobalKey<NavigatorState>? navigatorKey;
  final bool showDownloadProgress;

  @override
  State<UpdateWatcher> createState() => _UpdateWatcherState();
}

class _UpdateWatcherState extends State<UpdateWatcher> with WidgetsBindingObserver {
  bool _checking = false;
  DateTime? _lastCheck;
  UpdateStatus? _bannerStatus;

  AppCheck get _ac => widget.appCheck ?? AppCheck.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_run()));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.recheckOnResume) unawaited(_run());
  }

  Future<void> _run() async {
    if (_checking || UpdatePrompt.isShowing) return;
    final last = _lastCheck;
    final now = _ac.clock.now();
    if (last != null && now.difference(last) < widget.resumeThrottle) return;
    _checking = true;
    _lastCheck = now;
    try {
      final custom = widget.checkWith;
      final status = custom != null
          ? await _ac.checkForUpdate(source: UpdateSource.callback('watcher', custom), options: widget.checkOptions)
          : await _ac.checkForUpdate(source: widget.source, options: widget.checkOptions);
      if (!mounted) return;
      widget.onStatus?.call(status);
      if (!status.updateAvailable) {
        if (_bannerStatus != null) setState(() => _bannerStatus = null);
        return;
      }
      if (widget.style == PromptStyle.banner && !status.updateRequired) {
        if (!UpdatePrompt.isShowing) setState(() => _bannerStatus = status);
        unawaited(_ac.recordPromptShown());
        return;
      }
      final ctx = widget.navigatorKey?.currentContext ?? context;
      if (!ctx.mounted) return;
      await UpdatePrompt.show(ctx, status: status, style: widget.style, options: widget.promptOptions, appCheck: _ac);
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final overlay = _bannerStatus;
    return Stack(
      children: [
        widget.child,
        if (overlay != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: UpdateBanner(
              status: overlay,
              appCheck: _ac,
              options: widget.promptOptions,
              onDismiss: () => setState(() => _bannerStatus = null),
              onUpdated: () => setState(() => _bannerStatus = null),
            ),
          ),
        if (widget.showDownloadProgress)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: DownloadProgressBanner(appCheck: _ac, theme: widget.promptOptions.theme),
            ),
          ),
      ],
    );
  }
}
