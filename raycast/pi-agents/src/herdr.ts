import * as commands from "./herdr-commands.ts";
import { herdrBin } from "./paths.ts";

/**
 * Raycast-side facade: the herdr command surface with the configured binary
 * filled in. Views and `backend.ts` call these; `scripts/ask-pi.ts` calls
 * `herdr-commands.ts` directly with its own binary.
 */

export { HerdrError } from "./herdr-output.ts";
export type { RawAgent, WorkspaceHandle } from "./herdr-commands.ts";

export const listPiAgents = () => commands.listPiAgents(herdrBin());

export const ensureWorkspace = (label: string, cwd: string) => commands.ensureWorkspace(herdrBin(), label, cwd);

export const createPiAgent = (opts: Parameters<typeof commands.createPiAgent>[1]) =>
  commands.createPiAgent(herdrBin(), opts);

export const promptAgent = (target: string, text: string, waitMs?: number) =>
  commands.promptAgent(herdrBin(), target, text, waitMs);

export const readAgentTranscript = (target: string, lines?: number) =>
  commands.readAgentTranscript(herdrBin(), target, lines);

export const focusAgent = (target: string) => commands.focusAgent(herdrBin(), target);

export const closeTab = (tabId: string) => commands.closeTab(herdrBin(), tabId);
