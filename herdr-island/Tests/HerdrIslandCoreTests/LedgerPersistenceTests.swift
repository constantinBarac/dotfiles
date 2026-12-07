import Testing
import Foundation
@testable import HerdrIslandCore

struct LedgerPersistenceTests {
    @Test func testAtomicRoundTripAndCorruptLedgerIsRejected() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("ledger.json")
        let persistence = LedgerPersistence(fileURL: file)
        #expect(try persistence.load() == nil)
        var ledger = CompletionLedger()
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 1))
        ledger.observe(session: testSession(), snapshot: testSnapshot(sequence: 2))
        try persistence.save(ledger.document)
        let restored = try #require(try persistence.load())
        #expect(CompletionLedger(document: restored).unreadTokens.count == 1)
        try Data("corrupt".utf8).write(to: file)
        #expect(throws: (any Error).self) { try persistence.load() }
    }
    @Test func testUnsupportedVersionAndWriteFailureAreReported() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("ledger.json")
        try Data(#"{"version":999,"entries":[]}"#.utf8).write(to: file)
        #expect(throws: (any Error).self) { try LedgerPersistence(fileURL: file).load() }
        #expect(throws: (any Error).self) { try LedgerPersistence(fileURL: file.appendingPathComponent("child")).save(LedgerDocument()) }
    }
}
