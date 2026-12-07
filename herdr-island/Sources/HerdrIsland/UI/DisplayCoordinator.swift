import AppKit
import Carbon.HIToolbox
import SwiftUI
import HerdrIslandCore

@MainActor private final class ScreenIsland {
    let panel = IslandPanel()
    let presentation: IslandPresentation
    var screen: NSScreen
    private let store: MonitorStore
    private let focus: AgentFocusController
    private var animation: Task<Void, Never>?
    init(screen: NSScreen, store: MonitorStore, focus: AgentFocusController) {
        self.screen = screen; self.store = store; self.focus = focus
        presentation = IslandPresentation(geometry: DisplayGeometry.layout(screen: Self.describe(screen), expanded: false))
        panel.contentView = IslandHostingView(rootView: IslandView(store: store, presentation: presentation, focus: focus))
        presentation.resized = { [weak self] in self?.position(animated: true) }
        presentation.endKeyboard = { [weak self] in self?.releaseKeyboard() }
        panel.lostKeyboardFocus = { [weak self] in
            guard let self, !self.focus.isFocusing else { return }
            self.presentation.dismiss()
        }
        position()
        panel.orderFrontRegardless()
    }
    static func describe(_ screen: NSScreen) -> ScreenGeometry {
        ScreenGeometry(frame: screen.frame, visibleFrame: screen.visibleFrame, safeAreaTop: screen.safeAreaInsets.top, topLeft: screen.auxiliaryTopLeftArea, topRight: screen.auxiliaryTopRightArea)
    }
    func position(animated: Bool = false) {
        animation?.cancel()
        animation = nil
        let screenGeometry = Self.describe(screen)
        let target = DisplayGeometry.layout(screen: screenGeometry, expanded: presentation.expanded)
        presentation.contentGeometry = DisplayGeometry.layout(screen: screenGeometry, expanded: true)
        presentation.detailsInteractive = false
        if presentation.expanded { presentation.showsDetails = true }
        let transition = IslandExpansionTransition(from: presentation.geometry, to: target, reduceMotion: !animated || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        if transition.isComplete(elapsed: 0) {
            apply(target)
            finishTransition()
            return
        }
        let started = ProcessInfo.processInfo.systemUptime
        animation = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let elapsed = ProcessInfo.processInfo.systemUptime - started
                self.apply(transition.geometry(elapsed: elapsed))
                if transition.isComplete(elapsed: elapsed) {
                    self.finishTransition()
                    return
                }
                do { try await Task.sleep(nanoseconds: 16_000_000) } catch { return }
            }
        }
    }
    private func apply(_ geometry: IslandGeometry) {
        presentation.geometry = geometry
        panel.setFrame(geometry.frame, display: true)
    }
    private func finishTransition() {
        presentation.showsDetails = presentation.expanded
        presentation.detailsInteractive = presentation.expanded
    }
    private var visibleRows: [OccupantID] {
        presentation.board(rows: store.recentRows).visibleIDs(showIdle: presentation.showsAllIdle)
    }
    func openPicker() {
        presentation.openPicker(rows: visibleRows)
        panel.keyboardInput = { [weak self] event in self?.handleKey(event) ?? false }
        panel.makeKeyAndOrderFront(nil)
    }
    private func handleKey(_ event: NSEvent) -> Bool {
        let action: PickerKey
        switch Int(event.keyCode) {
        case kVK_Escape: action = .close
        case kVK_UpArrow: action = .up
        case kVK_DownArrow: action = .down
        case kVK_Return, kVK_ANSI_KeypadEnter: action = .focus
        default:
            guard presentation.tabQuery == nil, let character = event.characters,
                  event.modifierFlags.intersection([.command, .control]).isEmpty,
                  character == "/" || event.modifierFlags.intersection([.option, .shift]).isEmpty,
                  let key = PickerKey(vimCharacter: character) else { return false }
            action = key
        }
        switch action {
        case .close:
            if !event.isARepeat {
                dismissFromShortcut()
            }
        case .search:
            if !event.isARepeat, !focus.isFocusing { presentation.setTabQuery("", rows: store.recentRows) }
        case .up, .down:
            if !focus.isFocusing {
                presentation.moveSelection(action == .up ? -1 : 1, board: presentation.board(rows: store.recentRows))
            }
        case .toggleIdle:
            if !event.isARepeat { presentation.toggleIdle(); presentation.reconcileSelection(rows: visibleRows) }
        case .focus:
            if !event.isARepeat, let id = presentation.picker?.id, visibleRows.contains(id) {
                focus.focus(id, store: store) { [weak self] in self?.presentation.dismiss() }
            }
        }
        return true
    }
    func dismissFromShortcut() {
        focus.stop()
        let collapsed = DisplayGeometry.layout(screen: Self.describe(screen), expanded: false)
        presentation.dismiss(suppressHover: collapsed.frame.contains(NSEvent.mouseLocation))
    }
    private func releaseKeyboard() {
        panel.keyboardInput = nil
        if panel.isKeyWindow {
            // Ordering out releases the nonactivating panel's keyboard focus back to macOS.
            panel.orderOut(nil)
            panel.orderFrontRegardless()
        }
    }
    func close() { panel.lostKeyboardFocus = nil; animation?.cancel(); presentation.stop(); panel.close() }
}

@MainActor final class DisplayCoordinator {
    private var islands: [UInt32: ScreenIsland] = [:]
    private let store: MonitorStore
    private let focus: AgentFocusController
    init(store: MonitorStore, focus: AgentFocusController) { self.store = store; self.focus = focus }
    func reconcile(screens: [NSScreen]) {
        var live = Set<UInt32>()
        for screen in screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { continue }
            let id = number.uint32Value
            guard live.insert(id).inserted else { continue }
            if let island = islands[id] { island.screen = screen; island.position() }
            else { islands[id] = ScreenIsland(screen: screen, store: store, focus: focus) }
        }
        for id in Array(islands.keys) where !live.contains(id) { islands.removeValue(forKey: id)?.close() }
    }
    func togglePicker() {
        if let active = islands.values.first(where: { $0.presentation.picker != nil }) {
            active.dismissFromShortcut()
            return
        }
        let pointer = NSEvent.mouseLocation
        let target = islands.values.first { $0.screen.frame.contains(pointer) }
            ?? islands.values.first { $0.screen == NSScreen.main }
            ?? islands.values.first
        guard let target else { return }
        if target.presentation.expanded { target.dismissFromShortcut() }
        else { target.openPicker() }
    }
    func close() { for island in islands.values { island.close() }; islands.removeAll() }
}
