import SwiftUI
import HerdrIslandCore

private struct IslandClip: Shape {
    let bottomRadius: CGFloat
    func path(in rect: CGRect) -> Path { Path(IslandOutline.path(in: rect, bottomRadius: bottomRadius)) }
}

@MainActor struct IslandView: View {
    @ObservedObject var store: MonitorStore
    @ObservedObject var presentation: IslandPresentation
    @ObservedObject var focus: AgentFocusController
    @FocusState private var searchFocused: Bool
    var body: some View {
        let searching = presentation.tabQuery != nil
        let board = presentation.board(rows: store.recentRows)
        let visibleIDs = board.visibleIDs(showIdle: presentation.showsAllIdle)
        let frame = presentation.geometry.frame
        let headerHeight = presentation.geometry.headerHeight
        let finalFrame = presentation.contentGeometry.frame
        let detailHeight = max(0, finalFrame.height - headerHeight)
        let progress = detailHeight > 0 ? min(1, max(0, (frame.height - headerHeight) / detailHeight)) : 0
        VStack(spacing: 0) {
            header.frame(width: frame.width, height: headerHeight)
            if presentation.showsDetails {
                VStack(spacing: 0) {
                    Divider().overlay(Color.white.opacity(0.12)).padding(.horizontal, 12)
                    if searching {
                        TextField("Search tabs", text: Binding(
                            get: { presentation.tabQuery ?? "" },
                            set: { presentation.setTabQuery($0, rows: store.recentRows) }
                        ))
                        .textFieldStyle(.roundedBorder)
                        .focused($searchFocused)
                        .padding(.horizontal, 14).padding(.top, 8)
                        .onAppear { searchFocused = true }
                        .onDisappear { searchFocused = false }
                    }
                    AgentListView(board: board, visibleIDs: visibleIDs,
                                  emptyMessage: searching ? "No matching tabs" : store.summary.message, focusing: focus.isFocusing,
                                  selection: presentation.picker?.id, showsIdle: presentation.showsAllIdle, searching: searching,
                                  onToggleIdle: { presentation.toggleIdle() }, onMarkSeen: { store.markSeen($0) }, onFocus: { id in
                        focus.focus(id, store: store) { presentation.dismiss() }
                    })
                    .accessibilityHidden(!presentation.detailsInteractive)
                    .allowsHitTesting(presentation.detailsInteractive)
                    if let error = focus.errorMessage {
                        Text(error).font(.system(size: 10)).foregroundColor(.orange).lineLimit(4).padding(12)
                            .accessibilityLabel("Focus failed: \(error)")
                    }
                    if let diagnostic = store.diagnostic {
                        Text(diagnostic).font(.system(size: 10)).foregroundColor(.orange).lineLimit(3).padding(12)
                    }
                    HStack {
                        Text(store.summary.message)
                        Spacer()
                        Text(focus.isFocusing ? "Focusing…" : (searching ? "↑/↓ Select   ↵ Focus   Esc Close" : (presentation.picker != nil ? "/ Search   j/k Select   l Focus   i Idle   h Close" : "Click to focus in Ghostty")))
                    }
                    .font(.system(size: 9)).foregroundColor(.gray).padding(.horizontal, 14).padding(.bottom, 10)
                }
                .frame(width: finalFrame.width, height: detailHeight, alignment: .top)
            }
        }
        .frame(width: frame.width, height: frame.height, alignment: .top)
        .clipped()
        .background(Color.black)
        .clipShape(IslandClip(bottomRadius: 13 + 9 * progress))
        .foregroundColor(.white)
        .preferredColorScheme(.dark)
        .contentShape(Rectangle())
        .onHover { presentation.hover($0) }
        .onChange(of: visibleIDs) { presentation.reconcileSelection(rows: $0) }
        .ignoresSafeArea()
    }
    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 4) {
                if store.summary.working > 0 {
                    badge("bolt.fill", count: store.summary.working, color: .green)
                } else if presentation.geometry.notchWidth == 0 {
                    Text("herdr").foregroundColor(.gray)
                } else { Circle().fill(Color.gray.opacity(0.55)).frame(width: 5, height: 5) }
                if store.summary.unavailable > 0 { badge("wifi.slash", count: store.summary.unavailable, color: .orange) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if presentation.geometry.notchWidth > 0 {
                Color.clear.frame(width: presentation.geometry.notchWidth)
            } else {
                Text(store.summary.working == 0 && store.summary.blocked == 0 && store.summary.unread == 0 ? store.summary.message : "")
                    .font(.system(size: 10)).foregroundColor(.gray).lineLimit(1)
            }
            HStack(spacing: 4) {
                if store.summary.blocked > 0 { badge("exclamationmark.circle.fill", count: store.summary.blocked, color: .orange) }
                if store.summary.unread > 0 { badge("checkmark.circle.fill", count: store.summary.unread, color: .mint) }
                if store.summary.unknown > 0 && store.summary.blocked == 0 && store.summary.unread == 0 { badge("questionmark.circle", count: store.summary.unknown, color: .yellow) }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 8).font(.system(size: 10, weight: .medium))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(store.summary.accessibilityLabel)
        .help(store.summary.accessibilityLabel)
    }
    private func badge(_ symbol: String, count: Int, color: Color) -> some View {
        HStack(spacing: 2) {
            Image(systemName: symbol).font(.system(size: 9))
            Text(count > 9 ? "9+" : String(count)).font(.system(size: 9)).monospacedDigit()
        }.foregroundColor(color)
    }
}
