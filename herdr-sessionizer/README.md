# herdr-sessionizer (ibar.sessionizer)

tmux-sessionizer for [herdr](https://herdr.dev/), adapted from
[salkhalil/herdr-sessionizer](https://github.com/salkhalil/herdr-sessionizer)
and retargeted to herdr 0.9.5. One keybind opens a popup fzf picker over your
open workspaces and your zoxide git roots; selecting an open workspace focuses
it, selecting a directory creates a workspace there with your template tabs
(default: a single plain shell tab).

Open workspaces are ordered by how recently anything focused them — a
`workspace.focused` event hook records every focus, no matter whether it came
from this picker, the sidebar, the Goto picker, or number keys — with the
current workspace last, so `prefix+f`, `enter` toggles between your two most
recent workspaces, like tmux's `switch-client -l`.

Press `tab` inside the picker to flip to the **agent view**: one row per pane
with a detected agent, most urgent first (`blocked > done > working > idle`),
with a live-screen preview so you can read a blocked prompt before jumping.

## Install

```sh
herdr plugin link ~/dotfiles/herdr-sessionizer
```

Keybinds in `~/.config/herdr/config.toml`:

```toml
[[keys.command]]
key = "prefix+f"
type = "plugin_action"
command = "ibar.sessionizer.pick"
description = "fuzzy-switch workspace"

[[keys.command]]
key = "prefix+a"
type = "plugin_action"
command = "ibar.sessionizer.agents"
description = "jump to an agent"
```

Then `herdr server reload-config` (or `prefix+ctrl+r`).

Standalone CLI (optional):

```sh
ln -s ~/dotfiles/herdr-sessionizer/bin/sessionizer ~/.local/bin/sessionizer
```

`sessionizer` opens the picker, `sessionizer --agents` the agent view,
`sessionizer <dir>` switches or creates directly — handy for scripting.

## Requirements

`herdr` ≥ 0.9.5, `fzf` ≥ 0.45, `jq`, `bash`. `zoxide` is recommended but
optional — without it the picker only offers open workspaces and `extra_dirs`.

## Configuration

First run writes `config.json` to the plugin config dir
(`herdr plugin config-dir ibar.sessionizer`):

```json
{
  "template": [
    { "tab": "main" }
  ],
  "git_roots_only": true,
  "extra_dirs": [],
  "overrides": [
    {
      "match": "*/work/*",
      "template": [
        { "tab": "cc", "command": "claude" },
        { "tab": "dev", "command": "pnpm dev" },
        { "tab": "scratch" }
      ]
    }
  ]
}
```

- `template` — tabs for new workspaces. The first entry renames the initial
  tab and gets focus; `command` is typed into the tab's shell (arguments
  work), and omitting it leaves a plain shell.
- `git_roots_only` — set `false` to offer every zoxide directory, not just
  git roots.
- `extra_dirs` — directories always offered regardless of zoxide/git
  (leading `~` is expanded).
- `overrides` — per-project templates: the first entry whose glob `match`es
  the new workspace's directory replaces `template`. Overrides live in your
  config, never in the target repo, so cloned code can't inject commands into
  fresh shells.

Switch history lives in the plugin state dir and is written only by the
`workspace.focused` hook; the picker reads it for recency ordering.

Design details and verified API notes: [docs/design.md](docs/design.md).
