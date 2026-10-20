import SwiftUI

/// A plain-text message from one account. The spike's compose: no replies,
/// attachments or rich text yet.
struct ComposeSheet: View {
    @Environment(MailStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var accountId: Int64?
    @State private var to = ""
    @State private var subject = ""
    @State private var text = ""
    @State private var sending = false
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Form {
                Picker("From", selection: $accountId) {
                    ForEach(store.accounts, id: \.id) { account in
                        Text(account.email).tag(Optional(account.id))
                    }
                }
                TextField("To", text: $to, prompt: Text("Addresses, separated by commas"))
                TextField("Subject", text: $subject)
            }
            .formStyle(.columns)
            TextEditor(text: $text)
                .font(.body)
                .frame(minHeight: 220)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(.background.secondary, in: .rect(cornerRadius: 6))
            if let failure {
                Text(failure).foregroundStyle(.red).font(.callout)
            }
            HStack {
                if sending { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Send") { send() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(sending || accountId == nil || recipients.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 560)
        .onAppear { accountId = accountId ?? store.accounts.first?.id }
    }

    private var recipients: [Person] {
        to.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.contains("@") }
            .map { Person(name: nil, email: $0) }
    }

    private func send() {
        guard let accountId else { return }
        sending = true
        failure = nil
        let message = OutgoingMessage(
            accountId: accountId, to: recipients, cc: [], bcc: [],
            subject: subject, bodyText: text, bodyHtml: nil)
        Task {
            defer { sending = false }
            do {
                try await store.send(message)
                dismiss()
            } catch {
                failure = error.userMessage
            }
        }
    }
}
