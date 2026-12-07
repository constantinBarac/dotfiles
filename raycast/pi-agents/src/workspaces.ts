import { environment, getPreferenceValues } from "@raycast/api";
import * as fs from "node:fs";
import * as path from "node:path";
import { expandDir } from "./expand.ts";
import { loadRecent, mostRecentRepo, touchRepo } from "./recent-repos.ts";

export interface RepoEntry {
  name: string;
  dir: string;
  /** Epoch ms of last launch in this repo; 0 = never launched from here. */
  lastUsed: number;
}

interface Preferences {
  workspaceRoots?: string;
}

/** Comma-separated, ~-expanded directories scanned for repos (default: ~/castai/src). */
export function repoRoots(): string[] {
  const raw = (getPreferenceValues<Preferences>().workspaceRoots ?? "").trim();
  if (!raw) return [];
  const out: string[] = [];
  for (const part of raw.split(",")) {
    const dir = expandDir(part.trim());
    if (dir && fs.existsSync(dir) && fs.statSync(dir).isDirectory()) out.push(dir);
  }
  return out;
}

/** Direct subdirectories of the configured roots that contain a .git (dir or worktree file). */
export function scanRepos(): RepoEntry[] {
  const seen = new Map<string, RepoEntry>();
  for (const root of repoRoots()) {
    let entries: fs.Dirent[];
    try {
      entries = fs.readdirSync(root, { withFileTypes: true });
    } catch {
      continue;
    }
    for (const entry of entries) {
      if (!entry.isDirectory() || entry.name.startsWith(".")) continue;
      const dir = path.join(root, entry.name);
      if (!fs.existsSync(path.join(dir, ".git"))) continue;
      const key = fs.realpathSync(dir);
      if (!seen.has(key)) seen.set(key, { name: entry.name, dir: key, lastUsed: 0 });
    }
  }
  return [...seen.values()].sort((a, b) => a.name.localeCompare(b.name));
}

/** Where the picker keeps its MRU memory; `scripts/ask-pi.ts` reads the same file. */
function statePath(): string {
  return path.join(environment.supportPath, "recent-repos.json");
}

function isDirectory(dir: string): boolean {
  try {
    return fs.statSync(dir).isDirectory();
  } catch {
    return false;
  }
}

/** MRU-first (`lastUsed` desc), then alphabetical. */
export function orderRepos(repos: RepoEntry[]): RepoEntry[] {
  const recent = loadRecent(statePath());
  return repos
    .map((r) => ({ ...r, lastUsed: recent[r.dir] ?? 0 }))
    .sort((a, b) => b.lastUsed - a.lastUsed || a.name.localeCompare(b.name));
}

/** Directory of the repo most recently launched, if it still exists. */
export function mostRecentRepoDir(): string | null {
  return mostRecentRepo(statePath(), isDirectory);
}

/** Remember a repo so the picker surfaces it first next time. */
export function rememberRepo(dir: string): void {
  touchRepo(statePath(), dir);
}