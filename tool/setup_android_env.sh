#!/usr/bin/env bash
# SPDX-License-Identifier: CC-BY-NC-4.0
# Copyright (c) 2026 Savita Pawar <savitapawar0402@gmail.com>
# Author: Savita Pawar (SVPR94)
# Created: 2026
# Android build environment for APX Flight Manager (Linux host, no root needed).
# Installs only what an arm64 phone build needs: no emulator, no system images.
#
#   1. JDK 21 (Temurin) into .tools/jdk-21, unless a JDK 17-21 is on JAVA_HOME
#   2. Android SDK into $ANDROID_HOME (default ~/Android/Sdk):
#      cmdline-tools, platform-tools, platforms;android-36, build-tools, NDK
#   3. SDK licences, flutter config (android-sdk, jdk-dir)
#   4. .tools/android-env.sh to source in a shell; marked block in ~/.bashrc
#   5. flutter pub get, flutter doctor
#   6. With --build: arm64 release APK, and checks it
#   7. With --udev: udev rule so adb can see Samsung phones without root (sudo)
#
# Usage:
#   tool/setup_android_env.sh             # environment only
#   tool/setup_android_env.sh --build     # also build the release APK
#   tool/setup_android_env.sh --udev      # also install the Samsung udev rule
#   tool/setup_android_env.sh --no-persist  # do not touch ~/.bashrc

set -euo pipefail

# Pinned SDK components. compileSdk/NDK follow the Flutter SDK defaults
# (flutter_tools FlutterExtension.kt); minSdk 34 = Android 14.
CMDLINE_TOOLS_VERSION="17093898"
CMDLINE_TOOLS_SHA1="004febf4fc1c08a429c3a8bb9811ce5b48c69652"
SDK_PLATFORM="platforms;android-36"
SDK_BUILD_TOOLS="build-tools;36.0.0"
SDK_NDK="ndk;28.2.13676358"
JDK_MAJOR="21"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOLS_DIR="${REPO_ROOT}/.tools"
APP_DIR="${REPO_ROOT}/apps/flight_manager"
SDK_DIR="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-${HOME}/Android/Sdk}}"
ENV_FILE="${TOOLS_DIR}/android-env.sh"
MARK_BEGIN="# >>> APX Flight Manager Android (tool/setup_android_env.sh) >>>"
MARK_END="# <<< APX Flight Manager Android <<<"

do_build=0
do_udev=0
do_persist=1
for arg in "$@"; do
    case "${arg}" in
        --build)      do_build=1 ;;
        --udev)       do_udev=1 ;;
        --no-persist) do_persist=0 ;;
        -h|--help) sed -n '6,23p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "Unknown option: ${arg}" >&2; exit 2 ;;
    esac
done

log()  { echo -e "\033[1;34m[APX Android]\033[0m $*"; }
warn() { echo -e "\033[1;33m[APX Android] WARNING:\033[0m $*" >&2; }
die()  { echo -e "\033[1;31m[APX Android] ERROR:\033[0m $*" >&2; exit 1; }

for tool in curl unzip tar sha1sum sha256sum python3; do
    command -v "${tool}" >/dev/null || die "${tool} is required."
done
mkdir -p "${TOOLS_DIR}/downloads"

free_gb=$(( $(df --output=avail -k "$(dirname "${SDK_DIR}")" 2>/dev/null | tail -1 || echo 0) / 1024 / 1024 ))
[[ ${free_gb} -ge 8 ]] || warn "Only ${free_gb} GB free near ${SDK_DIR}; SDK + NDK + Gradle cache need about 8 GB."

# ------------------------------------------------------------------- JDK
jdk_major() { "$1/bin/java" -version 2>&1 | sed -n 's/.*version "\([0-9]*\).*/\1/p' | head -n1; }

JDK_DIR=""
if [[ -n "${JAVA_HOME:-}" && -x "${JAVA_HOME}/bin/java" ]]; then
    v="$(jdk_major "${JAVA_HOME}")"
    if [[ "${v}" -ge 17 && "${v}" -le 21 ]]; then JDK_DIR="${JAVA_HOME}"; log "Using JDK ${v} from JAVA_HOME."; fi
