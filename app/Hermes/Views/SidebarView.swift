import SwiftUI

struct SidebarView: View {
    @Environment(MailStore.self) private var store

    var body: some View {
        @Bindable var store = store
        List(selection: $store.mailbox) {
            Section("All Accounts") {
                ForEach(MailView.sidebarOrder, id: \.self) { view in
                    MailboxLabel(title: view.title, symbol: view.symbol, tint: view.tint)
                        .tag(Mailbox.allAccounts(view: view))
                }
            }
            ForEach(store.accounts, id: \.id) { account in
                Section {
                    ForEach(FolderTree.rows(store.folders[account.id] ?? []), id: \.folder.id) { row in
                        folderRow(row)
                    }
                } header: {
                    AccountHeader(account: account)
                }
            }
        }
        .listStyle(.sidebar)
        .toolbar {
            ToolbarItem {
                Button("Add Account", systemImage: "plus") { store.showingAddAccount = true }
            }
        }
    }

    @ViewBuilder
    private func folderRow(_ row: FolderTree.Row) -> some View {
        let view = MailView(role: row.folder.role)
        let label = MailboxLabel(
            title: row.folder.role == "inbox" ? "Inbox" : row.title,
            symbol: view?.symbol ?? "folder.fill",
            tint: view?.tint ?? Initials.color(for: row.folder.name)
        )
        .padding(.leading, CGFloat(row.depth) * 14)
        if row.folder.selectable {
            label.tag(Mailbox.folder(folderId: row.folder.id))
        } else {
            label.foregroundStyle(.secondary)
        }
    }
}

private struct AccountHeader: View {
    let account: AccountInfo

    var body: some View {
        HStack(spacing: 6) {
            Text(account.displayName ?? account.email)
                .lineLimit(1)
            if account.syncError != nil {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.orange)
                    .help(account.syncError ?? "")
            } else if account.syncState != "idle" {
                ProgressView().controlSize(.mini)
            }
        }
    }
}

/// Folders in sidebar order: special folders first, then user folders as a
/// tree sorted by name.
enum FolderTree {
    struct Row {
        let folder: Folder
        let depth: Int
        /// The name without its parent's path (`Hermes`, not `Projects/Hermes`).
        let title: String
    }

    static func rows(_ folders: [Folder]) -> [Row] {
        let roleOrder = ["inbox", "flagged", "drafts", "sent", "archive", "all", "spam", "junk", "trash"]
        let special = folders
            .filter { $0.role != nil && $0.parentId == nil }
            .sorted { (roleOrder.firstIndex(of: $0.role!) ?? 99) < (roleOrder.firstIndex(of: $1.role!) ?? 99) }
        let specialIds = Set(special.map(\.id))
        let children = Dictionary(grouping: folders.filter { !specialIds.contains($0.id) }, by: \.parentId)
        let names = Dictionary(uniqueKeysWithValues: folders.map { ($0.id, $0.name) })
        func title(_ folder: Folder) -> String {
            guard let parent = folder.parentId.flatMap({ names[$0] }) else { return folder.name }
            for delimiter in ["/", "."] where folder.name.hasPrefix(parent + delimiter) {
                return String(folder.name.dropFirst(parent.count + 1))
            }
            return folder.name
        }
        var rows: [Row] = []
        func walk(_ parent: Int64?, _ depth: Int) {
            for folder in (children[parent] ?? []).sorted(by: { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) {
                rows.append(Row(folder: folder, depth: depth, title: title(folder)))
                walk(folder.id, depth + 1)
            }
        }
        for folder in special {
            rows.append(Row(folder: folder, depth: 0, title: folder.name))
            walk(folder.id, 1)
        }
        walk(nil, 0)
        return rows
    }
}
