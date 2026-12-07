import 'package:material_ui/material_ui.dart';

import '../update_check/update_status.dart';
import 'prompt_texts.dart';

/// Builds a fully custom prompt. Call [actions] to run the built-in behaviour
/// (start update, remindLater, ignore) so state and events stay consistent.
typedef PromptBuilder = Widget Function(BuildContext context, UpdateStatus status, PromptActions actions);

/// Behaviour hooks handed to custom builders.
final class PromptActions {
  const PromptActions({required this.update, required this.later, required this.ignore, required this.canDismiss});

  final VoidCallback update;

  /// Null for required updates.
  final VoidCallback? later;

  /// Null for required updates, or when "Ignore this version" is off.
  final VoidCallback? ignore;
  final bool canDismiss;
}

/// Look and copy of the built-in prompts. Anything left null follows the app's [Theme].
@immutable
final class PromptTheme {
  const PromptTheme({
    this.texts,
    this.primaryColor,
    this.onPrimaryColor,
    this.backgroundColor,
    this.titleStyle,
    this.messageStyle,
    this.buttonTextStyle,
    this.shape,
    this.icon = Icons.system_update,
    this.iconColor,
    this.illustration,
    this.showReleaseNotes = true,
    this.dialogBuilder,
    this.sheetBuilder,
    this.fullScreenBuilder,
    this.bannerBuilder,
  });

  /// Overrides the localized texts.
  final PromptTexts? texts;
  final Color? primaryColor;
  final Color? onPrimaryColor;
  final Color? backgroundColor;
  final TextStyle? titleStyle;
  final TextStyle? messageStyle;
  final TextStyle? buttonTextStyle;
  final ShapeBorder? shape;
  final IconData icon;
  final Color? iconColor;

  /// Replaces the icon on the full-screen page (e.g. a Lottie or image).
  final Widget? illustration;
  final bool showReleaseNotes;
  final PromptBuilder? dialogBuilder;
  final PromptBuilder? sheetBuilder;
  final PromptBuilder? fullScreenBuilder;
  final PromptBuilder? bannerBuilder;

  PromptTexts textsOf(BuildContext context) => texts ?? PromptTexts.of(context);
}
