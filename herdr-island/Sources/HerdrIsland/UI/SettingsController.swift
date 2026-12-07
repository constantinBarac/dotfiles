import AppKit
import Combine
import HerdrIslandCore

@MainActor final class SettingsController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let store: MonitorStore
    private let selected: (URL) -> Void
    private let diagnostic = NSMenuItem(title: "Connecting", action: nil, keyEquivalent: "")
    private var subscription: AnyCancellable?
    init(store: MonitorStore, selected: @escaping (URL) -> Void) {
        self.store = store; self.selected = selected
        super.init()
        statusItem.button?.image = NSImage(systemSymbolName: "terminal", accessibilityDescription: "Herdr Island")
        let menu = NSMenu()
        menu.delegate = self
        diagnostic.isEnabled = false; menu.addItem(diagnostic)
        menu.addItem(.separator())
        let choose = NSMenuItem(title: "Select Herdr Executable…", action: #selector(selectExecutable), keyEquivalent: "")
        choose.target = self; menu.addItem(choose)
        let quit = NSMenuItem(title: "Quit Herdr Island", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp; menu.addItem(quit)
        statusItem.menu = menu
        subscription = store.$summary.sink { [weak self] summary in self?.statusItem.button?.toolTip = summary.accessibilityLabel }
    }
    func menuWillOpen(_ menu: NSMenu) { diagnostic.title = store.diagnostic ?? store.summary.accessibilityLabel }
    @objc private func selectExecutable() {
        let picker = NSOpenPanel()
        picker.title = "Select the herdr executable"
        picker.canChooseDirectories = false; picker.canChooseFiles = true; picker.allowsMultipleSelection = false
        NSApp.activate(ignoringOtherApps: true)
        guard picker.runModal() == .OK, let url = picker.url else { return }
        guard ExecutableLocator.resolve(selected: url) != nil else {
            let alert = NSAlert(); alert.messageText = "Select an executable file"; alert.informativeText = "The selected file cannot be executed."; alert.runModal(); return
        }
        selected(url)
    }
    func close() { subscription?.cancel(); NSStatusBar.system.removeStatusItem(statusItem) }
}
