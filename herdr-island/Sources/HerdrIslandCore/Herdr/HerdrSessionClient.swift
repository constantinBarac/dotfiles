import Foundation

private actor Invalidations {
    var revision: UInt64 = 0
    var failure: MonitorError?
    func invalidate() { revision &+= 1 }
    func fail(_ error: MonitorError) { failure = error; revision &+= 1 }
    func state() throws -> UInt64 { if let failure { throw failure }; return revision }
}

public struct HerdrSessionClient: Sendable {
    public typealias Factory = @Sendable (String) async throws -> any LineConnection
    private let factory: Factory
    private let retryDelay: @Sendable (Int) -> TimeInterval
    private let healthInterval: TimeInterval
    public init(factory: @escaping Factory = { try await JSONLineTransport.connect(path: $0) }, retryDelay: @escaping @Sendable (Int) -> TimeInterval = { attempt in min(15, pow(2, Double(min(attempt, 4)))) * Double.random(in: 0.8...1) }, healthInterval: TimeInterval = 15) {
        self.factory = factory; self.retryDelay = retryDelay; self.healthInterval = healthInterval
    }
    public func updates(for session: SessionDescriptor) -> AsyncThrowingStream<SessionUpdate, Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(16)) { continuation in
            let task = Task {
                var attempt = 0
                while !Task.isCancelled {
                    do { try await cycle(session, continuation: continuation) }
                    catch is CancellationError { break }
                    catch {
                        let failure = error as? MonitorError ?? .invalidResponse
                        continuation.yield(.unavailable(session, failure))
                        if failure == .incompatible { break }
                        do { try await Task.sleep(nanoseconds: UInt64(max(0.001, retryDelay(attempt)) * 1_000_000_000)) }
                        catch { break }
                        attempt = min(4, attempt + 1)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
    private func subscribe(path: String, panes: Set<String>, gate: Invalidations) async throws -> (any LineConnection, Task<Void, Never>) {
        let connection = try await factory(path)
        do {
            let request = SocketRequest(method: .subscribe, subscriptions: SubscriptionPlan.lifecycle() + SubscriptionPlan.statuses(paneIDs: panes))
            try await connection.send(request)
            let envelope = try JSONDecoder().decode(SocketEnvelope.self, from: try await connection.readLine(timeout: 5))
            try envelope.validate(id: request.id)
            guard envelope.result?.type == "subscription_started" else { throw MonitorError.invalidResponse }
            let reader = Task {
                do {
                    while !Task.isCancelled {
                        let data = try await connection.readLine(timeout: nil)
                        let envelope = try JSONDecoder().decode(SocketEnvelope.self, from: data)
                        try envelope.validate()
                        await gate.invalidate()
                    }
                } catch is CancellationError {
                    return
                } catch { await gate.fail(error as? MonitorError ?? .invalidResponse) }
            }
            return (connection, reader)
        } catch { await connection.close(); throw error }
    }
    private func snapshot(path: String) async throws -> SessionSnapshot {
        let connection = try await factory(path)
        do {
            let request = SocketRequest(method: .snapshot)
            try await connection.send(request)
            let envelope = try JSONDecoder().decode(SocketEnvelope.self, from: try await connection.readLine(timeout: 5))
            try envelope.validate(id: request.id)
            guard envelope.result?.type == "session_snapshot", let snapshot = envelope.result?.snapshot else { throw MonitorError.invalidResponse }
            await connection.close()
            return snapshot
        } catch { await connection.close(); throw error }
    }
    private func cycle(_ session: SessionDescriptor, continuation: AsyncThrowingStream<SessionUpdate, Error>.Continuation) async throws {
        let gate = Invalidations()
        var subscription: (any LineConnection)?
        var reader: Task<Void, Never>?
        do {
            (subscription, reader) = try await subscribe(path: session.socketPath, panes: [], gate: gate)
            var panes: Set<String>?
            var appliedRevision: UInt64?
            var lastRead: TimeInterval = 0
            while true {
                try Task.checkCancellation()
                let revision = try await gate.state()
                let now = ProcessInfo.processInfo.systemUptime
                if appliedRevision != revision || now - lastRead >= healthInterval {
                    let current = try await snapshot(path: session.socketPath)
                    let currentPanes = Set(current.panes.map(\.paneID))
                    if panes != currentPanes {
                        let replacement = try await subscribe(path: session.socketPath, panes: currentPanes, gate: gate)
                        reader?.cancel(); await subscription?.close()
                        (subscription, reader) = replacement
                        panes = currentPanes
                        appliedRevision = nil
                        continue
                    }
                    let afterRead = try await gate.state()
                    if afterRead != revision { appliedRevision = nil; continue }
                    continuation.yield(.snapshot(session, current))
                    appliedRevision = afterRead; lastRead = now
                }
                try await Task.sleep(nanoseconds: 50_000_000)
            }
        } catch {
            reader?.cancel(); await subscription?.close()
            throw error
        }
    }
}
