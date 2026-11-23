# Video (camera streaming, recording)

> Moved from the top-level README (it was §11; section numbers are kept so existing references still match).

Live camera video in the Fly view, modelled on APX Flight Manager: a floating video window over
the map, map/video swap, full screen, recording and snapshots. APX does not implement the
MAVLink camera protocol (`VIDEO_STREAM_INFORMATION`), so the stream is configured in
**Settings → Video**, like standard GCS manual RTSP/UDP sources.

## 11.1 Using it

- **Turn it on**: Settings → Video → *Video streaming*, choose the source, enter the URL/port,
  press **Test connection**. With *Connect automatically* on (default) the stream starts with
  the app and restarts when the source settings change.
- **Fly view layouts** — the video button in the map tools (right column) opens the menu:
  *Map only*, *Map + video window* (default), *Video + map window*, *Video only*,
  *Full‑screen video*, *Record*, *Snapshot*, *Start/Stop video*.
- **Video window (picture‑in‑picture)**: tap/click it to swap map and video. Drag it anywhere —
  it settles into the nearest corner. Resize with the grip (bottom‑right) or with two fingers.
  Its header (hover with a mouse; always shown on touch screens) has *Record*, *Swap*,
  *Full screen* and *Hide*. The window floats above the map but below the status rail,
  instruments and action panel, so flight controls are never covered. Position, size and
  layout are remembered.
- **When video fills the view** the right column shows the video tools: back to the map,
  record, snapshot, pause/resume, stop/start, full screen. Instruments and the status rail stay.
