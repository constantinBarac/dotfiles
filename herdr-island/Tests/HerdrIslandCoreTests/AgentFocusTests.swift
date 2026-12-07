import Testing
import Foundation
@testable import HerdrIslandCore

private actor FocusCommands: CommandRunning {
    struct Call: Sendable { let executable: URL; let arguments: [String] }
    var calls: [Call] = []
    let replies: [Data]
    let delay: UInt64
    init(_ replies: [Data], delay: UInt64 = 0) { self.replies = replies; self.delay = delay }
    func run(executable: URL, arguments: [String], timeout: TimeInterval) async throws -> Data {
        let index = calls.count
        calls.append(Call(executable: executable, arguments: arguments))
        if delay > 0 { try await Task.sleep(nanoseconds: delay) }
        guard index < replies.count else { throw MonitorError.commandFailed }
        return replies[index]
    }
}
private actor FocusGhostty: GhosttyFocusing {
    let failure: AgentFocusError?
    var activations: [String] = []
    init(failure: AgentFocusError? = nil) { self.failure = failure }
    func prepare() async throws -> String {
        if let failure { throw failure }
        return "surface-1"
    }
    func activate(terminalID: String) async throws { activations.append(terminalID) }
}
private func agentReply(terminal: String = "t1") throws -> Data {
    struct Result: Encodable { let type = "agent_info"; let agent: AgentRecord }
    struct Envelope: Encodable { let result: Result }
    return try JSONEncoder().encode(Envelope(result: Result(agent: testSnapshot(terminal: terminal).agents[0])))
}
private let focusOK = Data(#"{"result":{"type":"ok"}}"#.utf8)
private func focusTarget() -> AgentFocusTarget {
    AgentFocusTarget(session: testSession("/sessions/other/herdr.sock"), paneID: "w1:p1", terminalID: "t1")
}

struct AgentFocusTests {
    @Test func testLiveGhosttyScriptCompilesWithoutExecutingFocus() async throws {
        guard ProcessInfo.processInfo.environment["HERDR_ISLAND_LIVE_CHECK"] == "1" else { return }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        _ = try await CommandRunner().run(executable: URL(fileURLWithPath: "/usr/bin/osacompile"), arguments: ["-o", directory.appendingPathComponent("focus.scpt").path, "-e", GhosttyFocus.script], timeout: 10)
    }
    @Test func testFocusUsesExactSocketAndPaneThenActivatesPreparedGhosttySurface() async throws {
        let runner = FocusCommands([try agentReply(), focusOK])
        let ghostty = FocusGhostty()
        try await AgentFocuser(runner: runner, ghostty: ghostty).focus(focusTarget(), executable: URL(fileURLWithPath: "/selected/herdr"))
        let calls = await runner.calls
        #expect(calls.count == 2)
        #expect(calls.allSatisfy { $0.executable.path == "/usr/bin/env" })
        #expect(calls.first?.arguments == ["HERDR_SOCKET_PATH=/sessions/other/herdr.sock", "/selected/herdr", "agent", "get", "w1:p1"])
        #expect(calls.last?.arguments == ["HERDR_SOCKET_PATH=/sessions/other/herdr.sock", "/selected/herdr", "agent", "focus", "w1:p1"])
        #expect(await ghostty.activations == ["surface-1"])
    }
    @Test func testPermissionDenialNeverChangesHerdrFocus() async throws {
        let runner = FocusCommands([])
        let ghostty = FocusGhostty(failure: .automationDenied)
        await #expect(throws: AgentFocusError.automationDenied) {
            try await AgentFocuser(runner: runner, ghostty: ghostty).focus(focusTarget(), executable: URL(fileURLWithPath: "/herdr"))
        }
        #expect(await runner.calls.isEmpty)
        #expect(await ghostty.activations.isEmpty)
    }
    @Test func testReplacementAgentIsNotFocused() async throws {
        let runner = FocusCommands([try agentReply(terminal: "replacement"), focusOK])
        let ghostty = FocusGhostty()
        await #expect(throws: AgentFocusError.targetUnavailable) {
            try await AgentFocuser(runner: runner, ghostty: ghostty).focus(focusTarget(), executable: URL(fileURLWithPath: "/herdr"))
        }
        #expect(await runner.calls.count == 1)
        #expect(await ghostty.activations.isEmpty)
    }
    @Test func testMissingPaneAndInvalidFocusResponseDoNotActivateGhostty() async throws {
        for replies in [[Data](), [try agentReply(), Data(#"{"result":{"type":"pong"}}"#.utf8)]] {
            let runner = FocusCommands(replies)
            let ghostty = FocusGhostty()
            await #expect(throws: AgentFocusError.self) {
                try await AgentFocuser(runner: runner, ghostty: ghostty).focus(focusTarget(), executable: URL(fileURLWithPath: "/herdr"))
            }
            #expect(await ghostty.activations.isEmpty)
        }
    }
    @Test func testGhosttyPreparationAndActivationParseStatusesAndPassIDAsArgument() async throws {
        let runner = FocusCommands([Data("ready:surface-1\n".utf8), Data("ok\n".utf8)])
        let ghostty = GhosttyFocus(runner: runner)
        let id = try await ghostty.prepare()
        try await ghostty.activate(terminalID: id)
        let calls = await runner.calls
        #expect(calls.allSatisfy { $0.executable.path == "/usr/bin/osascript" })
        #expect(calls.last?.arguments.last == "surface-1")
        #expect(calls.count == 2)
    }
    @Test func testGhosttyRejectsAmbiguityDenialAndNoRunningTerminal() async {
        let cases: [(String, AgentFocusError)] = [("denied", .automationDenied), ("ambiguous", .ambiguousGhostty), ("not-running", .ghosttyUnavailable), ("unexpected", .ghosttyUnavailable)]
        for (status, error) in cases {
            let ghostty = GhosttyFocus(runner: FocusCommands([Data(status.utf8)]))
            await #expect(throws: error) { _ = try await ghostty.prepare() }
        }
    }
    @Test func testGhosttyActivationFailureIsNotSuccess() async {
        let ghostty = GhosttyFocus(runner: FocusCommands([Data("missing".utf8)]))
        await #expect(throws: AgentFocusError.ghosttyUnavailable) { try await ghostty.activate(terminalID: "closed-surface") }
    }
}

