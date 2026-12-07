// Last dedicated session-search investigator: target, cwd and timestamp only.
// Never prompt text — a reused investigator gets the new question fresh.
import * as fs from "fs";
import * as os from "os";
import * as path from "path";

export interface InvestigatorState {
  /** herdr agent name of the last dedicated investigator. */
  target: string;
  cwd: string;
  at: number;
}

export function defaultStateFile(): string {
  return path.join(
    os.homedir(),
    "Library",
    "Application Support",
    "com.raycast.macos",
    "extensions",
    "pi-agents",
    "session-search",
    "investigator.json",
  );
}

export function readInvestigatorState(file: string = defaultStateFile()): InvestigatorState | null {
  try {
    const raw = JSON.parse(fs.readFileSync(file, "utf8")) as Partial<InvestigatorState>;
    if (typeof raw.target !== "string" || !raw.target) return null;
    return {
      target: raw.target,
      cwd: typeof raw.cwd === "string" ? raw.cwd : "",
      at: typeof raw.at === "number" ? raw.at : 0,
    };
  } catch {
    return null;
  }
}

export function writeInvestigatorState(state: InvestigatorState, file: string = defaultStateFile()): void {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify({ target: state.target, cwd: state.cwd, at: state.at }));
}
