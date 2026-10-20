import SwiftUI

struct ReaderView: View {
    @Environment(MailStore.self) private var store
    /// The message whose remote content the user chose to load.
    @State private var remoteAllowedFor: Int64?

    var body: some View {
        if let message = store.body {
            VStack(alignment: .leading, spacing: 0) {
                header(message)
                Divider()
                if message.html == nil && message.text == nil {
                    ProgressView("Downloading message…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    let allowRemote = remoteAllowedFor == message.messageId
                    if !allowRemote && MessageDocument.hasRemoteContent(message) {
                        remoteBanner(message)
                    }
                    MessageWebView(message: message, allowRemote: allowRemote) { id, cid in
                        await store.inlineImage(messageId: id, contentId: cid)
                    }
                }
                if !message.visibleAttachments.isEmpty {
                    Divider()
                    attachments(message)
                }
            }
            .navigationTitle("")
        } else if store.selectedThread != nil {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ContentUnavailableView("No Message Selected", systemImage: "envelope")
        }
    }

    private func header(_ message: MessageBody) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(message.subject.isEmpty ? "(no subject)" : message.subject)
                .font(.title2.weight(.semibold))
                .textSelection(.enabled)
            HStack(alignment: .top, spacing: 10) {
                Initials(text: message.from.displayName, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(message.from.displayName).font(.headline)
                        if message.from.name != nil {
                            Text(message.from.email).foregroundStyle(.secondary)
                        }
                    }
                    if !message.to.isEmpty {
                        Text("To \(message.to.map(\.displayName).formatted())")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    if !message.cc.isEmpty {
                        Text("Cc \(message.cc.map(\.displayName).formatted())")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer()
                Text(message.date, format: .dateTime.weekday().day().month().year().hour().minute())
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .textSelection(.enabled)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    private func remoteBanner(_ message: MessageBody) -> some View {
        HStack {
            Image(systemName: "eye.slash")
            Text("Remote content is blocked to protect your privacy.")
            Spacer()
            Button("Load Remote Content") { remoteAllowedFor = message.messageId }
        }
        .font(.callout)
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(.yellow.opacity(0.12))
    }

    private func attachments(_ message: MessageBody) -> some View {
        ScrollView(.horizontal) {
            HStack {
                ForEach(message.visibleAttachments, id: \.id) { attachment in
                    Label {
                        Text(attachment.filename ?? "attachment")
                        if let size = attachment.size {
                            Text(Int64(size), format: .byteCount(style: .file))
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "paperclip")
                    }
                    .font(.callout)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.quaternary, in: .capsule)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
        }
    }
}

extension MessageBody {
    var date: Date { Date(timeIntervalSince1970: TimeInterval(dateMs) / 1000) }
    var visibleAttachments: [Attachment] { attachments.filter { !$0.inline } }
}
