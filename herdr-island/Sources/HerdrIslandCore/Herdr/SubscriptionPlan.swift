import Foundation

public enum HerdrReadMethod: String, Codable, Sendable, CaseIterable {
    case ping, snapshot = "session.snapshot", subscribe = "events.subscribe"
}
public struct Subscription: Encodable, Sendable, Equatable {
    public let type: String
    public let paneID: String?
    enum CodingKeys: String, CodingKey { case type, paneID = "pane_id" }
}
public enum SubscriptionPlan {
    public static func lifecycle() -> [Subscription] {
        ["workspace.created", "workspace.updated", "workspace.renamed", "workspace.moved", "workspace.reordered", "workspace.closed", "workspace.focused", "tab.created", "tab.closed", "tab.focused", "tab.renamed", "tab.moved", "pane.created", "pane.updated", "pane.closed", "pane.focused", "pane.moved", "pane.exited", "pane.agent_detected"].map { Subscription(type: $0, paneID: nil) }
    }
    public static func statuses(paneIDs: Set<String>) -> [Subscription] {
        paneIDs.sorted().map { Subscription(type: "pane.agent_status_changed", paneID: $0) }
    }
}
public struct SocketRequest: Encodable, Sendable {
    public let id: String
    public let method: HerdrReadMethod
    public let params: Parameters
    public struct Parameters: Encodable, Sendable { let subscriptions: [Subscription]? }
    public init(method: HerdrReadMethod, subscriptions: [Subscription]? = nil) {
        id = UUID().uuidString; self.method = method; params = Parameters(subscriptions: subscriptions)
    }
}
public protocol LineConnection: Sendable {
    func send(_ request: SocketRequest) async throws
    func readLine(timeout: TimeInterval?) async throws -> Data
    func close() async
}

struct SocketEnvelope: Decodable {
    struct Result: Decodable { let type: String; let snapshot: SessionSnapshot? }
    struct Failure: Decodable { let code: String }
    let id: String?
    let result: Result?
    let error: Failure?
    func validate(id: String? = nil) throws {
        if let id, self.id != id { throw MonitorError.invalidResponse }
        if let error {
            switch error.code {
            case "events_lost": throw MonitorError.eventsLost
            case "unknown_method", "method_not_found", "unsupported_method": throw MonitorError.incompatible
            default: throw MonitorError.invalidResponse
            }
        }
    }
}
