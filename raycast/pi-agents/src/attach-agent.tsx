import {
  Action,
  ActionPanel,
  Color,
  Form,
  Icon,
  List,
  Toast,
  closeMainWindow,
  confirmAlert,
  showToast,
  useNavigation,
} from "@raycast/api";
import * as path from "path";
import { useCallback, useEffect, useState } from "react";
import { attachAgent, killAgent, listAgents, sendPrompt } from "./backend.ts";
import { showFailure } from "./errors.ts";
import type { AgentEntry } from "./backend.ts";
import { statusColor } from "./status.ts";
import { Transcript } from "./transcript.tsx";

function PromptForm({ agent }: { agent: AgentEntry }) {
  const { pop } = useNavigation();
  const [isSending, setIsSending] = useState(false);
  return (
    <Form
      isLoading={isSending}
      actions={
        <ActionPanel>
          <Action.SubmitForm
            title="Send and Wait"
            onSubmit={async ({ text }: { text: string }) => {
              const trimmed = text.trim();
              if (!trimmed) return;
              setIsSending(true);
              const toast = await showToast({ style: Toast.Style.Animated, title: `Prompting ${agent.title}…` });
              const err = await sendPrompt(agent, trimmed);
              if (err) {
                toast.hide();
                await showFailure("Prompt failed", err);
                setIsSending(false);
                return;
              }
              toast.style = Toast.Style.Success;
              toast.title = `${agent.title} settled`;
              pop();
            }}
          />
        </ActionPanel>
      }
    >
      <Form.TextArea id="text" title="Prompt" placeholder="Message to send to the agent" autoFocus />
    </Form>
  );
}

export default function Command() {
  const [agents, setAgents] = useState<AgentEntry[]>([]);
  const [isLoading, setIsLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const refresh = useCallback(() => {
    listAgents()
      .then((list) => {
        setAgents(list);
        setError(null);
      })
      .catch((err) => setError(err instanceof Error ? err.message : String(err)))
      .finally(() => setIsLoading(false));
  }, []);

  useEffect(() => {
    refresh();
    // 5s rather than 3s: each tick spawns a `herdr agent list` process, and ⌘R
    // is one keystroke away for anything more urgent.
    const timer = setInterval(refresh, 5000);
    return () => clearInterval(timer);
  }, [refresh]);

  async function attach(entry: AgentEntry) {
    const err = await attachAgent(entry);
    if (err) {
      await showFailure("Could not attach", err);
      return;
    }
    await closeMainWindow();
  }

  async function kill(entry: AgentEntry) {
    if (
      await confirmAlert({
        title: `Kill ${entry.title}?`,
        message: "The pi process inside it is terminated.",
        primaryAction: { title: "Kill" },
      })
    ) {
      const err = await killAgent(entry);
      if (err) {
        await showFailure("Could not kill the agent", err);
      } else {
        await showToast({ style: Toast.Style.Success, title: `Killed ${entry.title}` });
      }
      refresh();
    }
  }

  return (
    <List isLoading={isLoading} searchBarPlaceholder="Filter pi agents...">
      {error ? (
        <List.EmptyView
          icon={{ source: Icon.ExclamationMark, tintColor: Color.Red }}
          title="Failed to list agents"
          description={error}
        />
      ) : (
        <List.EmptyView
          icon={{ source: Icon.Bolt, tintColor: Color.SecondaryText }}
          title="No running pi agents"
          description="Use “Ask Pi” to start one."
        />
      )}
      {agents.map((a) => (
        <List.Item
          key={a.id}
          icon={{ source: Icon.Bolt, tintColor: statusColor(a.status) }}
          title={a.title}
          accessories={[
            ...(a.status ? [{ tag: { value: a.status, color: statusColor(a.status) } }] : []),
            ...(a.cwd ? [{ text: path.basename(a.cwd), tooltip: a.cwd }] : []),
          ]}
          actions={
            <ActionPanel>
              <Action title="Attach" icon={Icon.Terminal} onAction={() => attach(a)} />
              <Action.Push
                title="Preview Transcript"
                icon={Icon.Text}
                shortcut={{ modifiers: ["cmd"], key: "t" }}
                target={<Transcript agent={a} />}
              />
              <Action.Push
                title="Send Prompt"
                icon={Icon.Message}
                shortcut={{ modifiers: ["cmd"], key: "p" }}
                target={<PromptForm agent={a} />}
              />
              <Action
                title="Kill Agent"
                icon={Icon.Trash}
                style={Action.Style.Destructive}
                shortcut={{ modifiers: ["ctrl"], key: "x" }}
                onAction={() => kill(a)}
              />
              <Action
                title="Refresh"
                icon={Icon.ArrowClockwise}
                shortcut={{ modifiers: ["cmd"], key: "r" }}
                onAction={refresh}
              />
            </ActionPanel>
          }
        />
      ))}
    </List>
  );
}
