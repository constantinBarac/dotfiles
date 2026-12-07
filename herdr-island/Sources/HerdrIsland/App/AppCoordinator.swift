import AppKit
import HerdrIslandCore

@MainActor final class AppCoordinator: NSObject, NSApplicationDelegate {
    private let store = MonitorStore(persistence: .applicationSupport())
    private let focus = AgentFocusController(executable: {
        let selected = UserDefaults.standard.string(forKey: "herdrExecutable").map { URL(fileURLWithPath: $0) }
        return ExecutableLocator.resolve(selected: selected)
    })
    private var displays: DisplayCoordinator?
    private var pickerRequested = false
    private var settings: SettingsController?
    private var monitoring: Task<Void, Never>?
    private var coordinator: SessionCoordinator?
    private var configurationGeneration: UInt64 = 0
    func applicationDidFinishLaunching(_ notification: Notification) {
        displays = DisplayCoordinator(store: store, focus: focus)
        displays?.reconcile(screens: NSScreen.screens)
        settings = SettingsController(store: store) { [weak self] url in
            UserDefaults.standard.set(url.path, forKey: "herdrExecutable")
            self?.startMonitoring()
        }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(screensChanged), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        startMonitoring()
        if pickerRequested { pickerRequested = false; displays?.togglePicker() }
    }
    func application(_ application: NSApplication, open urls: [URL]) {
        guard urls.contains(where: { $0.absoluteString == "herdr-island://picker" }) else { return }
        if let displays { displays.togglePicker() } else { pickerRequested.toggle() }
    }
    @objc private func screensChanged() { displays?.reconcile(screens: NSScreen.screens) }
    @objc private func woke() { screensChanged(); startMonitoring() }
    private func startMonitoring() {
        configurationGeneration &+= 1
        let generation = configurationGeneration
        monitoring?.cancel()
        let old = coordinator
        let selected = UserDefaults.standard.string(forKey: "herdrExecutable").map { URL(fileURLWithPath: $0) }
        let executable = ExecutableLocator.resolve(selected: selected)
        let next = SessionCoordinator()
        coordinator = next
        store.setSetupMessage(executable == nil ? "Select Herdr in menu bar" : "Connecting")
        monitoring = Task { [weak self] in
            await old?.stop()
            guard !Task.isCancelled, let self, self.configurationGeneration == generation, let executable else { return }
            await next.run(executable: executable) { [weak self] update in
                await self?.apply(update, generation: generation)
            }
        }
    }
    private func apply(_ update: SessionUpdate, generation: UInt64) {
        guard generation == configurationGeneration else { return }
        store.apply(update)
    }
    func applicationWillTerminate(_ notification: Notification) {
        monitoring?.cancel()
        focus.stop()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        displays?.close(); settings?.close()
    }
}
