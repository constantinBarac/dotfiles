import Testing
import Foundation
@testable import HerdrIslandCore

@MainActor struct PickerTests {
    @Test func ordersByObservedActivityAcrossSessionsAndSequenceWithinSession() {
        let store = MonitorStore()
        let a = testSession("/a.sock"), b = testSession("/b.sock")
        var snapshot = testSnapshot(terminal: "older")
        snapshot.agents[0].stateChangeSeq = 900
        var other = snapshot.agents[0]
        other.terminalID = "newer"; other.workspaceID = "w2"; other.stateChangeSeq = 901
        snapshot.agents.append(other)
        store.apply(.snapshot(a, snapshot))
        var bSnapshot = testSnapshot(terminal: "second-session")
        bSnapshot.agents[0].stateChangeSeq = 1
        store.apply(.snapshot(b, bSnapshot))
        #expect(store.recentRows.map(\.id.terminal) == ["newer", "older", "second-session"])
        bSnapshot.agents[0].stateChangeSeq = 2
        store.apply(.snapshot(b, bSnapshot))
        store.apply(.snapshot(a, snapshot))
        #expect(store.recentRows.map(\.id.terminal) == ["second-session", "newer", "older"])
        snapshot.agents[0].stateChangeSeq = 902
        store.apply(.snapshot(a, snapshot))
        #expect(store.recentRows.map(\.id.terminal) == ["older", "second-session", "newer"])
    }
    @Test func boardOrdersSectionsAndHidesIdleWhenCollapsed() {
        let store = MonitorStore()
        let session = testSession()
        var snapshot = testSnapshot(status: .idle, sequence: 1, terminal: "done")
        for (id, status) in [("idle", AgentStatus.idle), ("working", .working), ("blocked", .blocked), ("unknown", .unknown)] {
            var agent = snapshot.agents[0]; agent.terminalID = id; agent.status = status
            snapshot.agents.append(agent)
        }
        store.apply(.snapshot(session, snapshot))
        snapshot.agents[0].completionSeq = 2
        store.apply(.snapshot(session, snapshot))
        let board = AgentBoard(rows: store.recentRows)
        #expect(board.visibleIDs(showIdle: false).map(\.terminal) == ["blocked", "unknown", "working", "done"])
        #expect(board.visibleIDs(showIdle: true).map(\.terminal) == ["blocked", "unknown", "working", "done", "idle"])
        #expect(store.summary.unread == 1)
    }

    @Test(arguments: [false, true]) func movingDownIntoCollapsedIdleRevealsAndSelectsFirstIdle(hasWorkingRow: Bool) {
        let store = MonitorStore()
        var snapshot = testSnapshot(terminal: "idle-first")
        snapshot.agents[0].stateChangeSeq = 2
        var second = snapshot.agents[0]
        second.terminalID = "idle-second"; second.stateChangeSeq = 1
        snapshot.agents.append(second)
        if hasWorkingRow {
            var working = second
            working.terminalID = "working"; working.status = .working
            snapshot.agents.append(working)
        }
        store.apply(.snapshot(testSession(), snapshot))
        let board = AgentBoard(rows: store.recentRows)
        var showsIdle = false
        var selection = PickerSelection(rows: board.visibleIDs(showIdle: false))
        selection.move(-1, board: board, showsIdle: &showsIdle)
        #expect(!showsIdle)
        selection.move(1, board: board, showsIdle: &showsIdle)
        #expect(showsIdle)
        #expect(selection.id?.terminal == "idle-first")
        selection.move(1, board: board, showsIdle: &showsIdle)
        #expect(selection.id?.terminal == "idle-second")
        selection.move(-1, board: board, showsIdle: &showsIdle)
        #expect(selection.id?.terminal == "idle-first")
        if hasWorkingRow {
            selection.move(-1, board: board, showsIdle: &showsIdle)
            #expect(selection.id?.terminal == "working")
        }
    }

