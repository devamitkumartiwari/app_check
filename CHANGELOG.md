## 0.0.1

First release.

* **Requirements:** Flutter 3.50+, Android 7.0+, iOS 16+ / macOS 13+ (Swift Package Manager only).
  Web, Windows and Linux are pure Dart.
* **Update check:** `checkForUpdate()` tries your rules, then Google Play / AppGallery, then the
  store version. One timeout, shared requests, cached answers. Never throws.
* **Required updates** stay enforced offline once seen; a failed check never blocks the user.
* **Install:** `installUpdate()` uses Play "update now" or background download, AppGallery's
  dialog, or the store page.
* **Update rules:** a JSON file (URL, asset, string or loader) with min/latest version, blocked
  versions, rollout %, min OS, time window, countries, release notes, reminders and flavors.
  Optional Ed25519 signing; HTTPS required.
* **Google Play:** in-app updates with progress, priority rules, resume after interruption and
  `simulate()` for debug builds.
* **Huawei AppGallery:** updates through HMS Core, off unless `appcheck_kit.huawei=true`.
* **Store versions:** App Store, Mac App Store, RuStore, AppGallery, ApkPure (experimental), plus
  your own with `addStore()`.
* **Prompts:** dialog, sheet, full screen or banner; `UpdateWatcher`; remind later / ignore for
  optional updates; 8 built-in languages; `PromptTheme`; `DownloadProgressBanner`.
* **This app:** `appInfo()`, `installOrigin()` (Android stores, sideload, App Store, TestFlight) and `previousVersionAfterUpdate()`.
* **Device apps:** `isInstalled`, `areInstalled`, `findApp`, `openApp`, `openOrShowInStore` and
  `listApps`. No permissions declared; add only what you use.
* **Tools:** `events` stream, `previewUpdate()` and fakes in `package:appcheck_kit/testing.dart`.