fi
if [[ -z "${JDK_DIR}" ]]; then
    JDK_DIR="${TOOLS_DIR}/jdk-${JDK_MAJOR}"
    if [[ ! -x "${JDK_DIR}/bin/java" ]]; then
        log "Downloading Temurin JDK ${JDK_MAJOR} (the system JDK is outside 17-21, which the Android Gradle plugin needs)..."
        meta="$(curl -fsSL "https://api.adoptium.net/v3/assets/latest/${JDK_MAJOR}/hotspot?os=linux&architecture=x64&image_type=jdk")"
        read -r jdk_url jdk_sha < <(python3 -c 'import json,sys; p=json.load(sys.stdin)[0]["binary"]["package"]; print(p["link"], p["checksum"])' <<<"${meta}")
        archive="${TOOLS_DIR}/downloads/temurin-${JDK_MAJOR}.tar.gz"
        curl -fL --retry 3 -o "${archive}" "${jdk_url}"
        echo "${jdk_sha}  ${archive}" | sha256sum -c - >/dev/null || die "JDK checksum mismatch."
        rm -rf "${JDK_DIR}" && mkdir -p "${JDK_DIR}"
        tar -xzf "${archive}" -C "${JDK_DIR}" --strip-components=1
        rm -f "${archive}"
    fi
    log "JDK: ${JDK_DIR} ($("${JDK_DIR}/bin/java" -version 2>&1 | head -n1))"
fi
export JAVA_HOME="${JDK_DIR}"

# ----------------------------------------------------------- SDK tools
SDKMANAGER="${SDK_DIR}/cmdline-tools/latest/bin/sdkmanager"
if [[ ! -x "${SDKMANAGER}" ]]; then
    log "Downloading Android command-line tools ${CMDLINE_TOOLS_VERSION}..."
    zip="${TOOLS_DIR}/downloads/cmdline-tools.zip"
    curl -fL --retry 3 -o "${zip}" \
        "https://dl.google.com/android/repository/commandlinetools-linux-${CMDLINE_TOOLS_VERSION}_latest.zip"
    echo "${CMDLINE_TOOLS_SHA1}  ${zip}" | sha1sum -c - >/dev/null || die "cmdline-tools checksum mismatch."
    mkdir -p "${SDK_DIR}/cmdline-tools"
    rm -rf "${SDK_DIR}/cmdline-tools/latest" "${SDK_DIR}/cmdline-tools/cmdline-tools"
    unzip -q "${zip}" -d "${SDK_DIR}/cmdline-tools"
    mv "${SDK_DIR}/cmdline-tools/cmdline-tools" "${SDK_DIR}/cmdline-tools/latest"
    rm -f "${zip}"
fi
export ANDROID_HOME="${SDK_DIR}"
export PATH="${JDK_DIR}/bin:${SDK_DIR}/platform-tools:${SDK_DIR}/cmdline-tools/latest/bin:${PATH}"

PACKAGES=("platform-tools" "${SDK_PLATFORM}" "${SDK_BUILD_TOOLS}" "${SDK_NDK}")
ANDROID_CLI="${SDK_DIR}/cmdline-tools/latest/bin/android"
sdk_installed() {
    [[ -d "${SDK_DIR}/platform-tools" && -d "${SDK_DIR}/platforms/${SDK_PLATFORM#platforms;}" \
       && -d "${SDK_DIR}/build-tools/${SDK_BUILD_TOOLS#build-tools;}" && -d "${SDK_DIR}/ndk/${SDK_NDK#ndk;}" ]]
}

log "Installing SDK packages (${PACKAGES[*]})..."
for attempt in 1 2 3; do
    sdk_installed && break
    if [[ -x "${ANDROID_CLI}" ]]; then
        # cmdline-tools 17+: sdkmanager is a deprecated wrapper around the Android CLI.
        # Call it directly with usage metrics off; it needs no separate licence step.
        # A stalled download (no progress for 5 min) is killed and retried; .part files resume.
        timeout --foreground 3600 "${ANDROID_CLI}" --no-metrics --sdk="${SDK_DIR}" sdk install --no-downgrade \
            "${PACKAGES[@]//;//}" &
        pid=$!
        last=-1
        idle=0
        while kill -0 "${pid}" 2>/dev/null; do
            sleep 15
            now="$(du -sb "${SDK_DIR}" 2>/dev/null | cut -f1)"
            if [[ "${now}" == "${last}" ]]; then idle=$((idle + 15)); else idle=0; fi
            last="${now}"
            if [[ ${idle} -ge 300 ]]; then warn "SDK download stalled; retrying."; kill "${pid}" 2>/dev/null; fi
        done
        wait "${pid}" || true
    else
        yes 2>/dev/null | "${SDKMANAGER}" --sdk_root="${SDK_DIR}" --licenses >/dev/null || true
        "${SDKMANAGER}" --sdk_root="${SDK_DIR}" --install "${PACKAGES[@]}" | grep -vE '^\[=*' || true
    fi
