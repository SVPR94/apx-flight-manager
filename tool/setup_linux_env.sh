#!/usr/bin/env bash
# SPDX-License-Identifier: CC-BY-NC-4.0
# Copyright (c) 2026 Savita Pawar <savitapawar0402@gmail.com>
# Author: Savita Pawar (SVPR94)
# Created: 2026
# Linux (Ubuntu 22.04+) build environment for APX Flight Manager.
# Counterpart of tool/setup_windows_env.ps1.
#
#   1. apt packages for the Flutter Linux desktop build (+ libmpv for video)
#   2. Flutter (pinned) into .tools/flutter, unless that version is on PATH
#   3. A marked PATH block in ~/.bashrc / ~/.profile (replaced, never duplicated)
#   4. flutter pub get, flutter doctor
#   5. With --build: flutter build linux --release, and checks the binary
#
# Usage:
#   tool/setup_linux_env.sh            # environment only
#   tool/setup_linux_env.sh --build    # also build the release bundle
#   tool/setup_linux_env.sh --no-apt   # no sudo: Flutter + pub get only

set -euo pipefail

FLUTTER_VERSION="3.47.9"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOLS_DIR="${REPO_ROOT}/.tools"
APP_DIR="${REPO_ROOT}/apps/flight_manager"
MARK_BEGIN="# >>> APX Flight Manager (tool/setup_linux_env.sh) >>>"
MARK_END="# <<< APX Flight Manager <<<"

do_apt=1
do_build=0
for arg in "$@"; do
    case "${arg}" in
        --no-apt) do_apt=0 ;;
        --build)  do_build=1 ;;
        -h|--help) sed -n '6,19p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "Unknown option: ${arg}" >&2; exit 2 ;;
    esac
done

log()  { echo -e "\033[1;34m[APX FM setup]\033[0m $*"; }
warn() { echo -e "\033[1;33m[APX FM setup] WARNING:\033[0m $*" >&2; }
die()  { echo -e "\033[1;31m[APX FM setup] ERROR:\033[0m $*" >&2; exit 1; }

# ------------------------------------------------------------------- apt
if [[ ${do_apt} -eq 1 ]]; then
    command -v sudo >/dev/null || die "sudo not available; re-run with --no-apt."
    log "Installing build dependencies with apt (sudo password may be requested)..."
    sudo apt-get update
    sudo apt-get install -y curl git unzip xz-utils zip clang cmake ninja-build pkg-config \
        libgtk-3-dev liblzma-dev libstdc++-12-dev libmpv-dev libepoxy-dev
fi

# --------------------------------------------------------------- Flutter
flutter_version() {
    local root
    root="$(cd "$(dirname "$1")/.." && pwd)"
    if [[ -f "${root}/bin/cache/flutter.version.json" ]]; then
        sed -n 's/.*"frameworkVersion": *"\([^"]*\)".*/\1/p' "${root}/bin/cache/flutter.version.json" | head -n1
    elif [[ -f "${root}/version" ]]; then
        head -n1 "${root}/version"
    fi
}

FLUTTER_BIN=""
if command -v flutter >/dev/null; then
    sys_flutter="$(readlink -f "$(command -v flutter)")"
    if [[ "${sys_flutter}" != "${TOOLS_DIR}/"* && "$(flutter_version "${sys_flutter}")" == "${FLUTTER_VERSION}" ]]; then
        FLUTTER_BIN="$(dirname "${sys_flutter}")"
        log "Using Flutter ${FLUTTER_VERSION} from PATH."
    fi
fi
if [[ -z "${FLUTTER_BIN}" ]]; then
    FLUTTER_BIN="${TOOLS_DIR}/flutter/bin"
    if [[ ! -x "${FLUTTER_BIN}/flutter" || "$(flutter_version "${FLUTTER_BIN}/flutter")" != "${FLUTTER_VERSION}" ]]; then
        archive="flutter_linux_${FLUTTER_VERSION}-stable.tar.xz"
        mkdir -p "${TOOLS_DIR}/downloads"
        log "Downloading Flutter ${FLUTTER_VERSION}..."
        curl -fL --retry 3 -o "${TOOLS_DIR}/downloads/${archive}" \
            "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/${archive}"
        rm -rf "${TOOLS_DIR}/flutter"
        tar -xf "${TOOLS_DIR}/downloads/${archive}" -C "${TOOLS_DIR}"
    fi
fi
export PATH="${FLUTTER_BIN}:${PATH}"

# --------------------------------------------------- PATH (permanent)
if [[ "${FLUTTER_BIN}" == "${TOOLS_DIR}/"* ]]; then
    for profile in "${HOME}/.bashrc" "${HOME}/.profile"; do
        [[ -f "${profile}" ]] || touch "${profile}"
        tmp="$(mktemp)"
        awk -v b="${MARK_BEGIN}" -v e="${MARK_END}" '
            $0 == b {skip = 1; next}
            $0 == e {skip = 0; next}
            !skip {print}' "${profile}" > "${tmp}"
        { echo "${MARK_BEGIN}"; echo "export PATH=\"${FLUTTER_BIN}:\${PATH}\""; echo "${MARK_END}"; } >> "${tmp}"
        cat "${tmp}" > "${profile}"
        rm -f "${tmp}"
    done
    log "PATH entry written to ~/.bashrc and ~/.profile"
fi

# ---------------------------------------------------------- pub get
cd "${REPO_ROOT}"
log "flutter pub get (resolves the app and every package)..."
flutter --suppress-analytics pub get
flutter --suppress-analytics doctor || warn "flutter doctor reported issues (Android/Chrome are optional)."

if [[ ${do_build} -eq 1 ]]; then
    cd "${APP_DIR}"
    log "flutter build linux --release ..."
    flutter --suppress-analytics build linux --release
    bin="$(ls -d build/linux/*/release/bundle/apx_flight_manager 2>/dev/null | head -n1 || true)"
    [[ -n "${bin}" && -x "${bin}" ]] || die "Build finished but the apx_flight_manager binary is missing."
    log "Built ${APP_DIR}/${bin}"
else
    log "Done. Open a new terminal (or: source ~/.bashrc), then build with: tool/setup_linux_env.sh --build"
fi
