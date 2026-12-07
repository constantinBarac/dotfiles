import assert from "node:assert/strict";
import { test } from "node:test";
import { MAX_HERDR_NAME, autoName, pickName, sanitizeHerdrName, slugFromPrompt } from "../src/naming.ts";

test("sanitizeHerdrName keeps a valid name untouched", () => {
  assert.equal(sanitizeHerdrName("ask-pi"), "ask-pi");
});

test("sanitizeHerdrName strips what herdr rejects", () => {
  assert.equal(sanitizeHerdrName("Fix: the Build!"), "fix-the-build");
  assert.equal(sanitizeHerdrName("  --lead--  "), "lead");
  assert.equal(sanitizeHerdrName("Ünïcode"), "n-code");
});

test("sanitizeHerdrName prefixes names that do not start with a letter", () => {
  assert.equal(sanitizeHerdrName("3d-render"), "a3d-render");
  assert.equal(sanitizeHerdrName("42"), "a42");
});

test("sanitizeHerdrName leaves room for a collision suffix and keeps empty input empty", () => {
  // 32 is herdr's limit; three characters are reserved for "-xx".
  assert.equal(sanitizeHerdrName("a".repeat(40)).length, MAX_HERDR_NAME - 3);
  assert.equal(sanitizeHerdrName(""), "");
  assert.equal(sanitizeHerdrName("!!!"), "");
});

test("pickName never produces a name longer than herdr allows", () => {
  const base = sanitizeHerdrName("a".repeat(40));
  const taken = (name: string) => !name.endsWith("zz");
  const picked = pickName(base, taken, () => "zz");
  assert.ok("name" in picked);
  assert.ok(picked.name.length <= MAX_HERDR_NAME, picked.name);
});

test("slugFromPrompt drops stop words and keeps four", () => {
  assert.equal(slugFromPrompt("Please fix the failing build for my app"), "fix-failing-build-app");
});

test("slugFromPrompt cuts at a word boundary under 26 chars", () => {
  const slug = slugFromPrompt("refactor the authentication middleware abstraction layer");
  assert.ok(slug.length <= 26, slug);
  assert.equal(slug, "refactor-authentication");
});

test("slugFromPrompt yields empty for a prompt with no usable words", () => {
  assert.equal(slugFromPrompt("the of and"), "");
  assert.equal(slugFromPrompt(""), "");
});

test("autoName is herdr-safe and derived from the clock", () => {
  const name = autoName(new Date(2026, 0, 2, 3, 4, 5));
  assert.match(name, /^a030405[a-z0-9]{2}$/);
});

test("pickName returns the base when it is free", () => {
  assert.deepEqual(pickName("builder", () => false), { name: "builder" });
});

test("pickName avoids a taken base with a random suffix", () => {
  const picked = pickName("builder", (name) => name === "builder", () => "z9");
  assert.deepEqual(picked, { name: "builder-z9" });
});

test("pickName falls back to auto names, then reports failure", () => {
  const picked = pickName("", () => true);
  assert.ok("error" in picked);

  const free = pickName("", (name) => name.endsWith("00"));
  assert.ok("name" in free && !free.name.endsWith("00"));
});
