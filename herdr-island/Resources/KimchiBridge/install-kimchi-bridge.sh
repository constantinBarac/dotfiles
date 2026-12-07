#!/bin/bash
set -euo pipefail
umask 077

fail() { printf 'Kimchi bridge: %s\n' "$*" >&2; exit 1; }
usage() {
    printf '%s\n' 'Usage: bash install-kimchi-bridge.sh [--replace]' \
        'Install the bundled Herdr extension for the current user.' \
        'An identical copy is left alone. --replace backs up a different copy first.' \
        'Restart Kimchi inside Herdr after installation; this script starts or stops nothing.'
}

[[ $# -le 1 ]] || fail 'Expected at most one option. See --help.'
replace=false
case "${1-}" in
    '') ;;
    --replace) replace=true ;;
    -h|--help) usage; exit 0 ;;
    *) fail 'Unknown option. See --help.' ;;
esac

resources="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
name=herdr-agent-state.ts
source_file="${resources}/${name}"
[[ -f "$source_file" && -r "$source_file" && ! -L "$source_file" ]] || fail 'Bundled bridge is missing or unreadable.'
if [[ -n "${KIMCHI_CODING_AGENT_DIR:-}" ]]; then
    harness="$KIMCHI_CODING_AGENT_DIR"
else
    harness="${HOME:?Set HOME first}/.config/kimchi/harness"
fi
[[ "$harness" == /* ]] || fail 'The Kimchi harness directory must be an absolute path.'
extensions="${harness}/extensions"
dest="${extensions}/${name}"
mkdir -p "$extensions"

lock="${extensions}/.herdr-island-install.lock"
mkdir "$lock" || fail "Could not acquire installer lock: ${lock}"
staged="${lock}/pending"
trap 'rm -f "$staged"; rmdir "$lock"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

[[ ! -L "$dest" ]] || fail "Refusing to modify a symlink: ${dest}"
if [[ -e "$dest" ]]; then
    [[ -f "$dest" ]] || fail "Not a regular file: ${dest}"
    if cmp -s "$source_file" "$dest"; then
        printf 'Already installed: %s\n' "$dest"
        exit 0
    else
        [[ $? == 1 ]] || fail "Could not compare the existing bridge: ${dest}"
    fi
    "$replace" || fail "A different bridge exists at ${dest}. Run again with --replace to back it up and replace it."
    cp "$source_file" "$staged"
    backup_dir="$(mktemp -d "${harness}/herdr-island-bridge-backup.XXXXXXXX")"
    backup="${backup_dir}/${name}"
    cp -p "$dest" "$backup"
    cmp -s "$dest" "$backup" || fail "Backup did not match the existing bridge: ${backup}"
    printf 'Backed up existing bridge: %s\n' "$backup"
    mv -f "$staged" "$dest"
else
    cp "$source_file" "$staged"
    # Publish the complete file without clobbering a concurrently created one.
    ln -h "$staged" "$dest"
fi
printf 'Installed: %s\nQuit and reopen Kimchi inside Herdr, then check herdr agent list.\n' "$dest"
