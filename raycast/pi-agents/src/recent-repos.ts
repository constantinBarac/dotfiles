import * as fs from "node:fs";
import * as path from "node:path";

/**
 * The recent-repository file the picker maintains. The file is a parameter, so
 * the extension (Raycast's support path) and `scripts/ask-pi.ts` (same path,
 * overridable) read the same memory. No Raycast import.
 */

export type RecentRepos = Record<string, number>;

export function loadRecent(file: string): RecentRepos {
  try {
    const parsed: unknown = JSON.parse(fs.readFileSync(file, "utf8"));
    return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? (parsed as RecentRepos) : {};
  } catch {
    return {};
  }
}

/** Newest entry whose directory still exists, or null. */
export function mostRecentRepo(file: string, exists: (dir: string) => boolean): string | null {
  let best: string | null = null;
  let bestTs = 0;
  for (const [dir, ts] of Object.entries(loadRecent(file))) {
    if (ts > bestTs && exists(dir)) {
      best = dir;
      bestTs = ts;
    }
  }
  return best;
}

/** Remember a directory so it surfaces first next time. Losing this state is not fatal. */
export function touchRepo(file: string, dir: string): void {
  const recent = loadRecent(file);
  recent[dir] = Date.now();
  try {
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, JSON.stringify(recent));
  } catch {
    // best effort
  }
}
