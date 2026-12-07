import Foundation
import Combine

public struct AgentFocusTarget: Sendable {
    public let session: SessionDescriptor
    public let paneID: String
    public let terminalID: String
}

public enum AgentFocusError: Error, LocalizedError, Equatable, Sendable {
    case targetUnavailable, herdrUnavailable, automationDenied, ambiguousGhostty, ghosttyUnavailable, executableMissing
    public var errorDescription: String? {
        switch self {
        case .targetUnavailable: "This agent pane is no longer available. Try its current row."
        case .herdrUnavailable: "Herdr could not focus this pane. Its session may have disconnected."
        case .automationDenied: "Allow Herdr Island to control Ghostty in System Settings → Privacy & Security → Automation."
        case .ambiguousGhostty: "Click-to-focus requires one Ghostty terminal. Close extra Ghostty windows, tabs or splits first."
        case .ghosttyUnavailable: "Ghostty is unavailable or did not respond. Keep Herdr open in one Ghostty terminal."
        case .executableMissing: "Select the Herdr executable in the menu bar before focusing a pane."
        }
    }
}

/// This click-only service is separate from the read-only monitoring transport.
public struct AgentFocuser: Sendable {
    private let runner: any CommandRunning
    private let ghostty: any GhosttyFocusing
    public init(runner: any CommandRunning = CommandRunner(), ghostty: any GhosttyFocusing = GhosttyFocus()) {
        self.runner = runner; self.ghostty = ghostty
    }
    public func focus(_ target: AgentFocusTarget, executable: URL) async throws {
        let surface = try await ghostty.prepare()
        // Revalidate the live occupant before changing focus; never use a stale row's pane blindly.
        let current = try await command("get", target: target, executable: executable)
        guard current.type == "agent_info", current.agent?.terminalID == target.terminalID,
              current.agent?.paneID == target.paneID else { throw AgentFocusError.targetUnavailable }
        let focused = try await command("focus", target: target, executable: executable)
        guard focused.type == "ok" || (focused.type == "agent_info" && focused.agent?.terminalID == target.terminalID && focused.agent?.paneID == target.paneID) else {
            throw AgentFocusError.herdrUnavailable
        }
        try Task.checkCancellation()
        try await ghostty.activate(terminalID: surface)
    }
    private struct Result: Decodable { let type: String; let agent: AgentRecord? }
    private struct Envelope: Decodable { let result: Result? }
    private func command(_ action: String, target: AgentFocusTarget, executable: URL) async throws -> Result {
        try Task.checkCancellation()
        do {
            // env is invoked directly, without a shell. An explicit socket wins over inherited session context.
            let data = try await runner.run(executable: URL(fileURLWithPath: "/usr/bin/env"), arguments: ["HERDR_SOCKET_PATH=\(target.session.socketPath)", executable.path, "agent", action, target.paneID], timeout: 5)
            try Task.checkCancellation()
            guard let result = try JSONDecoder().decode(Envelope.self, from: data).result else { throw AgentFocusError.herdrUnavailable }
            return result
        } catch {
            try Task.checkCancellation()
            throw action == "get" ? AgentFocusError.targetUnavailable : AgentFocusError.herdrUnavailable
        }
    }
}

@MainActor public final class AgentFocusController: ObservableObject {
    @Published public private(set) var isFocusing = false
    @Published public private(set) var errorMessage: String?
    private let focuser: AgentFocuser
    private let executable: @MainActor () -> URL?
    private var task: Task<Void, Never>?
    public init(focuser: AgentFocuser = AgentFocuser(), executable: @escaping @MainActor () -> URL?) {
        self.focuser = focuser; self.executable = executable
    }
    @discardableResult public func focus(_ id: OccupantID, store: MonitorStore, onSuccess: @escaping @MainActor () -> Void) -> Task<Void, Never>? {
        guard !isFocusing else { return nil }
        errorMessage = nil
        guard let target = store.focusTarget(for: id) else {
            errorMessage = AgentFocusError.targetUnavailable.localizedDescription
            return nil
        }
        guard let executable = executable() else {
            errorMessage = AgentFocusError.executableMissing.localizedDescription
            return nil
        }
        let completion = store.pendingCompletion(for: id)
        isFocusing = true
        let next = Task { [weak self] in
            guard let self else { return }
            defer { self.isFocusing = false; self.task = nil }
            do {
                try await self.focuser.focus(target, executable: executable)
                try Task.checkCancellation()
                if let completion { store.markSeen(completion) }
                onSuccess()
            } catch {
                if !Task.isCancelled { self.errorMessage = error.localizedDescription }
            }
        }
        task = next
        return next
    }
    public func stop() { task?.cancel() }
}
