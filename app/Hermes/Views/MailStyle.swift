import SwiftUI

/// Names, symbols and colours for mailboxes, after Flectar's sidebar.
extension MailView {
    static let sidebarOrder: [MailView] = [.inbox, .starred, .sent, .drafts, .archive, .spam, .trash]

    var title: String {
        switch self {
        case .inbox: "Inbox"
        case .starred: "Starred"
        case .sent: "Sent"
        case .drafts: "Drafts"
        case .archive: "Archive"
        case .trash: "Trash"
        case .spam: "Spam"
        case .all: "All Mail"
        }
    }

    var symbol: String {
        switch self {
        case .inbox: "tray.fill"
        case .starred: "star.fill"
        case .sent: "paperplane.fill"
        case .drafts: "doc.text.fill"
        case .archive: "archivebox.fill"
        case .trash: "trash.fill"
        case .spam: "exclamationmark.triangle.fill"
        case .all: "tray.2.fill"
        }
    }

    var tint: Color {
        switch self {
        case .inbox: .blue
        case .starred: .yellow
        case .sent: .cyan
        case .drafts: .pink
        case .archive: .purple
        case .trash: .red
        case .spam: .orange
        case .all: .gray
        }
    }

    /// The view for a core folder role (`inbox`, `sent`…); nil for user folders.
    init?(role: String?) {
        switch role {
        case "inbox": self = .inbox
        case "sent": self = .sent
        case "drafts": self = .drafts
        case "archive": self = .archive
        case "trash": self = .trash
        case "spam", "junk": self = .spam
        case "all": self = .all
        case "flagged", "starred": self = .starred
        default: return nil
        }
    }
}

struct MailboxLabel: View {
    let title: String
    let symbol: String
    let tint: Color

    var body: some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(tint)
        }
    }
}

/// A round badge with initials, coloured from the text.
struct Initials: View {
    let text: String
    var size: CGFloat = 28

    var body: some View {
        Circle()
            .fill(Self.color(for: text).gradient)
            .frame(width: size, height: size)
            .overlay {
                Text(Self.initials(text))
                    .font(.system(size: size * 0.4, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }

    static func initials(_ text: String) -> String {
        let words = text.split { !$0.isLetter && !$0.isNumber }
        let letters = words.prefix(2).compactMap(\.first)
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }

    static func color(for text: String) -> Color {
        let palette: [Color] = [.blue, .green, .orange, .pink, .purple, .teal, .indigo, .red, .brown]
        let sum = text.lowercased().unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        return palette[abs(sum) % palette.count]
    }
}

extension Person {
    var displayName: String {
        if let name, !name.isEmpty { return name }
        return email
    }
}
