# Developing APX Flight Manager

Repository layout, tests, code generation and firmware workarounds. Moved from the top-level README.

## Repository layout

| Path | What |
|---|---|
| `apps/flight_manager` | The Flutter application (Windows, Linux, Android, iOS, macOS) |
| `packages/apx_mavlink` | MAVLink v2 codec (generated messages, framing, parser) |
| `packages/apx_link` | UDP, TCP and serial transports |
| `packages/apx_vehicle` | Vehicle session, telemetry, commands, parameters, mission transfer, firmware profile |
| `packages/apx_mission` | Mission planning: APX command catalogue, payloads, survey/corridor/orbit patterns, compiler, validator, plan files, resume |
| `packages/apx_geo` | Geodesy, map providers, tile cache and local tile server, Shapefile / GeoJSON / GeoTIFF / image overlays |
| `tool/mavlink_gen` | Generates `apx_mavlink` from the MAVLink XML in `tool/mavlink_gen/definitions` |
| `tool/param_meta_gen` | Generates parameter metadata (range, default, description) from APX's `param_manager.cpp` |
| `tool/fixtures` | Test fixture generators (pymavlink frames; GeoTIFF/Shapefile/image fixtures via pyproj, pyshp, Pillow) |

The repository is a Dart pub workspace: one `flutter pub get` at the root resolves
the app and every package.

## 12. Tests

```bash
cd packages/apx_mavlink && dart test     # codec: firmware CRC table + pymavlink byte‑exact
cd packages/apx_link    && dart test     # transports
cd packages/apx_vehicle && dart test     # services + real APX SITL (tag: sitl)
cd packages/apx_geo     && dart test     # projections, China datums, overlays (±1 px at z19), tile cache/server
cd packages/apx_mission && dart test     # patterns, compiler, validator, files, resume + a mission flown in SITL (tag: sitl)
cd apps/flight_manager  && flutter test  # widgets, maps/overlays, Plan and Vehicle flows, video, Fly view against real SITL (tag: sitl)
```

The video tests in `apps/flight_manager/test/video/` run anywhere except those tagged `media`,
which stream through the real libmpv/FFmpeg engine with `ffmpeg` as the camera (RTP H.264/H.265,
MPEG‑TS, reconnect, refused RTSP, recording checked with `ffprobe`). They skip when libmpv or
ffmpeg is missing:
```bash
flutter test --tags media test/video/                       # needs libmpv + ffmpeg (libx264/libx265)
VIDEO_TEST_RTSP_URL=rtsp://127.0.0.1:8554/live \
  flutter test --tags media test/video/ --plain-name 'RTSP server'   # optional: against a live RTSP server
```

The `sitl` tests start `apx_flight_controller` and the physics runner from
`$APX_ROOT/build/sitl` (default `../apx`) on free ports, and skip if SITL isn't built.
To build SITL in the firmware repository: `cmake --preset sitl && cmake --build build/sitl -j$(nproc)`.

## 13. Regenerating generated code and fixtures

```bash
dart run tool/mavlink_gen/bin/generate.dart
dart format -l 120 packages/apx_mavlink/lib/src/generated
python3 tool/fixtures/make_pymavlink_fixtures.py   # needs pymavlink
python3 tool/fixtures/make_geo_fixtures.py         # needs pyproj pyshp Pillow numpy eviltransform
dart run tool/param_meta_gen/bin/generate.dart     # after APX changes its parameter table (APX_ROOT or ../apx)
```

## 14. Firmware workarounds

GCS workarounds for known APX firmware gaps are tagged `TODO(APX-FW-n)`, where `n`
is the item in `docs/02_ARCHITECTURE.md` §13:

```bash
grep -rn "TODO(APX-FW-" packages apps
```
