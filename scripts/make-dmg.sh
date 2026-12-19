#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="ADB Commander"
APP_DIR="${ROOT_DIR}/build/${APP_NAME}.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${ROOT_DIR}/Resources/Info.plist")"
DIST_DIR="${ROOT_DIR}/dist"
DMG_PATH="${DIST_DIR}/ADB-Commander-${VERSION}.dmg"
STAGING_DIR="$(mktemp -d)"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${STAGING_DIR}" "${WORK_DIR}"' EXIT

if [[ ! -f "${ROOT_DIR}/vendor/adb/adb" ]]; then
	"${ROOT_DIR}/scripts/fetch-adb.sh"
fi
"${ROOT_DIR}/scripts/build-app.sh"

cp -R "${APP_DIR}" "${STAGING_DIR}/"
ln -s /Applications "${STAGING_DIR}/Applications"
mkdir -p "${STAGING_DIR}/.background"
cp "${ROOT_DIR}/Resources/dmg-background.tiff" "${STAGING_DIR}/.background/background.tiff"

mkdir -p "${DIST_DIR}"
rm -f "${DMG_PATH}"
RW_DMG="${WORK_DIR}/rw.dmg"
hdiutil create -volname "${APP_NAME} ${VERSION}" -srcfolder "${STAGING_DIR}" -fs HFS+ -format UDRW -ov "${RW_DMG}" >/dev/null
MOUNT_DIR="$(hdiutil attach -readwrite -noverify -noautoopen "${RW_DMG}" | awk -F '\t' '/\/Volumes\//{print $NF}')"
DISK_NAME="$(basename "${MOUNT_DIR}")"
chflags hidden "${MOUNT_DIR}/.background"

osascript - "${DISK_NAME}" "${APP_NAME}.app" <<'APPLESCRIPT'
on run argv
	set diskName to item 1 of argv
	set appName to item 2 of argv
	tell application "Finder"
		tell disk diskName
			open
			set current view of container window to icon view
			set toolbar visible of container window to false
			set statusbar visible of container window to false
			set bounds of container window to {200, 120, 860, 520}
			set viewOptions to icon view options of container window
			set arrangement of viewOptions to not arranged
			set icon size of viewOptions to 128
			set text size of viewOptions to 13
			set background picture of viewOptions to file ".background:background.tiff"
			set position of item appName of container window to {180, 190}
			set position of item "Applications" of container window to {480, 190}
			repeat with hiddenName in {".background", ".fseventsd", ".DS_Store", ".VolumeIcon.icns", ".Trashes"}
				try
					set position of item (hiddenName as text) of container window to {180, 700}
				end try
			end repeat
			update without registering applications
			delay 1
			close
		end tell
	end tell
end run
APPLESCRIPT

for attempt in 1 2 3 4 5 6 7 8 9 10; do
	if [[ -f "${MOUNT_DIR}/.DS_Store" ]]; then
		break
	fi
	sleep 1
done
if [[ ! -f "${MOUNT_DIR}/.DS_Store" ]]; then
	echo "Finder did not write the window layout (.DS_Store)" >&2
	exit 1
fi
cp "${ROOT_DIR}/Resources/AppIcon.icns" "${MOUNT_DIR}/.VolumeIcon.icns"
chflags hidden "${MOUNT_DIR}/.VolumeIcon.icns"
FINDER_INFO="$(xattr -px com.apple.FinderInfo "${MOUNT_DIR}" 2>/dev/null | tr -d ' \n' || true)"
if [[ ${#FINDER_INFO} -ne 64 ]]; then
	FINDER_INFO="$(printf '0%.0s' {1..64})"
fi
FLAGS_BYTE="$(printf '%02x' $((0x${FINDER_INFO:16:2} | 0x04)))"
FINDER_INFO="${FINDER_INFO:0:16}${FLAGS_BYTE}${FINDER_INFO:18}"
xattr -wx com.apple.FinderInfo "${FINDER_INFO}" "${MOUNT_DIR}"
sync
for attempt in 1 2 3 4 5; do
	if hdiutil detach "${MOUNT_DIR}" >/dev/null 2>&1; then
		break
	fi
	sleep 2
done
hdiutil convert "${RW_DMG}" -format UDZO -o "${DMG_PATH}" >/dev/null
codesign --force --sign - "${DMG_PATH}"
osascript -l JavaScript -e 'function run(argv) { ObjC.import("AppKit"); const image = $.NSImage.alloc.initWithContentsOfFile(argv[0]); $.NSWorkspace.sharedWorkspace.setIconForFileOptions(image, argv[1], 0); }' "${ROOT_DIR}/Resources/AppIcon.icns" "${DMG_PATH}" >/dev/null
hdiutil verify "${DMG_PATH}" >/dev/null

echo "DMG: ${DMG_PATH}"
