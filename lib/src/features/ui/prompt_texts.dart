import 'package:flutter/widgets.dart';

/// Every user-visible string of the built-in prompts. Built-in languages:
/// en, ar, hi, fr, es, de, ru, zh. Override any field with [copyWith], or pass a
/// whole instance through `PromptTheme.texts`.
@immutable
final class PromptTexts {
  const PromptTexts({
    required this.updateAvailableTitle,
    required this.updateRequiredTitle,
    required this.optionalMessage,
    required this.requiredMessage,
    required this.update,
    required this.updateNow,
    required this.later,
    required this.ignoreVersion,
    required this.whatsNew,
    required this.downloading,
    required this.readyToInstall,
    required this.restart,
    required this.close,
  });

  final String updateAvailableTitle;
  final String updateRequiredTitle;

  /// `{version}` is replaced with the target version (or removed when unknown).
  final String optionalMessage;
  final String requiredMessage;
  final String update;
  final String updateNow;
  final String later;
  final String ignoreVersion;
  final String whatsNew;
  final String downloading;
  final String readyToInstall;
  final String restart;
  final String close;

  /// Strings for the ambient locale, falling back to English.
  static PromptTexts of(BuildContext context) {
    final locale = Localizations.maybeLocaleOf(context);
    return forLanguage(locale?.languageCode ?? 'en');
  }

  static PromptTexts forLanguage(String languageCode) => _all[languageCode.toLowerCase()] ?? en;

  /// Fills `{version}`.
  static String format(String template, String? version) => version == null || version.isEmpty
      ? template.replaceAll(RegExp(r'\s*\{version\}'), '').replaceAll(RegExp(r'\s+([.,!?،。])'), r'$1')
      : template.replaceAll('{version}', version);

  PromptTexts copyWith({
    String? updateAvailableTitle,
    String? updateRequiredTitle,
    String? optionalMessage,
    String? requiredMessage,
    String? update,
    String? updateNow,
    String? later,
    String? ignoreVersion,
    String? whatsNew,
    String? downloading,
    String? readyToInstall,
    String? restart,
    String? close,
  }) => PromptTexts(
    updateAvailableTitle: updateAvailableTitle ?? this.updateAvailableTitle,
    updateRequiredTitle: updateRequiredTitle ?? this.updateRequiredTitle,
    optionalMessage: optionalMessage ?? this.optionalMessage,
    requiredMessage: requiredMessage ?? this.requiredMessage,
    update: update ?? this.update,
    updateNow: updateNow ?? this.updateNow,
    later: later ?? this.later,
    ignoreVersion: ignoreVersion ?? this.ignoreVersion,
    whatsNew: whatsNew ?? this.whatsNew,
    downloading: downloading ?? this.downloading,
    readyToInstall: readyToInstall ?? this.readyToInstall,
    restart: restart ?? this.restart,
    close: close ?? this.close,
  );

  static const en = PromptTexts(
    updateAvailableTitle: 'Update available',
    updateRequiredTitle: 'Update required',
    optionalMessage: 'A new version {version} is available with improvements and fixes.',
    requiredMessage: 'This version is no longer supported. Please update to {version} to continue.',
    update: 'Update',
    updateNow: 'Update now',
    later: 'Later',
    ignoreVersion: 'Skip this version',
    whatsNew: "What's new",
    downloading: 'Downloading update…',
    readyToInstall: 'Update downloaded',
    restart: 'Restart',
    close: 'Close',
  );

  static const ar = PromptTexts(
    updateAvailableTitle: 'يتوفر تحديث',
    updateRequiredTitle: 'التحديث مطلوب',
    optionalMessage: 'يتوفر إصدار جديد {version} مع تحسينات وإصلاحات.',
    requiredMessage: 'لم يعد هذا الإصدار مدعومًا. يرجى التحديث إلى {version} للمتابعة.',
    update: 'تحديث',
    updateNow: 'حدّث الآن',
    later: 'لاحقًا',
    ignoreVersion: 'تخطي هذا الإصدار',
    whatsNew: 'ما الجديد',
    downloading: 'جارٍ تنزيل التحديث…',
    readyToInstall: 'تم تنزيل التحديث',
    restart: 'إعادة التشغيل',
    close: 'إغلاق',
  );

