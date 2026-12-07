import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../appcheck_kit.dart';
import '../../core/events.dart';
import '../update_check/update_status.dart';
import '../google_play/google_play_models.dart';
import 'prompt_texts.dart';
import 'prompt_theme.dart';

/// How the update prompt looks.
enum PromptStyle {
  /// A dialog (Cupertino on iOS/macOS when `adaptive` is true).
  dialog,

  /// A bottom sheet.
  sheet,

  /// A full screen page.
  fullScreen,

  /// A small banner at the top that does not block the app. Optional updates only:
  /// required updates use [fullScreen] instead.
  banner,
}

/// Options shared by every prompt.
@immutable
final class PromptOptions {
  const PromptOptions({
    this.title,
    this.message,
    this.updateLabel,
    this.laterLabel,
    this.ignoreLabel,
    this.adaptive = false,
    this.remindLaterDuration,
    this.allowIgnoreVersion = false,
    this.closeAfterPressed = true,
    this.onUpdate,
    this.onRemindLater,
    this.onIgnoreVersion,
    this.theme = const PromptTheme(),
  });

  final String? title;
  final String? message;
  final String? updateLabel;
  final String? laterLabel;
  final String? ignoreLabel;

  /// Cupertino dialog on iOS/macOS.
  final bool adaptive;

  /// How long "Later" (or closing the banner) hides optional prompts. Null: until the next check.
  final Duration? remindLaterDuration;

  /// Show an "Ignore this version" button on optional prompts.
  final bool allowIgnoreVersion;

  /// Close the prompt after "Update" (optional updates only; required prompts stay).
  final bool closeAfterPressed;

  /// Replaces the default "Update" action (`AppCheck.installUpdate`).
  final VoidCallback? onUpdate;
  final VoidCallback? onRemindLater;
  final VoidCallback? onIgnoreVersion;
  final PromptTheme theme;
}

/// Shows the built-in prompts. Only one prompt is visible at a time.
abstract final class UpdatePrompt {
  static bool _showing = false;

  /// True while a prompt from this API is on screen.
  static bool get isShowing => _showing;

  /// Shows [status] in [style]. Returns when the prompt closes. Does nothing when
  /// another prompt is visible or [status] needs no update.
  static Future<void> show(
    BuildContext context, {
    required UpdateStatus status,
    PromptStyle style = PromptStyle.dialog,
    PromptOptions options = const PromptOptions(),
    AppCheck? appCheck,
  }) async {
    if (_showing || !status.updateAvailable) return;
    final ac = appCheck ?? AppCheck.instance;
    final effective = status.updateRequired && style == PromptStyle.banner ? PromptStyle.fullScreen : style;
    _showing = true;
    ac.emit(PromptShownEvent(ac.clock.now(), status, effective.name));
    if (!status.updateRequired) unawaited(ac.recordPromptShown());
    try {
      switch (effective) {
        case PromptStyle.dialog:
          await _dialog(context, status, options, ac);
        case PromptStyle.sheet:
          await _sheet(context, status, options, ac);
        case PromptStyle.fullScreen:
          await _fullScreen(context, status, options, ac);
        case PromptStyle.banner:
          await _banner(context, status, options, ac);
      }
    } finally {
      _showing = false;
    }
  }

  /// Test hook: resets the single-prompt lock.
  @visibleForTesting
  static void debugReset() => _showing = false;

  // --------------------------------------------------------------------------

  static Future<void> _dialog(BuildContext context, UpdateStatus d, PromptOptions o, AppCheck ac) {
    final platform = Theme.of(context).platform;
    final cupertino = o.adaptive && (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS);
    Widget build(BuildContext ctx) {
      final actions = _actions(ctx, d, o, ac);
      final custom = o.theme.dialogBuilder;
      final Widget body = custom != null
          ? custom(ctx, d, actions)
          : cupertino
          ? _CupertinoPrompt(status: d, options: o, actions: actions)
          : _MaterialDialog(status: d, options: o, actions: actions);
      return PopScope(canPop: !d.updateRequired, child: body);
    }

    return cupertino
        ? showCupertinoDialog<void>(context: context, barrierDismissible: !d.updateRequired, builder: build)
        : showDialog<void>(context: context, barrierDismissible: !d.updateRequired, builder: build);
  }

