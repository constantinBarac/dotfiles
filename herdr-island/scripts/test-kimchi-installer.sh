#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RESOURCES="${1:-${ROOT}/Resources/KimchiBridge}"
SCRIPT="${RESOURCES}/install-kimchi-bridge.sh"
BRIDGE="${RESOURCES}/herdr-agent-state.ts"
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
[[ -f "$SCRIPT" && -f "$BRIDGE" && -s "${RESOURCES}/LICENSE" ]] || fail 'bridge, installer or license missing'

scratch="$(mktemp -d "${TMPDIR:-/tmp}/island-installer.XXXXXXXX")"
trap 'rm -rf "$scratch"' EXIT
fake_home="${scratch}/fake home"
harness="${fake_home}/.config/kimchi/harness"
installed="${harness}/extensions/herdr-agent-state.ts"
run() { env -u KIMCHI_CODING_AGENT_DIR HOME="$fake_home" /bin/bash "$SCRIPT" "$@"; }

run --help >/dev/null
if run --unknown; then fail 'unknown flag accepted'; fi
[[ ! -e "$fake_home" ]] || fail 'help or invalid flag changed config'
run
cmp "$BRIDGE" "$installed"
inode="$(stat -f %i "$installed")"
run --replace
[[ "$(stat -f %i "$installed")" == "$inode" ]] || fail 'identical bridge rewritten'
[[ -z "$(compgen -G "${harness}/herdr-island-bridge-backup.*" || :)" ]] || fail 'identical bridge backed up'

original="${scratch}/original.ts"
cp /dev/null "$original"
cp "$original" "$installed"
if run; then fail 'different bridge overwritten without --replace'; fi
cmp "$original" "$installed"
run --replace
cmp "$BRIDGE" "$installed"
backups=("${harness}"/herdr-island-bridge-backup.*/herdr-agent-state.ts)
[[ ${#backups[@]} == 1 ]] || fail 'expected exactly one backup'
cmp "$original" "${backups[0]}"

rm "$installed"
ln -s "$original" "$installed"
if run --replace; then fail 'symlink accepted'; fi
[[ -L "$installed" && ! -s "$original" ]] || fail 'symlink or its target changed'
rm "$installed"
mkdir "$installed"
if run --replace; then fail 'directory accepted as bridge'; fi

custom="${scratch}/custom harness"
HOME="$fake_home" KIMCHI_CODING_AGENT_DIR="$custom" /bin/bash "$SCRIPT"
cmp "$BRIDGE" "${custom}/extensions/herdr-agent-state.ts"
[[ -d "$installed" ]] || fail 'custom harness install changed default harness'
printf 'PASS: fresh install, idempotence, overwrite refusal, backup, path safety, custom harness\n'
