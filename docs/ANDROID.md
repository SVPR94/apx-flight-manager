# APX Flight Manager on Android

Android support for phones and tablets running **Android 14 (API 34) or newer**, arm64 only.
The reference device is the **Samsung Galaxy S24 Ultra** (Snapdragon 8 Gen 3, 3120×1440,
shipped with Android 14 / One UI 6.1, updated to Android 15 and 16).

| | |
|---|---|
| `minSdk` | 34 (Android 14) |
| `targetSdk` / `compileSdk` | 36 (Android 16), the Flutter 3.47 default |
| ABI | `arm64-v8a` only |
| NDK | 28.2.13676358 (the Flutter default; used by native build hooks) |
| JDK | 21 (Temurin); JDK 22+ is too new for the Android Gradle plugin |

---

## 1. Set up the build machine

```bash
tool/setup_android_env.sh            # JDK 21, Android SDK + NDK, flutter config, pub get
tool/setup_android_env.sh --build    # ... and build the release APK
tool/setup_android_env.sh --udev     # ... and a udev rule so adb sees Samsung phones (sudo)
```

The script installs only what an arm64 phone build needs (no emulator, no system images):
`cmdline-tools`, `platform-tools`, `platforms;android-36`, `build-tools;36.0.0` and
`ndk;28.2.13676358`, into `$ANDROID_HOME` (default `~/Android/Sdk`), about 4 GB with the
Gradle cache. It writes `.tools/android-env.sh` (`JAVA_HOME`, `ANDROID_HOME`, `PATH`) and
sources it from `~/.bashrc` unless `--no-persist` is given.

## 2. Build and run

```bash
source .tools/android-env.sh
cd apps/flight_manager
flutter build apk --release --target-platform android-arm64   # build/app/outputs/flutter-apk/app-release.apk
flutter devices                                                # phone in USB debugging mode
flutter run -d <device-id> --release                          # or --profile to measure performance
adb install -r build/app/outputs/flutter-apk/app-release.apk   # install a built APK
```

**Phone setup:** Settings → About phone → Software information → tap *Build number* 7 times →
Developer options → *USB debugging* on. Accept the "Allow USB debugging" prompt on the phone.

**Signing and release.** Release builds are signed with the key that
`apps/flight_manager/android/key.properties` names; without that file they fall back to the debug
key (fine for testing, not for distributing).

```bash
tool/android/make_release_key.sh       # once: ~/.config/apx-flight-manager/android-release.jks + key.properties
tool/android/package_android.sh --version 0.1.0-beta.1 --build-number 2
# → dist/apx-flight-manager-0.1.0-beta.1-android-arm64.apk + .sha256, signer printed
```

Neither the keystore nor `key.properties` is in git: **back both up**. Every later APK must be
signed with the same key, otherwise phones must uninstall (losing settings and plans) to update.
Raise `--build-number` for each release: Android refuses to install a lower versionCode over a
higher one. An APK built with the debug key (e.g. from `flutter run`) cannot be updated by the
release APK either: uninstall it first.

---

## 3. Port plan

| Phase | Work | Status |
|---|---|---|
| 1. Environment | `tool/setup_android_env.sh`: JDK 21, minimal SDK/NDK, licences, `flutter config` | Done |
| 2. Build | `minSdk 34`, arm64-only, release APK builds (41 MB: libmpv 12, Flutter engine 12, app 11, SQLite 1.7) | Done |
| 3. Port | USB-OTG serial (`usb-serial-for-android` from source + Kotlin bridge); system "Save as" dialog for plans and parameters; keep-screen-on; drop pre-Android-11 storage permissions; hide the tile-folder source | Done, needs on-device testing |
| 4. On-device | Install on the S24 Ultra; TCP/UDP against SITL over Wi-Fi; USB-OTG with an APX board and a SiK radio; video (RTSP, hardware decode); profile frame times | Waiting for the device |
| 5. Performance | Profile-mode frame timing on the Fly view (map + instruments + video); throttle anything that rebuilds above the telemetry rate | After phase 4 |

---

