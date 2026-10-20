import SwiftUI

/// The message list with inboxed's date column: one big day number per day,
/// with "Today", "Yesterday" or the weekday under it, beside that day's mail.
struct MessageListView: View {
    @Environment(MailStore.self) private var store
    @FocusState private var focused: Bool

    var body: some View {
        let groups = DayGroup.make(store.rows)
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(groups) { group in
                        HStack(alignment: .top, spacing: 4) {
                            DateBadge(day: group.day)
                                .frame(width: 58)
                                .padding(.top, 10)
                            VStack(spacing: 2) {
                                ForEach(group.rows, id: \.threadId) { row in
                                    MessageRowView(
                                        row: row,
                                        selected: row.threadId == store.selectedThread,
                                        showAccount: store.showsAccountColumn
                                    )
                                    .id(row.threadId)
                                    .contentShape(.rect)
                                    .onTapGesture {
                                        store.selectedThread = row.threadId
                                        focused = true
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    if store.hasMore {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding()
                            .onAppear { store.loadMore() }
                    }
                }
                .padding(.horizontal, 8)
            }
            .focusable()
            .focused($focused)
            .focusEffectDisabled()
            .onKeyPress(.downArrow) { move(by: 1, proxy) }
            .onKeyPress(.upArrow) { move(by: -1, proxy) }
        }
        .overlay {
            if store.rows.isEmpty {
                if store.loadingList {
                    ProgressView()
                } else {
                    ContentUnavailableView("No Messages", systemImage: "tray")
                }
            }
        }
        .navigationTitle(store.mailboxTitle)
        .navigationSubtitle(store.syncNote ?? "")
        .toolbar {
            ToolbarItem {
                Button("Check for New Mail", systemImage: "arrow.clockwise") { store.syncNow() }
            }
            ToolbarItem {
                Button("New Message", systemImage: "square.and.pencil") { store.showingCompose = true }
                    .disabled(store.accounts.isEmpty)
            }
        }
    }

    private func move(by step: Int, _ proxy: ScrollViewProxy) -> KeyPress.Result {
        let ids = store.rows.map(\.threadId)
        guard !ids.isEmpty else { return .ignored }
        let index = store.selectedThread.flatMap { ids.firstIndex(of: $0) }
        let target = index.map { min(max($0 + step, 0), ids.count - 1) } ?? 0
        store.selectedThread = ids[target]
        proxy.scrollTo(ids[target])
        if target == ids.count - 1 { store.loadMore() }
        return .handled
    }
}

struct DayGroup: Identifiable {
    let day: Date
    let rows: [MessageRow]
    var id: Date { day }

    static func make(_ rows: [MessageRow]) -> [DayGroup] {
        let calendar = Calendar.current
        var groups: [DayGroup] = []
        var current: (day: Date, rows: [MessageRow])?
        for row in rows {
            let day = calendar.startOfDay(for: row.date)
            if current?.day == day {
                current?.rows.append(row)
            } else {
                if let current { groups.append(DayGroup(day: current.day, rows: current.rows)) }
                current = (day, [row])
            }
        }
        if let current { groups.append(DayGroup(day: current.day, rows: current.rows)) }
        return groups
    }
}

private struct DateBadge: View {
    let day: Date

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(day, format: .dateTime.day())
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.trailing, 8)
        .accessibilityElement(children: .combine)
    }

    private var caption: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        let weekday = day.formatted(.dateTime.weekday(.abbreviated))
        let days = calendar.dateComponents([.day], from: day, to: calendar.startOfDay(for: .now)).day ?? 0
        if days < 7 { return weekday }
        if calendar.isDate(day, equalTo: .now, toGranularity: .year) {
            return "\(weekday)\n\(day.formatted(.dateTime.month(.abbreviated)))"
        }
        return "\(weekday)\n\(day.formatted(.dateTime.month(.abbreviated).year()))"
    }
}

private struct MessageRowView: View {
    let row: MessageRow
    let selected: Bool
    let showAccount: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if row.unread {
                    Circle().fill(.blue).frame(width: 7, height: 7)
                        .accessibilityLabel("Unread")
                }
                Text(row.sender.displayName)
                    .font(.system(size: 13, weight: row.unread ? .bold : .semibold))
                    .lineLimit(1)
                if row.messageCount > 1 {
                    Text("\(row.messageCount)")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Text(row.date, format: .dateTime.hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 4) {
                Text(row.subject.isEmpty ? "(no subject)" : row.subject)
                    .font(.system(size: 13, weight: row.unread ? .semibold : .regular))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if row.hasAttachments {
                    Image(systemName: "paperclip").foregroundStyle(.secondary)
                        .accessibilityLabel("Has attachments")
                }
                if row.starred {
                    Image(systemName: "star.fill").foregroundStyle(.yellow)
                        .accessibilityLabel("Starred")
                }
            }
            .font(.caption)
            Text(row.snippet)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(2)
            if showAccount {
                Text(row.accountEmail)
                    .font(.caption2)
                    .foregroundStyle(Initials.color(for: row.accountEmail))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(selected ? Color.accentColor.opacity(0.22) : .clear)
        )
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension MessageRow {
    var date: Date { Date(timeIntervalSince1970: TimeInterval(dateMs) / 1000) }
}

extension MailStore {
    var mailboxTitle: String {
        switch mailbox {
        case .allAccounts(let view)?: view.title
        case .account(let id, let view)?:
            "\(view.title) · \(accounts.first { $0.id == id }?.email ?? "")"
        case .folder(let id)?:
            folders.values.lazy.flatMap { $0 }.first { $0.id == id }?.name ?? "Folder"
        case nil: "Hermes"
        }
    }

    var showsAccountColumn: Bool {
        if case .allAccounts? = mailbox { return accounts.count > 1 }
        return false
    }
}
