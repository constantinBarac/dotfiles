import { Action, ActionPanel, Detail, Icon } from "@raycast/api";
import { useCallback, useEffect, useState } from "react";
import { attachAgent, agentTranscript } from "./backend.ts";
import type { AgentEntry } from "./backend.ts";

/** Read-only tail of an agent's terminal, refreshed on open and on ⌘R. */
export function Transcript({ agent }: { agent: AgentEntry }) {
  const [body, setBody] = useState("Reading the terminal…");
  const [loading, setLoading] = useState(true);

  const load = useCallback(() => {
    setLoading(true);
    agentTranscript(agent).then((result) => {
      setBody("text" in result ? fence(result.text) : `**Error:** ${result.error}`);
      setLoading(false);
    });
  }, [agent.id]);

  useEffect(load, [load]);

  return (
    <Detail
      isLoading={loading}
      navigationTitle={agent.title}
      markdown={body}
      actions={
        <ActionPanel>
          <Action title="Reload" icon={Icon.ArrowClockwise} onAction={load} />
          <Action title="Attach" icon={Icon.Terminal} onAction={() => attachAgent(agent)} />
        </ActionPanel>
      }
    />
  );
}

/** Terminal snapshots carry box drawing and wide lines: a fence keeps Markdown from eating them. */
function fence(text: string): string {
  return `\`\`\`\n${text.replace(/```/g, "'''")}\n\`\`\``;
}
