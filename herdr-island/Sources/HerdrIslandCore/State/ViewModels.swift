import Foundation

public struct AgentRow: Identifiable, Equatable, Sendable {
    public let id: OccupantID
    public let label: String
    let agentType: String?
    public let status: AgentStatus
    public let completion: CompletionToken?
    var tabLabel: String? = nil
    var priority: Int {
        if status == .blocked { return 0 }
        if completion != nil { return 1 }
        switch status { case .working: return 2; case .unknown: return 3; default: return 4 }
    }
}
public struct AgentGroup: Identifiable, Equatable, Sendable {
    public let id: String
    public let session: String
    public let workspace: String
    public let rows: [AgentRow]
}
public struct IslandSummary: Equatable, Sendable {
    public var working = 0
    public var blocked = 0
    public var unread = 0
    public var unknown = 0
    public var unavailable = 0
    public var message = "Connecting"
    public init() {}
    public var accessibilityLabel: String {
        "Herdr: \(working) working, \(blocked) blocked, \(unread) unread completions, \(unknown) unknown, \(unavailable) sessions unavailable. \(message)"
    }
}
