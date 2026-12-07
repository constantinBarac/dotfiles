#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
swift build --package-path "${ROOT}" -c release
BIN="$(swift build --package-path "${ROOT}" --show-bin-path -c release)"
APP="${ROOT}/dist/Herdr Island.app"
mkdir -p "${APP}/Contents/MacOS"
cp "${BIN}/HerdrIsland" "${APP}/Contents/MacOS/HerdrIsland"
cp "${ROOT}/Resources/Info.plist" "${APP}/Contents/Info.plist"
chmod +x "${APP}/Contents/MacOS/HerdrIsland"
BRIDGE="${APP}/Contents/Resources/KimchiBridge"
mkdir -p "${BRIDGE}"
install -m 644 "${ROOT}/Resources/KimchiBridge/herdr-agent-state.ts" "${ROOT}/Resources/KimchiBridge/LICENSE" "${BRIDGE}/"
install -m 755 "${ROOT}/Resources/KimchiBridge/install-kimchi-bridge.sh" "${BRIDGE}/"
plutil -lint "${APP}/Contents/Info.plist"
printf 'Built: %s\n' "${APP}"
