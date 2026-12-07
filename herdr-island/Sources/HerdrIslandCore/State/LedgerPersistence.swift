import Foundation

public struct LedgerPersistence: Sendable {
    public let fileURL: URL
    public init(fileURL: URL) { self.fileURL = fileURL }
    public static func applicationSupport() -> LedgerPersistence {
        let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/HerdrIsland", isDirectory: true)
        return LedgerPersistence(fileURL: directory.appendingPathComponent("completions.json"))
    }
    public func load() throws -> LedgerDocument? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        guard (attributes[.size] as? NSNumber)?.intValue ?? 0 <= 4 * 1024 * 1024 else { throw MonitorError.outputTooLarge }
        let document = try JSONDecoder().decode(LedgerDocument.self, from: Data(contentsOf: fileURL))
        guard document.version == 1 else { throw MonitorError.invalidResponse }
        return document
    }
    public func save(_ document: LedgerDocument) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let data = try JSONEncoder().encode(document)
        guard data.count <= 4 * 1024 * 1024 else { throw MonitorError.outputTooLarge }
        try data.write(to: fileURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }
}
