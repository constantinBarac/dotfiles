import Foundation
import Darwin

public protocol CommandRunning: Sendable {
    func run(executable: URL, arguments: [String], timeout: TimeInterval) async throws -> Data
}

private final class CancellationFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    func cancel() { lock.lock(); cancelled = true; lock.unlock() }
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
}

public struct CommandRunner: CommandRunning {
    public init() {}
    public func run(executable: URL, arguments: [String], timeout: TimeInterval) async throws -> Data {
        let flag = CancellationFlag()
        return try await withTaskCancellationHandler {
            try await Task.detached {
                let process = Process()
                let output = Pipe(), errors = Pipe()
                process.executableURL = executable
                process.arguments = arguments
                process.standardOutput = output
                process.standardError = errors
                process.standardInput = FileHandle.nullDevice
                defer {
                    output.fileHandleForReading.closeFile(); output.fileHandleForWriting.closeFile()
                    errors.fileHandleForReading.closeFile(); errors.fileHandleForWriting.closeFile()
                }
                try process.run()
                let outFD = output.fileHandleForReading.fileDescriptor, errFD = errors.fileHandleForReading.fileDescriptor
                _ = fcntl(outFD, F_SETFL, O_NONBLOCK)
                _ = fcntl(errFD, F_SETFL, O_NONBLOCK)
                let deadline = ProcessInfo.processInfo.systemUptime + max(0, timeout)
                var result = Data(), discarded = 0
                var failure: MonitorError?
                var terminationAt: TimeInterval?
                func drain(_ fd: Int32, capture: Bool) {
                    var bytes = [UInt8](repeating: 0, count: 8192)
                    while true {
                        let count = Darwin.read(fd, &bytes, bytes.count)
                        if count <= 0 { break }
                        if capture { result.append(contentsOf: bytes.prefix(count)) } else { discarded += count }
                        if result.count + discarded > 2 * 1024 * 1024 { failure = .outputTooLarge; break }
                    }
                }
                repeat {
                    drain(outFD, capture: true); drain(errFD, capture: false)
                    if flag.isCancelled { failure = .cancelled }
                    if ProcessInfo.processInfo.systemUptime >= deadline && failure == nil { failure = .timeout }
                    if failure != nil && process.isRunning {
                        if terminationAt == nil { process.terminate(); terminationAt = ProcessInfo.processInfo.systemUptime }
                        else if ProcessInfo.processInfo.systemUptime - (terminationAt ?? 0) > 0.2 { _ = Darwin.kill(process.processIdentifier, SIGKILL) }
                    }
                    if !process.isRunning { break }
                    usleep(10_000)
                } while true
                process.waitUntilExit()
                drain(outFD, capture: true); drain(errFD, capture: false)
                if let failure { throw failure }
                guard process.terminationStatus == 0 else { throw MonitorError.commandFailed }
                return result
            }.value
        } onCancel: { flag.cancel() }
    }
}

public struct SessionDiscovery: Sendable {
    private let runner: any CommandRunning
    public init(runner: any CommandRunning = CommandRunner()) { self.runner = runner }
    public func discover(executable: URL) async throws -> [SessionDescriptor] {
        struct Response: Decodable { let sessions: [SessionDescriptor] }
        let data = try await runner.run(executable: executable, arguments: ["session", "list", "--json"], timeout: 5)
        return try JSONDecoder().decode(Response.self, from: data).sessions
    }
}
