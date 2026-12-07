import assert from "node:assert/strict";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { test } from "node:test";
import { loadRecent, mostRecentRepo, touchRepo } from "../src/recent-repos.ts";

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "recent-repos-"));

test("loadRecent tolerates missing and corrupt files", () => {
  assert.deepEqual(loadRecent(path.join(tmp, "absent.json")), {});

  const corrupt = path.join(tmp, "corrupt.json");
  fs.writeFileSync(corrupt, "{ not json");
  assert.deepEqual(loadRecent(corrupt), {});

  const array = path.join(tmp, "array.json");
  fs.writeFileSync(array, "[1,2]");
  assert.deepEqual(loadRecent(array), {});
});

test("mostRecentRepo returns the newest existing directory", () => {
  const file = path.join(tmp, "recent.json");
  fs.writeFileSync(file, JSON.stringify({ "/gone": 300, "/b": 200, "/a": 100 }));
  assert.equal(
    mostRecentRepo(file, (dir) => dir !== "/gone"),
    "/b",
  );
  assert.equal(
    mostRecentRepo(file, () => false),
    null,
  );
});

test("mostRecentRepo skips a stale entry even when it is the newest", () => {
  const file = path.join(tmp, "stale.json");
  fs.writeFileSync(file, JSON.stringify({ "/deleted": 900, "/alive": 100 }));
  assert.equal(
    mostRecentRepo(file, (dir) => dir === "/alive"),
    "/alive",
  );
});

test("touchRepo records a timestamp and creates the parent directory", () => {
  const deep = path.join(tmp, "nested", "recent.json");
  touchRepo(deep, "/a");
  assert.ok((loadRecent(deep)["/a"] ?? 0) > 0);
});

test("touchRepo keeps earlier entries", () => {
  const file = path.join(tmp, "keep.json");
  touchRepo(file, "/a");
  touchRepo(file, "/b");
  assert.deepEqual(Object.keys(loadRecent(file)).sort(), ["/a", "/b"]);
});
