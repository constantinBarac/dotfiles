import assert from "node:assert/strict";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { test } from "node:test";
import {
  closeTab,
  createPiAgent,
  ensureWorkspace,
  focusAgent,
  listPiAgents,
  promptAgent,
  readAgentTranscript,
} from "../src/herdr-commands.ts";
import { HerdrError } from "../src/herdr-output.ts";
import { readCalls, writeFakeHerdrFor } from "./fake-herdr.ts";
import type { FakeReply } from "./fake-herdr.ts";

/** Each test gets its own stub and call log, so assertions can compare the whole log. */
function stub(replies: Record<string, FakeReply | FakeReply[]>) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "herdr-commands-"));
  return { bin: writeFakeHerdrFor(dir, replies), calls: () => readCalls(dir) };
}

const TAB_CREATE = {
  stdout: '{"result":{"root_pane":{"pane_id":"w1:p1"},"tab":{"tab_id":"w1:t1"}}}',
};
const OK = { stdout: '{"result":{"ok":true}}' };

test("listPiAgents keeps pi agents only", async () => {
  const { bin, calls } = stub({
    "agent list": {
      stdout: JSON.stringify({
        result: {
          agents: [
            {
              agent: "pi",
              name: "a",
              pane_id: "w1:p1",
              tab_id: "w1:t1",
              workspace_id: "w1",
              cwd: "/x",
              agent_status: "idle",
            },
            {
              agent: "claude",
              name: "b",
              pane_id: "w1:p2",
              tab_id: "w1:t2",
              workspace_id: "w1",
              cwd: "/x",
              agent_status: "idle",
            },
          ],
        },
      }),
    },
  });
  const agents = await listPiAgents(bin);
  assert.deepEqual(
    agents.map((a) => a.name),
    ["a"],
  );
});

test("listPiAgents surfaces a bad payload instead of an empty list", async () => {
  const { bin, calls } = stub({ "agent list": { stdout: '{"result":{}}' } });
  await assert.rejects(
    listPiAgents(bin),
    (err: unknown) => err instanceof HerdrError && err.code === "bad_output",
  );
});

test("ensureWorkspace reuses a labelled workspace", async () => {
  const { bin, calls } = stub({
    "workspace list": { stdout: '{"result":{"workspaces":[{"workspace_id":"w9","label":"ray"}]}}' },
  });
  assert.deepEqual(await ensureWorkspace(bin, "ray", "/x"), { id: "w9" });
  assert.deepEqual(calls(), ["workspace list"]);
});

test("ensureWorkspace creates and returns the seed tab and pane", async () => {
  const { bin, calls } = stub({
    "workspace list": { stdout: '{"result":{"workspaces":[]}}' },
    "workspace create": {
      stdout: '{"result":{"workspace":{"workspace_id":"w1"},"tab":{"tab_id":"w1:t1"},"root_pane":{"pane_id":"w1:p1"}}}',
    },
  });
  assert.deepEqual(await ensureWorkspace(bin, "ray", "/x"), { id: "w1", rootTabId: "w1:t1", rootPaneId: "w1:p1" });
  assert.deepEqual(calls(), ["workspace list", "workspace create --cwd /x --label ray --no-focus"]);
});

test("createPiAgent retries agent_pane_busy and submits the prompt afterwards", async () => {
  const { bin, calls } = stub({
    "tab create": TAB_CREATE,
    "agent start": [
      { stderr: '{"error":{"code":"agent_pane_busy","message":"busy"}}', exitCode: 1 },
      { stdout: '{"result":{"ok":true}}' },
    ],
    "agent prompt": OK,
  });
  const started = await createPiAgent(bin, { name: "builder", dir: "/x", workspace: "w1", prompt: "do it" });
  assert.deepEqual(started, { target: "builder", tabId: "w1:t1", promptError: undefined });

  const log = calls();
  assert.ok(log.includes("tab create --workspace w1 --cwd /x --label pi-builder --no-focus"));
  assert.equal(log.filter((c) => c.startsWith("agent start builder ")).length, 2);
  assert.equal(log.at(-1), "agent prompt builder do it");
});

test("createPiAgent seeds an existing tab and renames it", async () => {
  const { bin, calls } = stub({ "tab rename": OK, "agent start": OK, "agent prompt": OK });
  await createPiAgent(bin, {
    name: "builder",
    dir: "/x",
    workspace: "w1",
    seed: { paneId: "w1:p1", tabId: "w1:t1" },
    prompt: "do it",
  });
  assert.deepEqual(calls(), [
    "tab rename w1:t1 pi-builder",
    "agent start builder --kind pi --pane w1:p1 -- --name builder",
    "agent prompt builder do it",
  ]);
});

test("createPiAgent reports a failed prompt without failing the start", async () => {
  const { bin, calls } = stub({
    "tab create": TAB_CREATE,
    "agent start": OK,
    "agent prompt": { stderr: '{"error":{"code":"agent_busy","message":"busy"}}', exitCode: 1 },
  });
  const result = await createPiAgent(bin, { name: "builder", dir: "/x", workspace: "w1", prompt: "do it" });
  assert.equal(result.target, "builder");
  assert.match(result.promptError ?? "", /busy/);
});

test("createPiAgent closes the tab it created when the start fails hard", async () => {
  const { bin, calls } = stub({
    "tab create": TAB_CREATE,
    "agent start": { stderr: '{"error":{"code":"agent_not_found","message":"gone"}}', exitCode: 1 },
    "tab close": OK,
  });
  await assert.rejects(
    createPiAgent(bin, { name: "builder", dir: "/x", workspace: "w1" }),
    (err: unknown) => err instanceof HerdrError,
  );
  assert.ok(calls().includes("tab close w1:t1"));
});

test("createPiAgent leaves a seeded tab open when the start fails", async () => {
  // No "tab close" reply is mapped, so a close attempt would fail the fake loudly.
  const { bin, calls } = stub({
    "tab rename": OK,
    "agent start": { stderr: '{"error":{"code":"agent_not_found","message":"gone"}}', exitCode: 1 },
  });
  await assert.rejects(
    createPiAgent(bin, {
      name: "builder",
      dir: "/x",
      workspace: "w1",
      seed: { paneId: "w1:p1", tabId: "w1:t1" },
    }),
    (err: unknown) => err instanceof HerdrError,
  );
  assert.equal(
    calls().some((c) => c.startsWith("tab close")),
    false,
  );
});

test("readAgentTranscript asks for text and trims it", async () => {
  const { bin, calls } = stub({ "agent read": { stdout: "\n  ❯  \n" } });
  assert.equal(await readAgentTranscript(bin, "builder", 5), "❯");
  assert.ok(calls().includes("agent read builder --source recent-unwrapped --lines 5 --format text"));
});

test("promptAgent waits, focusAgent and closeTab pass their target", async () => {
  const { bin, calls } = stub({ "agent prompt": OK, "agent focus": OK, "tab close": OK });
  await promptAgent(bin, "builder", "go", 1000);
  await focusAgent(bin, "builder");
  await closeTab(bin, "w1:t1");
  assert.deepEqual(calls(), [
    "agent prompt builder go --wait --timeout 1000",
    "agent focus builder",
    "tab close w1:t1",
  ]);
});