  static Future<void> _sheet(
    BuildContext context,
    UpdateStatus d,
    PromptOptions o,
    AppCheck ac,
  ) => showModalBottomSheet<void>(
    context: context,
    isDismissible: !d.updateRequired,
    enableDrag: !d.updateRequired,
    isScrollControlled: true,
    backgroundColor: o.theme.backgroundColor,
    shape: o.theme.shape ?? const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) {
      final actions = _actions(ctx, d, o, ac);
      final custom = o.theme.sheetBuilder;
      return PopScope(
        canPop: !d.updateRequired,
        child: custom != null ? custom(ctx, d, actions) : _SheetBody(status: d, options: o, actions: actions),
      );
    },
  );

  static Future<void> _fullScreen(BuildContext context, UpdateStatus d, PromptOptions o, AppCheck ac) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (ctx) {
            final actions = _actions(ctx, d, o, ac);
            final custom = o.theme.fullScreenBuilder;
            return PopScope(
              canPop: !d.updateRequired,
              child: custom != null ? custom(ctx, d, actions) : UpdateScreen(status: d, options: o, actions: actions),
            );
          },
        ),
      );

  static Future<void> _banner(BuildContext context, UpdateStatus d, PromptOptions o, AppCheck ac) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return Future.value();
    final done = Completer<void>();
    late final OverlayEntry entry;
    void close() {
      if (entry.mounted) entry.remove();
      if (!done.isCompleted) done.complete();
    }

    entry = OverlayEntry(
      builder: (ctx) => Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: UpdateBanner(status: d, appCheck: ac, options: o, onDismiss: close, onUpdated: close),
      ),
    );
    overlay.insert(entry);
    return done.future;
  }

  static PromptActions _actions(BuildContext ctx, UpdateStatus d, PromptOptions o, AppCheck ac) {
    void pop() {
      if (Navigator.of(ctx).canPop()) Navigator.of(ctx).pop();
    }

    return PromptActions(
      canDismiss: !d.updateRequired,
      update: () {
        final custom = o.onUpdate;
        if (custom != null) {
          ac.emit(UpdateAcceptedEvent(ac.clock.now(), d));
          custom();
        } else {
          unawaited(ac.installUpdate(d));
        }
        if (!d.updateRequired && o.closeAfterPressed) pop();
      },
      later: d.updateRequired
          ? null
          : () {
              final remindLater = o.remindLaterDuration;
              if (remindLater != null) unawaited(ac.remindLater(remindLater));
              ac.emit(UpdateDeclinedEvent(ac.clock.now(), d));
              o.onRemindLater?.call();
              pop();
            },
      ignore: d.updateRequired || !o.allowIgnoreVersion || d.targetVersion == null
          ? null
          : () {
              unawaited(ac.ignoreVersion(d.targetVersion!));
              o.onIgnoreVersion?.call();
              pop();
            },
    );
  }
}

String _title(BuildContext c, UpdateStatus d, PromptOptions o) {
  final s = o.theme.textsOf(c);
  return o.title ?? (d.updateRequired ? s.updateRequiredTitle : s.updateAvailableTitle);
}

String _message(BuildContext c, UpdateStatus d, PromptOptions o) {
  final s = o.theme.textsOf(c);
  return o.message ?? PromptTexts.format(d.updateRequired ? s.requiredMessage : s.optionalMessage, d.targetVersion);
}

String _updateLabel(BuildContext c, UpdateStatus d, PromptOptions o) {
  final s = o.theme.textsOf(c);
  return o.updateLabel ?? (d.updateRequired ? s.updateNow : s.update);
}

class _ReleaseNotes extends StatelessWidget {
  const _ReleaseNotes({required this.status, required this.options});

  final UpdateStatus status;
  final PromptOptions options;

  @override
  Widget build(BuildContext context) {
    final notes = status.releaseNotes;
    if (!options.theme.showReleaseNotes || notes == null || notes.trim().isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(options.theme.textsOf(context).whatsNew, style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 160),
            child: SingleChildScrollView(child: Text(notes.trim(), style: theme.textTheme.bodySmall)),
          ),
        ],
      ),
    );
  }
}

class _MaterialDialog extends StatelessWidget {
  const _MaterialDialog({required this.status, required this.options, required this.actions});

  final UpdateStatus status;
  final PromptOptions options;
  final PromptActions actions;

  @override
  Widget build(BuildContext context) {
    final t = options.theme;
    final s = t.textsOf(context);
    return AlertDialog(
      icon: Icon(t.icon, color: t.iconColor ?? t.primaryColor),
      title: Text(_title(context, status, options), style: t.titleStyle),
      backgroundColor: t.backgroundColor,
      shape: t.shape,
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_message(context, status, options), style: t.messageStyle),
            _ReleaseNotes(status: status, options: options),
          ],
        ),
      ),
      actions: [
        if (actions.ignore != null)
          TextButton(
            key: const Key('appcheck_kit.ignore'),
            onPressed: actions.ignore,
            child: Text(options.ignoreLabel ?? s.ignoreVersion, style: t.buttonTextStyle),
          ),
        if (actions.later != null)
          TextButton(
            key: const Key('appcheck_kit.later'),
            onPressed: actions.later,
            child: Text(options.laterLabel ?? s.later, style: t.buttonTextStyle),
          ),
        FilledButton(
          key: const Key('appcheck_kit.update'),
          style: t.primaryColor == null
              ? null
              : FilledButton.styleFrom(backgroundColor: t.primaryColor, foregroundColor: t.onPrimaryColor),
          onPressed: actions.update,
          child: Text(_updateLabel(context, status, options), style: t.buttonTextStyle),
        ),
      ],
    );
  }
}

