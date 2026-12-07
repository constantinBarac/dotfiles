/**
 * herdr CLI payload parsing. Pure: no Raycast and no child_process imports, so
 * `tests/herdr-output.test.ts` can pin what counts as valid output.
 */

export class HerdrError extends Error {
  code: string;

  constructor(code: string, message: string) {
    super(message);
    this.code = code;
  }
}

/** Command name for error messages: `herdr agent list` from ["agent", "list", ...]. */
export function commandOf(args: string[]): string {
  return ["herdr", ...args.slice(0, 2)].join(" ");
}

/** herdr failures arrive as JSON on stderr; anything else is passed through trimmed. */
export function parseError(stderr: string, fallback: string): HerdrError {
  try {
    const payload = JSON.parse(stderr) as { error?: { code?: string; message?: string } };
    if (payload.error?.code) {
      return new HerdrError(payload.error.code, (payload.error.message ?? fallback).slice(0, 300));
    }
  } catch {
    // not JSON
  }
  return new HerdrError("unknown", (stderr || fallback).trim().slice(0, 300));
}

/**
 * stdout to payload: null when the command printed nothing, an error when it
 * printed something that is not JSON. A CLI that changed shape must not read as
 * "no agents".
 */
export function parsePayload(args: string[], stdout: string): unknown {
  const text = stdout.trim();
  if (!text) return null;
  try {
    return JSON.parse(text);
  } catch {
    throw new HerdrError("bad_output", `${commandOf(args)} printed non-JSON: ${text.slice(0, 200)}`);
  }
}

export function resultOf(payload: unknown, args: string[]): Record<string, unknown> {
  const result = (payload as { result?: unknown } | null)?.result;
  if (!result || typeof result !== "object") {
    throw new HerdrError("bad_output", `${commandOf(args)} returned no result object`);
  }
  return result as Record<string, unknown>;
}

export function arrayOf<T>(payload: unknown, args: string[], key: string): T[] {
  const value = resultOf(payload, args)[key];
  if (!Array.isArray(value)) {
    throw new HerdrError("bad_output", `${commandOf(args)} returned no ${key} array`);
  }
  return value as T[];
}
