import * as fs from "fs";
import * as os from "os";
import * as path from "path";
import * as herdr from "./herdr.ts";
import { createAgent, defaultDir } from "./backend.ts";

/** Name base for the throwaway agent that answers one question. */
export const ASK_AGENT_NAME = "overseer";

const ANSWER_DIR = path.join(os.homedir(), ".ask-pi");
const ANSWER_FILE = path.join(ANSWER_DIR, "answer.md");
const LOCK_FILE = path.join(ANSWER_DIR, "ask.lock");
const STALE_LOCK_MS = 600_000;
const READ_CAP = 50_000;
/** A fresh agent has to boot, read a few transcripts, and write the file. */
const ANSWER_WAIT_MS = 240_000;

function errMsg(err: unknown): string {
  return err instanceof Error ? err.message : String(err);
}

function readAnswer(): string {
  const fd = fs.openSync(ANSWER_FILE, "r");
  try {
    const size = fs.fstatSync(fd).size;
    const start = Math.max(0, size - READ_CAP);
    const buf = Buffer.alloc(size - start);
    fs.readSync(fd, buf, 0, buf.length, start);
    return buf.toString("utf8");
  } finally {
    fs.closeSync(fd);
  }
}

interface LockInfo {
  /** Agent answering the in-flight question; empty between acquire and spawn. */
  agent: string;
  at: number;
}

function writeLock(agent: string): boolean {
  try {
    fs.writeFileSync(LOCK_FILE, JSON.stringify({ agent, at: Date.now() } satisfies LockInfo), { flag: "wx" });
    return true;
  } catch {
    return false;
  }
}

function readLock(): LockInfo | null {
  try {
    const raw = JSON.parse(fs.readFileSync(LOCK_FILE, "utf8")) as Partial<LockInfo>;
    return { agent: typeof raw.agent === "string" ? raw.agent : "", at: typeof raw.at === "number" ? raw.at : 0 };
  } catch {
    return null;
  }
}

/** A lock is stale when it is old, unreadable, or names an agent that is gone. */
async function lockIsStale(): Promise<boolean> {
  const info = readLock();
  if (!info) return true;
  if (Date.now() - info.at > STALE_LOCK_MS) return true;
  if (!info.agent) return false; // still choosing a name: held, not stale
  try {
    return !(await herdr.listPiAgents()).some((a) => a.name === info.agent);
  } catch {
    // Cannot ask herdr whether the agent lives: do not steal a live lock.
    return false;
  }
}

async function acquireLock(): Promise<boolean> {
  fs.mkdirSync(ANSWER_DIR, { recursive: true });
  if (writeLock("")) return true;
  if (!(await lockIsStale())) return false;
  fs.rmSync(LOCK_FILE, { force: true });
  return writeLock("");
}

/** Attach the spawned agent's name to the lock so the next ask can test its liveness. */
function ownLock(agent: string): void {
  try {
    fs.writeFileSync(LOCK_FILE, JSON.stringify({ agent, at: Date.now() } satisfies LockInfo));
  } catch {
    // best effort: the lock still expires by age
  }
}

function releaseLock(): void {
  fs.rmSync(LOCK_FILE, { force: true });
}

/**
 * The instructions that make the spawned agent able to find the other agents.
 * Sent with every question: the agent is one-shot, so it cannot rely on having
 * been primed earlier, and it must not be able to touch anything it reads.
 */
export function instructionsFor(self: string): string {
  return [
    `You are \`${self}\`, a throwaway supervisor answering exactly one question about the pi agents running in this herdr session.`,
    "Read the session through the herdr CLI (on PATH); every command below prints JSON.",
    "`herdr agent list` names every live agent with its kind, agent_status (idle/working/blocked/done/unknown), cwd, and terminal_title_stripped.",
    "`herdr agent get <name>` gives one agent's state.",
    "`herdr agent read <name> --source recent-unwrapped --lines 120` gives the tail of that agent's transcript, which is where what it is doing and where it is stuck shows up.",
    `Exclude yourself (\`${self}\`) from every report.`,
    "Never send input to any agent: no `herdr agent prompt`, `herdr agent send-keys`, or `herdr pane run` against anyone. You observe only.",
    "Answer in Markdown: blocked agents first, then one line per agent with name, status, and what it is doing; say plainly when nothing is running.",
    `Write the full answer to \`${ANSWER_FILE}\`, overwriting it, before you finish your turn — even when the answer is "nothing is running" or an error.`,
    "Keep your chat reply to one short line; the file is the answer.",
  ].join(" ");
}

export function composePrompt(self: string, question: string): string {
  return `${instructionsFor(self)}\n\nQuestion: ${question}`;
}

/**
 * Spawn a fresh agent for the question and read back the answer it writes.
 * Fresh per ask: no priming turn, no stale context, no busy persistent overseer.
 */
export async function askOverseer(question: string): Promise<{ answer: string } | { error: string }> {
  try {
    if (!(await acquireLock())) {
      return { error: "another overseer question is already in flight" };
    }
    try {
      fs.mkdirSync(ANSWER_DIR, { recursive: true });
      // The spawn is fresh, so a previous answer must not read as this one's.
      fs.rmSync(ANSWER_FILE, { force: true });

      const created = await createAgent({ name: ASK_AGENT_NAME, dir: defaultDir() });
      if ("error" in created) return created;
      const self = created.target;
      ownLock(self);

      let promptError: string | null = null;
      try {
        await herdr.promptAgent(self, composePrompt(self, question), ANSWER_WAIT_MS);
      } catch (err) {
        // A caller timeout settles the CLI, not the agent: the answer can still
        // land, so fall through to the file check instead of failing here.
        promptError = errMsg(err);
      }

      if (fs.existsSync(ANSWER_FILE)) return { answer: readAnswer() };
      if (promptError) return { error: `${self} did not answer: ${promptError}` };
      return { error: `${self} settled without writing an answer — attach to it` };
    } finally {
      releaseLock();
    }
  } catch (err) {
    // createAgent and readAnswer must never leak a rejection: the view has only
    // the { error } contract to render against.
    return { error: errMsg(err) };
  }
}