    @Test func showsAgeOnlyForObservedTransitions() {
        let store = MonitorStore(), session = testSession()
        let now = Date(timeIntervalSince1970: 100)
        var snapshot = testSnapshot(status: .working)
        snapshot.agents[0].stateChangeSeq = 1
        store.apply(.snapshot(session, snapshot), now: now)
        #expect(store.recentRows.first?.statusObservedAt == nil)
        snapshot.agents[0].stateChangeSeq = 2
        store.apply(.snapshot(session, snapshot), now: now.addingTimeInterval(60))
        store.apply(.snapshot(session, snapshot), now: now.addingTimeInterval(120))
        #expect(store.recentRows.first?.statusObservedAt == now.addingTimeInterval(60))
        #expect(store.recentRows.first?.statusAge(at: now.addingTimeInterval(180)) == "2m")
        store.apply(.unavailable(session, .disconnected))
        snapshot.agents[0].stateChangeSeq = 3
        store.apply(.snapshot(session, snapshot), now: now.addingTimeInterval(200))
        #expect(store.recentRows.first?.statusObservedAt == nil)
    }
    @Test func tabSearchUsesTabLabelsRatherThanPaneLabelsAndIncludesIdle() {
        let store = MonitorStore()
        var snapshot = testSnapshot(terminal: "match")
        snapshot.panes[0].label = "Different pane label"
        snapshot.tabs = [TabRecord(tabID: snapshot.agents[0].tabID, workspaceID: snapshot.agents[0].workspaceID, label: "Project Island")]
        var other = snapshot.agents[0]
        other.tabID = "missing"
        other.terminalID = "missing"
        other.status = .working
        snapshot.agents.append(other)
        store.apply(.snapshot(testSession(), snapshot))
        #expect(store.recentRows.first(where: { $0.id.terminal == "match" })?.row.label == "Different pane label")
        #expect(AgentBoard(rows: store.recentRows, tabQuery: " ISLAND ").visibleIDs(showIdle: true).map(\.terminal) == ["match"])
        #expect(AgentBoard(rows: store.recentRows, tabQuery: "Different pane").visibleIDs(showIdle: true).isEmpty)
        #expect(AgentBoard(rows: store.recentRows, tabQuery: " ").visibleIDs(showIdle: true).map(\.terminal) == ["missing", "match"])
        snapshot.tabs[0].label = "Renamed"
        store.apply(.snapshot(testSession(), snapshot))
        #expect(AgentBoard(rows: store.recentRows, tabQuery: "island").visibleIDs(showIdle: true).isEmpty)
    }

    @Test func queryChangeKeepsMatchingSelectionOrSelectsFirstResult() {
        let a = OccupantID(session: "/a", terminal: "a"), b = OccupantID(session: "/a", terminal: "b")
        var selection = PickerSelection(rows: [b, a])
        selection.updateSearchResults([a, b])
        #expect(selection.id == b)
        selection.updateSearchResults([a])
        #expect(selection.id == a)
        selection.updateSearchResults([])
        #expect(selection.id == nil)
        selection.updateSearchResults([b])
        #expect(selection.id == b)
    }

    @Test func vimKeysMapToPickerActions() {
        #expect(PickerKey(vimCharacter: "/") == .search)
        #expect(PickerKey(vimCharacter: "h") == .close)
        #expect(PickerKey(vimCharacter: "j") == .down)
        #expect(PickerKey(vimCharacter: "k") == .up)
        #expect(PickerKey(vimCharacter: "l") == .focus)
        #expect(PickerKey(vimCharacter: "i") == .toggleIdle)
        #expect(PickerKey(vimCharacter: "x") == nil)
    }
    @Test func selectionSurvivesReorderAndDoesNotRetargetOnRemoval() {
        let a = OccupantID(session: "/a", terminal: "a"), b = OccupantID(session: "/a", terminal: "b")
        var selection = PickerSelection(rows: [a,b])
        #expect(selection.id == a)
        selection.move(1, rows: [a,b]); #expect(selection.id == b)
        selection.reconcile(rows: [b,a]); #expect(selection.id == b)
        selection.move(-1, rows: [b,a]); #expect(selection.id == b)
        selection.reconcile(rows: [a]); #expect(selection.id == nil)
        selection.move(1, rows: [a]); #expect(selection.id == a)
    }
}