- **Full screen**: the OS window goes full screen on desktop (if it isn't already) and the
  system bars hide on phones/tablets; rotation stays free. Controls fade after 3 s — move the
  mouse or tap to show them. Keys: **Esc**/**F** exit, **Space** pause, **R** record,
  **S** snapshot; double‑tap/double‑click exits; Android back exits.
- **Map ↔ video switching never restarts the stream**: one player feeds every view, and the map
  stays mounted (hidden) in *Video only*, so its camera and layers are kept.
- **Status** is drawn on the picture: *Connecting…*, *Reconnecting in N s · attempt n* (with
  *Retry now*), *No video* + reason (with *Retry*), *Paused*, *Video stopped* (with *Start*).
  A red **REC mm:ss** sits under the status rail while recording, in every layout.

## 11.2 Video engine: choice and versions

| Candidate | Why not / why |
|---|---|
| **media_kit (libmpv + FFmpeg)** — *selected* | One engine, same behaviour on Android, iOS, Windows, macOS and Linux. RTSP (TCP/UDP), raw RTP via SDP, MPEG‑TS/UDP, HLS, RTMP, SRT; H.264/H.265 hardware decoding per platform; `stream-record` saves the received stream **without re‑encoding**; Flutter texture output. media_kit is MIT; the prebuilt libmpv/FFmpeg binaries carry their own (L)GPL licences — review the `media-kit/libmpv-*-build` licences before distributing |
| GStreamer (standard video engine) | No maintained Flutter plugin; would need a native texture plugin per platform plus GStreamer SDKs for Android/iOS/Windows — far more build and maintenance work |
| FFmpeg directly | Possible, but decoding, A/V sync, hardware decode and GPU texture upload would all be ours to write per platform; libmpv already does this on top of FFmpeg |
| Qt Multimedia | Not applicable — APX FM is Flutter, not Qt |
| `video_player` (ExoPlayer/AVPlayer) | No Windows/Linux, no RTSP or raw RTP on iOS, no recording |
| fvp / libmdk | Capable, but libmdk is closed source with its own licence terms for commercial use |
| flutter_vlc_player | Android/iOS only |

| Package | Version | What |
|---|---|---|
| `media_kit` | 1.2.6 | Player (libmpv via FFI) |
| `media_kit_video` | 2.0.1 | `Video` widget / texture, native full screen helper |
| `media_kit_libs_video` | 1.0.7 | Per-platform libmpv: Android 1.3.8 (libmpv-android-video-build v1.1.7), iOS/macOS 1.1.4 (libmpv-darwin-build v0.6.0), Windows 1.0.11 (mpv-dev 2023‑09‑24 + ANGLE), Linux 1.2.1 (system `libmpv`) |
| `gal` | 2.3.3 | Copy recordings/snapshots to the Android gallery / iOS Photos |
| `ffi` | 2.x | Free-space check (statvfs / GetDiskFreeSpaceExW) |

Code: `apps/flight_manager/lib/video/` — `video_settings.dart` (settings, validation,
stream endpoints), `video_backend.dart` (engine interface), `media_kit_backend.dart`
(libmpv implementation), `video_manager.dart` (stream state machine, reconnects, recording,
snapshots, test connection, app lifecycle), `video_storage.dart` (folders, free space,
storage limit), `video_layout.dart`, `video_pip.dart`, `video_widgets.dart`,
`video_fullscreen.dart`; the settings page is `lib/shell/video_settings_section.dart`.

## 11.3 Platform setup and permissions

| Platform | Extra setup | Permissions |
|---|---|---|
| Linux | `sudo apt install libmpv-dev` (build), `libmpv1`/`libmpv2` (run) | none |
| Windows | none — libmpv DLLs are downloaded at build time and bundled | firewall prompt for UDP video |
| Android | none — libmpv `.so` per ABI bundled | `INTERNET`; `WRITE_EXTERNAL_STORAGE` ≤ API 29 for gallery copy (asked when first copying) |
| iOS | `pod install` (frameworks downloaded by CocoaPods) | Local Network (asked on first connection), Photos add-only (asked when first copying) |
| macOS | as iOS | sandbox: network client/server, user-selected folders |

If libmpv can't be loaded (e.g. Linux without `libmpv`), the app still runs; the video panel
shows *Video engine unavailable* with the reason.

## 11.4 Sources, protocols and codecs

| Source (Settings → Video) | URL / port | Notes |
|---|---|---|
| RTSP stream | `rtsp://[user:pass@]host[:port]/path`, `rtsps://` | Transport TCP (default, robust over Wi‑Fi/NAT), UDP (lowest latency) or Automatic |
| UDP · RTP H.264 | port (default 5600), optional multicast group | standard "UDP h.264": raw RTP, payload type 96; parameter sets must be sent in-band |
| UDP · RTP H.265 | port | as above, H.265 |
| UDP · MPEG‑TS | port, optional multicast group | e.g. from ffmpeg/encoders sending TS over UDP |
| TCP · MPEG‑TS | `tcp://host:port` | |
| Other URL | `http(s)://…` (HLS, MJPEG), `rtmp(s)://`, `srt://`, `udp://`, `rtp://`, `file://` | anything FFmpeg opens |

Codecs: H.264 and H.265/HEVC (plus MJPEG, MPEG‑2/4, VP8/VP9, AV1 in software).

| Platform | Hardware decoding (Decoder setting) |
|---|---|
| Android | MediaCodec (default), MediaCodec copy-back; H.265 if the SoC supports it |
| iOS / macOS | VideoToolbox (H.264, H.265 on A9+/2017+ Macs) |
| Windows | D3D11VA (default via *Automatic*), DXVA2, NVDEC |
| Linux | VA-API (Intel/AMD), NVDEC, VDPAU — *Automatic* picks one that works (Ubuntu test machine: `vaapi-copy`) |

*Automatic* falls back to software when no hardware decoder accepts the stream; the live
status (Settings → Video, full‑screen top bar) shows which decoder is in use. *Hardware
acceleration* off forces software decoding **and** rendering — use it if the picture is
green/black/corrupt on a particular GPU driver.

## 11.5 Configuring a stream

**RTSP camera** (SIYI, Herelink, IP cameras, companion computers):
1. Source *RTSP stream*, URL e.g. `rtsp://192.168.144.25:8554/main.264`.
2. Transport *TCP* unless the camera only offers UDP.
3. *Test connection* → "Video received in 1.2 s — H264 · 1280×720 · 30 fps · HW decode".

**UDP RTP from a companion computer** (the standard GCS setup), on the companion:
```bash
gst-launch-1.0 v4l2src ! videoconvert ! x264enc tune=zerolatency bitrate=2000 key-int-max=30 \
  ! rtph264pay config-interval=1 pt=96 ! udpsink host=<GCS IP> port=5600
# or with ffmpeg:
ffmpeg -f v4l2 -i /dev/video0 -c:v libx264 -tune zerolatency -g 30 -x264-params repeat-headers=1 \
  -f rtp rtp://<GCS IP>:5600
```
In APX FM: Source *UDP · RTP H.264*, port `5600`. `config-interval=1` / `repeat-headers=1`
(SPS/PPS in every keyframe) is required — the receiver has no SDP from the sender.

**MPEG‑TS over UDP**: `ffmpeg … -f mpegts udp://<GCS IP>:5600?pkt_size=1316`, Source *UDP · MPEG‑TS*.

Other settings:

| Setting | Default | Meaning |
|---|---|---|
| Connect automatically | on | start with the app / after settings changes |
| Reconnect when lost | on | delay (default 2 s) doubles per attempt up to 30 s; *Max attempts* 0 = forever |
| Stream timeout | 10 s | no first frame / no new frame for this long = lost (triggers reconnect) |
| Low latency | on | no buffering, frames shown as decoded (`untimed`, `nobuffer`); off = ~1 s buffer, smoother on bad links |
| Decoder, Hardware acceleration | Automatic, on | see §11.4 |
| Fit | Fit (letterbox) | never distorts; *Fill* crops, *Stretch* distorts |
| Aspect ratio | From stream | override for anamorphic cameras (16:9, 4:3, 21:9, 1:1) |
| Play audio | off | most drone cameras have no audio; off saves decoding |

Settings are saved immediately (`settings.json` in the app data folder, keys `video` and
`videoLayout`) and restored on start. Invalid values are shown next to the field and the
stream is not started until they are fixed.

## 11.6 Recording and snapshots

- **Record** (red dot) is available while video is playing; stop with the same button. The
  received stream is written as is (mpv `stream-record`): no re‑encoding, no quality loss,
  almost no CPU, and resolution/bitrate are whatever the camera sends. (Hence there are no
  resolution/quality settings for recordings — change those on the camera/encoder.)
- **Formats**: MKV (default; survives a crash or power loss), MP4 (default on iOS; needed for
  iOS Photos), MOV. MP4/MOV are finalised when recording stops — the app stops recording
  cleanly on *Exit* and when the desktop window is closed.
- If the stream drops while recording, the file is closed and recording continues in
  `…_part2.mkv` when the stream returns (*REC · waiting for video* meanwhile).
- **Snapshot** (camera icon) saves the current frame as JPEG next to the recordings.
- **Where files go** (Settings → Video → Recording shows the folder, free space and recent files,
  with open/delete; desktop: *Choose folder…*):

  | Platform | Default folder | Access |
  |---|---|---|
  | Windows | `%USERPROFILE%\Videos\APX Flight Manager` | Explorer (*Open folder*) |
  | Linux | XDG videos folder (`~/Videos`)`/APX Flight Manager` | file manager |
  | Android | app's Movies folder (`Android/data/com.apx.apx_flight_manager/files/Movies`) | *Copy to gallery* (default on) → Gallery/Photos, album "APX Flight Manager"; or USB |
  | iOS | app Documents `/Video` | Files app; *Copy to gallery* (default on, MP4/MOV only) → Photos |
  | macOS | app Documents `/Video` (sandbox) | Finder, or choose a folder |

- **Storage**: recording needs 500 MB free to start and stops by itself below 150 MB, with a
  message. *Storage limit* (MB, 0 = none) deletes the oldest `APX_*` recordings in the folder
  before a new one starts. A warning appears if the file stops growing (disk removed/full).
- Names: `APX_2026-11-07_14-03-22.mkv`, `…_part2.mkv`, `…_snapshot.jpg`.

## 11.7 Behaviour details

- **Reconnects**: connect timeout, stall (no frames), stream end and errors all lead to
  *Reconnecting* with back‑off; *Stop* is respected (no reconnect until *Start*).
- **Errors are explained**: refused connection, unknown host, unreachable network, timeout,
  wrong RTSP path (server answers but no video), 401 login, 404 path, unsupported RTSP
  transport, UDP port in use, unrecognised data.
- **Pause** freezes the picture; resuming within 2 s continues, later it rejoins the live edge
  (a paused live stream falls behind). Pausing is disabled while recording.
- **Phones/tablets in the background**: the stream stops (saves battery and data) unless it is
  recording, and restarts when the app returns.
- **Changing settings** restarts only when needed: source/latency/audio/timeout reconnect;
  decoder/hardware acceleration recreate the player (an active recording is stopped first);
  fit/aspect/recording options apply live.
- The screen is kept awake while video is shown.

## 11.8 Troubleshooting and known limitations

| Symptom | Try |
|---|---|
| *No video received within N s* on UDP | Is the sender pointed at this device's IP and port? Firewall (Windows prompt, `ufw`)? Only one program can bind a UDP port — close APX Flight Manager/VLC |
| Grey/green blocks for a second after connecting | Normal until the next keyframe; use a keyframe interval ≤ 1 s on the encoder |
| RTSP works in VLC but not here | Try Transport *UDP* or *Automatic*; check credentials in the URL |
| Green/black picture, or crash on one GPU | Decoder *Software*, or turn *Hardware acceleration* off |
| High latency | Low latency on; RTSP *UDP*; encoder `tune=zerolatency`, no B‑frames |
| Linux: *Video engine unavailable* | `sudo apt install libmpv1` (22.04) / `libmpv2` (24.04) |

Known limitations:
- **Native OS picture‑in‑picture** (Android PiP mode, iOS `AVPictureInPictureController`) is not
  used: media_kit renders into a Flutter texture, which the OS PiP APIs cannot take. The in‑app
  floating window is used on every platform; video stops when the app is backgrounded on
  mobile (unless recording).
- Recording copies the stream: no transcoding, overlays/OSD or resolution change; MP4/MOV
  written during a crash are unreadable (use MKV for safety).
- On iOS, *Copy to gallery* accepts MP4/MOV only (Photos rejects MKV).
- Android/iOS: the recording folder can't be changed (the app's own storage is used).
- Free-space checks use `statvfs` on 64-bit Linux/Android/iOS/macOS and `GetDiskFreeSpaceExW`
  on Windows; on 32-bit Android (armeabi-v7a) only the growth check runs.
- No MAVLink camera control or stream discovery (APX doesn't implement the camera protocol).
- One stream at a time.
- CPU (measured, Linux, Ubuntu 22.04, 12-thread laptop, Intel VA-API): a 720p30 7.6 Mbit/s
  H.264 stream adds about 0.65 of one core (~6 % of the machine), mostly media_kit's per-frame
  texture rendering; it is similar with software decoding. Stopping the video releases it.

## 11.9 What has been verified

| Platform | Build | Video tested |
|---|---|---|
| Linux x64 (Ubuntu 22.04, Flutter 3.47.9) | ✅ release build | ✅ in the app: RTP H.264 over UDP with VA‑API decode, PiP, swap, layouts, full screen (Esc), recording MKV/MP4 (validated with ffprobe), exit while recording (MP4 finalised), Settings page + Test connection, sender loss → reconnect. ✅ automated against the real engine: RTP H.264/H.265, MPEG‑TS/UDP, RTSP (VLC server, UDP transport), refused RTSP, silent UDP timeout, MKV/MP4 recording |
| Windows | ❌ not built (no Windows machine in this environment) | ❌ |
| Android | ❌ not built (no Android SDK in this environment) | ❌ |
| iOS | ❌ not built (needs macOS/Xcode) | ❌ |
| macOS | ❌ not built | ❌ |

Dart code is shared and analyzer-clean for all platforms; the platform-specific parts are the
media_kit native libraries (maintained upstream for each platform), permissions/manifest
entries (§11.3) and `Platform.is…` branches for storage, decoders and full screen. Build and
smoke‑test on each target before release: connect a stream, swap, full screen, record, stop,
play the file, background/foreground (mobile), and check the decoder shown in the status.
