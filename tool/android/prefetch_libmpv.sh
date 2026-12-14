#!/usr/bin/env bash
# SPDX-License-Identifier: CC-BY-NC-4.0
# Copyright (c) 2026 Savita Pawar <savitapawar0402@gmail.com>
# Author: Savita Pawar (SVPR94)
# Created: 2026
# Pre-downloads the prebuilt libmpv jars that media_kit_libs_android_video
# fetches during the Gradle build. Its Gradle task downloads with no timeout
# or retry, so a slow GitHub release-asset host fails the whole build
# ("Connection timed out"). This uses curl with retries and the same MD5
# checks; Gradle then finds the verified files and skips the download.
#
# URLs and MD5s are read from the plugin's own build.gradle, so this follows
# plugin upgrades. Run from anywhere after `flutter pub get`.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
APP_DIR="${REPO_ROOT}/apps/flight_manager"
PKG_CONFIG="${REPO_ROOT}/.dart_tool/package_config.json"
[[ -f "${PKG_CONFIG}" ]] || { echo "[libmpv] run flutter pub get first" >&2; exit 1; }

plugin_dir="$(python3 -c '
import json, sys
from urllib.parse import urlparse, unquote
for p in json.load(open(sys.argv[1]))["packages"]:
    if p["name"] == "media_kit_libs_android_video":
        print(unquote(urlparse(p["rootUri"]).path))
' "${PKG_CONFIG}")"
gradle_file="${plugin_dir}/android/build.gradle"
[[ -f "${gradle_file}" ]] || { echo "[libmpv] media_kit_libs_android_video not found" >&2; exit 1; }

# android/build.gradle.kts puts each subproject's build dir under app/build/<name>.
dest_root="${APP_DIR}/build/media_kit_libs_android_video"

grep -oE '"url": "[^"]+", "md5": "[0-9a-f]{32}", "destination": file\("\$buildDir/[^"]+"\)' "${gradle_file}" |
while IFS= read -r line; do
    url="$(sed -E 's/.*"url": "([^"]+)".*/\1/' <<<"${line}")"
    md5="$(sed -E 's/.*"md5": "([0-9a-f]{32})".*/\1/' <<<"${line}")"
    rel="$(sed -E 's/.*\$buildDir\/([^"]+)".*/\1/' <<<"${line}")"
    out="${dest_root}/${rel}"
    if [[ -f "${out}" ]] && [[ "$(md5sum "${out}" | cut -d' ' -f1)" == "${md5}" ]]; then
        echo "[libmpv] ok      ${rel}"
        continue
    fi
    mkdir -p "$(dirname "${out}")"
    echo "[libmpv] fetch   ${rel}"
    curl -fL --retry 5 --retry-delay 3 --retry-all-errors --connect-timeout 30 --max-time 900 -sS \
        -o "${out}.part" "${url}"
    [[ "$(md5sum "${out}.part" | cut -d' ' -f1)" == "${md5}" ]] || { rm -f "${out}.part"; echo "[libmpv] MD5 mismatch: ${url}" >&2; exit 1; }
    mv "${out}.part" "${out}"
done
