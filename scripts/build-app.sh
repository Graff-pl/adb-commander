#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_DIR="${ROOT_DIR}/build/ADB Commander.app"
CONTENTS_DIR="${APP_DIR}/Contents"

cd "${ROOT_DIR}"
swift build -c release --arch arm64 --arch x86_64

rm -rf "${APP_DIR}"
mkdir -p "${CONTENTS_DIR}/MacOS" "${CONTENTS_DIR}/Resources" "${CONTENTS_DIR}/Helpers"

BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
cp "${BIN_DIR}/ADBCommander" "${CONTENTS_DIR}/MacOS/ADBCommander"
cp "Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"
cp "Resources/AppIcon.icns" "${CONTENTS_DIR}/Resources/AppIcon.icns"

if [[ -f "vendor/adb/adb" ]]; then
	cp "vendor/adb/adb" "${CONTENTS_DIR}/Helpers/adb"
	cp "vendor/adb/NOTICE.txt" "${CONTENTS_DIR}/Resources/NOTICE-adb.txt"
fi

if [[ -f "Sources/AdbCommanderApp/Resources/Localizable.xcstrings" ]]; then
	xcrun xcstringstool compile "Sources/AdbCommanderApp/Resources/Localizable.xcstrings" --output-directory "${CONTENTS_DIR}/Resources"
fi

if [[ -f "${CONTENTS_DIR}/Helpers/adb" ]]; then
	codesign --force --options runtime --sign - "${CONTENTS_DIR}/Helpers/adb"
fi
codesign --force --options runtime --sign - "${APP_DIR}"

echo "Built: ${APP_DIR}"
