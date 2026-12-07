import Testing
import Foundation
@testable import HerdrIslandCore

private actor OneSessionRunner: CommandRunning {
    func run(executable: URL, arguments: [String], timeout: TimeInterval) async throws -> Data {
        Data(#"{"sessions":[{"name":"test","running":true,"session_dir":"/test","socket_path":"/test.sock"}]}"#.utf8)
    }
}
struct LifecycleRegressionTests {
    @Test func testStopDuringDiscoveryCallbackDoesNotLaunchClients() async throws {
        let server = FakeHerdr()
        let coordinator = SessionCoordinator(discovery: SessionDiscovery(runner: OneSessionRunner()), client: HerdrSessionClient(factory: { _ in FakeConnection(server) }))
        try await coordinator.refresh(executable: URL(fileURLWithPath: "/bin/echo")) { _ in await coordinator.stop() }
        try await Task.sleep(nanoseconds: 20_000_000)
        let requests = await server.requests
        await coordinator.stop()
        #expect(requests.isEmpty)
    }
    @MainActor @Test func testDiscoveryFailureWithoutSessionsIsUnavailableNotEmpty() {
        let store = MonitorStore()
        store.apply(.discovered([]))
        store.setSetupMessage("Connecting")
        store.apply(.discoveryFailed)
        #expect(store.summary.message == "Unavailable")
        #expect(store.diagnostic != nil)
    }
}
