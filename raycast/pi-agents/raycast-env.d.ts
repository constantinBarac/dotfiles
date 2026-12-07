/// <reference types="@raycast/api">

/* 🚧 🚧 🚧
 * This file is auto-generated from the extension's manifest.
 * Do not modify manually. Instead, update the `package.json` file.
 * 🚧 🚧 🚧 */

/* eslint-disable @typescript-eslint/ban-types */

type ExtensionPreferences = {
  /** Default Directory - Working directory for new agents when none is given (default: your home directory). Supports ~. */
  "defaultDirectory"?: string,
  /** Workspace Roots - Comma-separated directories scanned for repositories (each direct subdirectory containing .git becomes a launch target). Supports ~. */
  "workspaceRoots": string,
  /** Herdr CLI - Path to the herdr binary */
  "herdrPath": string,
  /** Session Search Extension - Path to the session-search pi extension (index.ts) loaded by the Find Sessions investigator */
  "sessionSearchExtension": string,
  /** Breakglass Script - Script the breakglass command runs with the justification */
  "breakglassScript": string,
  /** Breakglass Script (prod-eu) - Script the breakglass-prod-eu command runs with the justification */
  "breakglassEuScript": string
}

/** Preferences accessible in all the extension's commands */
declare type Preferences = ExtensionPreferences

declare namespace Preferences {
  /** Preferences accessible in the `ask-pi` command */
  export type AskPi = ExtensionPreferences & {}
  /** Preferences accessible in the `ask-overseer` command */
  export type AskOverseer = ExtensionPreferences & {}
  /** Preferences accessible in the `find-sessions-with-pi` command */
  export type FindSessionsWithPi = ExtensionPreferences & {}
  /** Preferences accessible in the `agents-menubar` command */
  export type AgentsMenubar = ExtensionPreferences & {}
  /** Preferences accessible in the `attach-agent` command */
  export type AttachAgent = ExtensionPreferences & {}
  /** Preferences accessible in the `breakglass` command */
  export type Breakglass = ExtensionPreferences & {}
  /** Preferences accessible in the `breakglass-prod-eu` command */
  export type BreakglassProdEu = ExtensionPreferences & {}
}

declare namespace Arguments {
  /** Arguments passed to the `ask-pi` command */
  export type AskPi = {}
  /** Arguments passed to the `ask-overseer` command */
  export type AskOverseer = {
  /** What's going on? */
  "question": string
}
  /** Arguments passed to the `find-sessions-with-pi` command */
  export type FindSessionsWithPi = {}
  /** Arguments passed to the `agents-menubar` command */
  export type AgentsMenubar = {}
  /** Arguments passed to the `attach-agent` command */
  export type AttachAgent = {}
  /** Arguments passed to the `breakglass` command */
  export type Breakglass = {
  /** Justification */
  "justification": string
}
  /** Arguments passed to the `breakglass-prod-eu` command */
  export type BreakglassProdEu = {
  /** Justification */
  "justification": string
}
}
