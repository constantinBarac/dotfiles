import Foundation

public struct RecentAgentRow: Identifiable, Equatable, Sendable {
    public let row: AgentRow
    public let context: String
    public var id: OccupantID { row.id }
    public let statusObservedAt: Date?

    public func statusAge(at now: Date) -> String? {
        guard let statusObservedAt else { return nil }
        let minutes = Int(max(0, now.timeIntervalSince(statusObservedAt)) / 60)
        if minutes == 0 { return "<1m" }
        if minutes < 60 { return "\(minutes)m" }
        if minutes < 1440 { return "\(minutes / 60)h" }
        return "\(minutes / 1440)d"
    }
}

public enum BoardSection: String, CaseIterable, Identifiable, Sendable {
    case attention = "Needs attention", working = "Working", completed = "Newly done", idle = "Idle"
    public var id: Self { self }

    fileprivate init(row: AgentRow) {
        switch row.status {
        case .blocked, .unknown: self = .attention
        case .working: self = .working
        case .idle, .done: self = row.completion == nil ? .idle : .completed
        }
    }
}

public struct AgentBoard {
    private let grouped: [BoardSection: [RecentAgentRow]]
    public init(rows: [RecentAgentRow], tabQuery: String? = nil) {
        let query = tabQuery?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let matches = query.isEmpty ? rows : rows.filter {
            $0.row.tabLabel?.localizedCaseInsensitiveContains(query) == true
        }
        grouped = Dictionary(grouping: matches) { BoardSection(row: $0.row) }
    }
    public func rows(in section: BoardSection) -> [RecentAgentRow] { grouped[section] ?? [] }
    public func visibleIDs(showIdle: Bool) -> [OccupantID] {
        BoardSection.allCases.filter { showIdle || $0 != .idle }.flatMap { rows(in: $0).map(\.id) }
    }
}

public enum PickerKey: Equatable {
    case close, down, up, focus, toggleIdle, search

    public init?(vimCharacter: String) {
        switch vimCharacter {
        case "h": self = .close
        case "j": self = .down
        case "k": self = .up
        case "l": self = .focus
        case "i": self = .toggleIdle
        case "/": self = .search
        default: return nil
        }
    }
}

public struct PickerSelection {
    public private(set) var id: OccupantID?
    private var waitingForRows: Bool
    public init(rows: [OccupantID]) { id = rows.first; waitingForRows = rows.isEmpty }
    public mutating func reconcile(rows: [OccupantID]) {
        if waitingForRows, let first = rows.first { id = first; waitingForRows = false }
        else if let id, !rows.contains(id) { self.id = nil }
    }
    public mutating func updateSearchResults(_ rows: [OccupantID]) {
        if let id, rows.contains(id) { return }
        self = PickerSelection(rows: rows)
    }
    public mutating func move(_ direction: Int, board: AgentBoard, showsIdle: inout Bool) {
        let visible = board.visibleIDs(showIdle: showsIdle)
        if direction > 0, !showsIdle, id == visible.last, !board.rows(in: .idle).isEmpty {
            showsIdle = true
            move(direction, rows: board.visibleIDs(showIdle: true))
        } else {
            move(direction, rows: visible)
        }
    }
    public mutating func move(_ direction: Int, rows: [OccupantID]) {
        guard !rows.isEmpty else { id = nil; return }
        waitingForRows = false
        guard let id, let index = rows.firstIndex(of: id) else { self.id = rows.first; return }
        self.id = rows[min(rows.count - 1, max(0, index + (direction < 0 ? -1 : 1)))]
    }
}
