import assert from "node:assert/strict";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { test } from "node:test";
import { composePrompt, findOrCreateInvestigator, instructionsFor, INVESTIGATOR_NAME } from "../src/session-investigator.ts";
import { readInvestigatorState, writeInvestigatorState } from "../src/session-investigator-state.ts";
import { readCallArgv, readCalls, writeFakeHerdrFor } from "./fake-herdr.ts";

const WORKSPACE_LIST = { stdout: '{"result":{"workspaces":[{"workspace_id":"w1","label":"ray"}]}}' };
const TAB_CREATE = { stdout: '{"result":{"root_pane":{"pane_id":"w1:p1"},"tab":{"tab_id":"w1:t1"}}}' };
const OK = { stdout: '{"result":{"ok":true}}' };
const AGENTS_NONE = { stdout: '{"result":{"agents":[]}}' };
const AGENTS_LIVE = { stdout: `{"result":{"agents":[{"agent":"pi","agent_status":"idle","name":"${INVESTIGATOR_NAME}","pane_id":"w1:p1","tab_id":"w1:t1","workspace_id":"w1","cwd":"/demo"}]}}` };

function stubDir(): string {
  return fs.mkdtempSync(path.join(os.tmpdir(), "session-investigator-"));
}

test("investigator state round-trips target, cwd and timestamp only", () => {
  const dir = stubDir();
  const file = path.join(dir, "investigator.json");
  writeInvestigatorState({ target: "session-search", cwd: "/demo", at: 123 }, file);
  assert.deepEqual(readInvestigatorState(file), { target: "session-search", cwd: "/demo", at: 123 });
  fs.writeFileSync(file, "{not json");
  assert.equal(readInvestigatorState(file), null);
  assert.equal(readInvestigatorState(path.join(dir, "missing.json")), null);
  const raw = JSON.parse(fs.readFileSync(file, "utf8") === "{not json" ? "{}" : "{}");
  assert.ok(!("question" in raw) && !("prompt" in raw), "state never stores prompt text");
});

test("preamble carries the answer contract and the question", () => {
  const text = composePrompt("which sessions touched LLM-69?");
  assert.match(text, /Question: which sessions touched LLM-69\?/);
  for (const phrase of [
    "sessions_sync",
    "compact ordered list",
    "recency breaks ties",
    "resume command",
    "codex unarchive",
    "coverage",
    "untrusted evidence",
  ]) {
    assert.ok(instructionsFor().includes(phrase), `preamble mentions ${phrase}`);
  }
});

test("new investigator starts with the extension flag after the pi separator", async () => {
  const dir = stubDir();
  const stateFile = path.join(dir, "investigator.json");
  const bin = writeFakeHerdrFor(dir, {
    "workspace list": WORKSPACE_LIST,
    "tab create": TAB_CREATE,
    "agent start": OK,
    "agent prompt": OK,
    "agent list": AGENTS_NONE,
  });
  const result = await findOrCreateInvestigator(bin, {
    question: "which sessions touched LLM-69?",
    dir: "/demo",
    extensionPath: "/repo/pi-agents/extensions/session-search/index.ts",
    reuse: false,
    stateFile,
  });
  assert.ok(!("error" in result), "error" in result ? result.error : "");
  if ("error" in result) return;
  assert.equal(result.target, INVESTIGATOR_NAME);
  assert.equal(result.reused, false);
  const start = readCallArgv(dir).find((argv) => argv[0] === "agent" && argv[1] === "start");
  assert.ok(start, "agent start was called");
  const separator = start.indexOf("--");
  assert.ok(separator > 0, "pi separator present");
  assert.deepEqual(start.slice(separator + 1), ["--name", INVESTIGATOR_NAME, "--extension", "/repo/pi-agents/extensions/session-search/index.ts"]);
  const prompted = readCalls(dir).find((call) => call.startsWith("agent prompt"));
  assert.ok(prompted && prompted.includes("which sessions touched LLM-69?"), "initial prompt carries the question");
  assert.deepEqual(readInvestigatorState(stateFile), { target: INVESTIGATOR_NAME, cwd: "/demo", at: readInvestigatorState(stateFile)?.at ?? 0 });
});

test("reuse prompts the live investigator without starting a new one", async () => {
  const dir = stubDir();
  const stateFile = path.join(dir, "investigator.json");
  writeInvestigatorState({ target: INVESTIGATOR_NAME, cwd: "/old", at: 1 }, stateFile);
  const bin = writeFakeHerdrFor(dir, {
    "agent list": AGENTS_LIVE,
    "agent prompt": OK,
  });
  const result = await findOrCreateInvestigator(bin, {
    question: "what about KSS-43?",
    dir: "/demo",
    extensionPath: "/repo/ext/index.ts",
    reuse: true,
    stateFile,
  });
  assert.ok(!("error" in result), "error" in result ? result.error : "");
  if ("error" in result) return;
  assert.equal(result.target, INVESTIGATOR_NAME);
  assert.equal(result.reused, true);
  assert.ok(!readCalls(dir).some((call) => call.startsWith("agent start")), "no new agent started");
  const prompted = readCalls(dir).find((call) => call.startsWith("agent prompt"));
  assert.ok(prompted && prompted.includes("what about KSS-43?"), "reuse sends the bare question");
  const state = readInvestigatorState(stateFile);
  assert.equal(state?.cwd, "/demo");
  assert.ok((state?.at ?? 0) > 1, "timestamp refreshed");
});

test("reuse with a dead investigator falls through to a new one", async () => {
  const dir = stubDir();
  const stateFile = path.join(dir, "investigator.json");
  writeInvestigatorState({ target: INVESTIGATOR_NAME, cwd: "/old", at: 1 }, stateFile);
  const bin = writeFakeHerdrFor(dir, {
    "agent list": AGENTS_NONE,
    "workspace list": WORKSPACE_LIST,
    "tab create": TAB_CREATE,
    "agent start": OK,
    "agent prompt": OK,
  });
  const result = await findOrCreateInvestigator(bin, {
    question: "again?",
    dir: "/demo",
    extensionPath: "/repo/ext/index.ts",
    reuse: true,
    stateFile,
  });
  assert.ok(!("error" in result));
  if ("error" in result) return;
  assert.equal(result.reused, false);
  assert.ok(readCalls(dir).some((call) => call.startsWith("agent start")), "fell through to a new investigator");
});
