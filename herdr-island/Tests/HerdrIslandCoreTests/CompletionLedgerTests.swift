import Testing
import Foundation
@testable import HerdrIslandCore

struct CompletionLedgerTests {
    @Test func testBaselineNewCompletionAndExactAcknowledgment() throws {
        var ledger = CompletionLedger()
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 42))
        #expect(ledger.unreadTokens.isEmpty)
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 43))
        let first = try #require(ledger.unreadTokens.first)
        #expect(ledger.unreadTokens.count == 1)
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 44))
        ledger.acknowledgeVisible([first])
        #expect(ledger.unreadTokens.count == 1)
        ledger.acknowledgeVisible(ledger.unreadTokens)
        #expect(ledger.unreadTokens.isEmpty)
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 44))
        #expect(ledger.unreadTokens.isEmpty)
    }
    @Test func testWorkingPreservesUnreadAndIdleWithoutEvidenceDoesNotComplete() {
        var ledger = CompletionLedger()
        ledger.observe(session: testSession(), snapshot: testSnapshot(status: .working))
        ledger.observe(session: testSession(), snapshot: testSnapshot())
        #expect(ledger.unreadTokens.isEmpty)
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 2))
        #expect(ledger.unreadTokens.count == 1)
        ledger.observe(session: testSession(), snapshot: testSnapshot(status: .working))
        #expect(ledger.unreadTokens.count == 1)
    }
    @Test func testMovesPersistButReplacementBaselinesAndSessionsAreIndependent() {
        var ledger = CompletionLedger()
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 1))
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 2))
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 2, pane: "w2:p2"))
        #expect(ledger.unreadTokens.count == 1)
        ledger.observe(session: testSession("/other.sock"), snapshot: testSnapshot(sequence: 2))
        #expect(ledger.unreadTokens.count == 1)
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 3, terminal: "replacement"))
        #expect(ledger.unreadTokens.isEmpty)
    }
    @Test func testRestartAcknowledgmentsAndSequenceReset() {
        var ledger = CompletionLedger()
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 42))
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 43))
        ledger.acknowledgeVisible(ledger.unreadTokens)
        var restored = CompletionLedger(document: ledger.document)
        restored.observe(session: testSession(), snapshot: testSnapshot(sequence: 43))
        #expect(restored.unreadTokens.isEmpty)
        restored.observe(session: testSession(), snapshot: testSnapshot(sequence: 44))
        #expect(restored.unreadTokens.count == 1)
        restored.observe(session: testSession(), snapshot: testSnapshot(sequence: 1))
        #expect(restored.unreadTokens.isEmpty)
        restored.observe(session: testSession(), snapshot: testSnapshot(sequence: 2))
        #expect(restored.unreadTokens.count == 1)
    }
    @Test func testPrunesAfterThirtyDays() {
        var ledger = CompletionLedger()
        let start = Date(timeIntervalSince1970: 100)
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 1), now: start)
        ledger.prune(now: start.addingTimeInterval(31 * 86400))
        #expect(ledger.document.entries.isEmpty)
    }
}
