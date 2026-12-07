## 0.0.1

First release.

### Requirements

* Flutter 3.50+ / Dart 3.14+.
* Android 7.0+ (minSdk 24).
* iOS 16+ and macOS 13+, through Swift Package Manager only. CocoaPods is not supported.
* Web, Windows and Linux are written in pure Dart, with no native code to build.

### Updates

* `AppCheck.instance.checkForUpdate()` asks your update rules, then the store the app came from
  (Google Play or Huawei AppGallery), then the store version, until one answers.
  * The whole check has one timeout.
  * Checks running at the same time share one request, and answers are cached.
  * `UpdateStatus.details` says which source answered, how long each took, and what failed.
* It never throws. Problems come back as a `StatusReason` plus a typed `AppCheckFailure`.
* A failed check never blocks the user. A required update that was already seen is remembered,
  though, so offline launches stay blocked until the app is updated.
* `installUpdate()` picks the best way to install:
  * Google Play: "update now" or a background download
  * AppGallery: its own update dialog
  * otherwise: the store page, opening the store app first and the web page as a fallback

### Update rules

* A JSON file you host (URL, asset, string or your own loader) decides who should update.
* Keys:
  * minimum and latest version or build
  * blocked versions, with prefix matching
  * gradual rollout percentage
  * minimum OS version
  * time window
  * countries
  * release notes per language
  * reminder interval
  * store and store link
  * per-flavor blocks such as `android:huawei`
* Rules can be signed with Ed25519. HTTPS is required unless you opt out.

### Google Play

* `AppCheck.instance.googlePlay`: check, "update now", background download with a progress stream,
  and install downloaded.
* `PlayPriorityRules` turns Play's priority and days since release into required or optional.
* An interrupted "update now" flow resumes when the app returns to the foreground.
* `simulate()` runs the whole flow in debug builds without uploading a release.

### Huawei AppGallery

* `AppCheck.instance.appGallery`: check through HMS Core, and AppGallery's own update dialog.
* Off by default. Turn it on with `app_check.huawei=true` in `android/gradle.properties`; only then
  are the HMS SDK and Huawei's Maven repository used.

### Store versions

* `AppCheck.instance.stores.latestRelease()` reads the published version from:
  * App Store and Mac App Store, with locale-to-storefront rules (`ar-AE` means UAE)
  * RuStore
  * AppGallery, when Huawei support is on
  * ApkPure (experimental)
* Add your own store with `addStore()`.

### Prompts

* `UpdatePrompt.show()` has four styles: `dialog` (Material or Cupertino), `sheet`, `fullScreen` and
  `banner`.
* `UpdateWatcher` checks on launch and on resume and shows one prompt at a time.
* Required updates cannot be dismissed. "Remind me later", "Ignore this version" and
  `remind_every_hours` apply only to optional updates.
* Texts are built in for English, Arabic (right-to-left), Hindi, French, Spanish, German, Russian
  and Chinese. `PromptTheme` and builders customise everything.
* `DownloadProgressBanner` shows Google Play download progress, then a restart button.

### This app and device apps

* `appInfo()` and `installOrigin()`. The origin covers Google Play, AppGallery, Galaxy Store,
  RuStore, Amazon, Xiaomi, OPPO, vivo, ApkPure or sideload, and on Apple the App Store, TestFlight,
  debug or simulator.
* `previousVersionAfterUpdate()` for "What's new" screens.
* `AppCheck.instance.deviceApps`: `isInstalled`, `areInstalled`, `findApp`, `openApp`,
  `openOrShowInStore` and `listApps`.
  * In debug builds, it warns when an iOS scheme is missing from `LSApplicationQueriesSchemes`.
  * `QUERY_ALL_PACKAGES` is never requested.

### Tools

* `AppCheck.instance.events`, a stream for analytics. Events contain no personal data.
* `previewUpdate()` shows any prompt without a real release.
* `package:app_check/testing.dart`: `FakeAppCheckPlatform`, `FakeStoreProvider`, `FakeClock`,
  `InMemoryKeyValueStore`.
