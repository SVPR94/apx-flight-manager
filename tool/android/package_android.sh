#!/usr/bin/env bash
# SPDX-License-Identifier: CC-BY-NC-4.0
# Copyright (c) 2026 Savita Pawar <savitapawar0402@gmail.com>
# Author: Savita Pawar (SVPR94)
# Created: 2026
# Builds the Android release APK (arm64, Android 14+) and copies it to
#   dist/apx-flight-manager-<version>-android-arm64.apk (+ .sha256)
# for a GitHub release.
#
#   tool/android/package_android.sh [--version 0.1.0-beta.1] [--build-number N] [--no-build]
#
# --version defaults to pubspec.yaml's version. Signed with the release key
# from android/key.properties (tool/android/make_release_key.sh); without it
# the APK is debug-signed and the script says so.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
app="$root/apps/flight_manager"
pub="$(sed -n 's/^version: *//p' "$app/pubspec.yaml")"
version="${pub%%+*}"
number="${pub##*+}"
build=1
while [[ $# -gt 0 ]]; do
  case "$1" in
    --version) version="$2"; shift 2 ;;
    --build-number) number="$2"; shift 2 ;;
    --no-build) build=0; shift ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done

source "$root/.tools/android-env.sh"
[[ -f "$app/android/key.properties" ]] || echo "WARNING: no android/key.properties: the APK will be signed with the DEBUG key" >&2

if [[ $build == 1 ]]; then
  "$root/tool/android/prefetch_libmpv.sh"
  (cd "$app" && flutter build apk --release --target-platform android-arm64 \
     --build-name "$version" --build-number "$number")
fi

apk="$app/build/app/outputs/flutter-apk/app-release.apk"
[[ -f "$apk" ]] || { echo "no APK at $apk" >&2; exit 1; }
mkdir -p "$root/dist"
out="$root/dist/apx-flight-manager-$version-android-arm64.apk"
cp "$apk" "$out"
(cd "$root/dist" && sha256sum "$(basename "$out")" >"$(basename "$out").sha256")

"$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)/apksigner" verify --print-certs "$out" \
  | grep -E "Signer #1 certificate (DN|SHA-256)"
echo "$out"
cat "$out.sha256"