## 4. Feature status on Android

✅ works · ⚠️ works with a limitation · ❌ not available · 🔲 not yet tested on a device

| Area | Feature | Android | Notes |
|---|---|---|---|
| **Link** | TCP, UDP listen, UDP host | ✅ 🔲 | Pure Dart sockets |
| | Serial over USB-OTG | ✅ 🔲 | `UsbSerialBridge.kt` + usb-serial-for-android: CDC-ACM (APX USB), FTDI, CP210x, CH34x, PL2303. Android asks for USB access on first connect; plugging a board in offers to open the app |
| | Bluetooth serial (SPP / BLE radios) | ❌ | Not implemented on any platform |
| | Link kept alive with the app in the background | ⚠️ | No foreground service yet: Android may suspend the link when the app is not on screen. The screen is kept on while the app is open |
| **Fly** | Map, instruments, status bar, arm, take-off, RTL/Land/Brake, Guided | ✅ 🔲 | Pure Flutter |
| **Plan** | Waypoints, Survey, Corridor, Orbit, validation, upload/download | ✅ 🔲 | |
| | Open `.apxplan` / `.plan` / `.waypoints` | ✅ 🔲 | System file picker (the file is copied into the app cache) |
| | Save plan / export | ✅ 🔲 | System "Save as" dialog (`apx/files` in `MainActivity.kt`), any location including Drive and USB storage |
| **Vehicle** | Payloads, parameter pages, full parameter list | ✅ 🔲 | |
| | Save / apply parameter files | ✅ 🔲 | Same "Save as" dialog / file picker |
| **Maps** | Online providers, custom XYZ/WMS, offline tile cache | ✅ 🔲 | Cache uses SQLite (see libraries below) |
| | MBTiles file | ⚠️ | The picker copies the file into the app cache first; a multi-GB MBTiles needs that much free space |
| | Tile folder | ❌ | Android's folder picker returns a `content://` tree, not a filesystem path; the button is hidden on Android. Use MBTiles |
| | Share tiles on the LAN | ⚠️ 🔲 | Works while the app is in the foreground |
| **Overlays** | GeoTIFF, GeoJSON | ✅ 🔲 | |
| | Shapefile | ⚠️ | Pick the `.shp`, `.dbf` and `.prj` together (multi-select), or a `.zip` containing them; sibling files are not found automatically |
| | Georeferenced PNG/JPG | ⚠️ | World files (`.pgw`/`.jgw`) next to the image are not found; place the image by hand or use GeoTIFF |
| **Video** | RTSP/UDP/RTP, H.264/H.265 via libmpv | ✅ 🔲 | Hardware decoding through MediaCodec |
| | Recording, snapshots, save to Gallery | ✅ 🔲 | Recorded in app storage, then copied to the Gallery (`gal`); no storage permission on Android 14+ |
| | Choose recording folder / open folder | ❌ | Desktop only; Android uses the Gallery |
| **Audio** | Spoken alerts | ✅ 🔲 | `flutter_tts` (Android TTS engine) |
| | Alert chimes | ❌ | Linux only (`paplay`); Android speaks the alert without a chime |
| **Simulation** | APX SITL on the phone | ❌ | Not planned. Run SITL on a PC and connect over Wi-Fi (TCP `5760` or UDP `14550`) |
| **Tests** | `sitl`-tagged tests | ❌ | Desktop only |

---

## 5. Native libraries

