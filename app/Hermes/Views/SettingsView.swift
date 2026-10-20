import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("Sign-In", systemImage: "person.badge.key") {
                SignInSettings()
            }
        }
        .frame(width: 560)
    }
}

/// Hermes's own OAuth app registrations. Hermes never uses another app's
/// client IDs; without one, OAuth sign-in for that provider stays off.
private struct SignInSettings: View {
    @Environment(MailStore.self) private var store
    @State private var microsoftId = ""
    @State private var googleId = ""
    @State private var googleSecret = ""
    @State private var status: String?

    var body: some View {
        Form {
            Section {
                TextField("Application (client) ID", text: $microsoftId,
                          prompt: Text("00000000-0000-0000-0000-000000000000"))
            } header: {
                Text("Microsoft (Outlook.com, Hotmail)")
            } footer: {
                Text("From Hermes's app registration in Microsoft Entra. Redirect URI: http://localhost (Mobile and desktop applications).")
                    .foregroundStyle(.secondary)
            }
            Section {
                TextField("Client ID", text: $googleId, prompt: Text("….apps.googleusercontent.com"))
                SecureField("Client secret", text: $googleSecret)
            } header: {
                Text("Google (optional; Gmail also works with an app password)")
            }
            HStack {
                if let status { Text(status).foregroundStyle(.secondary) }
                Spacer()
                Button("Save") { save() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .formStyle(.grouped)
        .task {
            if let apps = await store.oauthApps() {
                microsoftId = apps.microsoftClientId
                googleId = apps.googleClientId
            }
        }
    }

    private func save() {
        Task {
            do {
                try await store.setOAuthApps(
                    googleId: googleId.trimmingCharacters(in: .whitespaces),
                    googleSecret: googleSecret.trimmingCharacters(in: .whitespaces),
                    microsoftId: microsoftId.trimmingCharacters(in: .whitespaces))
                status = "Saved"
            } catch {
                status = error.userMessage
            }
        }
    }
}
