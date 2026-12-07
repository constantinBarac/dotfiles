import Foundation
import Combine

@MainActor public final class MonitorStore: ObservableObject {
    @Published public private(set) var summary = IslandSummary()
    @Published public private(set) var groups: [AgentGroup] = []
    @Published public private(set) var recentRows: [RecentAgentRow] = []
    @Published public private(set) var diagnostic: String?
    private var ledger: CompletionLedger
    private let persistence: LedgerPersistence?
    private var sessions: [String: SessionDescriptor] = [:]
    private var snapshots: [String: SessionSnapshot] = [:]
    private var unavailable: [String: MonitorError] = [:]
    private struct Activity {
        let sequence: UInt64?
        let observed: UInt64
        let date: Date?
    }
    private var activity: [String: [String: Activity]] = [:]
    private var observation: UInt64 = 0
    private var discovered = false
    private var discoveryProblem = false
    private var persistenceProblem = false
    public init(persistence: LedgerPersistence? = nil) {
        self.persistence = persistence
        do { ledger = CompletionLedger(document: try persistence?.load() ?? LedgerDocument()) }
        catch { ledger = CompletionLedger(); persistenceProblem = true; diagnostic = "Completion history could not be loaded; starting from baseline." }
    }
    public func setSetupMessage(_ message: String) {
        snapshots.removeAll(); sessions.removeAll(); unavailable.removeAll(); groups = []; recentRows = []; activity.removeAll()
        summary = IslandSummary(); summary.message = message
    }
    public func apply(_ update: SessionUpdate, now: Date = Date()) {
        switch update {
        case .discovered(let current):
            discovered = true; discoveryProblem = false
            let live = Set(current.map(\.id))
            for id in Array(sessions.keys) where !live.contains(id) {
                snapshots.removeValue(forKey: id); unavailable.removeValue(forKey: id); ledger.removeSession(id); activity.removeValue(forKey: id)
            }
            sessions = Dictionary(current.map { ($0.id, $0) }, uniquingKeysWith: { _, newest in newest })
        case .snapshot(let session, let snapshot):
            sessions[session.id] = session; snapshots[session.id] = snapshot; unavailable.removeValue(forKey: session.id)
            observation &+= 1
            let previous = activity[session.id] ?? [:]
            var next: [String: Activity] = [:]
            for agent in snapshot.agents {
                let sequence = agent.stateChangeSeq
                let old = previous[agent.terminalID]
                if let old, let previousSequence = old.sequence, let sequence, sequence > previousSequence {
                    next[agent.terminalID] = Activity(sequence: sequence, observed: observation, date: now)
                } else if let old, old.sequence == sequence {
                    next[agent.terminalID] = old
                } else {
                    next[agent.terminalID] = Activity(sequence: sequence, observed: 0, date: nil)
                }
            }
            activity[session.id] = next
            ledger.observe(session: session, snapshot: snapshot)
        case .unavailable(let session, let error):
            sessions[session.id] = session; snapshots.removeValue(forKey: session.id); activity.removeValue(forKey: session.id); unavailable[session.id] = error
        case .discoveryFailed: discoveryProblem = true
        }
        save(); rebuild()
    }
    public func focusTarget(for id: OccupantID) -> AgentFocusTarget? {
        guard let session = sessions[id.session], let snapshot = snapshots[id.session],
              let agent = snapshot.agents.first(where: { $0.terminalID == id.terminal }) else { return nil }
        return AgentFocusTarget(session: session, paneID: agent.paneID, terminalID: agent.terminalID)
    }
    public func pendingCompletion(for id: OccupantID) -> CompletionToken? { ledger.pending(for: id) }
    public func markSeen(_ token: CompletionToken) {
        guard ledger.pending(for: token.occupant) == token else { return }
        ledger.acknowledgeVisible([token]); save(); rebuild()
    }
    private func save() {
        guard let persistence else { return }
        do { try persistence.save(ledger.document); persistenceProblem = false }
        catch { persistenceProblem = true }
    }
    private func rebuild() {
        var result = IslandSummary(), newGroups: [AgentGroup] = []
        result.unavailable = sessions.keys.filter { snapshots[$0] == nil }.count
        for session in sessions.values.sorted(by: { ($0.name, $0.id) < ($1.name, $1.id) }) {
            guard let snapshot = snapshots[session.id] else { continue }
            let workspaces = Dictionary(snapshot.workspaces.map { ($0.workspaceID, $0.label) }, uniquingKeysWith: { first, _ in first })
            let panes = Dictionary(snapshot.panes.map { ($0.paneID, $0) }, uniquingKeysWith: { first, _ in first })
            let tabs = Dictionary(snapshot.tabs.map { ($0.tabID, $0.label) }, uniquingKeysWith: { first, _ in first })
            let rowsByWorkspace = Dictionary(grouping: snapshot.agents, by: \.workspaceID)
            for workspaceID in rowsByWorkspace.keys.sorted() {
                let rows = (rowsByWorkspace[workspaceID] ?? []).map { agent in
                    let id = OccupantID(session: session.id, terminal: agent.terminalID)
                    return AgentRow(id: id, label: agent.rowLabel(pane: panes[agent.paneID], tabLabel: tabs[agent.tabID]), agentType: agent.displayAgent ?? agent.agent, status: agent.status, completion: ledger.pending(for: id), tabLabel: tabs[agent.tabID])
                }.sorted { ($0.priority, $0.id.terminal) < ($1.priority, $1.id.terminal) }
                result.working += rows.filter { $0.status == .working }.count
                result.blocked += rows.filter { $0.status == .blocked }.count
                result.unknown += rows.filter { $0.status == .unknown }.count
                result.unread += rows.filter { $0.completion != nil }.count
                newGroups.append(AgentGroup(id: session.id + "|" + workspaceID, session: session.name, workspace: workspaces[workspaceID] ?? workspaceID, rows: rows))
            }
        }
        if sessions.isEmpty { result.message = discoveryProblem ? "Unavailable" : (discovered ? "No Herdr sessions" : "Connecting") }
        else if snapshots.isEmpty { result.message = "Unavailable" }
        else if newGroups.isEmpty { result.message = "No agents" }
        else if result.blocked > 0 { result.message = "Needs attention" }
        else if result.unread > 0 { result.message = "Completed" }
        else if result.working > 0 { result.message = "Working" }
        else if result.unknown > 0 { result.message = "Unknown" }
        else { result.message = "Idle" }
        if persistenceProblem { diagnostic = "Completion history could not be saved or loaded. Monitoring continues." }
        else if discoveryProblem { diagnostic = "Session discovery failed. Existing connections remain active." }
        else if let error = unavailable.values.first { diagnostic = error.localizedDescription }
        else { diagnostic = nil }
        let ordered = newGroups.flatMap { group in
            let context = group.session == "default" ? group.workspace : "\(group.session) / \(group.workspace)"
            return group.rows.map { row in
                let type = row.agentType?.trimmingCharacters(in: .whitespacesAndNewlines)
                let subtitle = if let type, !type.isEmpty { "\(context) · \(type)" } else { context }
                return RecentAgentRow(row: row, context: subtitle, statusObservedAt: activity[row.id.session]?[row.id.terminal]?.date)
            }
        }.sorted { lhs, rhs in
            let a = activity[lhs.id.session]?[lhs.id.terminal]
            let b = activity[rhs.id.session]?[rhs.id.terminal]
            let aOrder = a?.observed ?? 0, bOrder = b?.observed ?? 0
            if aOrder != bOrder { return aOrder > bOrder }
            if lhs.id.session != rhs.id.session { return lhs.id.session < rhs.id.session }
            let aSequence = a?.sequence ?? 0, bSequence = b?.sequence ?? 0
            if aSequence != bSequence { return aSequence > bSequence }
            return lhs.id.terminal < rhs.id.terminal
        }
        if recentRows != ordered { recentRows = ordered }
        groups = newGroups; summary = result
    }
}
