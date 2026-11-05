# ibar.sessionizer — herdr-sessionizer design

Date: 2026-11-05 · Status: approved design, pending implementation plan
Inspiration: [salkhalil/herdr-sessionizer](https://github.com/salkhalil/herdr-sessionizer) (adopted-and-adapted; every line reviewed and retargeted to herdr 0.9.5)

## TLDR

A herdr plugin that replaces the tmux-sessionizer flow: `prefix+f` opens a popup picker over open workspaces and zoxide directories — select to focus, or create-with-template-tabs — and `prefix+a` opens the agent view to jump straight to the agent that needs you. Recency ordering stays truthful no matter how you switch workspaces, via a `workspace.focused` event hook.

## Goals

- One-keybind popup picker over open workspaces + zoxide git roots (create-or-focus).
- One-keybind agent view: urgency-ordered agent rows with live-screen preview, jump in one call.
- Recency ordering truthful across all switch paths (sidebar, Goto picker, number keys, sessionizer).
- Zero-maintenance directory discovery: zoxide frecency, git roots only, `extra_dirs` escape hatch.
- Standalone CLI (`sessionizer`, `sessionizer --agents`, `sessionizer <dir>`) for scripts and non-herdr shells.

## Non-goals

- Live agent-status auto-refresh (manual `ctrl-r` only).
- Per-project template overrides seeded up front (mechanism ships; data added later by editing config.json).
- Runtime action registration, link handlers, startup hooks beyond the focus hook.
- Duplicating herdr's built-in Goto picker (`prefix+g`); ours complements it and both stay.

## Identity & layout

```
~/dotfiles/herdr-sessionizer/
  herdr-plugin.toml
  bin/sessionizer      # all logic; symlinked to ~/.local/bin/sessionizer
  bin/open-picker      # action entrypoint: herdr plugin pane open ...
  bin/focus-hook       # [[events]] workspace.focused handler; appends recency history
  docs/design.md       # this file
  README.md
```

Manifest: `id = "ibar.sessionizer"`, `min_herdr_version = "0.9.5"`, `platforms = ["macos", "linux"]`. Two actions (`pick`, `agents`) with `command = ["bash", "bin/open-picker"]` (`--agents` variant appends `--env SESSIONIZER_MODE=agents`). One pane entrypoint:

```toml
[[panes]]
id = "picker"
title = "Sessionizer"
placement = "popup"
width = "85%"
height = "80%"
command = ["bash", "bin/sessionizer"]
```

Keybinds live in the user's `~/.config/herdr/config.toml` (outside the plugin):

```toml
[[keys.command]]
key = "prefix+f"
type = "plugin_action"
command = "ibar.sessionizer.pick"
description = "fuzzy workspace switcher"

[[keys.command]]
key = "prefix+a"
type = "plugin_action"
command = "ibar.sessionizer.agents"
description = "jump to an agent"
```

Both keys are free against herdr defaults and the user's existing binds (prefix is `ctrl+a`; custom binds use r, R, |, _, Q, ctrl+r).

## Picker surface (popup)

- `placement = "popup"`: session-modal, captures all input including Esc, auto-closes when the command exits, has no pane id or lifecycle. Opens with the active tiled pane as context. Size starts at `width = "85%"`, `height = "80%"` and is tuned live during verification (one-line manifest edit).
- fzf >= 0.45 required (transform bindings). Check before drawing; die with a clear message on older fzf.
- Internal flags (used by fzf itself): `--list workspaces|agents`, `--preview <type> <target>`, `--fzf-action toggle|refresh`. View flipping uses fzf `reload()` + `change-prompt`; current view is read statelessly from `$FZF_PROMPT`.
- Keys inside fzf: `tab` flips workspaces ⇄ agents, `ctrl-r` refreshes, `enter` selects, `esc` cancels (exit 0, no action).
- `die()` holds stderr open (`sleep 4`) when `HERDR_PLUGIN_ENTRYPOINT_ID` is set — plugin-pane stderr vanishes when the pane closes on exit.
- Calls go through `HERDR_BIN_PATH` (fallback `herdr`).

## Workspace view

Row sources, merged in one fzf list:

1. **Open workspaces**, focused one listed last, unfocused ordered by switch recency (rank = last position in the history file, keyed by the workspace's first-pane cwd, then workspace number). Row: label, agent status, tilde-abbreviated cwd. Selecting → `workspace focus`.
2. **Directories**: `zoxide query -l` filtered to git roots when `git_roots_only` (default true), plus `extra_dirs`, deduped, minus cwds of already-open workspaces, in zoxide frecency order. Row: tilde-abbreviated path. Selecting → create-or-focus by cwd:
   - an existing workspace whose first-pane cwd equals the directory → focus it;
   - otherwise `workspace create --cwd <dir> --label <basename> --focus`, then template tabs applied.

Bare `enter` toggles the two most recent workspaces (cursor starts on the last-used other workspace).

Workspace identity is the **cwd**, never the label; duplicate basenames across directories are tolerated.

Previews: open workspace → `tab list --workspace` (number, label, agent status); directory → `git status --short --branch` + `git log --oneline -8`.

## Agent view

- One row per pane with a detected agent, from `api snapshot` (panes with `.agent`): color-coded status, `workspace · tab` location, agent name.
- Order: `blocked > done > working > idle`, then workspace/tab numbers (positional, no reshuffle), focused agent last.
- Selecting → `agent focus <pane_id>`: jumps workspace + tab + pane in one call.
- Preview: `agent get` (name, status, cwd) + `agent read --source visible --format ansi` tailed to preview height — read a blocked prompt before committing to the jump.

## Recency: workspace.focused hook

```toml
[[events]]
on = "workspace.focused"
command = ["bash", "bin/focus-hook"]
```

- `bin/focus-hook` resolves the focused workspace's cwd (event payload field if present; otherwise one `api snapshot` lookup by workspace_id, first-pane cwd — the same key the picker ranks by) and appends it to `$HERDR_PLUGIN_STATE_DIR/history`, capped at 500 lines.
- The hook is the **single writer**. The picker no longer records its own switches or agent jumps — every focus path (picker, sidebar, Goto picker, number keys, `agent focus`) converges on the hook.
- Server-restore focus bursts are harmless: the last focused workspace ends up most recent; the cap bounds the file.
- One subprocess per workspace switch for the snapshot lookup; acceptable.

## Config & templates

`config.json` lives at `$HERDR_PLUGIN_CONFIG_DIR` (herdr-managed, not versioned in dotfiles). Resolution order: env var → `herdr plugin config-dir ibar.sessionizer` (standalone CLI runs) → `~/.config/herdr-sessionizer` fallback. Created with defaults on first run; JSON and template shape validated on load, die with the path on invalid input.

```json
{
  "template": [{ "tab": "main" }],
  "git_roots_only": true,
  "extra_dirs": [],
  "overrides": []
}
```

- `template`: first entry renames the created workspace's initial tab and takes focus; `command` (optional) is typed via `pane run` after a short settle delay (`sleep 0.2`, as in the reference) so the shell is up. Later entries: `tab create --no-focus` + optional command. Focus returns to the first tab.
- `overrides`: first entry whose glob `match`es the target directory (bash `case`) replaces `template`. Overrides live in user config only — cloned repos can never inject commands into fresh shells.
- README documents the schema.

## Migration

1. `herdr plugin link ~/dotfiles/herdr-sessionizer`
2. Add the two `[[keys.command]]` blocks to `~/.config/herdr/config.toml`; `herdr server reload-config` (user's bind: `prefix+ctrl+r`)
3. `rm ~/dotfiles/bin/herdr-sessionizer ~/.local/bin/herdr-sessionizer` (superseded)
4. `ln -s ~/dotfiles/herdr-sessionizer/bin/sessionizer ~/.local/bin/sessionizer`
5. `tmux-sessionizer` stays untouched

## Verification

- `shellcheck bin/sessionizer bin/open-picker bin/focus-hook` clean (shellcheck 0.11.0 installed).
- Smoke: `sessionizer --list workspaces` and `--list agents` return valid TSV against the live server.
- Manual checklist on the live herdr: `prefix+f` opens popup; `tab` toggles views; previews render; selecting an open workspace focuses; selecting a zoxide dir creates workspace with template tabs; bare `enter` toggles two most recent; `prefix+a` opens agent view; jumping to a blocked agent lands on its pane with preview readable first; `ctrl-r` refreshes; `esc` cancels with no side effect; popup size tuned; standalone `sessionizer <dir>` works from a non-herdr shell; recency updates after switching via sidebar click (hook proof).

## Decisions log (grilled, 2026-11-05)

| # | Decision | Outcome |
|---|----------|---------|
| 1 | Scope | Full plugin (B), not script upgrade |
| 2 | Discovery | zoxide frecency + `extra_dirs` (A) |
| 3 | Agent view | Yes, with preview and second keybind (A) |
| 4 | Templates | Default single shell tab; overrides later (A) |
| 5 | Home | Inside dotfiles (B) |
| 6 | Approach | Adopt-and-adapt reference (1) |
| 7 | Keybinds | `prefix+f` picker, `prefix+a` agents |
| 8 | Placement | `popup`, not overlay; starts 85%×80%, tune live |
| 9 | Agent view vs built-in Goto picker | Keep both; ours adds urgency order + live preview |
| 10 | `extra_dirs` | Starts empty |
| 11 | `git_roots_only` | true |
| 12 | Config location | herdr plugin config dir, unversioned |
| 13 | Old script | Deleted after plugin works |
| 14 | CLI symlink | `~/.local/bin/sessionizer` |
| 15 | tmux-sessionizer | Untouched |
| 16 | Done bar | shellcheck + `--list` smoke + manual checklist |
| 17 | Recency truth | `workspace.focused` hook is single history writer |
| 18 | Agent freshness | Manual `ctrl-r` |

## Verified herdr 0.9.5 facts (implementation notes)

- Popup placement: session-modal, optional width/height (cells or percent strings, default half terminal, clamped), auto-closes on command exit, no pane id, no pane/agent API participation, `ui_busy` if another modal is open.
- Runtime commands (actions, panes, event hooks) receive `HERDR_SOCKET_PATH`, `HERDR_BIN_PATH`, `HERDR_ENV=1`, `HERDR_PLUGIN_ID`, `HERDR_PLUGIN_ROOT`, `HERDR_PLUGIN_CONFIG_DIR`, `HERDR_PLUGIN_STATE_DIR`, `HERDR_PLUGIN_CONTEXT_JSON`; panes add `HERDR_PLUGIN_ENTRYPOINT_ID`; event hooks add `HERDR_PLUGIN_EVENT` and `HERDR_PLUGIN_EVENT_JSON`.
- Event hook `on` values are validated against known event names at link time (warning only); `workspace.focused` is in the emitted event catalogue.
- `api snapshot` shape: `.result.snapshot.{workspaces,tabs,panes}`; workspace has `workspace_id, label, number, focused, agent_status`; pane has `pane_id, tab_id, workspace_id, cwd, focused, agent, agent_status`.
- `agent focus <target>` accepts a pane id and jumps workspace + tab + pane in one call.
- `agent read <target> --source visible --format ansi` emits raw scrollback text (not a JSON envelope).
- Keybind syntax: `[[keys.command]]` with `key`, `type = "plugin_action"`, `command = "<plugin.id.action>"`.
- Built-in Goto picker (`prefix+g`) already jumps to agents with status filters; kept alongside ours.
