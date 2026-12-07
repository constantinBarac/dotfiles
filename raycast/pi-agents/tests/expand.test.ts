import assert from "node:assert/strict";
import * as os from "node:os";
import { test } from "node:test";
import { expandDir, expandPath } from "../src/expand.ts";

test("expandPath handles the home shorthand only", () => {
  assert.equal(expandPath(""), os.homedir());
  assert.equal(expandPath("~"), os.homedir());
  assert.equal(expandPath("~/castai/src"), `${os.homedir()}/castai/src`);
  assert.equal(expandPath("/abs/path"), "/abs/path");
  assert.equal(expandPath("~other/x"), "~other/x");
  assert.equal(expandPath("relative/dir"), "relative/dir");
});

test("expandDir trims first and keeps the empty-means-home rule", () => {
  assert.equal(expandDir("  "), os.homedir());
  assert.equal(expandDir(" ~/x "), `${os.homedir()}/x`);
});
