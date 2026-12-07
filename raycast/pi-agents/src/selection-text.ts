/**
 * Selection composition. Pure: no Raycast imports, so
 * `tests/selection-text.test.ts` can run it under plain `node --test`.
 */

/** Cap so selecting a whole file cannot turn the first turn into a token bonfire. */
export const MAX_SELECTION_CHARS = 20_000;

export interface Selection {
  text: string;
  /** Characters dropped by the cap. */
  dropped: number;
}

/** Trim, cap, and report what was cut; null when there is nothing to attach. */
export function capSelection(raw: string): Selection | null {
  const text = raw.trim();
  if (!text) return null;
  if (text.length <= MAX_SELECTION_CHARS) return { text, dropped: 0 };
  return { text: text.slice(0, MAX_SELECTION_CHARS), dropped: text.length - MAX_SELECTION_CHARS };
}

/** Prompt with the selection appended verbatim; the selection alone when no prompt was typed. */
export function composePrompt(prompt: string, selection: Selection | null): string {
  if (!selection) return prompt;
  if (!prompt) return selection.text;
  return `${prompt}\n\n${selection.text}`;
}

/** HUD suffix describing the attached selection; "" when there is none. */
export function selectionNote(selection: Selection | null): string {
  if (!selection) return "";
  const dropped = selection.dropped;
  const size = (n: number) => (n >= 1000 ? `${Math.round(n / 100) / 10}k` : `${n}`);
  if (!dropped) return ` with ${size(selection.text.length)} chars of selection`;
  const total = selection.text.length + dropped;
  return ` with ${size(selection.text.length)} of ${size(total)} chars of selection (truncated)`;
}

/**
 * Raycast's getSelectedText falls back to sending a copy command when the app
 * exposes no accessibility selection (raycast/extensions#15756). With nothing
 * selected that copy leaves the clipboard alone, and the call then returns the
 * clipboard as if it were a selection. Text that equals an unchanged clipboard
 * is therefore the clipboard, not a selection.
 */
export function isStaleClipboard(returned: string, before: string | null, after: string | null): boolean {
  if (before === null) return false;
  const text = returned.trim();
  if (!text) return false;
  return text === before.trim() && (after ?? "").trim() === before.trim();
}

/** One-line preview of what would be attached, for the view to show before starting. */
export function previewText(text: string, max = 60): string {
  const flat = text.replace(/\s+/g, " ").trim();
  if (flat.length <= max) return flat;
  return `${flat.slice(0, max - 1).trimEnd()}…`;
}
