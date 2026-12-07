# app_check

[![pub package](https://img.shields.io/pub/v/app_check.svg)](https://pub.dev/packages/app_check)
[![pub points](https://img.shields.io/pub/points/app_check)](https://pub.dev/packages/app_check/score)
[![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![platform](https://img.shields.io/badge/platform-android%20%7C%20ios%20%7C%20macos%20%7C%20web%20%7C%20windows%20%7C%20linux-lightgrey.svg)](#platform-support)

Keep your users on the latest version of your Flutter app. Tell them when a new version is out,
require an update when an old version must stop working, and check which other apps are installed.

- **One call** answers "should this app update?", from your own rules, Google Play, Huawei
  AppGallery or the app stores.
- **Ready-made prompts**: dialog, bottom sheet, full screen or banner.
- **Nothing throws**, and a failed check never locks a user out.

## Install

```yaml
dependencies:
  app_check: ^0.0.1
```

```dart
import 'package:app_check/app_check.dart';
```

Needs **Flutter 3.50+**, **Android 7.0+** (minSdk 24), and **iOS 16+ / macOS 13+** with Swift
Package Manager.

## Permissions

app_check declares **no permissions** itself, so your app ships only the ones it needs. Add a line
below only if you use that feature. None of them shows a prompt to the user.

| If you use… | Android | iOS | macOS |
|---|---|---|---|
| Update checks, prompts, rules, store versions | `INTERNET` | — | `network.client` |
| Google Play updates | `INTERNET` | | |
| Huawei AppGallery updates | `INTERNET` + Gradle flag | | |
| Is it installed? / Open it | `<queries>` (Android 11+) | `LSApplicationQueriesSchemes` | — |
| Open its store page | — | — | — |
| List apps | `QUERY_ALL_PACKAGES` (optional) | | |
| App info, install origin, previous version, remind later | — | — | — |
| Update rules over plain `http://` | — | ATS exception | ATS exception |

**Internet (Android).** Anything that talks to the network: update rules, store versions, Google
Play and AppGallery updates. Flutter adds this permission to debug builds only, so without it your
release build can't check and fails quietly (a failed check never blocks the user).

```xml
<!-- android/app/src/main/AndroidManifest.xml, inside <manifest> -->
<uses-permission android:name="android.permission.INTERNET"/>
```

**Network client (macOS).** The same network features, in a sandboxed macOS app. Add to both
`macos/Runner/DebugProfile.entitlements` and `macos/Runner/Release.entitlements`:

```xml
<key>com.apple.security.network.client</key>
<true/>
```

**Package visibility (Android 11+).** For `isInstalled`, `areInstalled`, `findApp` and `openApp`.
List every package you check; any package not listed is reported as not installed.

```xml
<!-- android/app/src/main/AndroidManifest.xml, inside <manifest> -->
<queries>
  <package android:name="com.whatsapp"/>
  <package android:name="org.telegram.messenger"/>
</queries>
```

**URL schemes (iOS).** For `isInstalled('whatsapp://')` and opening another app by its scheme. List
each scheme without `://`, at most 50. Any scheme not listed is reported as not installed.

```xml
<!-- ios/Runner/Info.plist -->
<key>LSApplicationQueriesSchemes</key>
<array>
  <string>whatsapp</string>
  <string>tg</string>
</array>
```

**All apps (Android, optional).** `listApps()` returns only the apps visible to yours: those in
`<queries>`, plus a few system ones. To see every app, add `QUERY_ALL_PACKAGES`, but only if your
app qualifies under the
[Google Play policy](https://support.google.com/googleplay/android-developer/answer/10158779);
otherwise Play rejects the release.

```xml
<uses-permission android:name="android.permission.QUERY_ALL_PACKAGES"/>
```

**Huawei AppGallery.** This needs a build flag, not a permission: add `app_check.huawei=true` to
`android/gradle.properties`. The Huawei SDK may merge permissions of its own into your app, so check
your merged manifest before publishing.

**Plain `http://` rules (iOS / macOS).** HTTPS needs nothing. A rules URL on plain HTTP needs an App
Transport Security exception for that domain in `Info.plist`.

## Quick start

**1. Wrap your app.** It checks on launch and when the app comes back to the foreground, then shows
the right prompt:

```dart
MaterialApp(
  navigatorKey: navigatorKey,
  builder: (context, child) => UpdateWatcher(
    navigatorKey: navigatorKey,
    child: child!,
  ),
);
```

**2. (Optional) Add your own rules**, to require an update or roll a release out gradually:

```dart
UpdateWatcher(
  navigatorKey: navigatorKey,
  source: const UpdateSource.auto(
    rules: UpdateSource.url('https://example.com/update_rules.json'),
  ),
  child: child!,
);
```

**3. Or check yourself:**

```dart
final status = await AppCheck.instance.checkForUpdate();
if (status.updateAvailable) {
  await UpdatePrompt.show(context, status: status);
}
```

### Reading the answer

`checkForUpdate()` returns an `UpdateStatus`:

```dart
status.updateAvailable; // true = show a prompt
status.updateRequired;  // true = the app must not be used until updated
status.reason;          // upToDate, mustUpdate, newVersionAvailable, remindLater, offline, …
status.latestVersion;   // e.g. "2.3.1"
status.details;         // which source answered, how long it took, what failed
```

Every other call returns an `AppCheckResult<T>`, which is either a success or a typed failure:

```dart
switch (await AppCheck.instance.stores.latestRelease()) {
  case AppCheckSuccess(:final value): print('The store has ${value.storeVersion}');
  case AppCheckError(failure: NotFoundFailure()): print('Not published yet');
  case AppCheckError(:final failure): print(failure.message);
}
```

## Features

| Group | Features |
|---|---|
| [Updates](#updates) | [UpdateWatcher](#updatewatcher) · [Check for updates](#check-for-updates) · [Prompts](#prompts) · [Update rules](#update-rules) · [Google Play](#google-play) · [Huawei AppGallery](#huawei-appgallery) · [Store versions](#store-versions) |
| [This app](#this-app) | [App info](#app-info) · [Install origin](#install-origin) · [Previous version](#previous-version) |
| [Device apps](#device-apps) | [Is it installed?](#is-it-installed) · [Open it, or its store page](#open-it-or-its-store-page) · [List apps](#list-apps) |
| [Tools](#tools) | [Remind later and ignore](#remind-later-and-ignore) · [Events](#events) · [Preview](#preview) |

---

## Updates

### UpdateWatcher

A widget that checks on launch and on resume and shows one prompt at a time. Required updates
cannot be dismissed. Google Play background downloads show a progress banner.

```dart
UpdateWatcher(navigatorKey: navigatorKey, style: PromptStyle.sheet, child: child!)
```

Android ✅ iOS ✅ macOS ✅ Web ✅ Windows ✅ Linux ✅

### Check for updates

`checkForUpdate()` asks each source in turn until one answers:

1. your [update rules](#update-rules)
2. the store the app came from: [Google Play](#google-play) or [AppGallery](#huawei-appgallery)
3. the [store version](#store-versions)

The whole check has one timeout. Checks that run at the same time share one request, and answers
are cached for 10 minutes.

```dart
final status = await AppCheck.instance.checkForUpdate(
  options: const CheckOptions(skipCache: true),
);
```

Pick one source with `UpdateSource.url`, `.asset`, `.json`, `.rulesLoader`, `.store`, `.googlePlay`,
`.appGallery` or `.callback` (your own check).

Android ✅ iOS ✅ macOS ✅ Web ✅ Windows ✅ Linux ✅

### Prompts

There are four styles:

- `dialog` (Material, or Cupertino with `adaptive: true`)
- `sheet`
- `fullScreen`
- `banner` (doesn't block the app; required updates use full screen instead)

Built-in texts cover English, Arabic (right-to-left), Hindi, French, Spanish, German, Russian and
Chinese.

```dart
await UpdatePrompt.show(
  context,
  status: status,
  style: PromptStyle.dialog,
  options: const PromptOptions(adaptive: true, allowIgnoreVersion: true),
);
```

Change texts, colors or whole widgets with `PromptTheme(texts:, dialogBuilder:, sheetBuilder:, …)`.

Android ✅ iOS ✅ macOS ✅ Web ✅ Windows ✅ Linux ✅

### Update rules

A JSON file you host decides who should update:

```json
{
  "rules_version": 1,
  "platforms": {
    "android": {
      "minimum_version": "2.0.0",
      "latest_version": "2.3.1",
      "blocked_versions": ["2.1.0", "1.*"],
      "rollout_percent": 25,
      "release_notes": { "en": "Faster transfers", "ar": "تحويلات أسرع" },
      "remind_every_hours": 24
    },
    "android:huawei": { "latest_version": "2.3.0", "store": "appGallery" },
    "ios": { "store_id": "123456789", "latest_version": "2.3.1" }
  }
}
```

Every key is optional:

| Key | Meaning |
|---|---|
| `minimum_version`, `minimum_build` | Below this, the user **must** update |
| `latest_version`, `latest_build` | Below this, an **optional** update is offered |
| `blocked_versions`, `blocked_builds` | These versions must update now (`"1.*"` matches a prefix) |
| `rollout_percent` | 0–100: share of installs that see the optional update |
| `minimum_os` | Devices below this OS version can't install it, so they get no prompt |
| `release_notes` | A string, or `{ "en": "…", "ar": "…" }` |
| `available_from`, `available_until` | ISO-8601 time window |
| `countries` | ISO country codes; empty means everywhere |
| `remind_every_hours` | Minimum gap between two optional prompts |
| `store`, `store_url`, `store_id`, `app_id` | Where to send the user |

A block such as `android:huawei` replaces `android` when `CheckOptions(flavor: 'huawei')` is set.
Rules can come from a URL, an asset, a string, or your own loader (Firebase Remote Config, your
API, …):

```dart
UpdateSource.url('https://…')       UpdateSource.asset('assets/update_rules.json')
UpdateSource.json(jsonString)       UpdateSource.rulesLoader('firebase', loadMyRules)
```

To accept only signed rules (Ed25519), set
`CheckOptions(signatureVerifier: RulesSignatureVerifier(publicKeyBase64: '…'))`.

Android ✅ iOS ✅ macOS ✅ Web ✅ Windows ✅ Linux ✅ · [sample file](example/assets/update_rules.json)

### Google Play

Shows Google Play's own update screen. "Update now" is full screen; a background download lets the
user keep working.

```dart
await AppCheck.instance.installUpdate(status); // "update now" if required, background otherwise
AppCheck.instance.googlePlay.downloadProgress.listen((d) => print(d.progress));
```

- Lower-level calls: `googlePlay.checkForUpdate()`, `updateNow()`, `downloadInBackground()` and
  `installDownloaded()`.
- `PlayPriorityRules` turns Play's priority and days since release into required or optional.
- If the user leaves an "update now" flow, it resumes when the app returns to the foreground.

Android ✅ (apps installed from Google Play)

### Huawei AppGallery

Asks AppGallery through HMS Core, and can show AppGallery's own update dialog. It is **off by
default**, so apps that don't ship on AppGallery never bundle the HMS SDK. Turn it on with one line
in `android/gradle.properties`:

```properties
app_check.huawei=true
```

Then `checkForUpdate()` uses AppGallery for apps installed from AppGallery, and `installUpdate()`
shows AppGallery's dialog. You can also call it directly:

```dart
if (await AppCheck.instance.appGallery.isAvailable()) {
  final update = (await AppCheck.instance.appGallery.checkForUpdate()).valueOrNull;
  if (update?.isAvailable ?? false) await AppCheck.instance.appGallery.showUpdateDialog();
}
```

Your app also needs the usual AppGallery Connect setup (`agconnect-services.json`).

Android ✅ (devices with HMS Core)

### Store versions

Reads the version published in a store.

```dart
final r = await AppCheck.instance.stores.latestRelease(locale: 'ar-AE');
r.valueOrNull?.isNewer; // store version > installed version
```

| Store | Status |
|---|---|
| App Store, Mac App Store | ✅ `ar` means Argentina, `ar-AE` means UAE |
| RuStore | ✅ |
| AppGallery | ✅ with [Huawei support](#huawei-appgallery) on, for the running app |
| Google Play | ⚠️ Play's web pages no longer show the version. Use [Google Play](#google-play) or [update rules](#update-rules). |
| ApkPure | `@experimental` |
| Your own | Implement `StoreProvider` and call `AppCheck.instance.addStore(...)` |

Android ✅ iOS ✅ macOS ✅ Web ✅ Windows ✅ Linux ✅

---

## This app

### App info

The name, id, version and build of the running app.

```dart
final info = (await AppCheck.instance.appInfo()).valueOrNull;
print('${info?.version}+${info?.buildNumber}');
```

Android ✅ iOS ✅ macOS ✅ Web ✅ (`version.json`) Windows ✅ (exe resources) Linux ✅ (`version.json`)

### Install origin

Where the app was installed from:

- **Android:** Google Play, AppGallery, Galaxy Store, RuStore, Amazon, Xiaomi, OPPO, vivo, ApkPure or
  sideload
- **Apple:** App Store, TestFlight, debug or simulator

```dart
final origin = (await AppCheck.instance.installOrigin()).valueOrNull?.source;
if (origin == InstallSource.huaweiAppGallery) { /* … */ }
```

Android ✅ iOS ✅ macOS ✅

### Previous version

On the first launch after an update, returns the version the user had before. Use it for "What's
new" screens and data migrations.

```dart
final previous = await AppCheck.instance.previousVersionAfterUpdate(); // "1.4.0+12", or null
```

Android ✅ iOS ✅ macOS ✅ Web ✅ Windows ✅ Linux ✅

---

## Device apps

### Is it installed?

On Android you check a package name. On iOS and macOS you check a URL scheme.

```dart
await AppCheck.instance.deviceApps.isInstalled('com.whatsapp'); // Android
await AppCheck.instance.deviceApps.isInstalled('whatsapp://');  // iOS / macOS
await AppCheck.instance.deviceApps.areInstalled(['com.whatsapp', 'org.telegram.messenger']);
```

`findApp(id)` also returns its details. On Android these include the version, installer, install
and update time, and target SDK.

Android ✅ iOS ✅ macOS ✅

### Open it, or its store page

```dart
await AppCheck.instance.deviceApps.openApp('com.whatsapp');
await AppCheck.instance.deviceApps.openOrShowInStore('com.whatsapp', store: StoreType.googlePlay);
```

Android ✅ iOS ✅ macOS ✅

### List apps

Every app visible to yours, optionally with icons.

```dart
final apps = (await AppCheck.instance.deviceApps.listApps(withIcons: true)).getOrElse((_) => []);
```

Android ✅

---

## Tools

### Remind later and ignore

These apply to optional updates only. Required updates are always shown.

```dart
await AppCheck.instance.remindLater(const Duration(days: 3));
await AppCheck.instance.ignoreVersion('2.3.1');
await AppCheck.instance.cancelRemindLater(); // clears both
```

### Events

A stream for analytics: check completed, prompt shown, update accepted or declined, remind later,
version ignored, failures and download progress. Events contain no personal data.

```dart
AppCheck.instance.events.listen((e) => analytics.log(e.runtimeType.toString()));
```

### Preview

See any prompt without publishing a release:

```dart
AppCheck.instance.previewUpdate(const UpdateStatus(
  updateAvailable: true,
  updateRequired: true,
  reason: StatusReason.mustUpdate,
));
```

In Android debug builds, try Google Play's whole update flow without uploading:

```dart
await AppCheck.instance.googlePlay.simulate(const PlaySimulation(availableVersionCode: 99));
```

---

## Platform setup

Permissions are covered in [Permissions](#permissions). Apart from those:

| Feature | What to add |
|---|---|
| Huawei AppGallery | `app_check.huawei=true` in `android/gradle.properties` |
| iOS / macOS | Swift Package Manager enabled (the default). CocoaPods is not supported. |

### Platform support

| | Android | iOS | macOS | Web | Windows | Linux |
|---|:-:|:-:|:-:|:-:|:-:|:-:|
| Minimum | 7.0 | 16.0 | 13.0 | — | 10 | — |
| Update checks, rules, prompts | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Store versions | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Google Play updates | ✅ | | | | | |
| Huawei AppGallery updates | ✅ | | | | | |
| App info | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Install origin, device apps | ✅ | ✅ | ✅ | | | |

## Testing your app

Swap in fakes in your widget and unit tests:

```dart
import 'package:app_check/app_check.dart';
import 'package:app_check/testing.dart';

setUp(() {
  AppCheck.instance = AppCheck(
    platform: FakeAppCheckPlatform(),
    keyValueStore: InMemoryKeyValueStore(),
  );
});
```

`testing.dart` also provides `FakeStoreProvider` and `FakeClock`.

## Example app

[`example/`](example) has one screen per feature group and a sample
[rules file](example/assets/update_rules.json).

```sh
cd example
flutter run
```

## Good to know

- **A failed check doesn't block anyone.** If every source fails (offline, store down), the app
  keeps working.
- **Except required updates.** Once a required update has been seen, it is remembered, so offline
  launches stay blocked until the app is updated or an online check clears it. Turn this off with
  `CheckOptions(rememberRequiredUpdates: false)`.
- **Google Play's web pages don't show versions any more.** On Android, use update rules or Google
  Play updates.
- **Private.** No data is collected. URL query strings are removed from logs. Gradual rollout uses a
  random id stored on the device. The package declares no permissions; see [Permissions](#permissions).

## More

- [CHANGELOG.md](CHANGELOG.md)
- [CONTRIBUTING.md](CONTRIBUTING.md)

## License

MIT. See [LICENSE](LICENSE).
