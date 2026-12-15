#!/usr/bin/env bash
# Installs the pinned Godot binary (and export templates unless --bin-only) on a
# Linux or macOS machine. Used by the GitHub Actions workflow and usable locally.
#
# It sets $GODOT_BIN, appends the binary directory to $GITHUB_PATH and writes
# GODOT_BIN to $GITHUB_ENV when those GitHub Actions variables exist, so later
# steps can call `godot` directly.
#
# Usage: bash tools/ci/install_godot.sh [--bin-only]
set -euo pipefail

GODOT_VERSION="${GODOT_VERSION:-4.7.2}"
GODOT_CHANNEL="stable"
TEMPLATE_VERSION="${GODOT_VERSION}.${GODOT_CHANNEL}"
RELEASE_BASE="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-${GODOT_CHANNEL}"
WORK_DIR="${RUNNER_TEMP:-/tmp}/godot-${GODOT_VERSION}"

BIN_ONLY=0
for arg in "$@"; do
  case "$arg" in
    --bin-only) BIN_ONLY=1 ;;
    *)
      echo "Unknown argument: $arg (supported: --bin-only)" >&2
      exit 2
      ;;
  esac
done

mkdir -p "${WORK_DIR}"

case "$(uname -s)" in
  Linux)
    BIN_ZIP="Godot_v${GODOT_VERSION}-${GODOT_CHANNEL}_linux.x86_64.zip"
    BIN_REL="Godot_v${GODOT_VERSION}-${GODOT_CHANNEL}_linux.x86_64"
    TEMPLATE_DIR="${HOME}/.local/share/godot/export_templates/${TEMPLATE_VERSION}"
    ;;
  Darwin)
    BIN_ZIP="Godot_v${GODOT_VERSION}-${GODOT_CHANNEL}_macos.universal.zip"
    BIN_REL="Godot.app/Contents/MacOS/Godot"
    TEMPLATE_DIR="${HOME}/Library/Application Support/Godot/export_templates/${TEMPLATE_VERSION}"
    ;;
  *)
    echo "Unsupported operating system: $(uname -s)" >&2
    exit 1
    ;;
esac

echo "==> Downloading ${BIN_ZIP}"
curl --fail --location --retry 3 --retry-delay 2 --silent --show-error \
  -o "${WORK_DIR}/${BIN_ZIP}" "${RELEASE_BASE}/${BIN_ZIP}"
unzip -q -o "${WORK_DIR}/${BIN_ZIP}" -d "${WORK_DIR}"

if [[ ! -f "${WORK_DIR}/${BIN_REL}" ]]; then
  echo "ERROR: Godot binary not found after unzip: ${BIN_REL}" >&2
  exit 1
fi

if [[ "$(uname -s)" == "Darwin" ]]; then
  chmod +x "${WORK_DIR}/${BIN_REL}"
  xattr -dr com.apple.quarantine "${WORK_DIR}/Godot.app" 2>/dev/null || true
fi

ln -sf "${WORK_DIR}/${BIN_REL}" "${WORK_DIR}/godot"
GODOT_BIN="${WORK_DIR}/godot"
export GODOT_BIN
echo "==> Godot binary: ${GODOT_BIN}"
"${GODOT_BIN}" --version

if [[ "${BIN_ONLY}" -eq 0 ]]; then
  TEMPLATE_ZIP="Godot_v${GODOT_VERSION}-${GODOT_CHANNEL}_export_templates.tpz"
  echo "==> Downloading ${TEMPLATE_ZIP}"
  curl --fail --location --retry 3 --retry-delay 2 --silent --show-error \
    -o "${WORK_DIR}/${TEMPLATE_ZIP}" "${RELEASE_BASE}/${TEMPLATE_ZIP}"
  rm -rf "${WORK_DIR}/templates"
  unzip -q -o "${WORK_DIR}/${TEMPLATE_ZIP}" -d "${WORK_DIR}"
  if [[ ! -d "${WORK_DIR}/templates" ]]; then
    echo "ERROR: export templates archive did not contain a templates/ folder" >&2
    exit 1
  fi
  mkdir -p "${TEMPLATE_DIR}"
  rm -rf "${TEMPLATE_DIR:?}/"*
  cp -R "${WORK_DIR}/templates/." "${TEMPLATE_DIR}/"
  echo "==> Export templates installed in: ${TEMPLATE_DIR}"
  echo "==> Template version: $(cat "${TEMPLATE_DIR}/version.txt" 2>/dev/null || echo 'unknown')"
  ls "${TEMPLATE_DIR}" | grep -E "ios|version" || true
fi

if [[ -n "${GITHUB_ENV:-}" ]]; then
  echo "GODOT_BIN=${GODOT_BIN}" >> "${GITHUB_ENV}"
fi
if [[ -n "${GITHUB_PATH:-}" ]]; then
  echo "${WORK_DIR}" >> "${GITHUB_PATH}"
fi
