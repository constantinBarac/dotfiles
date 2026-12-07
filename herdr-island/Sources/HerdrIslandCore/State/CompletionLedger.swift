import Foundation

public struct OccupantID: Codable, Hashable, Sendable {
    public let session: String
    public let terminal: String
    public init(session: String, terminal: String) { self.session = session; self.terminal = terminal }
}
public struct CompletionToken: Codable, Hashable, Sendable {
    public let occupant: OccupantID
    public let sequence: UInt64
    public let epoch: UUID
}
public struct LedgerEntry: Codable, Sendable {
    var occupant: OccupantID
    var latestSequence: UInt64?
    var latestStateSequence: UInt64?
    var acknowledgedSequence: UInt64?
    var epoch: UUID
    var pending: CompletionToken?
    var lastObserved: Date
}
public struct LedgerDocument: Codable, Sendable {
    var version: Int = 1
    var entries: [LedgerEntry] = []
    public init() {}
}
public struct CompletionLedger: Sendable {
    private var entries: [OccupantID: LedgerEntry] = [:]
    public init(document: LedgerDocument = LedgerDocument()) {
        for entry in document.entries { entries[entry.occupant] = entry }
    }
    public var document: LedgerDocument {
        var document = LedgerDocument(); document.entries = Array(entries.values); return document
    }
    public var unreadTokens: Set<CompletionToken> { Set(entries.values.compactMap(\.pending)) }
    public func pending(for occupant: OccupantID) -> CompletionToken? { entries[occupant]?.pending }
    public mutating func observe(session: SessionDescriptor, snapshot: SessionSnapshot, now: Date = Date()) {
        let live = Set(snapshot.agents.map { OccupantID(session: session.id, terminal: $0.terminalID) })
        for key in Array(entries.keys) where key.session == session.id && !live.contains(key) { entries[key]?.pending = nil }
        for agent in snapshot.agents {
            let key = OccupantID(session: session.id, terminal: agent.terminalID)
            guard var entry = entries[key] else {
                entries[key] = LedgerEntry(occupant: key, latestSequence: agent.completionSeq, latestStateSequence: agent.stateChangeSeq, acknowledgedSequence: agent.completionSeq, epoch: UUID(), pending: nil, lastObserved: now)
                continue
            }
            let sequenceReset = agent.completionSeq.map { value in entry.latestSequence.map { value < $0 } ?? false } ?? false
            let stateReset = agent.stateChangeSeq.map { value in entry.latestStateSequence.map { value < $0 } ?? false } ?? false
            if sequenceReset || stateReset {
                entry.epoch = UUID(); entry.pending = nil; entry.latestSequence = agent.completionSeq; entry.acknowledgedSequence = agent.completionSeq
            } else if (agent.status == .idle || agent.status == .done), let sequence = agent.completionSeq, sequence != entry.latestSequence {
                entry.latestSequence = sequence
                entry.pending = CompletionToken(occupant: key, sequence: sequence, epoch: entry.epoch)
            }
            entry.latestStateSequence = agent.stateChangeSeq ?? entry.latestStateSequence
            entry.lastObserved = now
            entries[key] = entry
        }
        prune(now: now)
    }
    public mutating func acknowledgeVisible(_ tokens: Set<CompletionToken>) {
        for token in tokens where entries[token.occupant]?.pending == token {
            entries[token.occupant]?.pending = nil
            entries[token.occupant]?.acknowledgedSequence = token.sequence
        }
    }
    public mutating func removeSession(_ id: String) {
        for key in Array(entries.keys) where key.session == id { entries[key]?.pending = nil }
    }
    public mutating func prune(now: Date = Date()) {
        entries = entries.filter { now.timeIntervalSince($0.value.lastObserved) <= 30 * 86400 }
    }
}
