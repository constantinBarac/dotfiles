import { runJson, runText } from "./herdr-cli.ts";
import { arrayOf, resultOf, HerdrError } from "./herdr-output.ts";
import { sleep } from "./util.ts";

/**
 * The herdr command surface with the binary injected, so both the extension
 * (configured path) and `scripts/ask-pi.ts` (flags/env) drive the same code.
 * No Raycast import here.
 */

export interface RawAgent {
  agent: string;
  agent_status: string;
  name?: string;
  pane_id: string;
  tab_id: string;
  workspace_id: string;
  cwd: string;
  terminal_title_stripped?: string;
  focused?: boolean;
}

export interface WorkspaceHandle {
  id: string;
  /** Set only when the workspace was just created: its default tab and pane, empty and ready for seeding. */
  rootTabId?: string;
  rootPaneId?: string;
}

const json = (bin: string, args: string[], timeoutMs?: number) => runJson(bin, args, timeoutMs);

export async function listPiAgents(bin: string): Promise<RawAgent[]> {
  const args = ["agent", "list"];
  const agents = arrayOf<RawAgent>(await json(bin, args), args, "agents");
  return agents.filter((a) => a.agent === "pi");
}

/** Find or create the workspace hosting extension-spawned agents. */
export async function ensureWorkspace(bin: string, label: string, cwd: string): Promise<WorkspaceHandle> {
  const listArgs = ["workspace", "list"];
  const workspaces = arrayOf<{ workspace_id: string; label?: string }>(
    await json(bin, listArgs),
    listArgs,
    "workspaces",
  );
  const existing = workspaces.find((w) => w.label === label);
  if (existing) return { id: existing.workspace_id };
  const createArgs = ["workspace", "create", "--cwd", cwd, "--label", label, "--no-focus"];
  const res = resultOf(await json(bin, createArgs), createArgs);
  const id = ((res.workspace as Record<string, unknown>) ?? {}).workspace_id as string | undefined;
  const rootTabId = ((res.tab as Record<string, unknown>) ?? {}).tab_id as string | undefined;
  const rootPaneId = ((res.root_pane as Record<string, unknown>) ?? {}).pane_id as string | undefined;
  if (!id) {
    throw new HerdrError("bad_output", "herdr workspace create returned no workspace id");
  }
  return { id, rootTabId, rootPaneId };
}

export async function createPiAgent(
  bin: string,
  opts: {
    name: string;
    dir: string;
    workspace: string;
    /** A fresh workspace's default tab/pane to seed instead of opening a second tab. */
    seed?: { paneId: string; tabId: string };
    prompt?: string;
    /** Extra pi argv after the `--` separator, e.g. ["--extension", path]. */
    piArgs?: string[];
  },
): Promise<{ target: string; tabId: string; promptError?: string }> {
  const label = `pi-${opts.name}`;
  let paneId: string;
  let tabId: string;
  let ownsTab: boolean;
  if (opts.seed) {
    paneId = opts.seed.paneId;
    tabId = opts.seed.tabId;
    ownsTab = false;
    await json(bin, ["tab", "rename", tabId, label]).catch(() => undefined);
  } else {
    const tabArgs = ["tab", "create", "--workspace", opts.workspace, "--cwd", opts.dir, "--label", label, "--no-focus"];
    const res = resultOf(await json(bin, tabArgs), tabArgs);
    paneId = ((res.root_pane as Record<string, unknown>) ?? {}).pane_id as string;
    tabId = ((res.tab as Record<string, unknown>) ?? {}).tab_id as string;
    ownsTab = true;
    if (!paneId || !tabId) {
      throw new HerdrError("bad_output", "herdr tab create returned no pane or tab id");
    }
  }

  // The prompt is submitted AFTER startup via `agent prompt`, not baked into the
  // start args: a long first turn would block herdr's startup readiness gate
  // (30s timeout) and our cleanup would kill the live agent.
  const startArgs = [
    "agent",
    "start",
    opts.name,
    "--kind",
    "pi",
    "--pane",
    paneId,
    "--",
    "--name",
    opts.name,
    ...(opts.piArgs ?? []),
  ];
  // A fresh tab's shell needs a moment to reach the interactive prompt; herdr
  // rejects agent start with agent_pane_busy until then. Retry that code only.
  const maxAttempts = 12;
  for (let attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      await json(bin, startArgs);
      let promptError: string | undefined;
      if (opts.prompt) {
        try {
          await json(bin, ["agent", "prompt", opts.name, opts.prompt]);
        } catch (err) {
          // The agent is up and usable; only the initial prompt failed to submit.
          promptError = err instanceof Error ? err.message : String(err);
        }
      }
      return { target: opts.name, tabId, promptError };
    } catch (err) {
      const retryable = err instanceof HerdrError && err.code === "agent_pane_busy";
      if (!retryable || attempt === maxAttempts) {
        if (ownsTab) await json(bin, ["tab", "close", tabId]).catch(() => undefined);
        throw err;
      }
      await sleep(750);
    }
  }
  throw new HerdrError("unreachable", "agent start retry loop exited unexpectedly");
}

/** Submit a prompt without waiting for the agent to settle. */
export async function sendPrompt(bin: string, target: string, text: string): Promise<void> {
  await json(bin, ["agent", "prompt", target, text]);
}

/** Submit a prompt and wait for the agent to settle (idle/done/blocked). */
export async function promptAgent(bin: string, target: string, text: string, waitMs = 120_000): Promise<void> {
  // execFile's kill must come after herdr's own timeout, so the caller sees
  // herdr's `timeout` error rather than a bare killed-process message.
  await json(bin, ["agent", "prompt", target, text, "--wait", "--timeout", String(waitMs)], waitMs + 10_000);
}

/** Tail of an agent's terminal, unwrapped so long lines stay readable. */
export function readAgentTranscript(bin: string, target: string, lines = 120): Promise<string> {
  return runText(bin, [
    "agent",
    "read",
    target,
    "--source",
    "recent-unwrapped",
    "--lines",
    String(lines),
    "--format",
    "text",
  ]);
}

export async function focusAgent(bin: string, target: string): Promise<void> {
  await json(bin, ["agent", "focus", target]);
}

export async function closeTab(bin: string, tabId: string): Promise<void> {
  await json(bin, ["tab", "close", tabId]);
}
