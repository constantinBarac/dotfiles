import { getPreferenceValues } from "@raycast/api";
import { expandPath } from "./expand.ts";

interface Preferences {
  herdrPath?: string;
  breakglassScript?: string;
  breakglassEuScript?: string;
}

function preference(key: keyof Preferences, fallback: string): string {
  return expandPath((getPreferenceValues<Preferences>()[key] ?? "").trim()) || expandPath(fallback);
}

/** herdr CLI. A GUI-launched Raycast gets a minimal PATH, so this is a preference. */
export function herdrBin(): string {
  return preference("herdrPath", "~/.local/bin/herdr");
}

/** Shell script the breakglass command detaches (prod-master-scl0). */
export function breakglassScript(): string {
  return preference("breakglassScript", "~/raycast-scripts/breakglass-container-admin-prod-master-scl0.sh");
}

/** Shell script the breakglass-prod-eu command detaches. */
export function breakglassEuScript(): string {
  return preference("breakglassEuScript", "~/raycast-scripts/breakglass-container-admin-prod-eu-93im.sh");
}
