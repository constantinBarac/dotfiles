# Raycast platform notes

Facts that cost a rewrite each. Extension code lives one directory up, in `src/`.

## Commands and their arguments

- Raycast shows the argument window only when **every** argument is `required: true`.
- A required text argument cannot be submitted empty. Together with the line above,
  "a prompt that may be empty" is impossible through arguments: marking it
  `required: false` makes a hotkey launch the command directly, with no window.
- The way out is a command with no arguments whose first view is a `List`: the
  search field is the prompt (`searchText` / `onSearchTextChange`), `↵` on the
  single item runs the primary action, and empty input is fine. `src/ask-pi.tsx`
  is the working example.
- A `Form` looks like the obvious place for a text field, and `↵` cannot submit it:
  inside a form `↵` commits the field, the primary action is `⌘↵` by design, and
  setting `shortcut={{ key: "enter", modifiers: [] }}` on `Action.SubmitForm`
  changes nothing. Pick `List` when `↵` has to start the work.
- `mode: "no-view"` reports through `showHUD`; a view closes its own window with
  `closeMainWindow()` before spawning anything.
- Entry points are read from `package.json` commands. Deleting a command's file
  before its manifest entry fails the build with "could not find an entry point for
  the command <name>", and a manifest entry without a file fails it the other way.

## Adding a command: the build is the deploy

- `npm run build` (`./node_modules/.bin/ray build`) **without `-o`**, run from the
  repo, compiles into `~/.config/raycast/extensions/pi-agents/` and pings the running
  app, which re-imports the manifest. New commands show up in root search at once,
  no Raycast restart.
- `-o/--output` builds somewhere else and skips that ping. Files copied into the
  extension directory by hand are inert: Raycast keeps the manifest it last imported,
  so a new command stays unknown (`Command not found: <name> in pi-agents` in the app
  log) even across a restart. Verified 2026-12-03 with a throwaway command.
- `ray develop` deploys the same way and keeps watching; use it only when you want
  rebuild-on-save. Stopping it leaves the deployed extension registered.
- Verify registration without the UI: `open "raycast://extensions/ibar/pi-agents/<name>"`,
  then grep the newest `~/Library/Logs/com.raycast.macos/raycast-x-*.log` for
  `Command not found: <name>`. Absence means it resolved; a bogus name is the positive
  control for the log path. `screencapture` is denied on this machine, so screenshots
  are not a check. A real command's deeplink without arguments only opens its argument
  window and runs nothing.
- Output layout, for debugging a stale install: one bundled `<name>.js` and
  `<name>.js.map` per command, plus `package.json`, `plugin.json` and `assets/`. Stale
  `.js` files from deleted commands stay behind and are harmless (Raycast reads
  `package.json`).
- A new preference needs an entry in `package.json` `preferences[]` and the
  `Preferences` interface in `src/paths.ts`. `raycast-env.d.ts` regenerates on the next
  build, so build before `npm run check` or the generated types are stale.

## Reading the selection (`getSelectedText`)

- Returns the accessibility (AX) selected text of the app Raycast considers frontmost.
- It fails while Raycast's own window holds focus, with `Unable to get selected text
  from frontmost application`. That is the normal case at command launch, not an error.
- It needs Accessibility permission for Raycast (System Settings → Privacy & Security →
  Accessibility).
- Working pattern, implemented in `src/selection.ts`: read once at launch without
  logging, close the window, then retry at 150ms and 400ms. Focus returns to the other
  app asynchronously, so the retries are what succeed.
- Log the frontmost app on failure. It names the app Raycast asked, which separates
  "asked the wrong app" from "no permission" from "nothing highlighted".
- **It falls back to a synthetic copy when the app has no accessibility selection**
  (`raycast/extensions#15756`). With nothing highlighted that copy leaves the
  clipboard alone and the call hands the clipboard back as if it were a selection,
  which looks like "the clipboard was attached". It also replaces the clipboard
  when the fallback does copy.
