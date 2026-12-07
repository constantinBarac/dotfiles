import { Action, ActionPanel, Icon, List } from "@raycast/api";
import { useEffect, useState } from "react";
import { defaultDir } from "./backend.ts";
import { cwdFromFinder } from "./finder.ts";
import { launch } from "./launch.ts";
import { RepositoryPicker } from "./repository-picker.tsx";
import { readSelection } from "./selection.ts";
import type { Selection } from "./selection-text.ts";
import { previewText } from "./selection-text.ts";
import { mostRecentRepoDir } from "./workspaces.ts";

/**
 * A List rather than command arguments: Raycast shows an argument window only
 * when every argument is required, and a required argument cannot be submitted
 * empty, so one hotkey could not cover "typed prompt" and "selection only".
 * Holding the prompt in the search field also keeps ↵ as the primary action,
 * which a Form binds to ⌘↵.
 */
export default function Command() {
  const [prompt, setPrompt] = useState("");
  const [selection, setSelection] = useState<Selection | null>(null);
  const [reading, setReading] = useState(true);
  const [dir, setDir] = useState<string | null>(null);

  // Usually misses: Raycast holds focus, so the real read happens in launch()
  // once the window is gone. A hit here is only a better hint.
  useEffect(() => {
    let cancelled = false;
    readSelection().then((s) => {
      if (cancelled) return;
      setSelection(s);
      setReading(false);
    });
    // Finder selection beats the repo used last, which beats the preference.
    cwdFromFinder()
      .then((finderDir) => {
        if (!cancelled) setDir(finderDir ?? mostRecentRepoDir() ?? defaultDir());
      })
      .catch(() => {
        if (!cancelled) setDir(defaultDir());
      });
    return () => {
      cancelled = true;
    };
  }, []);

  const hint = reading
    ? "Checking for a selection…"
    : selection
      ? `${selection.text.length} chars of selection, attached after the prompt`
      : "No selection: type a prompt above";

  // Show what would be attached: the platform read can hand back a selection
  // nobody highlighted, so it has to be visible before ↵ sends it.
  const subtitle = prompt.trim()
    ? hint
    : selection
      ? `Attach “${previewText(selection.text)}”`
      : dir
        ? `in ${dir}`
        : "resolving directory…";

  return (
    <List
      searchText={prompt}
      onSearchTextChange={setPrompt}
      searchBarPlaceholder="What should the agent do? Can be empty if text is selected"
      navigationTitle="Ask Pi"
    >
      <List.Item
        icon={Icon.Terminal}
        title={prompt.trim() || (selection ? "Start with the selection" : "Start agent")}
        subtitle={subtitle}
        accessories={selection ? [{ tag: { value: `${selection.text.length} chars` } }] : []}
        actions={
          <ActionPanel>
            <Action
              title="Start Agent"
              icon={Icon.Play}
              onAction={() => launch({ prompt, dir: dir ?? defaultDir(), selection, remember: true })}
            />
            {selection && (
              <Action
                title="Start Without Selection"
                icon={Icon.XmarkCircle}
                shortcut={{ modifiers: ["opt"], key: "enter" }}
                onAction={() => launch({ prompt, dir: dir ?? defaultDir(), selection: null, remember: true })}
              />
            )}
            <Action.Push
              title="Choose Repository…"
              icon={Icon.Folder}
              shortcut={{ modifiers: ["cmd"], key: "enter" }}
              target={<RepositoryPicker prompt={prompt} selection={selection} />}
            />
          </ActionPanel>
        }
      />
    </List>
  );
}
