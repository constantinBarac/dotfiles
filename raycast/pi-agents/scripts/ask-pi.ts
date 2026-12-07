#!/usr/bin/env node
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { expandPath } from "../src/expand.ts";
import { createPiAgent, ensureWorkspace, listPiAgents } from "../src/herdr-commands.ts";
import { pickName, sanitizeHerdrName, slugFromPrompt } from "../src/naming.ts";
import { mostRecentRepo } from "../src/recent-repos.ts";

/**
 * Start a pi agent without Raycast: the same herdr sequence, name derivation and
 * recent-repository memory as the Ask Pi command, with stdout/exit codes a bot
 * can read.
 */

interface Options {
  prompt: string;
  dir: string | null;
  name: string | null;
  herdr: string;
  dryRun: boolean;
}

const DEFAULT_RECENT = path.join(
  os.homedir(),
  "Library",
  "Application Support",
  "com.raycast.macos",
  "extensions",
  "pi-agents",
  "recent-repos.json",
);

const USAGE = `usage: ask-pi <prompt...> [--dir <path>] [--name <base>] [--dry-run] [--herdr <path>]

Starts a pi agent in the herdr "ray" workspace and submits <prompt>.

  --dir <path>     working directory (default: $PI_AGENTS_DIR, else the most
                   recent repository from Raycast, else $HOME)
  --name <base>    agent name base (default: derived from the prompt)
  --herdr <path>   herdr binary (default: $HERDR_BIN, else ~/.local/bin/herdr)
  --dry-run        print what would happen, call nothing

  --               treat the rest as the prompt, for prompts starting with --`;

function parseArgs(argv: string[]): Options {
  const words: string[] = [];
  let dir: string | null = null;
  let name: string | null = null;
  let herdr: string | null = null;
  let dryRun = false;

  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--help" || arg === "-h") {
      process.stdout.write(`${USAGE}\n`);
      process.exit(0);
    } else if (arg === "--dry-run") {
      dryRun = true;
    } else if (arg === "--dir" || arg === "--name" || arg === "--herdr") {
      const value = argv[++i];
      if (value === undefined) fail(`${arg} needs a value`);
      if (arg === "--dir") dir = value;
      else if (arg === "--name") name = value;
      else herdr = value;
    } else if (arg === "--") {
      words.push(...argv.slice(i + 1));
      break;
    } else if (arg.startsWith("--")) {
      fail(`unknown option: ${arg}`);
    } else {
      words.push(arg);
    }
  }

  return {
    prompt: words.join(" "),
    dir,
    name,
    herdr: herdr ?? process.env.HERDR_BIN ?? path.join(os.homedir(), ".local", "bin", "herdr"),
    dryRun,
  };
}

function fail(message: string): never {
  process.stderr.write(`error: ${message}\n`);
  process.exit(1);
}

function isDirectory(dir: string): boolean {
  try {
    return fs.statSync(dir).isDirectory();
  } catch {
    return false;
  }
}

function resolveDir(flag: string | null): string {
  if (flag) {
    const dir = expandPath(flag);
    if (!isDirectory(dir)) fail(`not a directory: ${dir}`);
    return dir;
  }
  const fromEnv = process.env.PI_AGENTS_DIR;
  if (fromEnv) {
    const dir = expandPath(fromEnv);
    if (!isDirectory(dir)) fail(`not a directory: ${dir}`);
    return dir;
  }
  const recent = mostRecentRepo(process.env.PI_AGENTS_RECENT ?? DEFAULT_RECENT, isDirectory);
  return recent ?? os.homedir();
}

async function main(): Promise<void> {
  const options = parseArgs(process.argv.slice(2));
  const prompt = options.prompt.trim();
  if (!prompt) fail("prompt required");
  const dir = resolveDir(options.dir);

  const base = sanitizeHerdrName(options.name ?? "") || sanitizeHerdrName(slugFromPrompt(prompt));

  if (options.dryRun) {
    // No herdr call at all, so a documented command can be checked without a
    // session: this name is the base, before collision suffixes.
    process.stdout.write(`would start ${base || "<auto>"} in ${dir} with ${prompt.length} chars\n`);
    return;
  }

  const live = new Set((await listPiAgents(options.herdr)).map((a) => a.name));
  const picked = pickName(base, (candidate) => live.has(candidate));
  if ("error" in picked) fail(picked.error);
  const name = picked.name;

  const workspace = await ensureWorkspace(options.herdr, "ray", dir);
  const seed = workspace.rootPaneId && workspace.rootTabId
    ? { paneId: workspace.rootPaneId, tabId: workspace.rootTabId }
    : undefined;
  const started = await createPiAgent(options.herdr, { name, dir, workspace: workspace.id, seed, prompt });
  process.stdout.write(`pi agent ${started.target} in ${dir}\n`);
  if (started.promptError) {
    process.stderr.write(`warning: agent ${started.target} started, prompt not submitted: ${started.promptError}\n`);
  }
}

main().catch((err: unknown) => {
  fail(err instanceof Error ? err.message : String(err));
});
