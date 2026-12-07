import assert from "node:assert/strict";
import { test } from "node:test";
import {
  MAX_SELECTION_CHARS,
  capSelection,
  composePrompt,
  isStaleClipboard,
  previewText,
  selectionNote,
} from "../src/selection-text.ts";

test("capSelection trims and reports nothing dropped", () => {
  assert.deepEqual(capSelection("  hello  "), { text: "hello", dropped: 0 });
});

test("capSelection returns null for blank text", () => {
  assert.equal(capSelection("   \n\t "), null);
});

test("capSelection keeps exactly the cap", () => {
  const exact = "x".repeat(MAX_SELECTION_CHARS);
  assert.deepEqual(capSelection(exact), { text: exact, dropped: 0 });
});

test("capSelection reports the dropped tail", () => {
  const long = "x".repeat(MAX_SELECTION_CHARS + 5000);
  const capped = capSelection(long);
  assert.equal(capped?.text.length, MAX_SELECTION_CHARS);
  assert.equal(capped?.dropped, 5000);
});

test("composePrompt appends the selection verbatim after the prompt", () => {
  assert.equal(composePrompt("fix it", { text: "the build", dropped: 0 }), "fix it\n\nthe build");
});

test("composePrompt uses the selection alone when the prompt is empty", () => {
  assert.equal(composePrompt("", { text: "the build", dropped: 0 }), "the build");
  assert.equal(composePrompt("fix it", null), "fix it");
});

test("selectionNote is empty without a selection", () => {
  assert.equal(selectionNote(null), "");
});

test("selectionNote shortens large counts and marks truncation", () => {
  assert.equal(selectionNote({ text: "x".repeat(420), dropped: 0 }), " with 420 chars of selection");
  assert.equal(selectionNote({ text: "x".repeat(1200), dropped: 0 }), " with 1.2k chars of selection");
  assert.equal(
    selectionNote({ text: "x".repeat(MAX_SELECTION_CHARS), dropped: 100_000 }),
    " with 20k of 120k chars of selection (truncated)",
  );
});

test("isStaleClipboard spots an unchanged clipboard returned as a selection", () => {
  // No AX selection: Raycast's copy fallback copied nothing and handed back the clipboard.
  assert.equal(isStaleClipboard("copied earlier", "copied earlier", "copied earlier"), true);
  assert.equal(isStaleClipboard("  copied earlier  ", "copied earlier", "copied earlier"), true);
});

test("isStaleClipboard accepts a real selection that happens to match the clipboard", () => {
  // The copy fallback ran, so the clipboard is the selection and something was selected.
  assert.equal(isStaleClipboard("copied earlier", "copied earlier", "new selection"), false);
  // An accessibility read needs no clipboard at all.
  assert.equal(isStaleClipboard("line under the cursor", "copied earlier", "copied earlier"), false);
  assert.equal(isStaleClipboard("anything", null, null), false);
  assert.equal(isStaleClipboard("", "text", "text"), false);
});

test("previewText flattens whitespace and truncates with an ellipsis", () => {
  assert.equal(previewText("fix\n  the\tbuild"), "fix the build");
  const long = previewText("x".repeat(100), 10);
  assert.equal(long.length, 10);
  assert.ok(long.endsWith("…"));
  assert.equal(previewText("short"), "short");
});