| Library | Used for | How it gets into the APK | Built from source? |
|---|---|---|---|
| [usb-serial-for-android](https://github.com/mik3y/usb-serial-for-android) v3.10.0 (MIT) | USB-OTG serial drivers | Java sources vendored into `android/third_party/usb-serial-for-android/` by `tool/android/vendor_usb_serial.sh` (pinned tag + commit) and compiled with the app | **Yes** |
| libmpv + FFmpeg ([libmpv-android-video-build](https://github.com/media-kit/libmpv-android-video-build) v1.1.7) | Video | `media_kit_libs_android_video` downloads the prebuilt jars at build time (checked by MD5). Its Gradle download has no retry; `tool/android/prefetch_libmpv.sh` fetches them with curl first (run by `setup_android_env.sh --build`). Only arm64 is packaged | No: building FFmpeg + mpv + dependencies for Android takes hours and several GB; the upstream release is used |
| SQLite (`sqlite3` 3.8.0 build hook) | Tile cache, MBTiles | The package's build hook downloads a prebuilt `libsqlite3.so` for arm64 (checked by hash) | No, but it can be: set `hooks: user_defines: sqlite3: source: …` to compile the amalgamation with the NDK |
| Flutter engine | UI (Impeller on Vulkan) | Flutter SDK | No |

---

## 6. Phone layout and UI scale

**Orientation.** Android runs **landscape** by default, either way up, full screen (system bars
appear on a swipe from the edge), like other ground control apps on a phone or tablet. The manifest
asks for `sensorLandscape`, so there is no portrait flash at launch. Settings → General →
**Screen orientation** switches to portrait (either way up, with the system bars); the choice is
saved and applied at start-up and after full-screen video (`lib/state/screen_orientation.dart`).
The option is shown on Android only: Linux and Windows windows are resized, not rotated.

**Phone or not** is decided by the screen's own size as well as the laid-out size
(`lib/design/layout.dart`): a screen under 600 dp wide is compact, a wide one under 560 dp high is
"short". So an S24 Ultra keeps its phone layout at any UI scale, although at 60 % the app is laid
out in 1387×640 px, more than many tablets.

**Landscape phone** (short): the side dock is kept but tighter (48 dp items, no link badge); on Fly
the map tools run down the left beside the dock, with layers/fence panels opening to their right,
actions at the bottom right and the instruments bottom left; on Plan the two tool groups sit side
by side and the panel is 340 px wide. Everything else uses the tablet/desktop layout.

**Instruments on a phone** (landscape or portrait) use a dense size, about half the area: a 140 px
dial instead of 200, 140 px tapes, thinner strokes and tighter padding. Labels, tick numbers and
the N/E/S/W letters keep their size (the sphere shrinks to leave the letters room); the speed and
altitude readouts drop from 17 to 15 px and shrink further only if a long value would not fit.

**Compact layout** (portrait option):

| Space | Phone (compact) | Tablet / desktop |
|---|---|---|
| Navigation | Bottom bar: Fly, Plan, Vehicle, Link, Settings; link lamp on the Link icon; Exit at the foot of the Settings list | Side dock with Exit and the link lamp |
| Fly | Status chips top left, map tools down the right edge, instruments above full-width actions at the bottom | Status centred, tools and actions in the right column, instruments bottom left |
| Plan | Plan panel as a bottom sheet (45 % of the height); the tools hide/show it; tools, layers and the tool bar stay above it | Panel down the left side |
| Vehicle, Settings | Section list, then the section with a back bar (system Back returns to the list) | List beside the page |
| Link | Cards full width, stacked | Cards side by side |

**UI scale** (Settings → General → UI scale, 60–140 % in 5 % steps, applied on release of the
slider). The app is laid out in `screen ÷ scale` logical pixels and drawn scaled, so below 100 %
panels, text, icons and touch targets shrink and more of the map shows. Map tiles are
counter-scaled (`tileDimension = 256 ÷ scale`), so roads and labels keep their size. Android
starts at **60 %**, the smallest step (an S24 Ultra in landscape is then laid out in 1387×640 px
instead of 832×384); other platforms at 100 %. Raise it in Settings if text is too small.

`test/compact_layout_test.dart` lays out every space and every Settings/Vehicle section on an
S24 Ultra-sized screen with the app's real fonts, and fails on any overflow: landscape
(832×384 dp) at 100 %, 85 % and 60 %, portrait (384×832 dp) at 60 %, 100 % and 120 %. It also
checks that a phone stays a phone at 60 % and that the
orientation option shows only where `orientationOptionProvider` is true (Android).

---

## 7. Keeping the UI light

- arm64-only APK (41 MB). `abiFilters` does not reach libraries that plugins ship in jars, so
  `packaging.jniLibs.excludes` drops the armeabi-v7a/x86/x86_64 copies of libmpv (−27 MB).
- Map tiles at 256 px without retina doubling; tiles off screen are evicted.
- USB reads on the library's I/O thread and writes on a worker thread; only decoded
  bytes cross to Dart.
- Profile on the device with `flutter run --profile` and DevTools → Performance. Target: no
  frame over 8 ms (120 Hz) on the Fly view with the map, instruments and a video PiP.

---

## 8. Device test log

**2026-12-14, Galaxy S24 Ultra (SM-S928B), Android 17 / API 37, One UI 9, release APK**

| Test | Result |
|---|---|
| Install (`adb install --user 0`) | ✅ (the phone has a second profile, user 150; `pm`/`install` need `--user 0`) |
| Cold start | ✅ 0.96 s; Impeller on Vulkan (Adreno) |
| TCP link to APX SITL on the PC, through `adb reverse tcp:5760 tcp:5760` (no Wi-Fi needed) | ✅ 136 msg/s, heartbeat seen by SITL, mode/arming/GPS/battery shown, vehicle on the map; reconnects by itself after a SITL restart |
| Link "loss" readout over TCP | ⚠️ 3.6 % reported on a lossless TCP link: compare with the desktop app |
| Idle CPU, connected, nothing on screen moving | ⚠️ 26–59 % of one core (UI thread ~20 %, raster ~9 %); same order with SITL `--sensor-profile ideal`, so not sensor noise. To profile (`flutter run --profile` + DevTools timeline) |
| Memory | ⚠️ 544 MB PSS, of which 369 MB graphics (GL 242 MB, EGL 108 MB) |
| Portrait layout | ⚠️ → fixed: the UI was laid out for landscape tablets (segments wrapped mid-word, the side rail took ~20 % of the width). Now a compact phone layout, see section 6. Later changed to landscape by default with portrait as an option |
| Landscape layout (default) | ✅ Fly, Plan, Vehicle, Link and Settings checked at 70 % UI scale, connected to SITL. Fixed on the device: dock labels were cut off and list items were pushed right by the camera-cutout inset (the dock now absorbs it and the page beside it has the inset removed); the Plan side panel is 340 dp on a landscape phone |
| Screen orientation option | ✅ Portrait rotates the phone and shows the system bars and the bottom navigation; Landscape returns to full screen |
| USB-OTG serial | 🔲 Needs a flight controller or radio on the phone's USB-C port (adb then over Wi-Fi: `adb tcpip` / Wireless debugging) |
| Video | 🔲 Needs an RTSP/UDP stream |

---

## 9. Build troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Connection timed out` in `media_kit_libs_android_video/android/build.gradle` | GitHub release assets are slow from this network; the plugin downloads without retry | `tool/android/prefetch_libmpv.sh`, then build again |
| SDK install stops making progress | Stalled download | `setup_android_env.sh` kills and retries after 5 minutes without progress; re-running resumes |
| `cannot find symbol BuildConfig` in usb-serial drivers | The vendored library expects its own module `BuildConfig` | `tool/android/vendor_usb_serial.sh` generates a stand-in; re-run it after updating the library |
| Warning: `flutter_tts` applies the Kotlin Gradle Plugin | Plugin not yet migrated to built-in Kotlin | Harmless today; upgrade `flutter_tts` when a migrated release exists |

---

## 10. Known gaps (to do)

- Foreground service so the vehicle link survives the app going to the background.
- Tile folders through the Storage Access Framework (or copying a folder into app storage).
- Sibling-file lookup (world files, Shapefile sidecars) for picked files.
- Bluetooth telemetry radios.
- Idle CPU while connected (26–59 % of one core): widgets rebuild on the 15 Hz frame tick even
  when nothing changed; profile with `flutter run --profile` and move them to state changes.
- Link "sequence loss" of 1–4 % reported on a lossless TCP link: compare with the desktop app.
- Portrait Plan view: the tools column is cut at the sheet edge; the empty sheet is too tall.
