import { getPreferenceValues } from "@raycast/api";
import * as herdr from "./herdr.ts";
import { pickName, sanitizeHerdrName, slugFromPrompt } from "./naming.ts";
import { expandDir, expandPath } from "./expand.ts";

export interface AgentEntry {
  /** herdr attach target: agent name, falling back to pane id. */
  id: string;
  title: string;
  status?: string;
  cwd?: string;
  /** herdr hosting tab, used for kill. */
  tabId?: string;
}

interface Preferences {
  defaultDirectory?: string;
}

export function defaultDir(): string {
  return expandDir((getPreferenceValues<Preferences>().defaultDirectory ?? "").trim());
}

/** pi extension loaded by the session-search investigator (kimchi-poor-mans-memory repo). */
export function sessionSearchExtensionPath(): string {
  const configured = (getPreferenceValues<{ sessionSearchExtension?: string }>().sessionSearchExtension ?? "").trim();
  return expandPath(configured) || expandPath("~/castai/src/kimchi-poor-mans-memory/extensions/session-search/index.ts");
}

const STATUS_ORDER: Record<string, number> = { blocked: 0, working: 1, idle: 2, unknown: 3, done: 4 };

export async function listAgents(): Promise<AgentEntry[]> {
  const agents = await herdr.listPiAgents();
  return agents
    .map((a) => ({
      id: a.name ?? a.pane_id,
      title: a.name ?? a.terminal_title_stripped ?? a.pane_id,
      status: a.agent_status,
      cwd: a.cwd,
      tabId: a.tab_id,
    }))
    .sort(
      (a, b) =>
        (STATUS_ORDER[a.status ?? "unknown"] ?? 3) - (STATUS_ORDER[b.status ?? "unknown"] ?? 3) ||
        a.title.localeCompare(b.title),
    );
}

/**
 * Start an agent. A failed initial prompt is reported separately from a failed
 * start: the agent is up and usable, so the caller shows a warning, not a failure.
 */
export async function createAgent(opts: {
  name?: string;
  dir: string;
  prompt?: string;
}): Promise<{ target: string; promptError?: string } | { error: string }> {
  try {
    const liveNames = new Set((await herdr.listPiAgents()).map((a) => a.name));
    const base = sanitizeHerdrName(opts.name ?? "") || sanitizeHerdrName(slugFromPrompt(opts.prompt ?? ""));
    const picked = pickName(base, (n) => liveNames.has(n));
    if ("error" in picked) return picked;
    const name = picked.name;
    const ws = await herdr.ensureWorkspace("ray", opts.dir);
    const seed = ws.rootPaneId && ws.rootTabId ? { paneId: ws.rootPaneId, tabId: ws.rootTabId } : undefined;
    const { target, promptError } = await herdr.createPiAgent({
      name,
      dir: opts.dir,
      workspace: ws.id,
      seed,
      prompt: opts.prompt,
    });
    return { target, promptError };
  } catch (err) {
    return { error: err instanceof Error ? err.message : String(err) };
  }
}

export async function attachAgent(entry: AgentEntry): Promise<string | null> {
  try {
    await herdr.focusAgent(entry.id);
    return null;
  } catch (err) {
    return err instanceof Error ? err.message : String(err);
  }
}

/** Tail of an agent's terminal output, for a look before attaching. */
export async function agentTranscript(
  entry: AgentEntry,
  lines = 120,
): Promise<{ text: string } | { error: string }> {
  try {
    const text = await herdr.readAgentTranscript(entry.id, lines);
    return { text: text || "(no output yet)" };
  } catch (err) {
    return { error: err instanceof Error ? err.message : String(err) };
  }
}

/** Submit a prompt to a running agent and wait for it to settle; returns an error string on failure. */
export async function sendPrompt(entry: AgentEntry, text: string): Promise<string | null> {
  try {
    await herdr.promptAgent(entry.id, text);
    return null;
  } catch (err) {
    return err instanceof Error ? err.message : String(err);
  }
}

export async function killAgent(entry: AgentEntry): Promise<string | null> {
  try {
    if (!entry.tabId) return "no tab id for this agent";
    await herdr.closeTab(entry.tabId);
    return null;
  } catch (err) {
    return err instanceof Error ? err.message : String(err);
  }
}