done
sdk_installed || die "SDK packages missing after 3 attempts; re-run the script (downloads resume)."

# ------------------------------------------------------------- Flutter
if ! command -v flutter >/dev/null; then
    if [[ -x "${TOOLS_DIR}/flutter/bin/flutter" ]]; then
        export PATH="${TOOLS_DIR}/flutter/bin:${PATH}"
    else
        die "Flutter not found. Run tool/setup_linux_env.sh --no-apt first."
    fi
fi
flutter --suppress-analytics config --android-sdk "${SDK_DIR}" --jdk-dir "${JDK_DIR}" >/dev/null

# --------------------------------------------------- env file + PATH
cat > "${ENV_FILE}" <<EOF
# Generated by tool/setup_android_env.sh: source it for Android builds.
export JAVA_HOME="${JDK_DIR}"
export ANDROID_HOME="${SDK_DIR}"
export PATH="${JDK_DIR}/bin:${SDK_DIR}/platform-tools:${SDK_DIR}/cmdline-tools/latest/bin:\${PATH}"
EOF
log "Wrote ${ENV_FILE}"

if [[ ${do_persist} -eq 1 ]]; then
    profile="${HOME}/.bashrc"
    [[ -f "${profile}" ]] || touch "${profile}"
    tmp="$(mktemp)"
    awk -v b="${MARK_BEGIN}" -v e="${MARK_END}" '
        $0 == b {skip = 1; next}
        $0 == e {skip = 0; next}
        !skip {print}' "${profile}" > "${tmp}"
    { echo "${MARK_BEGIN}"; echo "[ -f \"${ENV_FILE}\" ] && . \"${ENV_FILE}\""; echo "${MARK_END}"; } >> "${tmp}"
    cat "${tmp}" > "${profile}"
    rm -f "${tmp}"
    log "~/.bashrc now sources ${ENV_FILE}"
fi

# ------------------------------------------------------------- udev
if [[ ${do_udev} -eq 1 ]]; then
    rule='SUBSYSTEM=="usb", ATTR{idVendor}=="04e8", MODE="0660", GROUP="plugdev", TAG+="uaccess"'
    log "Installing /etc/udev/rules.d/51-android-samsung.rules (sudo)..."
    echo "${rule}" | sudo tee /etc/udev/rules.d/51-android-samsung.rules >/dev/null
    sudo udevadm control --reload-rules && sudo udevadm trigger
    id -nG | grep -qw plugdev || warn "Add yourself to plugdev: sudo usermod -aG plugdev \$USER (then log in again)."
fi

# ----------------------------------------------------------- pub get
cd "${REPO_ROOT}"
log "flutter pub get..."
flutter --suppress-analytics pub get >/dev/null
flutter --suppress-analytics doctor -v 2>&1 | sed -n '/Android toolchain/,/^$/p' || true

if [[ ${do_build} -eq 1 ]]; then
    log "Prefetching libmpv (media_kit) with retries..."
    "${REPO_ROOT}/tool/android/prefetch_libmpv.sh"
    cd "${APP_DIR}"
    log "flutter build apk --release --target-platform android-arm64 ..."
    flutter --suppress-analytics build apk --release --target-platform android-arm64
    apk="build/app/outputs/flutter-apk/app-release.apk"
    [[ -f "${apk}" ]] || die "Build finished but ${apk} is missing."
    log "Built ${APP_DIR}/${apk} ($(du -h "${apk}" | cut -f1))"
else
    log "Done. In a new shell (or: source ${ENV_FILE}) build with: tool/setup_android_env.sh --build"
fi
