# Herdr Island

A macOS island monitor for agents in every discovered local Herdr session, on every connected display. It stays visible when idle. Hover to see Needs attention, Working, Newly done, and a collapsed Idle section, newest first within each section. Click an agent row to focus its Herdr pane in Ghostty.

## Build and run

Build the local bundle with `bash scripts/build-app.sh`. Open `dist/Herdr Island.app` in Finder when ready. The app has no Dock icon; use its terminal-shaped menu-bar item for executable selection and Quit.

Requires macOS 12+, the Swift toolchain and an installed Herdr executable. Developed against Swift 6.3.3 and Herdr 0.9.5. The macOS 12 deployment target is not evidence of testing on macOS 12 hardware.

GUI launches may have a different PATH. The app checks PATH and conventional Homebrew/local locations. If it cannot locate Herdr, select the executable from the menu-bar item. An explicitly selected missing file must be selected again rather than silently using another binary.

## Optional Kimchi status bridge

The app bundle includes the custom Kimchi bridge and its installer. After putting `Herdr Island.app` in `/Applications`, run:

```bash
bash "/Applications/Herdr Island.app/Contents/Resources/KimchiBridge/install-kimchi-bridge.sh"
```

The script installs `herdr-agent-state.ts` into `~/.config/kimchi/harness/extensions/` (or the `extensions/` directory under `$KIMCHI_CODING_AGENT_DIR` if set). It leaves an identical copy alone. If a different copy exists, add `--replace` only if you want to replace it. The installer prints the backup path. To roll back, copy that backup over the installed file, or remove the installed file if there was no prior bridge.

Quit and reopen Kimchi inside Herdr, then check `herdr agent list` for `kimchi`. No Herdr registration or restart is needed. The installer does not change the Island, start or stop processes, or need `sudo`. The running bridge reports lifecycle status over the local Herdr socket and writes local diagnostics in the Kimchi harness directory.

## States and completions

Working, blocked, unknown and unavailable counts are separate. Disconnected sessions do not contribute stale live counts. No running sessions is distinct from connected sessions without agents.

Completion markers mean unread **in this app**, not unread in Herdr. First observation establishes a baseline. Hovering does not acknowledge completions. Click a row’s mint checkmark to mark it seen without switching panes, or jump successfully to that pane. Acknowledgments are shared across displays. New completions replace an agent's pending marker; this counts agents, not turns. A new working turn does not clear a prior unread completion.

Acknowledgments persist in `~/Library/Application Support/HerdrIsland/completions.json`. Missing/corrupt history starts at baseline with a diagnostic. Disconnects and fast transitions can hide work; this is not an audit log. Automatic monitoring stays read-only. No prompts, approvals or terminal-output reads are performed. An explicit row click is the only action that changes Herdr focus; Herdr also marks that target seen. Island unread markers remain independent.

## Click to focus

Keep Herdr attached in a single Ghostty window/tab/terminal. Clicking a row revalidates its current terminal identity, focuses the pane through its exact session socket, then brings Ghostty forward and collapses the island. It sends no terminal input. Pending clicks disable row buttons, and failures show a diagnostic without success dismissal.

Requires Ghostty 1.3+ with [AppleScript support](https://ghostty.org/docs/features/applescript). The first click may request macOS Automation permission for Herdr Island to control Ghostty. If denied, enable it in System Settings → Privacy & Security → Automation. Additional Ghostty windows, tabs or splits are rejected rather than guessed. The app does not attach a detached Herdr session or switch which session runs inside Ghostty; the target session must already be attached there.

## Raycast keyboard picker

Add `/Users/ibar/castai/src/sandbox/herdr-island/scripts/raycast` in Raycast Settings → Script Commands, then set the **Herdr Island Picker** command’s hotkey to **⌥I**. Raycast owns the shortcut; Herdr Island does not monitor global keystrokes.

Press **⌥I** to open the picker on the display under the pointer. Press **⌥I** again to close it without selecting. Use **j/k** to move down/up, **l** to focus the selected pane in Ghostty, **i** to show or hide idle agents, or **h** to close. Arrow keys, Return, and Esc still work. Live updates keep the same agent highlighted; removal clears the selection rather than silently targeting another pane.

Press **/** in the picker to search Herdr tab names. Search matches partial names regardless of case and includes idle agents. Use **↑/↓** to select, **Return** to focus, or **Esc** to close the picker.

Newest first means the last Herdr agent state transition, not the last terminal output. Within a session the app uses Herdr’s transition sequence; across sessions it uses when it observed changes. Status age measures time since the Island observed the transition. Initial and reconnected snapshots show no age until a change is observed.

## Tests

Run `bash scripts/test.sh`. The script supplies explicit search paths for built-in Swift Testing in Command Line Tools; no test dependency is downloaded. The installed Testing framework requires macOS 14+ for tests, independently of the app's deployment target.

Run `bash scripts/test-kimchi-installer.sh` to exercise the installer against an isolated config.

For an opt-in read-only handshake against running local sessions, run `HERDR_ISLAND_LIVE_CHECK=1 bash scripts/test.sh --filter LiveHerdrTests`. It prints only version/protocol and aggregate agent counts. Never launches or stops agents.

## Verification and limitations

See [.kimchi/docs/verification.md](.kimchi/docs/verification.md) for actual commands and outstanding hardware checks. Full-screen behavior, Spaces, hot-plugging, sleep/wake and mixed-display layout require manual validation. There is no app installer, updater, launch-at-login integration or notarization.
