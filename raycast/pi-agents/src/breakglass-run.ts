import { closeMainWindow, showHUD } from "@raycast/api";
import { spawn } from "child_process";
import * as fs from "fs";
import { showFailure } from "./errors.ts";

/**
 * Detach a breakglass shell script with the justification as its only argument.
 * The script owns the staged notifications, so this returns as soon as it is spawned.
 */
export async function requestBreakglass(script: string, rawJustification: string): Promise<void> {
  const justification = rawJustification.trim();
  if (!justification) {
    await showHUD("❌ Justification required");
    return;
  }
  if (!fs.existsSync(script)) {
    await showFailure("Breakglass script is missing", script);
    return;
  }

  await closeMainWindow({ clearRootSearch: true });

  const child = spawn(script, [justification], { detached: true, stdio: "ignore" });
  child.on("error", (err) => {
    // The HUD below has already fired; the log is where this shows up.
    console.error(`breakglass spawn failed: ${String(err)}`);
  });
  child.unref();
  await showHUD("🔓 Grant requested; watch for notifications");
}
