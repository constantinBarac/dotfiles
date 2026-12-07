import Testing
import Foundation
import Darwin
@testable import HerdrIslandCore

struct JSONLineTransportTests {
    @Test func testSplitUTF8AndMultipleFrames() async throws {
        var fds: [Int32] = [0, 0]
        #expect(socketpair(AF_UNIX, SOCK_STREAM, 0, &fds) == 0)
        defer { Darwin.close(fds[1]) }
        let transport = try JSONLineTransport(adopting: fds[0])
        let bytes = Array("é\nsecond\n".utf8)
        _ = bytes.withUnsafeBytes { Darwin.write(fds[1], $0.baseAddress, 1) }
        let writerFD = fds[1]
        let writer = Task { try await Task.sleep(nanoseconds: 20_000_000); _ = bytes.dropFirst().withUnsafeBytes { Darwin.write(writerFD, $0.baseAddress, $0.count) } }
        let first = try await transport.readLine(timeout: 1)
        let second = try await transport.readLine(timeout: 1)
        #expect(String(data: first, encoding: .utf8) == "é")
        #expect(String(data: second, encoding: .utf8) == "second")
        try await writer.value
        await transport.close()
    }
    @Test func testEOFIsDisconnected() async throws {
        var fds: [Int32] = [0, 0]; #expect(socketpair(AF_UNIX, SOCK_STREAM, 0, &fds) == 0)
        let t = try JSONLineTransport(adopting: fds[0]); Darwin.close(fds[1])
        await #expect(throws: MonitorError.disconnected) { try await t.readLine(timeout: 1) }
        await t.close()
    }
    @Test func testCancellationInterruptsRead() async throws {
        var fds: [Int32] = [0, 0]; #expect(socketpair(AF_UNIX, SOCK_STREAM, 0, &fds) == 0)
        defer { Darwin.close(fds[1]) }
        let t = try JSONLineTransport(adopting: fds[0])
        let task = Task { try await t.readLine(timeout: nil) }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        await t.close()
    }
    @Test func testOverlongSocketPathIsRejected() async {
        await #expect(throws: MonitorError.invalidSocketPath) { try await JSONLineTransport.connect(path: "/" + String(repeating: "x", count: 200)) }
    }
    @Test func testReadTimeout() async throws {
        var fds: [Int32] = [0, 0]; #expect(socketpair(AF_UNIX, SOCK_STREAM, 0, &fds) == 0)
        defer { Darwin.close(fds[1]) }
        let t = try JSONLineTransport(adopting: fds[0])
        await #expect(throws: MonitorError.timeout) { try await t.readLine(timeout: 0.02) }
        await t.close()
    }
    @Test func testReadOnlyMethodsAndPaneScopedSubscriptions() throws {
        #expect(Set(HerdrReadMethod.allCases.map(\.rawValue)) == ["ping", "session.snapshot", "events.subscribe"])
        let data = try JSONEncoder().encode(SubscriptionPlan.statuses(paneIDs: ["w1:p1"]))
        let objects = try #require(JSONSerialization.jsonObject(with: data) as? [[String: String]])
        #expect(objects == [["type": "pane.agent_status_changed", "pane_id": "w1:p1"]])
        #expect(!SubscriptionPlan.lifecycle().contains { $0.type.contains("output") || $0.type.contains("scroll") })
    }
}
