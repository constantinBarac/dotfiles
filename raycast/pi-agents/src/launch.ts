import { closeMainWindow, showHUD } from "@raycast/api";
import * as fs from "fs";
import { createAgent } from "./backend.ts";
import { showFailure } from "./errors.ts";
import { finishSelection } from "./selection.ts";
import type { Selection } from "./selection-text.ts";
import { composePrompt, selectionNote } from "./selection-text.ts";
import { rememberRepo } from "./workspaces.ts";

function isDirectory(dir: string): boolean {
  try {
    return fs.statSync(dir).isDirectory();
  } catch {
    return false;
  }
}

/**
 * The one path from "user pressed start" to "agent is running": both the plain
 * prompt and the repository picker end here, so they cannot drift apart.
 * `create` swaps the default agent for a specialized one (e.g. the
 * session-search investigator) while keeping selection, directory and
 * workspace behavior identical.
 */
export async function launch(opts: {
  prompt: string;
  dir: string;
  /** Selection read while the Raycast window still had focus; often null. */
  selection?: Selection | null;
  /** Record the directory as the most recently used one. */
  remember?: boolean;
  /** Custom agent creation: receives the composed prompt, returns its target. */
  create?: (
    fullPrompt: string,
  ) => Promise<{ target: string; reused?: boolean; promptError?: string } | { error: string }>;
}): Promise<void> {
  if (!isDirectory(opts.dir)) {
    await showFailure("Not a directory", opts.dir);
    return;
  }
  if (opts.remember) rememberRepo(opts.dir);

  await closeMainWindow({ clearRootSearch: true });
  // Retry the read with the window gone: the app behind Raycast holds focus
  // again, so its highlighted text is readable even if the mount attempt
  // landed while Raycast's search bar had focus.
  const attached = await finishSelection(opts.selection ?? null);
  const fullPrompt = composePrompt(opts.prompt, attached);
  if (!fullPrompt) {
    await showHUD("❌ Nothing to ask: no prompt and nothing selected");
    return;
  }
  if (attached?.dropped) {
    // The prompt carries a truncated selection on purpose; make the cut visible
    // here and in the log rather than letting the answer quietly miss the tail.
    console.warn(`selection truncated: sent ${attached.text.length} of ${attached.text.length + attached.dropped}`);
  }

  const result = opts.create
    ? await opts.create(fullPrompt)
    : await createAgent({ dir: opts.dir, prompt: fullPrompt });
  if ("error" in result) {
    await showFailure("Agent did not start", result.error);
    return;
  }
  if (result.promptError) {
    await showFailure(`Agent ${result.target} started, prompt not submitted`, result.promptError);
    return;
  }
  const reused = "reused" in result && result.reused === true;
  if (opts.create) {
    await showHUD(`🔎 ${result.target} ${reused ? "continues in" : "started in"} ${opts.dir}${selectionNote(attached)}`);
    return;
  }
  await showHUD(`🤖 ${result.target} started in ${opts.dir}${selectionNote(attached)}`);
}
