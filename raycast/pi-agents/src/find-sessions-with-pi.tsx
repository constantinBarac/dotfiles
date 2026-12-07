import { Action, ActionPanel, Icon, List } from "@raycast/api";
import { useEffect, useState } from "react";
import { defaultDir, sessionSearchExtensionPath } from "./backend.ts";
import { cwdFromFinder } from "./finder.ts";
import { launch } from "./launch.ts";
import { herdrBin } from "./paths.ts";
import { findOrCreateInvestigator } from "./session-investigator.ts";
import { readSelection } from "./selection.ts";
import type { Selection } from "./selection-text.ts";
import { previewText } from "./selection-text.ts";
import { mostRecentRepoDir } from "./workspaces.ts";

/**
 * Find Sessions with Pi: same prompt/selection/directory flow as Ask Pi, but
 * the agent is a dedicated session-search investigator with the sessions_*
 * tools. Primary action starts a fresh investigator; ⌥↵ continues the live
 * one. Answers appear in the pi terminal, not in Raycast.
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
      ? `${selection.text.length} chars of selection, attached after the question`
      : "No selection: type a question above";

  const subtitle = prompt.trim()
    ? hint
    : selection
      ? `Ask about “${previewText(selection.text)}”`
      : dir
        ? `in ${dir}`
        : "resolving directory…";

  function go(reuse: boolean) {
    void launch({
      prompt,
      dir: dir ?? defaultDir(),
      selection,
      remember: true,
      create: (fullPrompt) =>
        findOrCreateInvestigator(herdrBin(), {
          question: fullPrompt,
          dir: dir ?? defaultDir(),
          extensionPath: sessionSearchExtensionPath(),
          reuse,
        }),
    });
  }

  return (
    <List
      searchText={prompt}
      onSearchTextChange={setPrompt}
      searchBarPlaceholder="Which sessions? Ticket, PR/MR, topic or date — can be empty if text is selected"
      navigationTitle="Find Sessions with Pi"
    >
      <List.Item
        icon={Icon.MagnifyingGlass}
        title={prompt.trim() || (selection ? "Find sessions for the selection" : "Find sessions")}
        subtitle={subtitle}
        accessories={selection ? [{ tag: { value: `${selection.text.length} chars` } }] : []}
        actions={
          <ActionPanel>
            <Action title="Find Sessions" icon={Icon.Play} onAction={() => go(false)} />
            <Action
              title="Continue Last Investigator"
              icon={Icon.ArrowClockwise}
              shortcut={{ modifiers: ["opt"], key: "enter" }}
              onAction={() => go(true)}
            />
          </ActionPanel>
        }
      />
    </List>
  );
}
