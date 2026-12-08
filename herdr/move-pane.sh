#!/bin/sh
# Move the active Herdr pane. Invoked by [[keys.command]] entries in config.toml,
# which provide HERDR_ACTIVE_PANE_ID and HERDR_ACTIVE_WORKSPACE_ID.
# Usage: move-pane.sh tab <1-9> | new-tab | dump
set -eu

herdr_bin=${HERDR_BIN_PATH:-herdr}
pane=${HERDR_ACTIVE_PANE_ID:?no active pane}
ws=${HERDR_ACTIVE_WORKSPACE_ID:?no active workspace}

case ${1:-} in
  tab)
    n=${2:?usage: move-pane.sh tab <1-9>}
    # tab list returns tabs in display order (the order prefix+1..9 switches to)
    tab=$("$herdr_bin" tab list --workspace "$ws" |
      jq -r --argjson n "$n" '.result.tabs | if length >= $n then .[$n - 1].tab_id else empty end')
    [ -n "$tab" ] || { echo "workspace $ws has no tab $n" >&2; exit 1; }
    exec "$herdr_bin" pane move "$pane" --tab "$tab" --split right --no-focus
    ;;
  new-tab)
    exec "$herdr_bin" pane move "$pane" --new-tab --no-focus
    ;;
  dump)
    label=${HERDR_DUMP_WORKSPACE:-dump}
    dest=$("$herdr_bin" api snapshot |
      jq -r --arg l "$label" '[.result.snapshot.workspaces[] | select(.label == $l)] | first | .workspace_id? // empty')
    if [ -z "$dest" ]; then
      # A new workspace always starts with a root shell tab; move the pane
      # into it and drop the shell so dump holds only dumped panes.
      out=$("$herdr_bin" workspace create --label "$label" --no-focus)
      root_tab=$(printf '%s\n' "$out" | jq -r '.result.tab.tab_id')
      root_pane=$(printf '%s\n' "$out" | jq -r '.result.root_pane.pane_id')
      "$herdr_bin" pane move "$pane" --tab "$root_tab" --split right --no-focus
      exec "$herdr_bin" pane close "$root_pane"
    fi
    exec "$herdr_bin" pane move "$pane" --new-tab --workspace "$dest" --no-focus
    ;;
  *)
    echo "usage: move-pane.sh tab <1-9> | new-tab | dump" >&2
    exit 2
    ;;
esac
