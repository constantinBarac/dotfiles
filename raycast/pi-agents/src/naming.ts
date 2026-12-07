/**
 * Agent naming. Pure: no Raycast imports, so `tests/naming.test.ts` can run it
 * under plain `node --test`.
 */

/** herdr accepts `[a-z][a-z0-9_-]{0,31}`, so 32 characters in total. */
export const MAX_HERDR_NAME = 32;
/** A suffix of `-xx` has to fit inside the limit, so a base stops three short. */
const MAX_NAME_BASE = MAX_HERDR_NAME - 3;

export function sanitizeHerdrName(raw: string): string {
  const name = raw
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9_-]/g, "-")
    .replace(/-+/g, "-")
    .replace(/^-|-$/g, "")
    .slice(0, MAX_NAME_BASE);
  if (!name) return ""; // empty stays empty: the caller falls back to an auto name
  if (!/^[a-z]/.test(name)) return `a${name}`.slice(0, MAX_NAME_BASE);
  return name;
}

const STOP_WORDS = new Set(
  "a an the to of for my me i it in on and that this with please can could you".split(" "),
);

/** Prompt-derived base: up to 4 non-stopword words, kebab-cased, cut at a word boundary under 26 chars. */
export function slugFromPrompt(prompt: string): string {
  const words = prompt
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, " ")
    .split(/\s+/)
    .filter((w) => w && !STOP_WORDS.has(w));
  let base = "";
  for (const word of words.slice(0, 4)) {
    const next = base ? `${base}-${word}` : word;
    if (next.length > 26) break;
    base = next;
  }
  return base;
}

const rand2 = () => Math.random().toString(36).slice(2, 4);

/** Fallback name: `a` + HHmmss + 2 random base36 chars. */
export function autoName(now: Date = new Date()): string {
  const hms = [now.getHours(), now.getMinutes(), now.getSeconds()]
    .map((n) => String(n).padStart(2, "0"))
    .join("");
  return `a${hms}${rand2()}`;
}

/**
 * Try the base, then `base-<xx>` five times, then ten random names. The probe
 * is injected so this stays pure and testable.
 */
export function pickName(
  base: string,
  taken: (name: string) => boolean,
  random: () => string = rand2,
): { name: string } | { error: string } {
  const candidates: string[] = [];
  if (base) {
    candidates.push(base.slice(0, MAX_HERDR_NAME));
    for (let i = 0; i < 5; i++) candidates.push(`${base}-${random()}`.slice(0, MAX_HERDR_NAME));
  }
  for (let i = 0; i < 10; i++) candidates.push(autoName(new Date(Date.now() + i)));
  for (const candidate of candidates) {
    if (!taken(candidate)) return { name: candidate };
  }
  return { error: "could not pick a free agent name" };
}
