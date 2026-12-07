import AppKit
import SwiftUI
import HerdrIslandCore

@MainActor final class IslandHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor final class IslandPanel: NSPanel {
    var keyboardInput: ((NSEvent) -> Bool)?
    var lostKeyboardFocus: (() -> Void)?
    override var canBecomeKey: Bool { keyboardInput != nil }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, keyboardInput?(event) == true { return }
        super.sendEvent(event)
    }
    override func resignKey() {
        super.resignKey()
        lostKeyboardFocus?()
    }
    override var canBecomeMain: Bool { false }
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        hidesOnDeactivate = false
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        // The island animates its own frame, including when keyboard release reorders it.
        animationBehavior = .none
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isMovable = false
        setAccessibilityIdentifier("herdr-island")
    }
}

@MainActor final class IslandPresentation: ObservableObject {
    @Published private(set) var expanded = false
    @Published var geometry: IslandGeometry
    @Published var contentGeometry: IslandGeometry
    @Published var showsDetails = false
    @Published var detailsInteractive = false
    @Published private(set) var showsIdle = false
    @Published private(set) var picker: PickerSelection?
    @Published private(set) var tabQuery: String?
    var showsAllIdle: Bool { showsIdle || tabQuery != nil }
    func board(rows: [RecentAgentRow]) -> AgentBoard { AgentBoard(rows: rows, tabQuery: tabQuery) }
    func setTabQuery(_ query: String?, rows: [RecentAgentRow]) {
        guard var selection = picker, query != tabQuery else { return }
        tabQuery = query
        selection.updateSearchResults(board(rows: rows).visibleIDs(showIdle: showsAllIdle))
        picker = selection
    }
    var resized: (() -> Void)?
    var endKeyboard: (() -> Void)?
    private var collapse: Task<Void, Never>?
    private var hoverSuppressed = false
    init(geometry: IslandGeometry) { self.geometry = geometry; contentGeometry = geometry }
    func hover(_ inside: Bool) {
        guard picker == nil else { return }
        if hoverSuppressed {
            // Reordering and resizing can emit hover changes without moving the pointer.
            if !inside, !geometry.frame.contains(NSEvent.mouseLocation) { hoverSuppressed = false }
            return
        }
        collapse?.cancel()
        if inside {
            guard !expanded else { return }
            expanded = true; resized?()
        } else {
            collapse = Task { [weak self] in
                do { try await Task.sleep(nanoseconds: 180_000_000) } catch { return }
                guard let self else { return }
                self.expanded = false; self.resized?()
            }
        }
    }
    func toggleIdle() { showsIdle.toggle() }
    func openPicker(rows: [OccupantID]) {
        collapse?.cancel(); collapse = nil
        picker = PickerSelection(rows: rows)
        if !expanded { expanded = true; resized?() }
    }
    func moveSelection(_ direction: Int, board: AgentBoard) {
        guard var selection = picker else { return }
        var idle = showsIdle
        if tabQuery != nil { selection.move(direction, rows: board.visibleIDs(showIdle: true)) }
        else { selection.move(direction, board: board, showsIdle: &idle) }
        if showsIdle != idle { showsIdle = idle }
        picker = selection
    }
    func reconcileSelection(rows: [OccupantID]) {
        guard var current = picker else { return }
        current.reconcile(rows: rows)
        if picker?.id != current.id { picker = current }
    }
    func dismiss(suppressHover: Bool = false) {
        if suppressHover { hoverSuppressed = true }
        collapse?.cancel(); collapse = nil
        tabQuery = nil
        let wasPicking = picker != nil
        picker = nil
        if expanded { expanded = false; resized?() }
        if wasPicking { endKeyboard?() }
    }
    func stop() { collapse?.cancel(); collapse = nil }
}
