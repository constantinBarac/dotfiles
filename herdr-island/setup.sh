#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bridge=0
case "${1:-}" in
  --kimchi) bridge=1; shift ;;
  --help|-h) printf 'Usage: bash setup.sh [--kimchi]\n'; exit 0 ;;
esac
if (( $# )); then printf 'Usage: bash setup.sh [--kimchi]\n' >&2; exit 2; fi
app="$HOME/Applications/Herdr Island.app"
if [[ -e "$app" || -L "$app" ]]; then
  printf 'Already exists: %s\nMove it aside before installing a new build.\n' "$app" >&2
  exit 1
fi
if ! command -v swift >/dev/null || ! xcode-select -p >/dev/null 2>&1; then
  printf 'Install Swift 6 and the macOS developer tools before running setup.\n' >&2
  exit 1
fi
/bin/bash "$root/scripts/build-app.sh"
mkdir -p "$HOME/Applications"
mkdir "$app"
/usr/bin/ditto "$root/dist/Herdr Island.app" "$app"
printf 'Installed: %s\n' "$app"
if ! command -v herdr >/dev/null; then
  printf 'Herdr not found on PATH. See https://herdr.dev/tui/docs/install/\n'
fi
if (( bridge )); then
  /bin/bash "$app/Contents/Resources/KimchiBridge/install-kimchi-bridge.sh"
fi
