#!/usr/bin/env bash
set -euo pipefail

# Builds Aseprite from the latest official source release on Linux and
# updates the installed app in the asperite parent directory.
#
# Usage:
#   ./build-linux.sh [install_dir]
#
# install_dir defaults to the "asperite" parent directory (../.. from this script),
# i.e. the directory that contains the current aseprite binary.

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${1:-$(cd -- "${SCRIPT_DIR}/../.." && pwd)}"
WORK_DIR="${WORK_DIR:-${SCRIPT_DIR}/.build}"
SKIA_VERSION="${SKIA_VERSION:-m124-08a5439a6b}"
SKIA_ZIP="Skia-Linux-Release-x64.zip"
SKIA_URL="https://github.com/aseprite/skia/releases/download/${SKIA_VERSION}/${SKIA_ZIP}"
JOBS="${JOBS:-$(nproc)}"

echo "==> Install target: ${INSTALL_DIR}"
echo "==> Work dir:       ${WORK_DIR}"

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || { echo "Missing required command: $1" >&2; exit 1; }
}

for cmd in curl unzip cmake ninja python3; do
  need_cmd "$cmd"
done

mkdir -p "${WORK_DIR}"

# --- Skia (cached) -----------------------------------------------------------
if [ ! -f "${WORK_DIR}/skia/out/Release-x64/libskia.a" ]; then
  echo "==> Downloading Skia ${SKIA_VERSION}..."
  rm -rf "${WORK_DIR}/skia"
  mkdir -p "${WORK_DIR}/skia"
  curl -fL --retry 3 -o "${WORK_DIR}/${SKIA_ZIP}" "${SKIA_URL}"
  unzip -q "${WORK_DIR}/${SKIA_ZIP}" -d "${WORK_DIR}/skia"
  rm -f "${WORK_DIR}/${SKIA_ZIP}"
else
  echo "==> Using cached Skia at ${WORK_DIR}/skia"
fi

# --- Aseprite source (latest release) ----------------------------------------
echo "==> Fetching latest Aseprite release info..."
RELEASE_JSON="$(curl -fsSL https://api.github.com/repos/aseprite/aseprite/releases/latest)"
LATEST_TAG="$(echo "${RELEASE_JSON}" | python3 -c 'import json,sys; print(json.load(sys.stdin)["tag_name"])')"
DOWNLOAD_URL="$(echo "${RELEASE_JSON}" | python3 -c 'import json,sys; a=json.load(sys.stdin)["assets"]; print(a[0]["browser_download_url"] if a else "")')"

if [ -z "${DOWNLOAD_URL}" ]; then
  echo "Could not determine Aseprite source download URL for ${LATEST_TAG}" >&2
  exit 1
fi

echo "==> Latest Aseprite release: ${LATEST_TAG}"
echo "==> Downloading source: ${DOWNLOAD_URL}"

rm -rf "${WORK_DIR}/aseprite-src" "${WORK_DIR}/aseprite.zip"
mkdir -p "${WORK_DIR}/aseprite-src"
curl -fL --retry 3 -o "${WORK_DIR}/aseprite.zip" "${DOWNLOAD_URL}"
unzip -q "${WORK_DIR}/aseprite.zip" -d "${WORK_DIR}/aseprite-src"
rm -f "${WORK_DIR}/aseprite.zip"

# --- Build -------------------------------------------------------------------
echo "==> Configuring..."
rm -rf "${WORK_DIR}/aseprite-src/build"
mkdir -p "${WORK_DIR}/aseprite-src/build"

cmake -S "${WORK_DIR}/aseprite-src" -B "${WORK_DIR}/aseprite-src/build" \
  -DCMAKE_BUILD_TYPE=RelWithDebInfo \
  -DLAF_BACKEND=skia \
  -DSKIA_DIR="${WORK_DIR}/skia" \
  -DSKIA_LIBRARY_DIR="${WORK_DIR}/skia/out/Release-x64" \
  -G Ninja

echo "==> Building (jobs=${JOBS})..."
ninja -C "${WORK_DIR}/aseprite-src/build" -j "${JOBS}" aseprite

BIN_DIR="${WORK_DIR}/aseprite-src/build/bin"
if [ ! -x "${BIN_DIR}/aseprite" ]; then
  echo "Build finished but ${BIN_DIR}/aseprite was not found" >&2
  exit 1
fi

# --- Install / update --------------------------------------------------------
echo "==> Updating Aseprite in ${INSTALL_DIR}..."
mkdir -p "${INSTALL_DIR}"

# Backup existing binary if present.
if [ -f "${INSTALL_DIR}/aseprite" ]; then
  cp -a "${INSTALL_DIR}/aseprite" "${INSTALL_DIR}/aseprite.bak"
  echo "==> Backed up existing binary to ${INSTALL_DIR}/aseprite.bak"
fi

# Copy binary and support files.
cp -a "${BIN_DIR}/aseprite" "${INSTALL_DIR}/aseprite"
chmod +x "${INSTALL_DIR}/aseprite"

# Update data/ (keeps any extra user files; overwrites shipped files).
if [ -d "${BIN_DIR}/data" ]; then
  mkdir -p "${INSTALL_DIR}/data"
  cp -a "${BIN_DIR}/data/." "${INSTALL_DIR}/data/"
fi

# Copy any other runtime files produced by the build (e.g. icudtl.dat).
for f in "${BIN_DIR}"/*; do
  base="$(basename "$f")"
  case "$base" in
    aseprite|data|gen|gen.exe|modp_b64_gen|modp_b64_gen.exe|*.manifest) continue ;;
  esac
  if [ -f "$f" ]; then
    cp -a "$f" "${INSTALL_DIR}/$base"
  fi
done

# Ensure portable marker exists (keeps config next to the app).
if [ ! -f "${INSTALL_DIR}/aseprite.ini" ]; then
  printf '# This file is here so Aseprite behaves as a portable program\n' > "${INSTALL_DIR}/aseprite.ini"
fi

echo "==> Done. Updated Aseprite ${LATEST_TAG} in ${INSTALL_DIR}"
"${INSTALL_DIR}/aseprite" --version 2>/dev/null || true
