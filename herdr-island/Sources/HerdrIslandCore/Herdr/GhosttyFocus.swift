import Foundation

public protocol GhosttyFocusing: Sendable {
    func prepare() async throws -> String
    func activate(terminalID: String) async throws
}

public struct GhosttyFocus: GhosttyFocusing {
    private let runner: any CommandRunning
    public init(runner: any CommandRunning = CommandRunner()) { self.runner = runner }

    // Only terminal identity and focus are queried. No terminal content or input is accessed.
    static let script = """
    on run argv
        try
            if application "Ghostty" is not running then return "not-running"
            tell application "Ghostty"
                set allTerminals to terminals
                if (count of allTerminals) is not 1 then return "ambiguous"
                set targetTerminal to item 1 of allTerminals
                set surfaceID to (id of targetTerminal) as text
                if (count of argv) is 0 then return "ready:" & surfaceID
                if surfaceID is not (item 1 of argv) then return "missing"
                focus targetTerminal
                activate
                return "ok"
            end tell
        on error errorText number errorNumber
            if errorNumber is -1743 then return "denied"
            return "unavailable"
        end try
    end run
    """

    public func prepare() async throws -> String {
        let status = try await run(arguments: [])
        guard status.hasPrefix("ready:"), status.count > 6 else { throw failure(status) }
        return String(status.dropFirst(6))
    }
    public func activate(terminalID: String) async throws {
        let status = try await run(arguments: [terminalID])
        guard status == "ok" else { throw failure(status) }
    }
    private func run(arguments: [String]) async throws -> String {
        try Task.checkCancellation()
        do {
            let data = try await runner.run(executable: URL(fileURLWithPath: "/usr/bin/osascript"), arguments: ["-e", Self.script] + arguments, timeout: 30)
            try Task.checkCancellation()
            guard let response = String(data: data, encoding: .utf8) else { throw AgentFocusError.ghosttyUnavailable }
            return response.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            try Task.checkCancellation()
            throw AgentFocusError.ghosttyUnavailable
        }
    }
    private func failure(_ status: String) -> AgentFocusError {
        switch status {
        case "denied": .automationDenied
        case "ambiguous": .ambiguousGhostty
        default: .ghosttyUnavailable
        }
    }
}