@MainActor struct AgentFocusControllerTests {
    @Test func testLiveStoreResolvesPaneMoveButNotRemovedOrUnavailableAgent() throws {
        let store = MonitorStore()
        store.apply(.snapshot(testSession(), testSnapshot()))
        let id = try #require(store.groups.first?.rows.first?.id)
        store.apply(.snapshot(testSession(), testSnapshot(pane: "w2:p8")))
        #expect(store.focusTarget(for: id)?.paneID == "w2:p8")
        store.apply(.unavailable(testSession(), .disconnected))
        #expect(store.focusTarget(for: id) == nil)
    }
    @Test func testSuccessCallbackRunsOnceAndDuplicateClickIsIgnored() async throws {
        let runner = FocusCommands([try agentReply(), focusOK], delay: 10_000_000)
        let controller = AgentFocusController(focuser: AgentFocuser(runner: runner, ghostty: FocusGhostty()), executable: { URL(fileURLWithPath: "/herdr") })
        let store = MonitorStore(); store.apply(.snapshot(testSession(), testSnapshot()))
        let id = try #require(store.groups.first?.rows.first?.id)
        var completed = 0
        let task = try #require(controller.focus(id, store: store) { completed += 1 })
        #expect(controller.isFocusing)
        let duplicate = controller.focus(id, store: store) { completed += 1 }
        #expect(duplicate == nil)
        await task.value
        #expect(completed == 1)
        #expect(!controller.isFocusing)
        #expect(controller.errorMessage == nil)
        #expect(await runner.calls.count == 2)
    }
    @Test func testFailureStaysExpandedByNotCallingSuccessCallbackAndKeepsDiagnosticAcrossSnapshots() async throws {
        let controller = AgentFocusController(focuser: AgentFocuser(runner: FocusCommands([]), ghostty: FocusGhostty(failure: .automationDenied)), executable: { URL(fileURLWithPath: "/herdr") })
        let store = MonitorStore(); store.apply(.snapshot(testSession(), testSnapshot()))
        let id = try #require(store.groups.first?.rows.first?.id)
        store.apply(.snapshot(testSession(), testSnapshot(sequence: 2)))
        let pending = try #require(store.pendingCompletion(for: id))
        var collapsed = false
        let task = try #require(controller.focus(id, store: store) { collapsed = true })
        await task.value
        store.apply(.snapshot(testSession(), testSnapshot(status: .working)))
        #expect(!collapsed)
        #expect(store.pendingCompletion(for: id) == pending)
        #expect(controller.errorMessage == AgentFocusError.automationDenied.localizedDescription)
        #expect(!controller.isFocusing)
    }
    @Test(arguments: [false, true]) func successfulJumpAcknowledgesOnlyCapturedCompletion(superseded: Bool) async throws {
        let controller = AgentFocusController(focuser: AgentFocuser(runner: FocusCommands([try agentReply(), focusOK]), ghostty: FocusGhostty()), executable: { URL(fileURLWithPath: "/herdr") })
        let store = MonitorStore(), session = testSession()
        store.apply(.snapshot(session, testSnapshot(sequence: 1)))
        store.apply(.snapshot(session, testSnapshot(sequence: 2)))
        let id = try #require(store.recentRows.first?.id)
        let task = try #require(controller.focus(id, store: store) {})
        if superseded { store.apply(.snapshot(session, testSnapshot(sequence: 3))) }
        await task.value
        #expect(store.recentRows.first?.row.completion?.sequence == (superseded ? 3 : nil))
        #expect(controller.errorMessage == nil)
    }
    @Test func testMissingExecutableAndStaleRowsDoNotLaunchFocus() async throws {
        let store = MonitorStore(); store.apply(.snapshot(testSession(), testSnapshot()))
        let id = try #require(store.groups.first?.rows.first?.id)
        let controller = AgentFocusController(executable: { nil })
        #expect(controller.focus(id, store: store, onSuccess: {}) == nil)
        #expect(controller.errorMessage != nil)
        store.apply(.discovered([]))
        #expect(controller.focus(id, store: store, onSuccess: {}) == nil)
        #expect(!controller.isFocusing)
    }
}
