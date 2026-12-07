#!/bin/bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
DEVELOPER="$(xcode-select -p)"
FRAMEWORKS="${DEVELOPER}/Library/Developer/Frameworks"
exec swift test --disable-xctest -Xswiftc -F -Xswiftc "${FRAMEWORKS}" -Xlinker -rpath -Xlinker "${FRAMEWORKS}" -Xlinker -rpath -Xlinker "${DEVELOPER}/Library/Developer/usr/lib" "$@"