class _CupertinoPrompt extends StatelessWidget {
  const _CupertinoPrompt({required this.status, required this.options, required this.actions});

  final UpdateStatus status;
  final PromptOptions options;
  final PromptActions actions;

  @override
  Widget build(BuildContext context) {
    final s = options.theme.textsOf(context);
    final notes = status.releaseNotes;
    return CupertinoAlertDialog(
      title: Text(_title(context, status, options)),
      content: Text(
        [
          _message(context, status, options),
          if (options.theme.showReleaseNotes && notes != null && notes.trim().isNotEmpty)
            '\n${s.whatsNew}\n${notes.trim()}',
        ].join('\n'),
      ),
      actions: [
        if (actions.ignore != null)
          CupertinoDialogAction(
            key: const Key('appcheck_kit.ignore'),
            onPressed: actions.ignore,
            child: Text(options.ignoreLabel ?? s.ignoreVersion),
          ),
        if (actions.later != null)
          CupertinoDialogAction(
            key: const Key('appcheck_kit.later'),
            onPressed: actions.later,
            child: Text(options.laterLabel ?? s.later),
          ),
        CupertinoDialogAction(
          key: const Key('appcheck_kit.update'),
          isDefaultAction: true,
          onPressed: actions.update,
          child: Text(_updateLabel(context, status, options)),
        ),
      ],
    );
  }
}

class _SheetBody extends StatelessWidget {
  const _SheetBody({required this.status, required this.options, required this.actions});

  final UpdateStatus status;
  final PromptOptions options;
  final PromptActions actions;

