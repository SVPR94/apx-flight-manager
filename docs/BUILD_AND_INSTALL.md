# Building and installing APX Flight Manager

Per-platform prerequisites, run and release-build steps. Moved from the top-level README; the short version is in the [README](../README.md#build-and-run).

## Platform status

| Platform | Status |
|---|---|
| Linux (x64) | Primary development platform; release build verified (Ubuntu 22.04, Flutter 3.47.9) |
| Windows 10/11 (x64) | Primary target; project configured, build on a Windows PC |
| Android 14+ (arm64 phones and tablets) | Beta; release APK verified on a Galaxy S24 Ultra (`tool/setup_android_env.sh`, see [ANDROID.md](ANDROID.md)) |
| iOS (iPad/iPhone) | Target; project configured (`ios/`), needs a Mac with Xcode |
| macOS | Optional; project configured, untested (no test hardware) |

Video streaming has its own per-platform status in [Video → What has been verified](VIDEO.md#119-what-has-been-verified).

---

## 1. Common setup (all platforms)

1. Install **Flutter 3.47 stable** (includes Dart 3.13):
   https://docs.flutter.dev/get-started/install — or on Linux:
   ```bash
   mkdir -p ~/development && cd ~/development
   curl -fLO https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.47.9-stable.tar.xz
   tar -xf flutter_linux_3.47.9-stable.tar.xz
   export PATH=$HOME/development/flutter/bin:$PATH   # add to ~/.bashrc
   ```
2. Get the code's dependencies from the repository root:
   ```bash
   cd APX_Flight_Manager
   flutter pub get
   ```
3. Check what your machine can build:
   ```bash
   flutter doctor
   ```

All app commands below run from `apps/flight_manager`.

---

## 2. Linux (Ubuntu 22.04 or newer)

**Prerequisites**
```bash
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libstdc++-12-dev \
                 libmpv-dev libepoxy-dev
```
`libmpv-dev` is the video engine ([VIDEO.md](VIDEO.md)); without it the Linux build fails at CMake. Users of the
release bundle need the runtime library only (`libmpv1` on Ubuntu 22.04, `libmpv2` on 24.04).
The first build also downloads mimalloc (media_kit's allocator) from GitHub, so it needs internet.

**Run (debug, hot reload)**
```bash
cd apps/flight_manager
flutter run -d linux
```

**Build a release**
```bash
flutter build linux --release
```
Output: `apps/flight_manager/build/linux/x64/release/bundle/`. Ship the whole
`bundle` folder; start it with `./apx_flight_manager`.

**Serial / USB access** (for USB‑connected flight controllers and telemetry radios,
once the serial connection lands in the app): add your user to the `dialout` group,
then log out and back in.
```bash
sudo usermod -aG dialout $USER
```

---

## 3. Windows 10 / 11 (x64)

**Scripted setup and build** (from the repository root):
```bat
tool\setup_windows_env.cmd           :: environment only
tool\setup_windows_env.cmd -Build    :: environment + release .exe (verified at the end)
```
It installs what is missing: portable Git, `nuget.exe` and the pinned Flutter into `.tools\` (gitignored),
Visual Studio 2022 Build Tools with the C++ desktop workload, Developer Mode and Win32 long paths.
The last three need administrator rights, so Windows asks for approval (once for the VS install,
once for both settings); `-SkipAdmin` reports them instead. Flutter and Git are added to the user PATH (`-NoPersist` skips that; then call
`.tools\env.cmd` or dot-source `.tools\env.ps1` in each shell).

**Prerequisites** (what the script installs, for a manual setup)
- Flutter SDK (unzip the Windows release, add `flutter\bin` to `PATH`).
- **Visual Studio 2022** (Community is fine) with the **"Desktop development with C++"**
  workload. Visual Studio Code is not enough.
- Git for Windows.
- `nuget.exe` on `PATH` (the `flutter_tts` plugin's Windows build fetches C++/WinRT with it;
  <https://www.nuget.org/downloads>).
- Turn on **Developer Mode** (Settings → System → For developers). Flutter plugins
  need symlink support.
- Turn on **Win32 long paths** (`HKLM\SYSTEM\CurrentControlSet\Control\FileSystem`,
  `LongPathsEnabled` = 1). The `media_kit` plugin's MSBuild logs exceed 260 characters,
  and the build fails with `MSB3491 ... exceeds the OS max path limit` without it.

**Run**
```powershell
cd apps\flight_manager
flutter run -d windows
```

**Build a release**
```powershell
flutter build windows --release
```
Output: `apps\flight_manager\build\windows\x64\runner\Release\`. Ship the whole
`Release` folder; start `apx_flight_manager.exe`.

**Package a release** (zip for a GitHub release):
```bat
tool\package_windows.cmd            :: or: tool\package_windows.cmd -Build
```
Writes `dist\apx-flight-manager-<version>-windows-x64.zip` (the `Release` folder plus the Visual C++
runtime DLLs and LICENSE, in one top-level folder) and a `.sha256` file. `<version>` comes from
`apps/flight_manager/pubspec.yaml`. Attach both files to the GitHub release for tag `v<version>`.

**Firewall**: on the first UDP connection Windows asks whether to allow network
access. Allow it on private networks, or the app won't receive telemetry on UDP 14550
(or video on UDP 5600).

**Video**: the first build downloads the libmpv/FFmpeg DLLs (`mpv-dev-x86_64-20230924`) and
ANGLE from GitHub (~35 MB, cached in the build folder), so it needs internet. They are copied
into `Release\` automatically — ship the whole folder.

---

## 4. Android (tablets)

**Prerequisites**
- Android Studio (or the Android command‑line tools) with an Android SDK platform and
  build tools installed.
- `ANDROID_HOME` pointing at the SDK, and the licences accepted:
  ```bash
  flutter doctor --android-licenses
  ```
- A tablet with **USB debugging** on (Settings → About → tap *Build number* 7 times →
  Developer options → USB debugging), or an emulator.

**Run**
```bash
cd apps/flight_manager
flutter devices                 # find the device id
flutter run -d <device-id>
```

**Build**
```bash
flutter build apk --release --target-platform android-arm64   # side‑loadable APK
flutter build appbundle --release      # for Google Play
```
Output: `build/app/outputs/flutter-apk/app-release.apk` (APK) and
`build/app/outputs/bundle/release/app-release.aab` (bundle).

> Release builds are signed with the key named in `android/key.properties`
> (`tool/android/make_release_key.sh` creates it, outside git), or with the debug key when that
> file is missing. `tool/android/package_android.sh` builds the signed APK for a GitHub release:
> see [ANDROID.md](ANDROID.md) section 2.

The app requests the `INTERNET` permission for UDP/TCP vehicle links and video. USB‑OTG serial
(APX USB CDC, FTDI, CP210x, CH34x, PL2303) uses `usb-serial-for-android`, vendored from source;
Android asks for USB access on the first connect.

**Android 14+ only, arm64 only.** `tool/setup_android_env.sh` sets up JDK 21 and a minimal SDK/NDK
without Android Studio. Feature status and what is missing on Android: [ANDROID.md](ANDROID.md).

**Video**: the build downloads libmpv for each ABI (`libmpv-android-video-build` v1.1.7) from
GitHub on the first build; each ABI adds roughly 25–30 MB to a universal APK — use
`flutter build apk --split-per-abi` (or an app bundle) to ship one ABI per device.
Saving recordings to the gallery needs no storage permission on Android 14+.

---

## 5. macOS (optional, untested)

**Prerequisites**: Xcode (with command‑line tools) and CocoaPods
(`sudo gem install cocoapods` or `brew install cocoapods`).

```bash
cd apps/flight_manager
flutter run -d macos
flutter build macos --release
```
Output: `build/macos/Build/Products/Release/APX Flight Manager.app`. Network client
and server entitlements are already set so vehicle links work inside the macOS sandbox;
`files.user-selected.read-write` lets you pick a video recording folder.

---

## 6. iOS / iPadOS (needs a Mac)

**Prerequisites**: macOS with Xcode 16+ and CocoaPods, an Apple developer account for
signing, iOS/iPadOS 15 or newer on the device.

```bash
cd apps/flight_manager
flutter pub get
cd ios && pod install && cd ..        # first time; Flutter also runs it on build
open ios/Runner.xcworkspace           # set your Team under Signing & Capabilities once
flutter run -d <device-id>
flutter build ipa --release           # App Store / TestFlight
```

The `ios/` project was generated with `flutter create --platforms=ios` (bundle id
`com.apx.apxFlightManager` — change it to yours). `Info.plist` already contains:

| Key | Why |
|---|---|
| `NSLocalNetworkUsageDescription` | iOS 14+ asks before the app may talk to the vehicle/camera on the LAN (MAVLink, RTSP/UDP video) |
| `NSPhotoLibraryAddUsageDescription` | "Copy to gallery" for recordings and snapshots (add-only access) |
| `UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace` | Recordings appear in the Files app (On My iPad → APX Flight Manager → Video) |

Multicast UDP video on iOS additionally needs Apple's
`com.apple.developer.networking.multicast` entitlement (request it from Apple); unicast UDP
and RTSP need nothing extra.
