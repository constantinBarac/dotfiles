import Foundation

public enum ExecutableLocator {
    public static func resolve(selected: URL?, environmentPath: String? = ProcessInfo.processInfo.environment["PATH"]) -> URL? {
        let fm = FileManager.default
        if let selected { return fm.isExecutableFile(atPath: selected.path) ? selected : nil }
        let paths = (environmentPath ?? "").split(separator: ":").map(String.init) + ["/opt/homebrew/bin", "/usr/local/bin", FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin").path]
        return paths.lazy.filter { $0.hasPrefix("/") }.map { URL(fileURLWithPath: $0).appendingPathComponent("herdr") }.first { fm.isExecutableFile(atPath: $0.path) }
    }
}
