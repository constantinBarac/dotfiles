import Testing
import Foundation
@testable import HerdrIslandCore

@MainActor struct MonitorStoreTests {
    @Test func testPaneNamesAndSessionSubtitles() throws {
        let store = MonitorStore()
        var snapshot = testSnapshot(status: .working)
        snapshot.panes = try JSONDecoder().decode([PaneRecord].self, from: Data(#"[{"pane_id":"w1:p1","terminal_id":"t1","label":" Review ","terminal_title_stripped":"Other title"}]"#.utf8))
        var session = testSession(); session.name = "default"
        store.apply(.snapshot(session, snapshot))
        #expect(store.recentRows.first?.row.label == "Review")
        #expect(store.recentRows.first?.context == "Work · pi")
        #expect(store.summary.working == 1)
        session.name = "dev"
        snapshot.panes = try JSONDecoder().decode([PaneRecord].self, from: Data(#"[{"pane_id":"w1:p1","terminal_id":"t1","terminal_title_stripped":"Build"}]"#.utf8))
        store.apply(.snapshot(session, snapshot))
        #expect(store.recentRows.first?.row.label == "Build")
        #expect(store.recentRows.first?.context == "dev / Work · pi")
        snapshot.panes = []
        store.apply(.snapshot(session, snapshot))
        #expect(store.recentRows.first?.row.label == "w1:p1")
    }
    @Test func testTabLabelBetweenPaneLabelAndTerminalTitle() {
        let store = MonitorStore()
        let session = testSession()
        var snapshot = testSnapshot(status: .working)
        let agent = snapshot.agents[0]
        snapshot.tabs = [
            TabRecord(tabID: "unrelated", workspaceID: agent.workspaceID, label: "Wrong tab"),
            TabRecord(tabID: agent.tabID, workspaceID: agent.workspaceID, label: " island ")
        ]
        snapshot.panes = [PaneRecord(paneID: agent.paneID, terminalID: agent.terminalID, terminalTitle: "kimchi - ai-enabler")]
        store.apply(.snapshot(session, snapshot))
        #expect(store.recentRows.first?.row.label == "island")

        snapshot.panes[0].label = " Review "
        store.apply(.snapshot(session, snapshot))
        #expect(store.recentRows.first?.row.label == "Review")

        snapshot.panes[0].label = " "
        snapshot.tabs[1].label = "renamed"
        store.apply(.snapshot(session, snapshot))
        #expect(store.recentRows.first?.row.label == "renamed")

        snapshot.tabs[1].label = " "
        store.apply(.snapshot(session, snapshot))
        #expect(store.recentRows.first?.row.label == "kimchi - ai-enabler")

        snapshot.tabs.removeLast()
        store.apply(.snapshot(session, snapshot))
        #expect(store.recentRows.first?.row.label == "kimchi - ai-enabler")
    }
    @Test func testAvailabilityAndEmptyStatesAreDistinct() {
        let store = MonitorStore()
        #expect(store.summary.message == "Connecting")
        store.apply(.discovered([]))
        #expect(store.summary.message == "No Herdr sessions")
        store.apply(.discovered([testSession()]))
        #expect(store.summary.unavailable == 1)
        var empty = testSnapshot(); empty.agents = []; empty.panes = []
        store.apply(.snapshot(testSession(), empty))
        #expect(store.summary.message == "No agents")
        store.apply(.snapshot(testSession(), testSnapshot(status: .working)))
        #expect(store.summary.working == 1)
        store.apply(.unavailable(testSession(), .disconnected))
        #expect(store.summary.working == 0)
        #expect(store.summary.unavailable == 1)
    }
    @Test func testGroupingPriorityAndSharedAcknowledgments() {
        let store = MonitorStore()
        store.apply(.discovered([testSession()]))
        var snapshot = testSnapshot(status: .working, sequence: 1)
        var blocked = snapshot.agents[0]; blocked.terminalID = "blocked"; blocked.paneID = "w1:p2"; blocked.status = .blocked
        snapshot.agents.append(blocked)
        store.apply(.snapshot(testSession(), snapshot))
        #expect(store.groups.first?.rows.first?.status == .blocked)
        snapshot.agents[0].status = .idle; snapshot.agents[0].completionSeq = 2
        store.apply(.snapshot(testSession(), snapshot))
        #expect(store.summary.blocked == 1)
        #expect(store.summary.unread == 1)
        for token in store.groups.flatMap(\.rows).compactMap(\.completion) { store.markSeen(token) }
        #expect(store.summary.unread == 0)
        store.apply(.discoveryFailed)
        #expect(store.summary.blocked == 1)
        #expect(store.diagnostic != nil)
    }
    @Test func testPersistenceFailureDoesNotStopMonitoring() throws {
        let invalid = URL(fileURLWithPath: "/dev/null/ledger")
        let store = MonitorStore(persistence: LedgerPersistence(fileURL: invalid))
        store.apply(.snapshot(testSession(), testSnapshot(status: .working)))
        #expect(store.summary.working == 1)
        #expect(store.diagnostic != nil)
    }
}
