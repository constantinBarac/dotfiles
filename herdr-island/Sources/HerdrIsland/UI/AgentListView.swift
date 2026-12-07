import SwiftUI
import HerdrIslandCore

@MainActor struct AgentListView: View {
    let board: AgentBoard
    let visibleIDs: [OccupantID]
    let emptyMessage: String
    let focusing: Bool
    let selection: OccupantID?
    let showsIdle: Bool
    let searching: Bool
    let onToggleIdle: () -> Void
    let onMarkSeen: (CompletionToken) -> Void
    let onFocus: (OccupantID) -> Void

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                TimelineView(.periodic(from: .now, by: 30)) { clock in
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(BoardSection.allCases) { section in
                            let rows = board.rows(in: section)
                            if !rows.isEmpty {
                                sectionHeader(section, count: rows.count)
                                if section != .idle || showsIdle {
                                    ForEach(rows) { item in rowView(item, now: clock.date).id(item.id) }
                                }
                            }
                        }
                        if BoardSection.allCases.allSatisfy({ board.rows(in: $0).isEmpty }) {
                            Text(emptyMessage).font(.system(size: 12)).foregroundColor(.gray).padding(.vertical, 16)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                }
            }
            .onChange(of: selection) { id in if let id { scroll.scrollTo(id) } }
            .onChange(of: visibleIDs) { ids in if let selection, ids.contains(selection) { scroll.scrollTo(selection) } }
            .onAppear { if let selection { scroll.scrollTo(selection) } }
        }
    }

    @ViewBuilder private func sectionHeader(_ section: BoardSection, count: Int) -> some View {
        if section == .idle && !searching {
            Button(action: onToggleIdle) {
                Label("Idle (\(count))", systemImage: showsIdle ? "chevron.down" : "chevron.right")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(showsIdle ? "Hide idle agents" : "Show idle agents")
            .font(.system(size: 10, weight: .semibold)).foregroundColor(.gray).padding(.top, 4)
        } else {
            Text(section.rawValue).font(.system(size: 10, weight: .semibold)).foregroundColor(.gray)
                .accessibilityAddTraits(.isHeader).padding(.top, 4)
        }
    }

    private func rowView(_ item: RecentAgentRow, now: Date) -> some View {
        let row = item.row
        let status = item.statusAge(at: now).map { "\(row.status.rawValue) · \($0)" } ?? row.status.rawValue
        return HStack(spacing: 6) {
            Button { onFocus(row.id) } label: {
                HStack(spacing: 8) {
                    Circle().fill(color(row.status)).frame(width: 6, height: 6)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.label).font(.system(size: 12, weight: .medium)).lineLimit(1)
                        Text(item.context).font(.system(size: 9)).foregroundColor(.gray).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Text(status).font(.system(size: 10, weight: .medium)).foregroundColor(.gray)
                    Image(systemName: "arrow.up.forward").font(.system(size: 9)).foregroundColor(.gray).accessibilityHidden(true)
                }
                .frame(height: 34)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .disabled(focusing)
            .help("Focus \(row.label) in Ghostty")
            .accessibilityHint("Selects this Herdr pane and brings Ghostty forward")
            .accessibilityAddTraits(selection == row.id ? .isSelected : [])
            if let token = row.completion {
                Button { onMarkSeen(token) } label: {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(.mint)
                        .frame(width: 24, height: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Mark completion seen")
                .accessibilityLabel("Mark completion seen for \(row.label)")
            }
        }
        .padding(.horizontal, 6)
        .background(selection == row.id ? Color.accentColor.opacity(0.32) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
    }

    private func color(_ status: AgentStatus) -> Color {
        switch status { case .working: .green; case .blocked: .orange; case .done: .mint; case .unknown: .yellow; case .idle: .gray }
    }
}
