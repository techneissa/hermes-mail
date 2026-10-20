import SwiftUI

@main
struct HermesApp: App {
    @State private var store = MailStore()

    var body: some Scene {
        WindowGroup("Hermes Mail") {
            MainView()
                .environment(store)
                .task { await store.start() }
        }
        .defaultSize(width: 1320, height: 840)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Message") { store.showingCompose = true }
                    .keyboardShortcut("n")
                    .disabled(store.accounts.isEmpty)
                Button("Add Account…") { store.showingAddAccount = true }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
            }
            CommandMenu("Mailbox") {
                Button("Check for New Mail") { store.syncNow() }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
            }
        }

        Settings {
            SettingsView()
                .environment(store)
        }
    }
}
