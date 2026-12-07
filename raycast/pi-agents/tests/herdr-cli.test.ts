import assert from "node:assert/strict";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { test } from "node:test";
import { runJson, runText } from "../src/herdr-cli.ts";
import { HerdrError } from "../src/herdr-output.ts";
import { writeFakeHerdr } from "./fake-herdr.ts";

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "herdr-cli-"));

test("runJson parses JSON and rejects non-JSON", async () => {
  const ok = writeFakeHerdr(tmp, `printf %s '{"result":{"agents":[]}}'`);
  assert.deepEqual(await runJson(ok, ["agent", "list"]), { result: { agents: [] } });

  const junk = writeFakeHerdr(tmp, "printf %s 'plain terminal text'");
  await assert.rejects(
    runJson(junk, ["agent", "read", "w1:p1"]),
    (err: unknown) =>
      err instanceof HerdrError && err.code === "bad_output" && err.message.includes("herdr agent read"),
  );
});

test("runJson resolves null on empty stdout and runText returns raw text", async () => {
  const silent = writeFakeHerdr(tmp, "exit 0");
  assert.equal(await runJson(silent, ["tab", "close", "w1:t1"]), null);

  const text = writeFakeHerdr(tmp, "printf '  hello\\n  world  \\n'");
  assert.equal(await runText(text, ["agent", "read", "x"]), "hello\n  world");
});

test("a non-zero exit becomes a HerdrError carrying herdr's code", async () => {
  const failing = writeFakeHerdr(
    tmp,
    `printf %s '{"error":{"code":"agent_pane_busy","message":"busy"}}' >&2; exit 1`,
  );
  await assert.rejects(
    runJson(failing, ["agent", "start", "x"]),
    (err: unknown) => err instanceof HerdrError && err.code === "agent_pane_busy" && err.message === "busy",
  );
});

test("runText turns a non-zero exit into a HerdrError too", async () => {
  const failing = writeFakeHerdr(tmp, `printf %s '{"error":{"code":"tab_not_found","message":"gone"}}' >&2; exit 1`);
  await assert.rejects(
    runText(failing, ["agent", "read", "x"]),
    (err: unknown) => err instanceof HerdrError && err.code === "tab_not_found",
  );
});

test("a missing binary rejects instead of hanging", async () => {
  await assert.rejects(
    runJson(path.join(tmp, "nope-herdr"), ["agent", "list"]),
    (err: unknown) => err instanceof HerdrError && err.code === "unknown" && err.message.includes("nope-herdr"),
  );
});