  @override
  Widget build(BuildContext context) {
    final t = options.theme;
    final s = t.textsOf(context);
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(t.icon, size: 40, color: t.iconColor ?? t.primaryColor ?? theme.colorScheme.primary),
            const SizedBox(height: 12),
            Text(
              _title(context, status, options),
              textAlign: TextAlign.center,
              style: t.titleStyle ?? theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              _message(context, status, options),
              textAlign: TextAlign.center,
              style: t.messageStyle ?? theme.textTheme.bodyMedium,
            ),
            _ReleaseNotes(status: status, options: options),
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('appcheck_kit.update'),
              style: t.primaryColor == null
                  ? null
                  : FilledButton.styleFrom(backgroundColor: t.primaryColor, foregroundColor: t.onPrimaryColor),
              onPressed: actions.update,
              child: Text(_updateLabel(context, status, options), style: t.buttonTextStyle),
            ),
            if (actions.later != null)
              TextButton(
                key: const Key('appcheck_kit.later'),
                onPressed: actions.later,
                child: Text(options.laterLabel ?? s.later),
              ),
            if (actions.ignore != null)
              TextButton(
                key: const Key('appcheck_kit.ignore'),
                onPressed: actions.ignore,
                child: Text(options.ignoreLabel ?? s.ignoreVersion),
              ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen update page (also usable directly, e.g. as a route of your own).
class UpdateScreen extends StatelessWidget {
  const UpdateScreen({super.key, required this.status, required this.actions, this.options = const PromptOptions()});

  final UpdateStatus status;
  final PromptOptions options;
  final PromptActions actions;

  @override
  Widget build(BuildContext context) {
    final t = options.theme;
    final s = t.textsOf(context);
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: t.backgroundColor,
      appBar: actions.canDismiss ? AppBar(backgroundColor: Colors.transparent, elevation: 0) : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  t.illustration ??
                      Icon(t.icon, size: 96, color: t.iconColor ?? t.primaryColor ?? theme.colorScheme.primary),
                  const SizedBox(height: 24),
                  Text(
                    _title(context, status, options),
                    textAlign: TextAlign.center,
                    style: t.titleStyle ?? theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _message(context, status, options),
                    textAlign: TextAlign.center,
                    style: t.messageStyle ?? theme.textTheme.bodyLarge,
                  ),
                  _ReleaseNotes(status: status, options: options),
                  const SizedBox(height: 32),
                  FilledButton(
                    key: const Key('appcheck_kit.update'),
                    style: t.primaryColor == null
                        ? null
                        : FilledButton.styleFrom(backgroundColor: t.primaryColor, foregroundColor: t.onPrimaryColor),
                    onPressed: actions.update,
                    child: Text(_updateLabel(context, status, options), style: t.buttonTextStyle),
                  ),
                  if (actions.later != null)
                    TextButton(
                      key: const Key('appcheck_kit.later'),
                      onPressed: actions.later,
                      child: Text(options.laterLabel ?? s.later),
                    ),
                  if (actions.ignore != null)
                    TextButton(
                      key: const Key('appcheck_kit.ignore'),
                      onPressed: actions.ignore,
                      child: Text(options.ignoreLabel ?? s.ignoreVersion),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A banner at the top for optional updates. Put it in a `Stack` (UpdateWatcher does
/// this for you), or let `UpdatePrompt.show(style: PromptStyle.banner)` insert it.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({
    super.key,
    required this.status,
    this.appCheck,
    this.options = const PromptOptions(),
    this.onDismiss,
    this.onUpdated,
  });

  final UpdateStatus status;
  final AppCheck? appCheck;
  final PromptOptions options;

  /// Called after the user closes the banner ("remind me later" is already saved).
  final VoidCallback? onDismiss;

  /// Called after the user taps update.
  final VoidCallback? onUpdated;

  @override
  Widget build(BuildContext context) {
    final ac = appCheck ?? AppCheck.instance;
    final t = options.theme;
    final s = t.textsOf(context);
    final theme = Theme.of(context);
    final background = t.primaryColor ?? theme.colorScheme.primaryContainer;
    final foreground = t.onPrimaryColor ?? theme.colorScheme.onPrimaryContainer;
    final custom = t.bannerBuilder;
    final actions = PromptActions(
      canDismiss: true,
      update: () {
        final open = options.onUpdate;
        if (open != null) {
          ac.emit(UpdateAcceptedEvent(ac.clock.now(), status));
          open();
        } else {
          unawaited(ac.installUpdate(status));
        }
        onUpdated?.call();
      },
      later: () {
        final remindLater = options.remindLaterDuration;
        if (remindLater != null) unawaited(ac.remindLater(remindLater));
        ac.emit(UpdateDeclinedEvent(ac.clock.now(), status));
        options.onRemindLater?.call();
        onDismiss?.call();
      },
      ignore: null,
    );
    if (custom != null) return custom(context, status, actions);
    return SafeArea(
      bottom: false,
      child: Material(
        color: background,
        elevation: 4,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 4, 8),
          child: Row(
            children: [
              Icon(t.icon, color: foreground),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  options.message ?? PromptTexts.format(s.optionalMessage, status.targetVersion),
                  style: (t.messageStyle ?? theme.textTheme.bodyMedium)?.copyWith(color: foreground),
                ),
              ),
              TextButton(
                key: const Key('appcheck_kit.update'),
                onPressed: actions.update,
                child: Text(
                  options.updateLabel ?? s.update,
                  style: TextStyle(color: foreground, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                key: const Key('appcheck_kit.later'),
                tooltip: s.close,
                onPressed: actions.later,
                icon: Icon(Icons.close, color: foreground),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows Google Play background-download progress, then a "Restart" button when it is ready.
class DownloadProgressBanner extends StatefulWidget {
  const DownloadProgressBanner({super.key, this.appCheck, this.theme = const PromptTheme()});

  final AppCheck? appCheck;
  final PromptTheme theme;

  @override
  State<DownloadProgressBanner> createState() => _DownloadProgressBannerState();
}

class _DownloadProgressBannerState extends State<DownloadProgressBanner> {
  StreamSubscription<AppCheckEvent>? _sub;
  PlayDownload? _download;

  AppCheck get _ac => widget.appCheck ?? AppCheck.instance;

  @override
  void initState() {
    super.initState();
    _sub = _ac.events.listen((e) {
      if (e is DownloadEvent && mounted) setState(() => _download = e.download);
    });
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final download = _download;
    if (download == null) return const SizedBox.shrink();
    final s = widget.theme.textsOf(context);
    final theme = Theme.of(context);
    return switch (download.stage) {
      DownloadStage.pending || DownloadStage.downloading => Material(
        color: theme.colorScheme.surfaceContainerHighest,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.downloading),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: download.progress),
            ],
          ),
        ),
      ),
      DownloadStage.downloaded => Material(
        color: theme.colorScheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 4, 4),
          child: Row(
            children: [
              Expanded(child: Text(s.readyToInstall)),
              TextButton(
                key: const Key('appcheck_kit.restart'),
                onPressed: () => unawaited(_ac.installDownloadedUpdate()),
                child: Text(s.restart),
              ),
            ],
          ),
        ),
      ),
      _ => const SizedBox.shrink(),
    };
  }
}
