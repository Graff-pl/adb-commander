#!/usr/bin/env bash
set -euo pipefail

PLATFORM_TOOLS_VERSION="37.0.0"
PLATFORM_TOOLS_SHA256="094a1395683c509fd4d48667da0d8b5ef4d42b2abfcd29f2e8149e2f989357c7"
PLATFORM_TOOLS_URL="https://dl.google.com/android/repository/platform-tools_r${PLATFORM_TOOLS_VERSION}-darwin.zip"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VENDOR_DIR="${ROOT_DIR}/vendor/adb"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT

echo "Downloading platform-tools ${PLATFORM_TOOLS_VERSION}"
curl --fail --silent --show-error --location --output "${WORK_DIR}/platform-tools.zip" "${PLATFORM_TOOLS_URL}"

ACTUAL_SHA256="$(shasum -a 256 "${WORK_DIR}/platform-tools.zip" | awk '{print $1}')"
if [[ "${ACTUAL_SHA256}" != "${PLATFORM_TOOLS_SHA256}" ]]; then
	echo "SHA-256 mismatch: expected ${PLATFORM_TOOLS_SHA256}, got ${ACTUAL_SHA256}" >&2
	exit 1
fi

unzip -q -o "${WORK_DIR}/platform-tools.zip" "platform-tools/adb" "platform-tools/NOTICE.txt" -d "${WORK_DIR}"
mkdir -p "${VENDOR_DIR}"
cp "${WORK_DIR}/platform-tools/adb" "${VENDOR_DIR}/adb"
cp "${WORK_DIR}/platform-tools/NOTICE.txt" "${VENDOR_DIR}/NOTICE.txt"
chmod +x "${VENDOR_DIR}/adb"

ARCHS="$(lipo -archs "${VENDOR_DIR}/adb")"
if [[ "${ARCHS}" != *"x86_64"* || "${ARCHS}" != *"arm64"* ]]; then
	echo "Unexpected adb architectures: ${ARCHS}" >&2
	exit 1
fi

echo "adb ${PLATFORM_TOOLS_VERSION} (${ARCHS}) saved to ${VENDOR_DIR}"
