import Testing
import Foundation
import Darwin
@testable import HerdrIslandCore

private actor DiscoveryRunner: CommandRunning {
    var arguments: [String] = []
    let output: Data
    let fail: Bool
    init(output: String = #"{"sessions":[{"name":"default","running":true,"session_dir":"/config","socket_path":"/config/herdr.sock"}]}"#, fail: Bool = false) {
        self.output = Data(output.utf8); self.fail = fail
    }
    func run(executable: URL, arguments: [String], timeout: TimeInterval) async throws -> Data {
        self.arguments = arguments
        if fail { throw MonitorError.commandFailed }
        return output
    }
}

struct SessionDiscoveryTests {
    @Test func testSessionDiscoveryUsesExactArguments() async throws {
        let runner = DiscoveryRunner()
        let sessions = try await SessionDiscovery(runner: runner).discover(executable: URL(fileURLWithPath: "/bin/echo"))
        #expect(sessions.count == 1)
        #expect(sessions.first?.socketPath == "/config/herdr.sock")
        let args = await runner.arguments
        #expect(args == ["session", "list", "--json"])
    }
    @Test func testDiscoveryFailureIsNotEmptySessions() async {
        do {
            _ = try await SessionDiscovery(runner: DiscoveryRunner(fail: true)).discover(executable: URL(fileURLWithPath: "/bin/echo"))
            Issue.record("Discovery errors must be reported")
        } catch { #expect(error as? MonitorError == .commandFailed) }
    }
    @Test func testMalformedDiscoveryIsRejected() async {
        do {
            _ = try await SessionDiscovery(runner: DiscoveryRunner(output: "{}")).discover(executable: URL(fileURLWithPath: "/bin/echo"))
            Issue.record("Malformed discovery must not look empty")
        } catch { #expect(error is DecodingError) }
    }
    @Test func testExplicitExecutableWorksWithoutPATH() {
        #expect(ExecutableLocator.resolve(selected: URL(fileURLWithPath: "/bin/echo"), environmentPath: "") == URL(fileURLWithPath: "/bin/echo"))
    }
    @Test func testNonExecutableSelectionIsRejected() {
        #expect(ExecutableLocator.resolve(selected: URL(fileURLWithPath: "/definitely/missing/herdr"), environmentPath: "") == nil)
    }
    @Test func testRealCommandCapturesOutput() async throws {
        let result = try await CommandRunner().run(executable: URL(fileURLWithPath: "/bin/echo"), arguments: ["hello"], timeout: 2)
        #expect(String(data: result, encoding: .utf8) == "hello\n")
    }
    @Test func testTimedOutProcessIsTerminatedAndReaped() async throws {
        let start = Date()
        do {
            _ = try await CommandRunner().run(executable: URL(fileURLWithPath: "/bin/sleep"), arguments: ["30"], timeout: 0.1)
            Issue.record("Must time out")
        } catch { #expect(error as? MonitorError == .timeout) }
        #expect(Date().timeIntervalSince(start) < 3)
    }
}
