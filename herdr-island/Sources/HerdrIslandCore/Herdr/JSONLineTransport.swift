import Foundation
import Darwin

public actor JSONLineTransport: LineConnection {
    private var fd: Int32
    private var buffer = Data()
    private let limit = 8 * 1024 * 1024
    init(adopting descriptor: Int32) throws {
        fd = descriptor
        guard fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else { Darwin.close(fd); throw MonitorError.disconnected }
        var enabled: Int32 = 1
        guard setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout<Int32>.size)) == 0 else { Darwin.close(fd); throw MonitorError.disconnected }
    }
    deinit { if fd >= 0 { Darwin.close(fd) } }
    public static func connect(path: String) async throws -> JSONLineTransport {
        var address = sockaddr_un()
        let bytes = Array(path.utf8)
        guard path.hasPrefix("/"), !bytes.contains(0), bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { throw MonitorError.invalidSocketPath }
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        withUnsafeMutableBytes(of: &address.sun_path) { target in target.copyBytes(from: bytes + [0]) }
        let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw MonitorError.disconnected }
        let transport: JSONLineTransport
        do { transport = try JSONLineTransport(adopting: descriptor) } catch { throw error }
        do {
            let result = withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
            }
            if result != 0 {
                guard errno == EINPROGRESS || errno == EAGAIN else { throw MonitorError.disconnected }
                try await transport.wait(events: Int16(POLLOUT), deadline: ProcessInfo.processInfo.systemUptime + 5)
                var error: Int32 = 0, length = socklen_t(MemoryLayout<Int32>.size)
                guard getsockopt(descriptor, SOL_SOCKET, SO_ERROR, &error, &length) == 0, error == 0 else { throw MonitorError.disconnected }
            }
            return transport
        } catch { await transport.close(); throw error }
    }
    public func close() { if fd >= 0 { Darwin.close(fd); fd = -1; buffer.removeAll() } }
    private func wait(events: Int16, deadline: TimeInterval?) async throws {
        while true {
            try Task.checkCancellation()
            guard fd >= 0 else { throw MonitorError.disconnected }
            if let deadline, ProcessInfo.processInfo.systemUptime >= deadline { throw MonitorError.timeout }
            var descriptor = pollfd(fd: fd, events: events, revents: 0)
            let result = Darwin.poll(&descriptor, 1, 0)
            if result > 0 {
                if descriptor.revents & events != 0 { return }
                if descriptor.revents & Int16(POLLHUP | POLLERR | POLLNVAL) != 0 { throw MonitorError.disconnected }
            } else if result < 0 && errno != EINTR { throw MonitorError.disconnected }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
    }
    public func send(_ request: SocketRequest) async throws {
        var data = try JSONEncoder().encode(request); data.append(10)
        guard data.count <= limit else { throw MonitorError.outputTooLarge }
        let deadline = ProcessInfo.processInfo.systemUptime + 5
        var offset = 0
        while offset < data.count {
            try await wait(events: Int16(POLLOUT), deadline: deadline)
            let count = data.withUnsafeBytes { Darwin.write(fd, $0.baseAddress!.advanced(by: offset), data.count - offset) }
            if count > 0 { offset += count }
            else if count < 0 && (errno == EAGAIN || errno == EINTR) { continue }
            else { throw MonitorError.disconnected }
        }
    }
    public func readLine(timeout: TimeInterval?) async throws -> Data {
        let deadline = timeout.map { ProcessInfo.processInfo.systemUptime + $0 }
        while true {
            try Task.checkCancellation()
            if let newline = buffer.firstIndex(of: 10) {
                let line = Data(buffer[..<newline]); buffer.removeSubrange(...newline)
                guard String(data: line, encoding: .utf8) != nil else { throw MonitorError.invalidResponse }
                return line
            }
            guard buffer.count < limit else { throw MonitorError.outputTooLarge }
            try await wait(events: Int16(POLLIN), deadline: deadline)
            var chunk = [UInt8](repeating: 0, count: min(65536, limit - buffer.count))
            let count = Darwin.read(fd, &chunk, chunk.count)
            if count > 0 { buffer.append(contentsOf: chunk.prefix(count)) }
            else if count == 0 { throw MonitorError.disconnected }
            else if errno != EAGAIN && errno != EINTR { throw MonitorError.disconnected }
        }
    }
}