- The guard: read the clipboard before and after, and treat text that equals an
  unchanged clipboard as no selection (`isStaleClipboard` in `selection-text.ts`).
  Restore the clipboard afterwards, since the fallback clobbered it. Both tested.
- Because a wrong answer here is invisible in a prompt, Ask Pi shows the attached
  text in one line (`previewText`) and offers Start Without Selection on `⌥↵`.

## Ask Overseer: one agent per question

- `src/overseer.ts` spawns a fresh pi agent (`createAgent`, named `overseer`, suffixed
  when one is still live), sends the question with the herdr instructions attached
  (`instructionsFor`), and reads the answer back from `~/.ask-pi/answer.md`.
- Nothing persists between questions, so the instructions travel with every prompt:
  `herdr agent list` / `agent get` / `agent read --source recent-unwrapped`, read-only,
  self excluded.
- The answer file is deleted before each spawn; its existence is the success signal.
  The lock file now serialises two Raycast invocations, not a shared agent.

## Reading an agent's terminal

- `herdr agent read <target> --source recent-unwrapped --lines N --format text` prints
  a plain-text snapshot, not JSON, so it needs its own runner (`runText` in
  `src/herdr.ts`) instead of the JSON one.
- The snapshot keeps box-drawing separators and the status line; `src/transcript.tsx`
  shows it inside a fence so Markdown does not reflow it.

## Dev loop

- `npm run dev` is `ray develop`: builds, hot-reloads into Raycast, and streams the
  extension's `console.log` / `console.error` into that terminal. It never exits, so
  start it in the background and read its output file; the extension console is the
  only runtime visibility the extension has.
- `npm run build` is `ray build`: one shot, exits when done. Use it to verify a change
  instead of polling the dev server.
- `ray` is on `PATH` only inside npm scripts (it resolves from `node_modules/.bin`).
  From a plain shell, call `./node_modules/.bin/ray`.
- Editing `package.json` (arguments, mode, preferences) regenerates `raycast-env.d.ts`.
  Let the dev server rebuild before typechecking, or the generated types are stale.

## Starting an agent from outside Raycast

- Raycast cannot be driven from outside: a `raycast://` deeplink opens a command but
  cannot type into its search field, and there is no AppleScript path to the view.
- `scripts/ask-pi.ts` is the outside entry point, run by plain `node`:
  `node scripts/ask-pi.ts "<prompt>" [--dir <path>]`. It shares `herdr-commands.ts`,
  `naming.ts` and `recent-repos.ts` with the extension, so names, workspace and
  recent-directory memory cannot drift. stdout is one line, `pi agent <name> in <dir>`;
  failures print `error:` and exit 1. `--dry-run` resolves everything without herdr.
- The Discord entry point is the Hermes skill at
  `~/.hermes/skills/software-development/ask-pi/SKILL.md`.

## Guardrails

- `npm run check` runs `tsc -p tsconfig.json`, then `tsc -p tsconfig.check.json`, then
  `node --test tests/*.test.ts`. The second config exists solely to enforce type-only
  imports via `verbatimModuleSyntax`, which cannot run under this extension's CommonJS
  build (TS1295).
- The tests run under plain Node with type stripping, which requires the `.ts`
  extension in test imports (`../src/naming.ts`); `allowImportingTsExtensions` exists
  for that. Only modules with no `@raycast/api` import can be tested: keep the pure
  parts (`naming.ts`, `selection-text.ts`, `herdr-output.ts`) free of it, and put the
  Raycast calls in a sibling module.
- `ray lint` validates the manifest against raycast.com and fails on an `author`
  handle that is not registered there. It is left out of the hook.

## What the shell cannot test
Selection and focus behaviour needs the human, and so does an end-to-end Ask Overseer
run: it spawns a real agent in the herdr session. `osascript` cannot send keystrokes
(Accessibility is not granted to the shell host), so a highlight cannot be seeded from
a script, and Raycast's own selection read cannot be driven. Ask for a manual run.
