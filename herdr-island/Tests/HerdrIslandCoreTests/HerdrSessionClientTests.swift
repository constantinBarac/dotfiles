import Testing
import Foundation
@testable import HerdrIslandCore

actor FakeHerdr {
    var requests: [String] = []
    var snapshots = 0
    var incompatible = false
    var lostOnce = false
    var injectInvalidation = false
    var closeCount = 0
    var lossAwaitingDelivery = false
    func lossDelivered() { lossAwaitingDelivery = false }
    func configure(incompatible: Bool = false, lostOnce: Bool = false, invalidation: Bool = false) {
        self.incompatible = incompatible; self.lostOnce = lostOnce; self.injectInvalidation = invalidation
    }
    func response(_ request: SocketRequest) async throws -> [Data] {
        requests.append(request.method.rawValue)
        if incompatible { return [Data("{\"id\":\"\(request.id)\",\"error\":{\"code\":\"unknown_method\"}}".utf8)] }
        if request.method == .subscribe {
            var result = [Data("{\"id\":\"\(request.id)\",\"result\":{\"type\":\"subscription_started\"}}".utf8)]
            if lostOnce { lostOnce = false; lossAwaitingDelivery = true; result.append(Data("{\"id\":\"\(request.id)\",\"error\":{\"code\":\"events_lost\"}}".utf8)) }
            if injectInvalidation { injectInvalidation = false; result.append(Data(#"{"event":"pane_updated","data":{"agent_status":"blocked"}}"#.utf8)) }
            return result
        }
        while lossAwaitingDelivery { try await Task.sleep(nanoseconds: 1_000_000) }
        snapshots += 1
        let snapshot = testSnapshot(status: snapshots > 1 ? .working : .idle)
        struct Result: Encodable { let type = "session_snapshot"; let snapshot: SessionSnapshot }
        struct Envelope: Encodable { let id: String; let result: Result }
        return [try JSONEncoder().encode(Envelope(id: request.id, result: Result(snapshot: snapshot)))]
    }
    func closed() { closeCount += 1 }
}
actor FakeConnection: LineConnection {
    let server: FakeHerdr
    var pending: [Data] = []
    var closed = false
    init(_ server: FakeHerdr) { self.server = server }
    var sentRequest = false
    func send(_ request: SocketRequest) async throws {
        if sentRequest { throw MonitorError.disconnected }
        sentRequest = true
        pending += try await server.response(request)
    }
    func readLine(timeout: TimeInterval?) async throws -> Data {
        let deadline = Date().addingTimeInterval(timeout ?? 60)
        while pending.isEmpty {
            try Task.checkCancellation()
            if closed { throw MonitorError.disconnected }
            if Date() > deadline { throw MonitorError.timeout }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        let line = pending.removeFirst()
        if String(data: line, encoding: .utf8)?.contains("events_lost") == true { await server.lossDelivered() }
        return line
    }
    func close() async { closed = true; await server.closed() }
}
func testSession(_ socket: String = "/test.sock") -> SessionDescriptor {
    SessionDescriptor(name: "test", running: true, sessionDirectory: "/test", socketPath: socket)
}
func testSnapshot(status: AgentStatus = .idle, sequence: UInt64? = nil, terminal: String = "t1", pane: String = "w1:p1") -> SessionSnapshot {
    SessionSnapshot(version: "0.9.5", protocolVersion: 22, workspaces: [WorkspaceRecord(workspaceID: "w1", label: "Work")], tabs: [], panes: [PaneRecord(paneID: pane, terminalID: terminal)], agents: [AgentRecord(terminalID: terminal, paneID: pane, workspaceID: "w1", tabID: "w1:t1", agent: "pi", status: status, completionSeq: sequence)])
}
struct HerdrSessionClientTests {
    @Test func testSubscribePrecedesSnapshotAndNewPaneGetsSubscription() async throws {
        let server = FakeHerdr()
        let client = HerdrSessionClient(factory: { _ in FakeConnection(server) }, retryDelay: { _ in 0.001 })
        var updates = client.updates(for: testSession()).makeAsyncIterator()
        guard case .snapshot(_, let snapshot) = try await updates.next() else { Issue.record("Expected authoritative snapshot"); return }
        #expect(snapshot.agents.first?.status == .working)
        let requests = await server.requests
        #expect(requests.first == "events.subscribe")
        #expect(requests.filter { $0 == "events.subscribe" }.count >= 2)
        #expect(requests.filter { $0 == "session.snapshot" }.count >= 2)
    }
    @Test func testUnsupportedMethodMarksOnlySessionIncompatible() async throws {
        let server = FakeHerdr(); await server.configure(incompatible: true)
        let client = HerdrSessionClient(factory: { _ in FakeConnection(server) })
        var updates = client.updates(for: testSession()).makeAsyncIterator()
        guard case .unavailable(_, let error) = try await updates.next() else { Issue.record("Expected incompatible"); return }
        #expect(error == .incompatible)
    }
    @Test func testEventsLostResubscribes() async throws {
        let server = FakeHerdr(); await server.configure(lostOnce: true)
        let client = HerdrSessionClient(factory: { _ in FakeConnection(server) }, retryDelay: { _ in 0.001 })
        var gotSnapshot = false
        for try await update in client.updates(for: testSession()) {
            if case .snapshot = update { gotSnapshot = true; break }
        }
        #expect(gotSnapshot)
        let requests = await server.requests
        #expect(requests.filter { $0 == "events.subscribe" }.count >= 3)
    }
    @Test func testStaleEventPayloadNeverOverwritesSnapshot() async throws {
        let server = FakeHerdr(); await server.configure(invalidation: true)
        let client = HerdrSessionClient(factory: { _ in FakeConnection(server) })
        for try await update in client.updates(for: testSession()) {
            if case .snapshot(_, let snapshot) = update { #expect(snapshot.agents.first?.status == .working); break }
        }
    }
}
