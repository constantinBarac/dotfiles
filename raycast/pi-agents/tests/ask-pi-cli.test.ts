import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { fileURLToPath } from "node:url";
import { test } from "node:test";
import { sanitizeHerdrName, slugFromPrompt } from "../src/naming.ts";
import { readCalls, writeFakeHerdrFor } from "./fake-herdr.ts";
import type { FakeReply } from "./fake-herdr.ts";

const here = path.dirname(fileURLToPath(import.meta.url));
const script = path.join(here, "..", "scripts", "ask-pi.ts");
/** Spawn the script the way `npm run ask-pi` does: node, type stripping, quiet. */
const nodeArgs = ["--disable-warning=MODULE_TYPELESS_PACKAGE_JSON", script];
const quiet: { stdio: ["ignore", "pipe", "pipe"] } = { stdio: ["ignore", "pipe", "pipe"] };

const WORKSPACE_LIST = { stdout: '{"result":{"workspaces":[{"workspace_id":"w1","label":"ray"}]}}' };
const TAB_CREATE = { stdout: '{"result":{"root_pane":{"pane_id":"w1:p1"},"tab":{"tab_id":"w1:t1"}}}' };
const OK = { stdout: '{"result":{"ok":true}}' };

/** A stub herdr plus the environment that points the script at it. */
function stub(extra: Record<string, FakeReply | FakeReply[]> = {}) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "ask-pi-cli-"));
  const bin = writeFakeHerdrFor(dir, {
    "workspace list": WORKSPACE_LIST,
    "tab create": TAB_CREATE,
    "agent start": OK,
    "agent prompt": OK,
    "agent list": { stdout: '{"result":{"agents":[]}}' },
    ...extra,
  });
  const recent = path.join(dir, "recent.json");
  fs.writeFileSync(recent, JSON.stringify({ [dir]: Date.now() }));
  return {
    dir,
    bin,
    recent,
    env: { ...process.env, HERDR_BIN: bin, PI_AGENTS_RECENT: recent },
    lastCall: () => readCalls(dir).at(-1) ?? "",
    logs: () => readCalls(dir),
  };
}

function run(argv: string[], env: NodeJS.ProcessEnv): string {
  return execFileSync(process.execPath, [...nodeArgs, ...argv], { encoding: "utf8", env, ...quiet });
}

function runExpectingFailure(argv: string[], env: NodeJS.ProcessEnv): { status: number; stderr: string } {
  try {
    run(argv, env);
  } catch (err) {
    const failure = err as { status?: number; stderr?: string };
    return { status: failure.status ?? 0, stderr: failure.stderr ?? "" };
  }
  throw new Error("expected a non-zero exit");
}

test("starts an agent and reports name and directory", () => {
  const fake = stub();
  const out = run(["fix the failing build", "--dir", fake.dir], fake.env);
  assert.equal(out.trim(), `pi agent fix-failing-build in ${fake.dir}`);
  assert.equal(fake.lastCall(), "agent prompt fix-failing-build fix the failing build");
});

test("a prompt with quotes, newlines and emoji arrives unmodified", () => {
  const fake = stub();
  const prompt = `fix "quoted" $HOME\nsecond line 🚀`;
  run([prompt, "--dir", fake.dir], fake.env);
  assert.equal(fake.lastCall(), `agent prompt ${expectedName(prompt)} ${prompt}`);
});

test("a 10k-character prompt is passed whole", () => {
  const fake = stub();
  const prompt = "x".repeat(10_000);
  run([prompt, "--dir", fake.dir], fake.env);
  // The name falls back to the auto form here: 10k x's slugify past the 26-char cut.
  const [, verb, name, ...rest] = fake.lastCall().split(" ");
  assert.equal(verb, "prompt");
  // One 10k-char word cannot slugify, so the name falls back to the auto form.
  assert.match(name, /^a\d{6}[a-z0-9]{2}$/);
  assert.equal(rest.join(" "), prompt);
});

test("a missing herdr binary exits 1 naming the path", () => {
  const fake = stub();
  const { status, stderr } = runExpectingFailure(
    ["hi", "--dir", fake.dir, "--herdr", path.join(fake.dir, "nope")],
    fake.env,
  );
  assert.equal(status, 1);
  assert.match(stderr, /error: .*nope/);
});

test("a live agent holding the slug gets a suffixed name", () => {
  const fake = stub({
    "agent list": {
      stdout: JSON.stringify({
        result: {
          agents: [
            {
              agent: "pi",
              name: "fix-failing-build",
              pane_id: "w1:p9",
              tab_id: "w1:t9",
              workspace_id: "w1",
              cwd: "/x",
              agent_status: "working",
            },
          ],
        },
      }),
    },
  });
  const name = run(["fix the failing build", "--dir", fake.dir], fake.env).trim().split(" ")[2];
  assert.notEqual(name, "fix-failing-build");
  assert.ok(name.startsWith("fix-failing-build"));
});

test("--dir that is not a directory exits 1", () => {
  const fake = stub();
  const { status, stderr } = runExpectingFailure(["hi", "--dir", path.join(fake.dir, "absent")], fake.env);
  assert.equal(status, 1);
  assert.match(stderr, /not a directory/);
});

test("--dry-run never calls herdr", () => {
  const fake = stub();
  const out = run(["hello", "--dir", fake.dir, "--dry-run"], fake.env);
  assert.equal(out.trim(), `would start hello in ${fake.dir} with 5 chars`);
  assert.deepEqual(fake.logs(), []);
});

test("a stale recent-repository entry falls through to the next candidate", () => {
  const fake = stub();
  fs.writeFileSync(
    fake.recent,
    JSON.stringify({ "/definitely/deleted": Date.now() + 1000, [fake.dir]: Date.now() }),
  );
  assert.ok(run(["hello"], fake.env).trim().endsWith(`in ${fake.dir}`));
});

test("a herdr failure mid-sequence exits 1 with its message", () => {
  const fake = stub({
    "workspace list": { stderr: '{"error":{"code":"session_gone","message":"no herdr session"}}', exitCode: 1 },
  });
  const { status, stderr } = runExpectingFailure(["hi", "--dir", fake.dir], fake.env);
  assert.equal(status, 1);
  assert.match(stderr, /^error: no herdr session$/m);
});

test("a prompt starting with -- is passed through after --", () => {
  const fake = stub();
  const out = run(["--dry-run", "--", "--verbose flag is broken"], fake.env);
  assert.equal(out.trim(), `would start verbose-flag-is-broken in ${fake.dir} with 24 chars`);
});

test("a missing prompt exits 1", () => {
  const fake = stub();
  const { status, stderr } = runExpectingFailure(["--dir", fake.dir], fake.env);
  assert.equal(status, 1);
  assert.match(stderr, /prompt required/);
});

test("a failed prompt submission warns on stderr but exits 0", () => {
  const fake = stub({
    "agent prompt": { stderr: '{"error":{"code":"agent_busy","message":"busy"}}', exitCode: 1 },
  });
  const child = spawnSync(process.execPath, [...nodeArgs, "go", "--dir", fake.dir], {
    encoding: "utf8",
    env: fake.env,
    ...quiet,
  });
  assert.equal(child.status, 0);
  assert.match(child.stdout.trim(), /^pi agent go in /);
  assert.match(child.stderr, /warning: agent go started, prompt not submitted: busy/);
});

/** The name the script derives from a prompt. */
function expectedName(prompt: string): string {
  return sanitizeHerdrName(slugFromPrompt(prompt));
}
