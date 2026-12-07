import assert from "node:assert/strict";
import { test } from "node:test";
import { HerdrError, arrayOf, commandOf, parseError, parsePayload, resultOf } from "../src/herdr-output.ts";

test("parsePayload parses JSON output", () => {
  assert.deepEqual(parsePayload(["agent", "list"], '{"result":{"agents":[]}}'), { result: { agents: [] } });
});

test("parsePayload treats empty output as no payload", () => {
  assert.equal(parsePayload(["tab", "close", "w1:t1"], "  \n"), null);
});

test("parsePayload rejects non-JSON output and names the command", () => {
  assert.throws(
    () => parsePayload(["agent", "read", "w1:p1"], "❯ prompt line"),
    (err: unknown) =>
      err instanceof HerdrError &&
      err.code === "bad_output" &&
      err.message.includes("herdr agent read") &&
      err.message.includes("prompt line"),
  );
});

test("resultOf rejects a payload without a result object", () => {
  for (const payload of [null, {}, { result: null }, { result: 7 }]) {
    assert.throws(() => resultOf(payload, ["agent", "list"]), (err: unknown) => err instanceof HerdrError);
  }
});

test("resultOf returns the result object", () => {
  assert.deepEqual(resultOf({ result: { pane_id: "w1:p1" } }, ["agent", "get", "x"]), { pane_id: "w1:p1" });
});

test("arrayOf requires the key to be an array", () => {
  const args = ["agent", "list"];
  assert.deepEqual(arrayOf<{ name: string }>({ result: { agents: [{ name: "a" }] } }, args, "agents"), [{ name: "a" }]);
  assert.throws(() => arrayOf({ result: {} }, args, "agents"), (err: unknown) => {
    assert.ok(err instanceof HerdrError);
    assert.match(err.message, /herdr agent list returned no agents array/);
    return true;
  });
  assert.throws(() => arrayOf({ result: { agents: "nope" } }, args, "agents"), (err: unknown) => err instanceof HerdrError);
});

test("parseError reads a JSON error payload", () => {
  const err = parseError('{"error":{"code":"agent_pane_busy","message":"pane busy"}}', "fallback");
  assert.equal(err.code, "agent_pane_busy");
  assert.equal(err.message, "pane busy");
});

test("parseError falls back to stderr for anything else", () => {
  const err = parseError("  command not found: herdr  ", "fallback");
  assert.equal(err.code, "unknown");
  assert.equal(err.message, "command not found: herdr");

  const empty = parseError("", "spawn herdr ENOENT");
  assert.equal(empty.message, "spawn herdr ENOENT");
});

test("parseError truncates long messages", () => {
  assert.equal(parseError("x".repeat(1000), "fallback").message.length, 300);
});

test("commandOf names the subcommand only", () => {
  assert.equal(commandOf(["agent", "list", "--json"]), "herdr agent list");
  assert.equal(commandOf(["tab", "close", "w1:t1"]), "herdr tab close");
  assert.equal(commandOf(["agent"]), "herdr agent");
});
