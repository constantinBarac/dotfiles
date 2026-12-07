// Derived from herdr-kimchi, licensed under Apache-2.0 (see LICENSE).
// Modified for Herdr Island: report custom Kimchi lifecycle state and log local diagnostics.

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent"
import net from "node:net"
import fs from "node:fs"
import { homedir } from "node:os"
import { join } from "node:path"

const HERDR_ENV = process.env.HERDR_ENV
const socketPath = process.env.HERDR_SOCKET_PATH
const socketEndpoint =
	process.platform === "win32" && socketPath ? `\\\\.\\pipe\\${socketPath}` : socketPath
const paneId = process.env.HERDR_PANE_ID
// Local override: use the custom lifecycle API instead of the built-in Pi identity.
const source = "custom:kimchi"
const agent = "kimchi"

function enabled() {
	return HERDR_ENV === "1" && !!socketPath && !!paneId
}

const diagnosticsFile = join(process.env.KIMCHI_CODING_AGENT_DIR ?? join(homedir(), ".config", "kimchi", "harness"), "herdr-bridge-diagnostics.log")

function diagnostic(event: string, details: Record<string, string | boolean> = {}): void {
	if (HERDR_ENV !== "1") return
	try {
		fs.appendFileSync(diagnosticsFile, JSON.stringify({ time: new Date().toISOString(), pane: paneId, event, ...details }) + "\n", {
			mode: 0o600, flag: fs.constants.O_WRONLY | fs.constants.O_APPEND | fs.constants.O_CREAT | fs.constants.O_NOFOLLOW | fs.constants.O_NONBLOCK,
		})
	} catch (error) {
		process.emitWarning(error instanceof Error ? error.message : "Unable to write Herdr bridge diagnostics")
	}
}

type Report = { id: string; method: string; params: Record<string, unknown> }

function sendRequestAttempt(request: Report, timeoutMs: number): Promise<boolean> {
	if (!enabled()) {
		return Promise.resolve(true)
	}

	return new Promise((resolve) => {
		let done = false
		let timeout: ReturnType<typeof setTimeout> | undefined
		const finish = (delivered: boolean) => {
			if (done) return
			done = true
			if (timeout) {
				clearTimeout(timeout)
			}
			socket.destroy()
			resolve(delivered)
		}

		const socket = net.createConnection(socketEndpoint!)
		const details = { method: request.method, ...(typeof request.params.state === "string" ? { state: request.params.state } : {}) }
		const transportFailure = (event: string) => {
			if (done) return
			diagnostic(event, details)
			finish(false)
		}
		let response = ""
		socket.on("error", () => transportFailure("socket-error"))
		socket.on("connect", () => socket.write(`${JSON.stringify(request)}\n`))
		socket.on("data", (chunk) => {
			if (done) return
			response += chunk.toString()
			if (response.length > 65536) return transportFailure("oversized-reply")
			const newline = response.indexOf("\n")
			if (newline < 0) return
			try {
				const reply = JSON.parse(response.slice(0, newline))
				if (reply?.id !== request.id) return transportFailure("reply-id-mismatch")
				if (reply.error) {
					const code = reply.error.code
					diagnostic("rejected", { ...details, code: typeof code === "string" && /^[a-z0-9_]{1,64}$/.test(code) ? code : "unknown" })
				} else if (reply.result != null) {
					diagnostic("acknowledged", details)
				} else {
					return transportFailure("missing-result")
				}
				finish(true) // A definitive reply, including a rejection, does not need a retry.
			} catch {
				transportFailure("invalid-reply")
			}
		})
		socket.on("end", () => transportFailure("incomplete-reply"))
		timeout = setTimeout(() => transportFailure("timeout"), timeoutMs)
		timeout.unref?.()
	})
}

async function sendRequest(request: Report): Promise<void> {
	if (await sendRequestAttempt(request, 500)) {
		return
	}
	await sendRequestAttempt(request, 1500)
}