  static const hi = PromptTexts(
    updateAvailableTitle: 'अपडेट उपलब्ध है',
    updateRequiredTitle: 'अपडेट ज़रूरी है',
    optionalMessage: 'नया वर्ज़न {version} सुधारों के साथ उपलब्ध है।',
    requiredMessage: 'यह वर्ज़न अब समर्थित नहीं है। जारी रखने के लिए कृपया {version} पर अपडेट करें।',
    update: 'अपडेट करें',
    updateNow: 'अभी अपडेट करें',
    later: 'बाद में',
    ignoreVersion: 'यह वर्ज़न छोड़ें',
    whatsNew: 'नया क्या है',
    downloading: 'अपडेट डाउनलोड हो रहा है…',
    readyToInstall: 'अपडेट डाउनलोड हो गया',
    restart: 'रीस्टार्ट करें',
    close: 'बंद करें',
  );

  static const fr = PromptTexts(
    updateAvailableTitle: 'Mise à jour disponible',
    updateRequiredTitle: 'Mise à jour requise',
    optionalMessage: 'Une nouvelle version {version} est disponible avec des améliorations.',
    requiredMessage: "Cette version n'est plus prise en charge. Mettez à jour vers {version} pour continuer.",
    update: 'Mettre à jour',
    updateNow: 'Mettre à jour',
    later: 'Plus tard',
    ignoreVersion: 'Ignorer cette version',
    whatsNew: 'Nouveautés',
    downloading: 'Téléchargement de la mise à jour…',
    readyToInstall: 'Mise à jour téléchargée',
    restart: 'Redémarrer',
    close: 'Fermer',
  );

  static const es = PromptTexts(
    updateAvailableTitle: 'Actualización disponible',
    updateRequiredTitle: 'Actualización obligatoria',
    optionalMessage: 'Hay una nueva versión {version} con mejoras y correcciones.',
    requiredMessage: 'Esta versión ya no es compatible. Actualiza a {version} para continuar.',
    update: 'Actualizar',
    updateNow: 'Actualizar ahora',
    later: 'Más tarde',
    ignoreVersion: 'Omitir esta versión',
    whatsNew: 'Novedades',
    downloading: 'Descargando actualización…',
    readyToInstall: 'Actualización descargada',
    restart: 'Reiniciar',
    close: 'Cerrar',
  );

  static const de = PromptTexts(
    updateAvailableTitle: 'Update verfügbar',
    updateRequiredTitle: 'Update erforderlich',
    optionalMessage: 'Eine neue Version {version} mit Verbesserungen ist verfügbar.',
    requiredMessage: 'Diese Version wird nicht mehr unterstützt. Bitte aktualisiere auf {version}.',
    update: 'Aktualisieren',
    updateNow: 'Jetzt aktualisieren',
    later: 'Später',
    ignoreVersion: 'Diese Version überspringen',
    whatsNew: 'Neuigkeiten',
    downloading: 'Update wird geladen…',
    readyToInstall: 'Update heruntergeladen',
    restart: 'Neu starten',
    close: 'Schließen',
  );

  static const ru = PromptTexts(
    updateAvailableTitle: 'Доступно обновление',
    updateRequiredTitle: 'Требуется обновление',
    optionalMessage: 'Доступна новая версия {version} с улучшениями и исправлениями.',
    requiredMessage: 'Эта версия больше не поддерживается. Обновитесь до {version}, чтобы продолжить.',
    update: 'Обновить',
    updateNow: 'Обновить сейчас',
    later: 'Позже',
    ignoreVersion: 'Пропустить версию',
    whatsNew: 'Что нового',
    downloading: 'Загрузка обновления…',
    readyToInstall: 'Обновление загружено',
    restart: 'Перезапустить',
    close: 'Закрыть',
  );

  static const zh = PromptTexts(
    updateAvailableTitle: '有可用更新',
    updateRequiredTitle: '需要更新',
    optionalMessage: '新版本 {version} 已发布，包含改进和修复。',
    requiredMessage: '此版本已不再受支持。请更新到 {version} 以继续使用。',
    update: '更新',
    updateNow: '立即更新',
    later: '稍后',
    ignoreVersion: '跳过此版本',
    whatsNew: '新功能',
    downloading: '正在下载更新…',
    readyToInstall: '更新已下载',
    restart: '重新启动',
    close: '关闭',
  );

  static const Map<String, PromptTexts> _all = {
    'en': en,
    'ar': ar,
    'hi': hi,
    'fr': fr,
    'es': es,
    'de': de,
    'ru': ru,
    'zh': zh,
  };
}
