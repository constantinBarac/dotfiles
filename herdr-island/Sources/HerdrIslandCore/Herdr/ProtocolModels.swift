import Foundation

public enum MonitorError: Error, Equatable, LocalizedError, Sendable {
    case commandFailed, timeout, cancelled, outputTooLarge, invalidResponse, disconnected, invalidSocketPath, incompatible, eventsLost
    public var errorDescription: String? {
        switch self {
        case .commandFailed: "Herdr command failed. Check the selected executable."
        case .timeout: "Herdr did not respond in time."
        case .cancelled: "Operation cancelled."
        case .outputTooLarge: "Herdr response exceeded the safety limit."
        case .invalidResponse: "Herdr returned an invalid response."
        case .disconnected: "Herdr connection unavailable."
        case .invalidSocketPath: "Herdr socket path is invalid or too long."
        case .incompatible: "This Herdr session does not support the required API."
        case .eventsLost: "Herdr event history was lost; reconnecting."
        }
    }
}

public enum AgentStatus: String, Codable, Sendable {
    case idle, working, blocked, done, unknown
    public init(from decoder: Decoder) throws {
        self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
    }
}

public struct SessionDescriptor: Codable, Sendable, Equatable, Identifiable {
    public var name: String
    public var running: Bool
    public var sessionDirectory: String
    public var socketPath: String
    public var id: String { socketPath }
    enum CodingKeys: String, CodingKey {
        case name, running, sessionDirectory = "session_dir", socketPath = "socket_path"
    }
}

public struct AgentRecord: Codable, Sendable, Equatable {
    public var terminalID: String
    public var paneID: String
    public var workspaceID: String
    public var tabID: String
    public var agent: String?
    public var name: String?
    public var displayAgent: String?
    public var status: AgentStatus
    public var completionSeq: UInt64?
    public var stateChangeSeq: UInt64?
    func rowLabel(pane: PaneRecord?, tabLabel: String? = nil) -> String {
        [pane?.label, tabLabel, pane?.title, pane?.terminalTitle, name]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? paneID
    }
    enum CodingKeys: String, CodingKey {
        case terminalID = "terminal_id", paneID = "pane_id", workspaceID = "workspace_id", tabID = "tab_id"
        case agent, name, displayAgent = "display_agent", status = "agent_status", completionSeq = "completion_seq", stateChangeSeq = "state_change_seq"
    }
}

public struct WorkspaceRecord: Codable, Sendable, Equatable {
    public var workspaceID: String
    public var label: String
    enum CodingKeys: String, CodingKey { case workspaceID = "workspace_id", label }
}
public struct TabRecord: Codable, Sendable, Equatable {
    public var tabID: String
    public var workspaceID: String
    public var label: String
    enum CodingKeys: String, CodingKey { case tabID = "tab_id", workspaceID = "workspace_id", label }
}
public struct PaneRecord: Codable, Sendable, Equatable {
    public var paneID: String
    public var terminalID: String
    public var label: String? = nil
    public var title: String? = nil
    public var terminalTitle: String? = nil
    enum CodingKeys: String, CodingKey {
        case paneID = "pane_id", terminalID = "terminal_id", label, title, terminalTitle = "terminal_title_stripped"
    }
}
public struct SessionSnapshot: Codable, Sendable, Equatable {
    public var version: String
    public var protocolVersion: Int
    public var workspaces: [WorkspaceRecord]
    public var tabs: [TabRecord]
    public var panes: [PaneRecord]
    public var agents: [AgentRecord]
    enum CodingKeys: String, CodingKey { case version, protocolVersion = "protocol", workspaces, tabs, panes, agents }
}
public enum SessionUpdate: Sendable {
    case snapshot(SessionDescriptor, SessionSnapshot)
    case unavailable(SessionDescriptor, MonitorError)
    case discovered([SessionDescriptor])
    case discoveryFailed
}
