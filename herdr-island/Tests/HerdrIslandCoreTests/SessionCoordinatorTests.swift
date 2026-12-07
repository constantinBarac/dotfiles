import Testing
import Foundation
@testable import HerdrIslandCore

private actor ChangingDiscovery: CommandRunning {
    var mode = 0
    func set(_ mode: Int) { self.mode = mode }
    func run(executable: URL, arguments: [String], timeout: TimeInterval) async throws -> Data {
        if mode == 1 { throw MonitorError.commandFailed }
        if mode == 2 { return Data(#"{"sessions":[]}"#.utf8) }
        return Data(#"{"sessions":[{"name":"test","running":true,"session_dir":"/test","socket_path":"/test.sock"}]}"#.utf8)
    }
}
private actor Updates {
    var values: [SessionUpdate] = []
    func add(_ value: SessionUpdate) { values.append(value) }
    func hasDiscoveryFailure() -> Bool { values.contains { if case .discoveryFailed = $0 { true } else { false } } }
    func hasEmptyDiscovery() -> Bool { values.contains { if case .discovered(let sessions) = $0 { sessions.isEmpty } else { false } } }
}
struct SessionCoordinatorTests {
    @Test func testDiscoveryFailureKeepsHealthyConnectionsAndStoppedSessionIsRemoved() async throws {
        let runner = ChangingDiscovery(), server = FakeHerdr(), updates = Updates()
        let coordinator = SessionCoordinator(discovery: SessionDiscovery(runner: runner), client: HerdrSessionClient(factory: { _ in FakeConnection(server) }))
        let sink: @Sendable (SessionUpdate) async -> Void = { await updates.add($0) }
        try await coordinator.refresh(executable: URL(fileURLWithPath: "/bin/echo"), sink: sink)
        try await Task.sleep(nanoseconds: 20_000_000)
        let before = await server.closeCount
        await runner.set(1)
        try await coordinator.refresh(executable: URL(fileURLWithPath: "/bin/echo"), sink: sink)
        #expect(await updates.hasDiscoveryFailure())
        #expect(await server.closeCount == before)
        await runner.set(2)
        try await coordinator.refresh(executable: URL(fileURLWithPath: "/bin/echo"), sink: sink)
        #expect(await updates.hasEmptyDiscovery())
        await coordinator.stop()
    }
    @Test func testQuietConnectionHealthReadAndFailedHealthRead() async throws {
        let server = FakeHerdr()
        let client = HerdrSessionClient(factory: { _ in FakeConnection(server) }, healthInterval: 0.01)
        var observed = 0
        for try await update in client.updates(for: testSession()) {
            if case .snapshot = update {
                observed += 1
                if observed == 1 { await server.configure(incompatible: true) }
            }
            if case .unavailable(_, let error) = update { #expect(error == .incompatible); break }
        }
        #expect(observed == 1)
        #expect(await server.snapshots >= 2)
    }
}
