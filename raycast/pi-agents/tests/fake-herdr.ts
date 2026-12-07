import * as fs from "node:fs";
import * as path from "node:path";

/** A stub herdr CLI, so the spawn and parse paths run for real against known output. */

/** `body` is a `sh` script body; it runs with the stub's argv. */
export function writeFakeHerdr(dir: string, body: string): string {
  const file = path.join(dir, "herdr");
  fs.writeFileSync(file, `#!/bin/sh\n${body}\n`);
  fs.chmodSync(file, 0o755);
  return file;
}

export interface FakeReply {
  stdout?: string;
  stderr?: string;
  exitCode?: number;
}

/**
 * Stub herdr that answers per `"<cmd> <sub>"` (first two argv entries) and logs
 * every call's argv to `<dir>/calls.log`. A reply array is consumed in order, so
 * a retry can be sequenced. Unmapped keys and exhausted arrays exit 3.
 */
export function writeFakeHerdrFor(dir: string, replies: Record<string, FakeReply | FakeReply[]>): string {
  const log = path.join(dir, "calls.log");
  const state = path.join(dir, "calls.state.json");
  const script = `#!/usr/bin/env node
const fs = require("node:fs");
const path = require("node:path");
const { appendFileSync, readFileSync, writeFileSync, existsSync } = fs;
const logPath = ${JSON.stringify(log)};
const statePath = ${JSON.stringify(state)};
const replies = ${JSON.stringify(replies)};
const args = process.argv.slice(2);
appendFileSync(logPath, JSON.stringify(args) + "\\n");
const key = args.slice(0, 2).join(" ");
const entry = replies[key];
if (entry === undefined) {
  process.stderr.write("fake herdr: unexpected call: " + key + "\\n");
  process.exit(3);
}
let seen = existsSync(statePath) ? JSON.parse(readFileSync(statePath, "utf8")) : {};
if (!Array.isArray(entry)) {
  process.stdout.write(entry.stdout ?? "");
  if (entry.stderr) process.stderr.write(entry.stderr);
  process.exit(entry.exitCode ?? 0);
}
const index = seen[key] ?? 0;
const reply = entry[index];
if (reply === undefined) {
  process.stderr.write("fake herdr: no reply left for: " + key + "\\n");
  process.exit(3);
}
seen[key] = index + 1;
writeFileSync(statePath, JSON.stringify(seen));
process.stdout.write(reply.stdout ?? "");
if (reply.stderr) process.stderr.write(reply.stderr);
process.exit(reply.exitCode ?? 0);
`;
  const file = path.join(dir, "herdr");
  fs.writeFileSync(file, script);
  fs.chmodSync(file, 0o755);
  return file;
}

function logLines(dir: string): string[] {
  const log = path.join(dir, "calls.log");
  if (!fs.existsSync(log)) return [];
  return fs
    .readFileSync(log, "utf8")
    .split("\n")
    .filter((line) => line !== "");
}

/** Every recorded call, in order, as the argv joined by spaces. */
export function readCalls(dir: string): string[] {
  return logLines(dir).map((line) => (JSON.parse(line) as string[]).join(" "));
}

/** The raw argv of every recorded call, to assert an argument stayed one element. */
export function readCallArgv(dir: string): string[][] {
  return logLines(dir).map((line) => JSON.parse(line) as string[]);
}
