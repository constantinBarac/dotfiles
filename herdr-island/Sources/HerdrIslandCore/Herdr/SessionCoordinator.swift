import Foundation

public actor SessionCoordinator {
    private let discovery: SessionDiscovery
    private let client: HerdrSessionClient
    private var tasks: [String: Task<Void, Never>] = [:]
    private var generation: UInt64 = 0
    public init(discovery: SessionDiscovery = SessionDiscovery(), client: HerdrSessionClient = HerdrSessionClient()) {
        self.discovery = discovery; self.client = client
    }
    public func refresh(executable: URL, sink: @escaping @Sendable (SessionUpdate) async -> Void) async throws {
        let currentGeneration = generation
        let sessions: [SessionDescriptor]
        do { sessions = try await discovery.discover(executable: executable) }
        catch {
            try Task.checkCancellation()
            guard generation == currentGeneration else { return }
            await sink(.discoveryFailed)
            return
        }
        try Task.checkCancellation()
        guard generation == currentGeneration else { return }
        let running = sessions.filter(\.running)
        let live = Set(running.map(\.socketPath))
        for path in Array(tasks.keys) where !live.contains(path) { tasks.removeValue(forKey: path)?.cancel() }
        await sink(.discovered(running))
        guard generation == currentGeneration, !Task.isCancelled else { return }
        for session in running where tasks[session.socketPath] == nil {
            let client = self.client
            tasks[session.socketPath] = Task {
                do {
                    for try await update in client.updates(for: session) {
                        try Task.checkCancellation()
                        await sink(update)
                    }
                } catch is CancellationError { return }
                catch { await sink(.unavailable(session, error as? MonitorError ?? .invalidResponse)) }
            }
        }
    }
    public func run(executable: URL, sink: @escaping @Sendable (SessionUpdate) async -> Void) async {
        do {
            while !Task.isCancelled {
                try await refresh(executable: executable, sink: sink)
                try await Task.sleep(nanoseconds: 5_000_000_000)
            }
        } catch is CancellationError {
            await stop()
            return
        } catch {
            await sink(.discoveryFailed)
        }
        await stop()
    }
    public func stop() async {
        generation &+= 1
        let pending = Array(tasks.values); tasks.removeAll()
        for task in pending { task.cancel() }
        for task in pending { await task.value }
    }
}
