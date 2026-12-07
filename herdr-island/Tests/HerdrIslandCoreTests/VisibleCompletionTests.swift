import Testing
import Foundation
import CoreGraphics
@testable import HerdrIslandCore

struct VisibleCompletionTests {
    @Test func testCollapsedOffscreenClippedAndZeroHeightNeverAcknowledge() throws {
        var ledger = CompletionLedger()
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 1))
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 2))
        let token = try #require(ledger.unreadTokens.first)
        let viewport = CGRect(x: 0, y: 0, width: 100, height: 100)
        let visible = RowFrame(token: token, frame: CGRect(x: 0, y: 20, width: 100, height: 30))
        #expect(VisibleRows.tokens(rows: [visible], viewport: viewport, expanded: false).isEmpty)
        #expect(VisibleRows.tokens(rows: [visible], viewport: viewport, expanded: true) == [token])
        for frame in [CGRect(x: 0, y: 110, width: 100, height: 30), CGRect(x: 0, y: 90, width: 100, height: 30), CGRect(x: 0, y: 20, width: 100, height: 0)] {
            #expect(VisibleRows.tokens(rows: [RowFrame(token: token, frame: frame)], viewport: viewport, expanded: true).isEmpty)
        }
    }
    @Test func testScrollIntoViewportAndStaleTokenDoNotClearNewCompletion() throws {
        var ledger = CompletionLedger()
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 1))
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 2))
        let old = try #require(ledger.unreadTokens.first)
        let row = RowFrame(token: old, frame: CGRect(x: 0, y: 110, width: 100, height: 30))
        let visible = VisibleRows.tokens(rows: [row], viewport: CGRect(x: 0, y: 100, width: 100, height: 100), expanded: true)
        #expect(visible == [old])
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 3))
        ledger.acknowledgeVisible(visible)
        #expect(ledger.unreadTokens.first?.sequence == 3)
    }
}
