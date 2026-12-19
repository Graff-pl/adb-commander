#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SVG_PATH="${ROOT_DIR}/Resources/dmg-background.svg"
TIFF_PATH="${ROOT_DIR}/Resources/dmg-background.tiff"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT

if ! command -v rsvg-convert >/dev/null 2>&1; then
	echo "rsvg-convert is required: brew install librsvg" >&2
	exit 1
fi

python3 "${ROOT_DIR}/scripts/make_dmg_background_svg.py" "${SVG_PATH}"
rsvg-convert -w 660 -h 400 "${SVG_PATH}" -o "${WORK_DIR}/background.png"
rsvg-convert -w 1320 -h 800 "${SVG_PATH}" -o "${WORK_DIR}/background@2x.png"
sips -s dpiWidth 144 -s dpiHeight 144 "${WORK_DIR}/background@2x.png" >/dev/null
tiffutil -cathidpicheck "${WORK_DIR}/background.png" "${WORK_DIR}/background@2x.png" -out "${TIFF_PATH}" >/dev/null

echo "Background: ${TIFF_PATH}"
