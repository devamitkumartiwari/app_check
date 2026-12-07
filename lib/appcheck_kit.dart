/// Keep your app up to date and know what is on the device: update checks from
/// your own rules, Google Play, Huawei AppGallery or the stores, ready-made update
/// prompts, and checks for other installed apps.
library;

export 'src/appcheck_kit.dart';
export 'src/core/app_platform.dart';
export 'src/core/app_version.dart';
export 'src/core/clock.dart';
export 'src/core/events.dart';
export 'src/core/kv_store.dart';
export 'src/core/logger.dart';
export 'src/core/result.dart';
export 'src/features/app_gallery/app_gallery_api.dart';
export 'src/features/app_gallery/app_gallery_channel.dart';
export 'src/features/app_gallery/app_gallery_models.dart';
export 'src/features/app_info/app_info.dart';
export 'src/features/update_check/prompt_memory.dart' show SavedRequirement, PromptMemory;
export 'src/features/update_check/update_channel.dart';
export 'src/features/update_check/update_status.dart';
export 'src/features/update_check/check_options.dart';
export 'src/features/update_check/update_source.dart';
export 'src/features/install_source/install_source.dart';
export 'src/features/device_apps/device_app.dart';
export 'src/features/device_apps/device_apps_api.dart' show DeviceAppsApi;
export 'src/features/google_play/google_play_api.dart';
export 'src/features/google_play/google_play_models.dart';
export 'src/features/rules/rules_engine.dart';
export 'src/features/rules/signature_verifier.dart';
export 'src/features/rules/update_rules.dart';
export 'src/features/store_lookup/locale_resolver.dart';
export 'src/features/store_lookup/providers/apk_pure_provider.dart';
export 'src/features/store_lookup/providers/app_gallery_provider.dart';
export 'src/features/store_lookup/providers/app_store_provider.dart';
export 'src/features/store_lookup/providers/google_play_provider.dart';
export 'src/features/store_lookup/providers/ru_store_provider.dart';
export 'src/features/store_lookup/stores_api.dart';
export 'src/features/store_lookup/store_provider.dart';
export 'src/features/store_lookup/store_type.dart';
export 'src/features/store_lookup/store_urls.dart';
export 'src/features/ui/update_watcher.dart';
export 'src/features/ui/prompt_texts.dart';
export 'src/features/ui/prompt_theme.dart';
export 'src/features/ui/update_prompt.dart';
export 'src/platform/appcheck_kit_platform.dart' show AppCheckPlatform;
export 'src/platform/desktop/appcheck_kit_desktop.dart' show AppCheckDesktop;
export 'src/platform/platform_guard.dart' show NativeErrorCodes, guardPlatform, mapPlatformException;
