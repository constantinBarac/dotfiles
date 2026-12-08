# herdr-tmux-keybindings Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make Herdr’s keybindings match the tmux bindings defined in `dotfiles/tmux/config/tmux.conf`, and wire the new Herdr config into the dotfiles install script.

**Architecture:** Add a new `dotfiles/herdr/config.toml` that overrides Herdr’s default `[keys]` section and adds popup-style custom commands. Update `install.sh` to symlink that file to `~/.config/herdr/config.toml`. Validate with `herdr config check` and a live Herdr smoke test.

**Tech Stack:** Herdr (`~/.local/bin/herdr`), TOML, tmux keybinding conventions, Bash install script.

---

## File map

| File | Purpose |
|------|---------|
| `dotfiles/herdr/config.toml` | New Herdr config with tmux-aligned keys, theme, and popup commands. |
| `dotfiles/install.sh` | Add a `link_file` call for the new Herdr config. |

---

## Task 1: Create the Herdr config file

**Files:**
- Create: `dotfiles/herdr/config.toml`

**Rationale for the keymap**

Your tmux prefix is `C-a`, so Herdr’s prefix becomes `ctrl+a`.  Most tmux actions map naturally to Herdr concepts:

| tmux binding (after `C-a`) | Herdr action | Config value |
|---|---|---|
| `c` | New tab | `new_tab = "prefix+c"` |
| `r` | Rename tab | `rename_tab = "prefix+r"` |
| `R` | Rename workspace | `rename_workspace = "prefix+R"` |
| `\|` | Split vertical | `split_vertical = "prefix+\|"` |
| `_` | Split horizontal | `split_horizontal = "prefix+_"` |
| `C-[` / `C-]` | Previous / next tab | `previous_tab = "prefix+ctrl+["`, `next_tab = "prefix+ctrl+]"` |
| `[` / `]` | Cycle pane previous / next | `cycle_pane_previous = "prefix+["`, `cycle_pane_next = "prefix+]"` |
| `Tab` | Last pane (closest to last-window) | `last_pane = "prefix+tab"` |
| `C-o` | Swap pane down | `swap_pane_down = "prefix+ctrl+o"` |
| `+` | Zoom | `zoom = "prefix+plus"` |
| `x` | Close pane | `close_pane = "prefix+x"` |
| `X` | Close tab | `close_tab = "prefix+shift+x"` |
| `Q` | Close workspace (tmux: kill session) | `close_workspace = "prefix+Q"` |
| `d` | Detach | `detach = "prefix+d"` |
| `C-s` | Toggle sidebar (tmux: status bar) | `toggle_sidebar = "prefix+ctrl+s"` |
| `M-1..9` | Switch tab 1-9 | `switch_tab = "alt+1..9"` |
| `M-Up` | Copy mode | `copy_mode = "alt+up"` |
| `g` | lazygit popup | Custom `keys.command` |
| `K` | k9s popup | Custom `keys.command` |
| `H` | htop popup | Custom `keys.command` |
| `M-t` | Scratch popup | Custom `keys.command` |

`goto` is moved from `prefix+g` to `prefix+G` so `prefix+g` can stay free for the lazygit popup.

- [ ] **Step 1: Write the config file**

```toml
# ~/.config/herdr/config.toml
# Keybindings aligned with dotfiles/tmux/config/tmux.conf

[theme]
name = "catppuccin"

[terminal]
new_cwd = "follow"

[keys]
prefix = "ctrl+a"

# Tab/workspace creation & naming
new_tab = "prefix+c"
rename_tab = "prefix+r"
rename_workspace = "prefix+R"

# Tab navigation
previous_tab = "prefix+ctrl+["
next_tab = "prefix+ctrl+]"
switch_tab = "alt+1..9"

# Pane cycling & focus
cycle_pane_previous = "prefix+["
cycle_pane_next = "prefix+]"
last_pane = "prefix+tab"

# Pane splitting
split_vertical = "prefix+|"
split_horizontal = "prefix+_"

# Pane arrangement
swap_pane_down = "prefix+ctrl+o"
zoom = "prefix+plus"

# Closing things
close_pane = "prefix+x"
close_tab = "prefix+shift+x"
close_workspace = "prefix+Q"

# Session control
detach = "prefix+d"

# UI toggles
toggle_sidebar = "prefix+ctrl+s"

# Copy mode (tmux uses Alt+Up)
copy_mode = "alt+up"

# Move goto out of the way of the lazygit popup
goto = "prefix+G"

# Popup commands (tmux-style)
[[keys.command]]
key = "prefix+g"
type = "popup"
command = "lazygit"
width = "80%"
height = "80%"
description = "lazygit popup"

[[keys.command]]
key = "prefix+K"
type = "popup"
command = "k9s"
width = "80%"
height = "80%"
description = "k9s popup"

[[keys.command]]
key = "prefix+H"
type = "popup"
command = "htop"
width = "80%"
height = "80%"
description = "htop popup"

[[keys.command]]
key = "alt+t"
type = "popup"
command = "exec \"${SHELL:-sh}\""
width = "60%"
height = "60%"
description = "scratch terminal popup"
```

- [ ] **Step 2: Validate TOML syntax and keybinding strings**

Run:

```bash
HERDR_CONFIG_PATH="$PWD/dotfiles/herdr/config.toml" herdr config check
```

