import * as os from "node:os";

/** `~` expansion, without Raycast's preference layer. */

/** Expand a leading `~`; an empty string means the home directory. */
export function expandPath(raw: string): string {
  if (!raw || raw === "~") return os.homedir();
  if (raw.startsWith("~/")) return os.homedir() + raw.slice(1);
  return raw;
}

/** A directory preference: trimmed, then expanded. */
export function expandDir(raw: string): string {
  return expandPath((raw ?? "").trim());
}
