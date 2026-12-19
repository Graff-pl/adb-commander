#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="ADB Commander"
APP_DIR="${ROOT_DIR}/build/${APP_NAME}.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${ROOT_DIR}/Resources/Info.plist")"
DIST_DIR="${ROOT_DIR}/dist"
DMG_PATH="${DIST_DIR}/ADB-Commander-${VERSION}.dmg"
STAGING_DIR="$(mktemp -d)"
trap 'rm -rf "${STAGING_DIR}"' EXIT

if [[ ! -f "${ROOT_DIR}/vendor/adb/adb" ]]; then
	"${ROOT_DIR}/scripts/fetch-adb.sh"
fi
"${ROOT_DIR}/scripts/build-app.sh"

cp -R "${APP_DIR}" "${STAGING_DIR}/"
ln -s /Applications "${STAGING_DIR}/Applications"
cp "${ROOT_DIR}/README.md" "${STAGING_DIR}/README.txt"
cp "${ROOT_DIR}/README.pl.md" "${STAGING_DIR}/README-pl.txt"

mkdir -p "${DIST_DIR}"
rm -f "${DMG_PATH}"
hdiutil create -volname "${APP_NAME} ${VERSION}" -srcfolder "${STAGING_DIR}" -fs HFS+ -format UDZO -ov "${DMG_PATH}" >/dev/null
codesign --force --sign - "${DMG_PATH}"
hdiutil verify "${DMG_PATH}" >/dev/null

echo "DMG: ${DMG_PATH}"
