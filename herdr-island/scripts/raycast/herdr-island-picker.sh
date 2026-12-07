#!/bin/bash
# @raycast.schemaVersion 1
# @raycast.title Herdr Island Picker
# @raycast.mode silent
# @raycast.packageName Herdr Island

set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
APP="${HOME}/Applications/Herdr Island.app"
[[ -d "${APP}" ]] || APP="${ROOT}/dist/Herdr Island.app"
exec /usr/bin/open -g -a "${APP}" "herdr-island://picker"
