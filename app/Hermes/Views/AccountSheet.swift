import SwiftUI

/// Adds an account. Passwords go straight to the core, which keeps them in
/// the Keychain; nothing here is written to disk.
struct AccountSheet: View {
    enum Kind: String, CaseIterable, Identifiable {
        case icloud, gmail, outlook, other
        var id: Self { self }

        var title: String {
            switch self {
            case .icloud: "iCloud"
            case .gmail: "Gmail"
            case .outlook: "Outlook.com"
            case .other: "Other IMAP"
            }
        }
    }

    @Environment(MailStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings

    @State private var kind = Kind.icloud
    @State private var email = ""
    @State private var name = ""
    @State private var username = ""
    @State private var password = ""
    @State private var imapHost = ""
    @State private var imapPort = 993
    @State private var smtpHost = ""
    @State private var smtpPort = 587
    @State private var busy = false
    @State private var failure: String?
    @State private var microsoftReady = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Add Account").font(.title2.weight(.semibold))
            Picker("Provider", selection: $kind) {
                ForEach(Kind.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if kind == .outlook {
                outlook
            } else {
                passwordForm
            }

            if let failure {
                Text(failure)
                    .foregroundStyle(.red)
                    .font(.callout)
                    .textSelection(.enabled)
            }

            HStack {
                if busy { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel", role: .cancel) {
                    if busy && kind == .outlook { store.cancelOAuth() }
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                if kind == .outlook {
                    Button("Sign In with Microsoft") { signInMicrosoft() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(busy || !microsoftReady)
                } else {
                    Button("Add Account") { addPasswordAccount() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(busy || !passwordFormComplete)
                }
            }
        }
        .padding(24)
        .frame(width: 500)
        .onChange(of: kind) { failure = nil }
        .task { microsoftReady = await store.microsoftAppConfigured() }
        .interactiveDismissDisabled(busy)
    }

    private var passwordForm: some View {
        Form {
            TextField("Email", text: $email, prompt: Text("you@example.com"))
                .textContentType(.emailAddress)
            TextField("Name", text: $name, prompt: Text("Shown to recipients (optional)"))
            if kind == .other || kind == .icloud {
                TextField("Username", text: $username, prompt: Text(usernamePrompt))
            }
            SecureField(kind == .other ? "Password" : "App password", text: $password)
                .textContentType(.password)
            if kind == .other {
                TextField("IMAP server", text: $imapHost, prompt: Text("imap.example.com"))
                TextField("IMAP port", value: $imapPort, format: .number.grouping(.never))
                TextField("SMTP server", text: $smtpHost, prompt: Text("smtp.example.com"))
                TextField("SMTP port", value: $smtpPort, format: .number.grouping(.never))
            }
            Text(help)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .formStyle(.columns)
    }

    private var outlook: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Outlook.com and Hotmail need a browser sign-in; they turned off passwords for mail apps.")
            if microsoftReady {
                Text("Your browser opens Microsoft's sign-in page. Approve Hermes there, then come back.")
                    .foregroundStyle(.secondary)
            } else {
                Text("Hermes needs its own Microsoft app registration first. Enter its Application (client) ID in Settings → Sign-In.")
                    .foregroundStyle(.secondary)
                Button("Open Settings…") { openSettings() }
            }
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var usernamePrompt: String {
        kind == .icloud ? "Defaults to the email" : "Usually the email"
    }

    private var help: String {
        switch kind {
        case .icloud:
            "Make an app-specific password at account.apple.com → Sign-In and Security → App-Specific Passwords. If you use a custom domain, the username is your @icloud.com address."
        case .gmail:
            "Make an app password at myaccount.google.com/apppasswords (needs 2-Step Verification), and make sure IMAP is on in Gmail's settings."
        case .other, .outlook:
            "Hermes connects over TLS. Port 993 is IMAP over TLS; SMTP is usually 587 (STARTTLS) or 465 (TLS)."
        }
    }

    private var passwordFormComplete: Bool {
        let base = email.contains("@") && !password.isEmpty
        return kind == .other ? base && !imapHost.isEmpty && !smtpHost.isEmpty : base
    }

    private func addPasswordAccount() {
        let trimmedEmail = email.trimmingCharacters(in: .whitespaces)
        let user = username.trimmingCharacters(in: .whitespaces)
        let account: PasswordAccount
        switch kind {
        case .icloud:
            account = PasswordAccount(
                email: trimmedEmail, displayName: name.isEmpty ? nil : name,
                username: user.isEmpty ? trimmedEmail : user, password: password,
                imapHost: "imap.mail.me.com", imapPort: 993,
                smtpHost: "smtp.mail.me.com", smtpPort: 587)
        case .gmail:
            account = PasswordAccount(
                email: trimmedEmail, displayName: name.isEmpty ? nil : name,
                username: trimmedEmail, password: password,
                imapHost: "imap.gmail.com", imapPort: 993,
                smtpHost: "smtp.gmail.com", smtpPort: 465)
        case .other, .outlook:
            account = PasswordAccount(
                email: trimmedEmail, displayName: name.isEmpty ? nil : name,
                username: user.isEmpty ? trimmedEmail : user, password: password,
                imapHost: imapHost.trimmingCharacters(in: .whitespaces), imapPort: UInt16(clamping: imapPort),
                smtpHost: smtpHost.trimmingCharacters(in: .whitespaces), smtpPort: UInt16(clamping: smtpPort))
        }
        run { try await store.addPasswordAccount(account) }
    }

    private func signInMicrosoft() {
        run { try await store.addOAuthAccount(.microsoft) }
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        busy = true
        failure = nil
        Task {
            defer { busy = false }
            do {
                try await work()
                password = ""
                dismiss()
            } catch {
                failure = error.userMessage
            }
        }
    }
}