type AgentState = "working" | "blocked" | "idle"

type QueuedState = {
	state: AgentState
	message?: string
	seq: number
}

let reportSeq = Date.now() * 1000

function nextReportSeq(): number {
	return ++reportSeq
}

function sendState(state: AgentState, message: string | undefined, seq: number): Promise<void> {
	return sendRequest({
		id: `${source}:${Date.now()}:${Math.random().toString(36).slice(2)}`,
		method: "pane.report_agent",
		params: { pane_id: paneId, source, agent, state, message, seq },
	})
}

function releaseAgent(): Promise<void> {
	return sendRequest({
		id: `${source}:release:${Date.now()}:${Math.random().toString(36).slice(2)}`,
		method: "pane.release_agent",
		params: {
			pane_id: paneId,
			source,
			agent,
			seq: nextReportSeq(),
		},
	})
}

function shouldReleaseOnSessionShutdown(event: any): boolean {
	const reason = event?.reason
	return reason === "quit"
}

let sendInFlight = false
let queuedState: QueuedState | undefined

function queueState(state: AgentState, message?: string): void {
	queuedState = { state, message, seq: nextReportSeq() }
	if (!sendInFlight) {
		void drainStateQueue()
	}
}

async function drainStateQueue(): Promise<void> {
	if (sendInFlight) {
		return
	}

	sendInFlight = true
	try {
		while (queuedState) {
			const next = queuedState
			queuedState = undefined
			await sendState(next.state, next.message, next.seq)
		}
	} finally {
		sendInFlight = false
		if (queuedState) {
			void drainStateQueue()
		}
	}
}

export default function (pi: ExtensionAPI): void {
	diagnostic("loaded", { enabled: enabled() })
	if (!enabled()) {
		return
	}

	let agentActive = false
	let blockedCount = 0
	let blockedMessage: string | undefined
	let lastState: AgentState | undefined
	let lastMessage: string | undefined
	let rootSession = false

	function desiredState() {
		if (blockedCount > 0) {
			return { state: "blocked" as const, message: blockedMessage }
		}
		if (agentActive) {
			return { state: "working" as const, message: undefined }
		}
		return { state: "idle" as const, message: undefined }
	}

	function publishState(force = false) {
		const next = desiredState()
		if (!force && next.state === lastState && next.message === lastMessage) {
			return
		}
		lastState = next.state
		lastMessage = next.message
		queueState(next.state, next.message)
	}

	pi.events.on("herdr:blocked", (data: any) => {
		if (!rootSession) {
			return
		}
		if (!data?.active) {
			blockedCount = Math.max(0, blockedCount - 1)
			if (blockedCount === 0) {
				blockedMessage = undefined
			}
			publishState()
			return
		}

		blockedCount += 1
		blockedMessage = data.label
		publishState()
	})

	pi.on("session_start", (_event: any, ctx: any) => {
		diagnostic("session-start", { hasUI: ctx?.hasUI === true })
		if (ctx?.hasUI !== true) {
			return
		}
		rootSession = true
		agentActive = ctx?.isIdle?.() === false
		publishState(true)
	})

	pi.on("agent_start", () => {
		if (!rootSession) {
			return
		}
		agentActive = true
		publishState()
	})

	// Pi 0.79.10+ (including 0.84.1) emits `agent_end`. Herdr's bundled Pi
	// extension only listens for `agent_settled`, so the pane stays stuck in
	// `working` after a turn completes. Listen for `agent_end` so Herdr
	// transitions back to `idle` when the agent run is done.
	pi.on("agent_end", () => {
		if (!rootSession) {
			return
		}
		agentActive = false
		publishState()
	})

	pi.on("session_shutdown", async (event: any) => {
		if (!rootSession) {
			return
		}
		if (shouldReleaseOnSessionShutdown(event)) {
			await releaseAgent()
		}
	})
}
