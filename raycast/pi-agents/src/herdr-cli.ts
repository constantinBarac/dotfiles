import { execFile } from "child_process";
import { parseError, parsePayload } from "./herdr-output.ts";

/** Spawn + parse for the herdr CLI. No Raycast import, so scripts can use it. */

/**
 * Run a herdr command that answers in JSON. Empty stdout resolves `null`; a
 * non-zero exit or unparsable stdout rejects with a `HerdrError`.
 */
export function runJson(bin: string, args: string[], timeoutMs = 130_000): Promise<unknown> {
  return new Promise((resolve, reject) => {
    execFile(bin, args, { maxBuffer: 16 * 1024 * 1024, timeout: timeoutMs }, (err, stdout, stderr) => {
      if (err) {
        reject(parseError(stderr, err.message));
        return;
      }
      try {
        resolve(parsePayload(args, stdout));
      } catch (parseFailure) {
        reject(parseFailure);
      }
    });
  });
}

/** Run a herdr command that answers in text (terminal snapshots). */
export function runText(bin: string, args: string[], timeoutMs = 20_000): Promise<string> {
  return new Promise((resolve, reject) => {
    execFile(bin, args, { maxBuffer: 16 * 1024 * 1024, timeout: timeoutMs }, (err, stdout, stderr) => {
      if (err) reject(parseError(stderr, err.message));
      else resolve(stdout.trim());
    });
  });
}
