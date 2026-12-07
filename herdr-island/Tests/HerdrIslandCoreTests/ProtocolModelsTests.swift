import Testing
import Foundation
@testable import HerdrIslandCore

struct ProtocolModelsTests {
    @Test func testUnknownStatusDecodesAsUnknown() throws {
        #expect(try JSONDecoder().decode(AgentStatus.self, from: Data("\"future\"".utf8)) == .unknown)
    }
    @Test func testMinimalAgentAllowsAbsentNameAndCompletion() throws {
        let data = Data(#"{"terminal_id":"t1","pane_id":"w1:p1","workspace_id":"w1","tab_id":"w1:t1","focused":false,"revision":1,"agent_status":"idle"}"#.utf8)
        let agent = try JSONDecoder().decode(AgentRecord.self, from: data)
        #expect(agent.terminalID == "t1")
        #expect(agent.completionSeq == nil)
        #expect(agent.rowLabel(pane: nil) == "w1:p1")
    }
    @Test func testMalformedAgentDoesNotBecomeEmptySnapshot() {
        #expect(throws: (any Error).self) { try JSONDecoder().decode(SessionSnapshot.self, from: Data(#"{"agents":[{}]}"#.utf8)) }
    }
}
