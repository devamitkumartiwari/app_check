# Contributing

The plugin sits at the repository root, with the example app in `example/`. Run
`flutter pub get` at the root and again in `example/`.

## Before you open a pull request

```sh
dart format lib test example/lib
flutter analyze
flutter test
```

- **Changing the native contract?** Edit `pigeon/messages.dart`, run
  `dart run pigeon --input pigeon/messages.dart`, and commit the generated files.
- **Changing a store provider?** Add a recorded page or response under `test/fixtures/`, then run the
  live canary: `flutter test -t live --run-skipped test/live`.
- **Android native code:** run `./gradlew :appcheck_kit:testDebugUnitTest` from `example/android`.
- **Huawei code** (`android/src/huawei`) only compiles with `appcheck_kit.huawei=true` in
  `example/android/gradle.properties`. Build the example both ways, and keep the stub in
  `android/src/nohuawei` in step with it.
- **iOS / macOS native code:** run the `RunnerTests` target of the example app on a Mac.
- Add a line to `CHANGELOG.md` for every user-visible change.

Windows note: if the pub cache and the repo are on different drives, Kotlin incremental compilation
fails. The example app sets `kotlin.incremental=false` for this reason.

## Rules

- The public API never throws: return an `AppCheckResult` or an `UpdateStatus`.
- No new required setup for existing users. Store-policy-sensitive permissions such as
  `QUERY_ALL_PACKAGES` stay opt-in for the app.
- iOS and macOS stay Swift Package Manager only.
