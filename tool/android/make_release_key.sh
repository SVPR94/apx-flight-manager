#!/usr/bin/env bash
# SPDX-License-Identifier: CC-BY-NC-4.0
# Copyright (c) 2026 Savita Pawar <savitapawar0402@gmail.com>
# Author: Savita Pawar (SVPR94)
# Created: 2026
# Creates the Android release signing key once, outside the repository, and
# writes apps/flight_manager/android/key.properties (git-ignored) pointing at it.
#
#   tool/android/make_release_key.sh [keystore path]
#
# Default keystore: ~/.config/apx-flight-manager/android-release.jks
# BACK UP the keystore and key.properties: every later version must be signed
# with the same key, or phones have to uninstall the app (and lose its data)
# to update.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
props="$here/apps/flight_manager/android/key.properties"
store="${1:-$HOME/.config/apx-flight-manager/android-release.jks}"
alias=apx-flight-manager

if [[ -f "$props" ]]; then
  echo "key.properties already exists: $props (not overwriting)" >&2
  exit 1
fi
if [[ -f "$store" ]]; then
  echo "Keystore already exists: $store. Write key.properties by hand for it." >&2
  exit 1
fi
[[ -f "$here/.tools/android-env.sh" ]] && source "$here/.tools/android-env.sh"
command -v keytool >/dev/null || { echo "keytool not found: run tool/setup_android_env.sh" >&2; exit 1; }

mkdir -p "$(dirname "$store")"
chmod 700 "$(dirname "$store")"
pass="$(head -c 32 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 32)"
keytool -genkeypair -v -keystore "$store" -storetype PKCS12 -alias "$alias" \
  -keyalg RSA -keysize 4096 -validity 10000 \
  -storepass "$pass" -keypass "$pass" \
  -dname "CN=APX Flight Manager, O=APX" >/dev/null
chmod 600 "$store"
umask 077
cat >"$props" <<PROPS
storeFile=$store
storePassword=$pass
keyAlias=$alias
keyPassword=$pass
PROPS
echo "Keystore:       $store"
echo "key.properties: $props"
echo "Back both up somewhere safe; they are not in git."