Expected:

```
config: ok
```

If any punctuation binding (`prefix+|`, `prefix+_`, `prefix+plus`) is rejected, replace it with the nearest valid Herdr binding and document the change in a comment in the file:

- `prefix+|` fallback → `prefix+backslash`
- `prefix+_` fallback → `prefix+minus`
- `prefix+plus` fallback → `prefix+z`

---

## Task 2: Wire the config into the install script

**Files:**
- Modify: `dotfiles/install.sh`

- [ ] **Step 1: Add the Herdr symlink**

Insert this line after the `ghostty` link and before the `nvim` link:

```bash
link_file "$DOTFILES/herdr/config.toml" "$HOME/.config/herdr/config.toml"
```

The relevant section of `install.sh` should look like:

```bash
echo "🔗 Linking Configs..."
link_file "$DOTFILES/zsh/.zshrc" "$HOME/.zshrc"
link_file "$DOTFILES/zsh/.p10k.zsh" "$HOME/.p10k.zsh"
link_file "$DOTFILES/ghostty/config" "$HOME/.config/ghostty/config"
link_file "$DOTFILES/herdr/config.toml" "$HOME/.config/herdr/config.toml"
link_file "$DOTFILES/tmux/config/tmux.conf" "$HOME/.tmux.conf"
link_file "$DOTFILES/nvim" "$HOME/.config/nvim"
link_file "$DOTFILES/claude/CLAUDE.md" "$HOME/.claude/CLAUDE.md"
link_file "$DOTFILES/claude/statusline.sh" "$HOME/.claude/statusline.sh"
```

- [ ] **Step 2: Ensure the Herdr config directory exists**

`herdr` already creates `~/.config/herdr` on first run. If you want the install script to work on a fresh machine before Herdr has run, add a directory-creation guard right before the new link:

```bash
mkdir -p "$HOME/.config/herdr"
link_file "$DOTFILES/herdr/config.toml" "$HOME/.config/herdr/config.toml"
```

---

## Task 3: Install and smoke-test

**Files:**
- No file changes; validation only.

- [ ] **Step 1: Run the install script**

```bash
./install.sh
```

Expected: script completes with `✅ Done! Reload your shell.` and no Herdr config errors.

- [ ] **Step 2: Confirm the symlink**

```bash
ls -l ~/.config/herdr/config.toml
```

Expected: symlink pointing to `.../dotfiles/herdr/config.toml`.

- [ ] **Step 3: Validate with Herdr**

```bash
herdr config check
```

Expected:

```
config: ok
```

- [ ] **Step 4: Reload a running Herdr server (if any)**

```bash
herdr server reload-config
```

If Herdr is not running, start it with:

```bash
herdr
```

- [ ] **Step 5: Manual smoke tests**

Inside Herdr, verify each binding:

1. `Ctrl+a` then `?` opens the keybinding help panel.
2. `Ctrl+a` then `c` creates a new tab.
3. `Ctrl+a` then `r` prompts to rename the active tab.
4. `Ctrl+a` then `|` splits the pane vertically.
5. `Ctrl+a` then `_` splits the pane horizontally.
6. `Alt+1` switches to tab 1 (test `Alt+2`, etc., if tabs exist).
7. `Ctrl+a` then `g` opens a lazygit popup; quit lazygit to return.
8. `Ctrl+a` then `H` opens an htop popup.
9. `Ctrl+a` then `x` closes the focused pane.
10. `Ctrl+a` then `d` detaches from the session.

- [ ] **Step 6: Commit**

```bash
git add dotfiles/herdr/config.toml dotfiles/install.sh
# if the plan file itself should be tracked, also add it:
# git add .kimchi/docs/plans/2026-07-30-herdr-tmux-keybindings.md
git commit -m "feat: align herdr keybindings with tmux config"
```

---

## Notable differences and unmapped bindings

These tmux bindings either have no Herdr equivalent or are intentionally left on mouse/UI defaults:

| tmux binding | Why it is not mapped |
|---|---|
| `L` link window | Herdr has no link-window concept; tabs live inside one workspace. |
| `C-x` kill other windows | Herdr has no "close all other tabs" action. Could be implemented via the socket API later if needed. |
| `D` detach other clients | Herdr does not expose per-client detach. |
| `C-u` merge session | No Herdr equivalent. |
| `C-e` edit config, `C-r` reload config | Herdr already has `prefix+shift+r` for reload; editing config is done outside Herdr. |
| `m` / `M` monitor activity/silence | Herdr has built-in agent state monitoring in the sidebar. |
| `f` tmux-sessionizer | Replaced by Herdr’s `goto` (`prefix+G`) and workspace picker. |
| Mouse / copy-mode vi details | Herdr copy mode keeps its own vi-style defaults; only the entry key is aligned. |

---

## Self-review checklist

- [x] **Spec coverage:** Every major tmux keybinding in `tmux.conf` is either mapped to Herdr or explicitly listed as unmapped above.
- [x] **No placeholders:** All config values, file paths, and commands are concrete.
- [x] **Type consistency:** Keybinding strings use Herdr’s documented `prefix+...` / modifier syntax consistently.
- [x] **Testability:** Validation starts with `herdr config check`, then the install script, then live smoke tests.
