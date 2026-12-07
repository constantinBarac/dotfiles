# Local Raycast tools

## Herdr Island picker

Build and install the app with Swift 6 and the macOS developer tools:

```bash
bash "$HOME/dotfiles/herdr-island/setup.sh"
```

Add `--kimchi` to install the bundled bridge as well. Setup does not replace an existing app or start any processes. See the [Island README](../herdr-island/README.md) for Herdr prerequisites.

In Raycast, open **Settings → Script Commands → Add Script Directory**, select `~/dotfiles/herdr-island/scripts/raycast`, and assign **⌥I** to **Herdr Island Picker**.

## Pi Agents

With Raycast and Node.js 24 installed, run:

```bash
cd "$HOME/dotfiles/raycast/pi-agents"
npm ci
npm run check
npm run build
```

Use Raycast’s **Import Extension** command and select the `pi-agents` directory. Configure extension preferences for your own paths and tools. This is the tracked source from revision `714e2ba`; keep it in authorized channels. Company-specific break-glass commands still require separately provisioned scripts and existing access. This setup does not install or run those scripts.
