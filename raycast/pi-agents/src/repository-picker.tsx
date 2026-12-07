import { Action, ActionPanel, Icon, List } from "@raycast/api";
import { useEffect, useState } from "react";
import { defaultDir } from "./backend.ts";
import { cwdFromFinder } from "./finder.ts";
import { launch } from "./launch.ts";
import type { Selection } from "./selection-text.ts";
import { orderRepos, scanRepos } from "./workspaces.ts";
import type { RepoEntry } from "./workspaces.ts";

/**
 * Repository list, reached from Ask Pi with ⌘↵. Kept as a pushed view rather
 * than its own command so both entry points share one launch path.
 */
export function RepositoryPicker(props: { prompt: string; selection: Selection | null }) {
  const [repos, setRepos] = useState<RepoEntry[]>([]);
  const [loading, setLoading] = useState(true);
  const [finderDir, setFinderDir] = useState<string | null>(null);

  useEffect(() => {
    let cancelled = false;
    cwdFromFinder().then((dir) => {
      if (!cancelled) setFinderDir(dir);
    });
    Promise.resolve()
      .then(() => scanRepos())
      .then((all) => {
        if (cancelled) return;
        setRepos(orderRepos(all));
        setLoading(false);
      })
      .catch(() => {
        if (cancelled) return;
        setRepos([]);
        setLoading(false);
      });
    return () => {
      cancelled = true;
    };
  }, []);

  const start = (dir: string) => launch({ prompt: props.prompt, dir, selection: props.selection, remember: true });

  return (
    <List isLoading={loading} searchBarPlaceholder="Repository…" navigationTitle={props.prompt || "Ask Pi"}>
      {!loading && repos.length === 0 && (
        <List.EmptyView
          title="No repositories found"
          description="Set the workspace roots preference, e.g. ~/castai/src"
          actions={
            <ActionPanel>
              <Action title="Run in Default Directory" icon={Icon.Play} onAction={() => start(defaultDir())} />
            </ActionPanel>
          }
        />
      )}
      {finderDir && (
        <List.Item
          icon={Icon.Finder}
          title="Finder selection"
          subtitle={finderDir}
          actions={
            <ActionPanel>
              <Action title="Run Here" icon={Icon.Play} onAction={() => start(finderDir)} />
            </ActionPanel>
          }
        />
      )}
      {repos.map((repo) => (
        <List.Item
          key={repo.dir}
          icon={Icon.Folder}
          title={repo.name}
          subtitle={repo.dir}
          keywords={[repo.dir]}
          actions={
            <ActionPanel>
              <Action title={`Run in ${repo.name}`} icon={Icon.Play} onAction={() => start(repo.dir)} />
            </ActionPanel>
          }
        />
      ))}
    </List>
  );
}
