# Android

The Android app is the module `LayerbayUI`, which [Skip](https://skip.dev) Fuse compiles as native Swift.
Compose draws the interface.
The Apple apps do not use Skip.

## Build on GitHub

The workflow `Android` builds the APK, starts it on an emulator and takes pictures.
The APK and the pictures are in the artifact `android` of the run.

While the repository is private, the workflow runs on the Mac mini of the owner.
There it only builds the APK for `aarch64`: a macOS guest cannot start an emulator.

## Build on a Mac

1. Install Android Studio. You must accept the licence of the Android SDK yourself.
2. Install Skip: `brew install skiptools/skip/skip`.
3. Install the Swift SDK for Android: `skip android sdk install --version 6.4.4`.
   Skip needs a Swift toolchain of the same version, which is also in `.swift-version`.
4. Run `mise run android:build`.

The APK is in `.artifacts/android`.

A check of the interface without the Android SDK is faster.
It shows if Skip accepts the code, but it does not compile the code for Android:

```sh
BAMBUDDY_ANDROID=1 swift build --scratch-path .build/android --target LayerbayUI
```

## Release on GitHub

The key never goes to GitHub: the virtual machine builds the app, and the computer of the owner signs it.

1. Set `ANDROID_HOME` and have `keytool` of Java in the path.
2. Make the key one time: `scripts/release_android.sh key`.
   It is in `~/.layerbay`. Save the key and its password in a password store too.
   Without this key, nobody can update an installed app.
3. Push the commit and start the build: `gh workflow run android.yml -f build=release`.
4. Sign the result: `scripts/release_android.sh sign RUN`.
   The script stops when the version, the signature or the commit is wrong.
5. Install the APK on an emulator or a phone and start it. The release build removes code that nothing calls,
   so a debug build is no proof.
6. Publish: `scripts/release_android.sh publish NOTES.md`.

The APK is for `aarch64`, which each usual phone has.
Its libraries are compressed and have no symbols.
`Layerbay-VERSION-symbols.zip` in the release has the same libraries with symbols, for a crash report.
The version code is the number of commits, as on Apple.

## Rules

- `BAMBUDDY_ANDROID=1` adds the Skip packages. Without it, SwiftPM does not download them.
- `Android/Package.resolved` holds the versions for Android. The file in the root holds the versions for Apple.
- A view and its properties are not `private`, because Skip cannot see them.
- Code for one platform is in `#if os(Android)` or `#if !os(Android)`.
- The credential is in encrypted storage from `skip-keychain`.
- The APK of CI has a debug signature. `scripts/release_android.sh` signs a release with the key of the owner.

## Rules for the interface

Skip accepts this code and shows no error, but the app then has an empty place, a wrong size or a crash.

- Write the list of platforms, for example `#if os(iOS) || os(Android)`.
  Skip ignores a view or an `@Environment` value in `#if !os(macOS)`. The lint finds this.
- Look for a language with `url(forResource: "Localizable", …, localization:)`.
  Skip does not find the folder `kk.lproj` as a resource.
- Use `question(_:onCancel:)` for the binding of a `confirmationDialog`.
  Skip closes the dialog before it calls the button, so a direct cancel removes the confirmation. The lint finds this.
- Use `wholeArea()` and not `contentShape`.
  Skip has no such modifier, and Android needs none.
- Use `cellGrid` and not `LazyVGrid`.
  Skip draws no grid that has a neighbor in its scroll view.
- Use `readable(480)` and not `frame(maxWidth: 480)` for a column.
  Skip makes the column that wide on a smaller screen too.
- Do not give a value that changes to a section from `MainView`.
  A tab in Skip keeps the values of its first drawing. A section measures its own size with `readsWindow`.
- Give a closure for Compose at most five values. The bridge has no larger closures.
- Use `Icon.bar` in a bar and `Icon.tab` in a tab.
  Skip draws an image in the size of its file.
- Call `AnyDynamicObject` only in a function with `@MainActor`.
  On a different thread, the first call stops the app.
