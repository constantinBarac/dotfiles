import { Clipboard, getFrontmostApplication, getSelectedText } from "@raycast/api";
import { capSelection, isStaleClipboard } from "./selection-text.ts";
import type { Selection } from "./selection-text.ts";
import { sleep } from "./util.ts";

interface ReadOptions {
  /** Wait first, for callers whose target app needs a moment to take focus. */
  waitMs?: number;
  /** Log failures. Off for attempts expected to fail. */
  log?: boolean;
}

async function readClipboard(): Promise<string | null> {
  try {
    return (await Clipboard.readText()) ?? null;
  } catch {
    return null;
  }
}

/** One attempt. Never throws: null means nothing was readable. */
async function readOnce({ waitMs = 0, log = false }: ReadOptions): Promise<Selection | null> {
  if (waitMs > 0) await sleep(waitMs);
  const clipboardBefore = await readClipboard();
  try {
    const text = await getSelectedText();
    const clipboardAfter = await readClipboard();
    if (isStaleClipboard(text, clipboardBefore, clipboardAfter)) {
      if (log) console.log("getSelectedText returned the clipboard: nothing is selected in the frontmost app");
      return null;
    }
    // Raycast's copy fallback replaces the clipboard to capture the selection;
    // put the user's text back rather than leaving them with a surprise paste.
    if (clipboardBefore !== null && clipboardAfter !== clipboardBefore) {
      await Clipboard.copy(clipboardBefore).catch(() => undefined);
    }
    return capSelection(text);
  } catch (err) {
    if (log) {
      // Log the app Raycast resolved as frontmost: it is the app it asked.
      const app = await getFrontmostApplication().catch(() => null);
      console.error(
        `getSelectedText failed (frontmost: ${app?.name ?? "?"} [${app?.bundleId ?? "?"}]): ${String(err)}`,
      );
    }
    return null;
  }
}

/**
 * Text selected in the app that was frontmost when the command was invoked.
 * Silent on purpose: this runs while the Raycast window still holds focus, so
 * failing here is the normal case and says nothing about permissions.
 */
export function readSelection(): Promise<Selection | null> {
  return readOnce({});
}

/**
 * The selection once the Raycast window is gone. Focus needs a variable moment
 * to return to the previous app, so retry before giving up. `early` is the
 * pre-close attempt, which wins when it already succeeded.
 */
export async function finishSelection(early: Selection | null): Promise<Selection | null> {
  if (early) return early;
  for (const waitMs of [150, 400]) {
    const selection = await readOnce({ waitMs, log: true });
    if (selection) return selection;
  }
  return null;
}
