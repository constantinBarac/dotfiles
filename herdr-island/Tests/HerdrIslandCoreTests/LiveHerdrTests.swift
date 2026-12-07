import Testing
import Foundation
@testable import HerdrIslandCore

struct LiveHerdrTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["HERDR_ISLAND_LIVE_CHECK"] == "1"))
    func testNativeReadOnlyHandshake() async throws {
        let executable = try #require(ExecutableLocator.resolve(selected: nil))
        let sessions = try await SessionDiscovery().discover(executable: executable)
        #expect(!sessions.filter(\.running).isEmpty)
        for session in sessions where session.running {
            for try await update in HerdrSessionClient().updates(for: session) {
                switch update {
                case .snapshot(_, let snapshot):
                    print("LIVE: Herdr \(snapshot.version), protocol \(snapshot.protocolVersion), \(snapshot.agents.count) agents")
                    #expect(!snapshot.version.isEmpty)
                case .unavailable(_, let error): throw error
                default: Issue.record("Unexpected handshake update")
                }
                break
            }
        }
    }
    @Test func testMismatchedResponseIDAndEventsLostAreRejected() throws {
        let wrong = try JSONDecoder().decode(SocketEnvelope.self, from: Data(#"{"id":"wrong","result":{"type":"pong"},"future":true}"#.utf8))
        #expect(throws: MonitorError.invalidResponse) { try wrong.validate(id: "expected") }
        let lost = try JSONDecoder().decode(SocketEnvelope.self, from: Data(#"{"id":"sub","error":{"code":"events_lost"}}"#.utf8))
        #expect(throws: MonitorError.eventsLost) { try lost.validate() }
    }
}
