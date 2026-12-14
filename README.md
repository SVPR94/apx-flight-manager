# APX Flight Manager

[![License](https://img.shields.io/badge/License-CC_BY--NC_4.0-lightgrey.svg)](LICENSE)
[![Flutter](https://img.shields.io/badge/Flutter-3.47-blue.svg)]()
[![Platforms](https://img.shields.io/badge/Platforms-Linux_%7C_Windows_%7C_Android-green.svg)]()
[![Protocol](https://img.shields.io/badge/MAVLink-v2-brightgreen.svg)]()

**APX Flight Manager** is the ground control station for the
**[APX flight controller](https://github.com/SVPR94/apx-firmware)**. It is a Flutter/Dart
application for Linux, Windows and Android tablets (iOS and macOS are configured but untested),
built for agricultural spraying drones: fly, plan field surveys, set up the sprayer and other
payloads, tune parameters, and watch live video.

![APX Flight Manager Fly view connected to the APX SITL hexacopter flying a spray mission in AUTO](docs/images/flight_manager_fly_hex_auto.png)

*Fly view connected to the APX SITL hexacopter (`hex_x`) flying a spray survey in AUTO: status
bar, mission progress, planned route (orange) and flown track (blue), instruments, and the
Return/Land/Brake actions.*

---

## Contents

1. [Features](#features)
2. [Screenshots](#screenshots)
3. [Environment setup](#environment-setup)
4. [Build and run](#build-and-run)
5. [Try it with the APX simulator](#try-it-with-the-apx-simulator)
6. [Documentation](#documentation)
7. [Repository layout](#repository-layout)
8. [License](#license)

---

## Features

| Area | What you get |
|---|---|
| **Fly** | Map with the vehicle, mission and flown track; status bar (mode, arming, link quality, GPS, battery, flight time); attitude/speed/altitude instruments; slide-to-arm, take-off, Return/Land/Brake; long-press to fly to a point in Guided |
| **Plan** | Waypoints with altitude, speed, corner radius, heading and payload actions; **Survey** (field coverage with swath spacing), **Corridor** and **Orbit** patterns; validation; upload with read-back, download, resume an interrupted mission; `.apxplan`, `.plan` and `.waypoints` files |
| **Vehicle** | Payloads (sprayer, spreader/seeder, servo/relay, gimbal) with test buttons; sprayer, navigation, landing/return, battery/failsafe, frame/motor, tuning and flight-mode parameters in plain units; full parameter list with search and file save/apply |
| **Maps** | OpenStreetMap, OpenTopoMap, Esri, Google, Azure, Mapbox, MapTiler, Tianditu, Gaode, Baidu; offline tile cache, MBTiles and tile folders, custom XYZ/WMS; tile sharing on the LAN |
| **Overlays** | GeoTIFF, georeferenced PNG/JPG (or placed by hand), Shapefile and GeoJSON field boundaries |
| **Video** | RTSP/UDP/RTP streams (H.264/H.265, MPEG-TS) via libmpv; map/video swap, full screen, recording and snapshots |
| **Link** | TCP, UDP (listen or host) and serial; transport statistics and what the connected firmware supports |

---

## Screenshots

| | |
|---|---|
| ![Plan view: spray survey downloaded from the vehicle, sprayer action selected](docs/images/flight_manager_plan_spray_mission.png) | ![Gazebo: the same hexacopter spraying over the field](docs/images/gazebo_hex_spraying.png) |
| *Plan: a spray survey read back from the vehicle; green legs are flown with the sprayer on* | *The same flight in Gazebo: APX SITL `hex_x` spraying* |

![Vehicle → Sprayer: pump rate, minimum pump, spray speed threshold, PWM and output channels](docs/images/flight_manager_vehicle_sprayer.png)

*Vehicle → Sprayer: the pump runs in proportion to ground speed while spraying.*

![APX SITL in Gazebo and APX Flight Manager side by side during the spray mission](docs/images/hex_spray_sitl_with_flight_manager.png)

*Simulation and ground station together: Gazebo (left) and APX Flight Manager (right).*

---

## Download

Windows 10/11 (x64): download `apx-flight-manager-<version>-windows-x64.zip` from
[Releases](https://github.com/SVPR94/apx-flight-manager/releases/latest), unzip it anywhere and run
`apx_flight_manager.exe`. Nothing else to install; the Visual C++ runtime is included. Check the
download against the `.sha256` file next to it.

Android 14+ (arm64, **beta**): download `apx-flight-manager-<version>-android-arm64.apk` from the
[Releases](https://github.com/SVPR94/apx-flight-manager/releases) page (marked *Pre-release*),
open it on the phone and allow installing from that source. Not yet flight-tested: see
[docs/ANDROID.md](docs/ANDROID.md) for what works and what is missing.

## Environment setup

**Scripted setup** (pinned Flutter in `.tools/`, gitignored; each step is skipped when already done):

```bash
tool/setup_linux_env.sh --build          # Ubuntu 22.04+: apt packages, Flutter, pub get, release build
```

```bat
tool\setup_windows_env.cmd -Build        :: Windows 10/11: Git, NuGet, Flutter, VS 2022 C++ Build Tools,
                                         :: Developer Mode + long paths, pub get, release .exe
```

On Windows, installing the Visual Studio Build Tools and turning on Developer Mode and Win32 long
paths need administrator rights: the script asks Windows for approval only for what is missing
(`-SkipAdmin` never asks). The manual steps follow.

**1. Flutter 3.47 stable** (includes Dart 3.13): <https://docs.flutter.dev/get-started/install>, or on Linux:

```bash
mkdir -p ~/development && cd ~/development
curl -fLO https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.47.9-stable.tar.xz
tar -xf flutter_linux_3.47.9-stable.tar.xz
export PATH=$HOME/development/flutter/bin:$PATH   # add to ~/.bashrc
```

**2. Platform tools**

| Platform | Install |
|---|---|
| Linux (Ubuntu 22.04+) | `sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libstdc++-12-dev libmpv-dev libepoxy-dev` |
| Windows 10/11 | Visual Studio 2022 with *Desktop development with C++*, Git for Windows, and **Developer Mode** turned on |
| Android | `tool/setup_android_env.sh` (JDK 21, minimal SDK + NDK, no Android Studio needed); Android 14+ arm64 only, see [docs/ANDROID.md](docs/ANDROID.md) |

`libmpv-dev` is the video engine; the Linux build fails at CMake without it.

**3. Dependencies** (one `pub get` at the root resolves the app and every package):

```bash
cd APX_Flight_Manager
flutter pub get
flutter doctor        # shows what this machine can build
```

Full per-platform notes (macOS, iOS, signing, permissions, firewall, video libraries):
[docs/BUILD_AND_INSTALL.md](docs/BUILD_AND_INSTALL.md).

---

## Build and run

All app commands run from `apps/flight_manager`.

```bash
cd apps/flight_manager

# Run in debug (hot reload)
flutter run -d linux          # or: -d windows, or an Android device id from `flutter devices`

# Release builds
flutter build linux --release      # build/linux/x64/release/bundle/apx_flight_manager
flutter build windows --release    # build\windows\x64\runner\Release\apx_flight_manager.exe
flutter build apk --release --target-platform android-arm64   # build/app/outputs/flutter-apk/app-release.apk
```

Ship the whole `bundle` (Linux) or `Release` (Windows) folder. On Linux, add yourself to the
`dialout` group for USB serial links: `sudo usermod -aG dialout $USER`.

**Tests**

```bash
cd apps/flight_manager && flutter test     # app: widgets, maps, Plan/Vehicle flows, video
cd packages/apx_vehicle && dart test       # each package has its own tests
```

Tests tagged `sitl` fly against a real APX SITL build (`../apx/build/sitl`) and skip when it is
missing. All test commands: [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md#12-tests).

---

## Try it with the APX simulator

In the [APX firmware](https://github.com/SVPR94/apx-firmware) repository:

```bash
cmake --preset sitl && cmake --build build/sitl -j$(nproc)
python3 sitl/sim_vehicle.py --vehicle hex_x --sim gazebo     # or: --vehicle quad_x --sim builtin
```

On Windows: `tools\setup_windows_env.cmd -NativeSimulator` once, then
`tools\run_sitl_windows.cmd -Native` (built-in physics; Gazebo needs WSL2, see the firmware README).

In APX Flight Manager, the connect form on the Fly view: **TCP** → host `127.0.0.1`, port `5760`
→ **Connect**. (UDP listen on `14550` also works, as long as nothing else is listening there.)
Then plan a survey in **Plan**, turn the sprayer on for the passes, **Upload**, and start it from
the Fly view.

More on connecting, planning, vehicle setup and maps: [docs/USER_GUIDE.md](docs/USER_GUIDE.md).

---

## Documentation

| Topic | Document |
|---|---|
| Install and build on every platform | [docs/BUILD_AND_INSTALL.md](docs/BUILD_AND_INSTALL.md) |
| Android: setup, feature status, missing functionality, native libraries | [docs/ANDROID.md](docs/ANDROID.md) |
| Using the app: connect, Plan, Vehicle, maps and overlays | [docs/USER_GUIDE.md](docs/USER_GUIDE.md) |
| Video streaming, recording, codecs, troubleshooting | [docs/VIDEO.md](docs/VIDEO.md) |
| Repository layout, tests, code generation, firmware workarounds | [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) |
| What the app supports for each APX capability | [docs/01_APX_CAPABILITY_MATRIX.md](docs/01_APX_CAPABILITY_MATRIX.md) |
| Architecture | [docs/02_ARCHITECTURE.md](docs/02_ARCHITECTURE.md) |
| UI concept | [docs/03_UI_CONCEPT.md](docs/03_UI_CONCEPT.md) |

---

## Android status

Android 14+ phones and tablets (arm64; reference device Galaxy S24 Ultra). Everything in
[Features](#features) works except:

| Missing or limited on Android | Why / workaround |
|---|---|
| Tile folders as a map source | The folder picker gives a `content://` tree; use an MBTiles file |
| Auto-found sidecar files (world files, Shapefile `.dbf`/`.prj`) | Multi-select the Shapefile parts or pick a `.zip`; place images by hand |
| Link while the app is in the background | No foreground service yet; the screen stays on while the app is open |
| Alert chimes | Linux only; Android speaks alerts without the chime |
| Choosing a recording folder | Recordings go to the Gallery |
| Bluetooth radios, SITL on the phone | Not implemented; run SITL on a PC and connect over Wi-Fi |

Android runs full-screen landscape (either way up) by default, like other ground control apps;
Settings → General → **Screen orientation** (Android only) switches to portrait, which uses a
compact layout (bottom navigation, stacked Fly panels, Plan as a bottom sheet). Settings →
General → **UI scale** shrinks or grows panels and text while the map keeps its size. USB-OTG serial (APX USB, SiK/RFD radios) is
supported. Details and the per-feature table:
[docs/ANDROID.md](docs/ANDROID.md).

---

## Repository layout

| Path | What |
|---|---|
| `apps/flight_manager` | The Flutter application |
| `packages/apx_mavlink` | MAVLink v2 codec |
| `packages/apx_link` | UDP, TCP and serial transports |
| `packages/apx_vehicle` | Vehicle session, telemetry, commands, parameters, mission transfer |
| `packages/apx_mission` | Mission planning: patterns, compiler, validator, plan files |
| `packages/apx_geo` | Geodesy, map providers, tile cache, overlays |
| `tool/` | Code generators (MAVLink, parameter metadata) and test fixtures |
| `docs/` | Documentation; screenshots in `docs/images/` |

---

## License

Released under the **Creative Commons Attribution-NonCommercial 4.0 International** license
(CC BY-NC 4.0). See [LICENSE](LICENSE).
