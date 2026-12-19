#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SVG_PATH="${ROOT_DIR}/Resources/AppIcon.svg"
ICNS_PATH="${ROOT_DIR}/Resources/AppIcon.icns"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT

if ! command -v rsvg-convert >/dev/null 2>&1; then
	echo "rsvg-convert is required: brew install librsvg" >&2
	exit 1
fi

python3 "${ROOT_DIR}/scripts/make_icon_svg.py" "${SVG_PATH}"

ICONSET_DIR="${WORK_DIR}/AppIcon.iconset"
mkdir -p "${ICONSET_DIR}"
for size in 16 32 128 256 512; do
	rsvg-convert -w "${size}" -h "${size}" "${SVG_PATH}" -o "${ICONSET_DIR}/icon_${size}x${size}.png"
	double=$((size * 2))
	rsvg-convert -w "${double}" -h "${double}" "${SVG_PATH}" -o "${ICONSET_DIR}/icon_${size}x${size}@2x.png"
done
iconutil -c icns "${ICONSET_DIR}" -o "${ICNS_PATH}"

echo "Icon: ${ICNS_PATH}"
