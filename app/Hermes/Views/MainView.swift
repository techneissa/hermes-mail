import SwiftUI

struct MainView: View {
    @Environment(MailStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Group {
            switch store.phase {
            case .starting:
                ProgressView("Opening mail…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let message):
                ContentUnavailableView(
                    "Hermes could not start", systemImage: "exclamationmark.triangle",
                    description: Text(message))
            case .ready:
                NavigationSplitView {
                    SidebarView()
                        .navigationSplitViewColumnWidth(min: 200, ideal: 250, max: 340)
                } content: {
                    MessageListView()
                        .navigationSplitViewColumnWidth(min: 340, ideal: 430, max: 640)
                } detail: {
                    ReaderView()
                }
            }
        }
        .sheet(isPresented: $store.showingAddAccount) {
            AccountSheet()
        }
        .sheet(isPresented: $store.showingCompose) {
            ComposeSheet()
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }),
            presenting: store.errorMessage
        ) { _ in
            Button("OK") {}
        } message: { message in
            Text(message)
        }
    }
}
