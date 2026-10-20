import Foundation
import Observation

/// App state on the main actor. Every core call goes through here.
@MainActor
@Observable
final class MailStore {
    enum Phase: Equatable {
        case starting
        case ready
        case failed(String)
    }

    private(set) var phase = Phase.starting
    private(set) var accounts: [AccountInfo] = []
    private(set) var folders: [Int64: [Folder]] = [:]
    private(set) var rows: [MessageRow] = []
    private(set) var hasMore = false
    private(set) var loadingList = false
    private(set) var body: MessageBody?
    private(set) var syncNote: String?
    var errorMessage: String?
    var showingAddAccount = false
    var showingCompose = false

    var mailbox: Mailbox? = .allAccounts(view: .inbox) {
        didSet {
            guard mailbox != oldValue else { return }
            selectedThread = nil
            reloadList(reset: true)
        }
    }

    var selectedThread: Int64? {
        didSet {
            guard selectedThread != oldValue else { return }
            loadBody()
        }
    }

    private(set) var core: HermesCore?
    private var next: PageCursor?
    private var listGeneration = 0
    private var bodyTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?

    static let pageSize: UInt32 = 100
    static let bundleId = Bundle.main.bundleIdentifier ?? "io.github.techneissa.HermesMail"

    /// `HERMES_PROFILE_DIR` runs the app on a separate store and Keychain
    /// service, for tests against a local mail server.
    static let profileDir = ProcessInfo.processInfo.environment["HERMES_PROFILE_DIR"]
        .map { URL(filePath: $0, directoryHint: .isDirectory) }

    static var keychainService: String {
        profileDir.map { "\(bundleId).profile.\($0.lastPathComponent)" } ?? bundleId
    }

    // MARK: Startup

    func start() async {
        guard core == nil else { return }
        let events = CoreEvents()
        do {
            let (data, cache) = try Self.storageDirectories()
            core = try await HermesCore.start(
                dataDir: data.path, cacheDir: cache.path,
                keychainService: Self.keychainService, host: events)
        } catch {
            phase = .failed(error.userMessage)
            return
        }
        phase = .ready
        Task { [weak self] in
            for await event in events.stream {
                self?.handle(event)
            }
        }
        await reloadAccounts()
        #if DEBUG
        await addDevAccountIfNeeded()
        #endif
        reloadList(reset: true)
        if accounts.isEmpty { showingAddAccount = true }
    }

    private static func storageDirectories() throws -> (URL, URL) {
        if let profileDir {
            return (profileDir.appending(path: "data"), profileDir.appending(path: "cache"))
        }
        let files = FileManager.default
        let data = try files.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true
        ).appending(path: bundleId, directoryHint: .isDirectory)
        let cache = try files.url(
            for: .cachesDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true
        ).appending(path: bundleId, directoryHint: .isDirectory)
        return (data, cache)
    }

    #if DEBUG
    /// Debug builds in a test profile only: `HERMES_DEV_ACCOUNT` is
    /// `email|password|imapHost|imapPort|smtpHost|smtpPort` for a local test
    /// server, added once on first start.
    private func addDevAccountIfNeeded() async {
        guard Self.profileDir != nil, accounts.isEmpty,
              let spec = ProcessInfo.processInfo.environment["HERMES_DEV_ACCOUNT"]
        else { return }
        let parts = spec.split(separator: "|").map(String.init)
        guard parts.count == 6, let imapPort = UInt16(parts[3]), let smtpPort = UInt16(parts[5]) else { return }
        do {
            try await addPasswordAccount(PasswordAccount(
                email: parts[0], displayName: nil, username: parts[0].components(separatedBy: "@")[0],
                password: parts[1], imapHost: parts[2], imapPort: imapPort,
                smtpHost: parts[4], smtpPort: smtpPort))
        } catch {
            errorMessage = error.userMessage
        }
    }
    #endif

    // MARK: Accounts and folders

    func reloadAccounts() async {
        guard let core else { return }
        do {
            accounts = try await core.listAccounts()
            let all = try await core.listFolders(accountId: nil)
            folders = Dictionary(grouping: all, by: \.accountId)
        } catch {
            errorMessage = error.userMessage
        }
    }

    func addPasswordAccount(_ account: PasswordAccount) async throws {
        guard let core else { return }
        _ = try await core.addPasswordAccount(account: account)
        await reloadAccounts()
        reloadList(reset: true)
    }

    func addOAuthAccount(_ provider: MailProvider) async throws {
        guard let core else { return }
        _ = try await core.addOauthAccount(provider: provider)
        await reloadAccounts()
        reloadList(reset: true)
    }

    func cancelOAuth() {
        core?.cancelOauth()
    }

    func setOAuthApps(googleId: String, googleSecret: String, microsoftId: String) async throws {
        try await core?.setOauthApps(
            googleClientId: googleId, googleClientSecret: googleSecret,
            microsoftClientId: microsoftId)
    }

    func send(_ message: OutgoingMessage) async throws {
        guard let core else { return }
        _ = try await core.send(message: message)
    }

    func oauthApps() async -> OAuthApps? {
        try? await core?.oauthApps()
    }

    func microsoftAppConfigured() async -> Bool {
        guard let apps = await oauthApps() else { return false }
        return !apps.microsoftClientId.isEmpty
    }

    func syncNow() {
        guard let core else { return }
        Task {
            do { try await core.syncNow(accountId: nil) } catch { errorMessage = error.userMessage }
        }
    }

    // MARK: Message list

    /// Reload from the top. `reset` clears the list first (a new mailbox);
    /// otherwise the current rows stay until the fresh page arrives.
    func reloadList(reset: Bool) {
        guard let core, let mailbox else { return }
        listGeneration += 1
        let generation = listGeneration
        if reset {
            rows = []
            next = nil
            hasMore = false
        }
        // Keep as many rows as are on screen, up to the core's page limit.
        let limit = max(Self.pageSize, min(UInt32(rows.count), 200))
        // Whether the fresh page spans every row on screen, so a selected
        // thread missing from it is really gone.
        let spansScreen = rows.count <= Int(limit)
        loadingList = true
        Task {
            defer { if generation == listGeneration { loadingList = false } }
            do {
                let page = try await core.listMessages(mailbox: mailbox, cursor: nil, limit: limit)
                guard generation == listGeneration else { return }
                rows = page.rows
                next = page.next
                hasMore = page.next != nil
                if spansScreen, let thread = selectedThread, !rows.contains(where: { $0.threadId == thread }) {
                    selectedThread = nil
                }
            } catch {
                guard generation == listGeneration else { return }
                errorMessage = error.userMessage
            }
        }
    }

    func loadMore() {
        guard let core, let mailbox, let cursor = next, !loadingList else { return }
        let generation = listGeneration
        loadingList = true
        Task {
            defer { if generation == listGeneration { loadingList = false } }
            do {
                let page = try await core.listMessages(
                    mailbox: mailbox, cursor: cursor, limit: Self.pageSize)
                guard generation == listGeneration else { return }
                let seen = Set(rows.map(\.threadId))
                rows += page.rows.filter { !seen.contains($0.threadId) }
                next = page.next
                hasMore = page.next != nil
            } catch {
                errorMessage = error.userMessage
            }
        }
    }

    // MARK: Reader

    private func loadBody() {
        bodyTask?.cancel()
        guard let core, let thread = selectedThread else {
            body = nil
            return
        }
        if body?.threadId != thread { body = nil }
        bodyTask = Task {
            do {
                let loaded = try await core.fetchMessage(threadId: thread)
                guard !Task.isCancelled, selectedThread == thread else { return }
                if loaded != body { body = loaded }
            } catch HermesError.Core(code: "not_found", message: _) {
                // The thread went away (moved or deleted on the server).
                guard !Task.isCancelled, selectedThread == thread else { return }
                selectedThread = nil
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.userMessage
            }
        }
    }

    func inlineImage(messageId: Int64, contentId: String) async -> InlineImage? {
        try? await core?.inlineImage(messageId: messageId, contentId: contentId)
    }

    // MARK: Events

    private func handle(_ event: HermesEvent) {
        switch event {
        case .mailChanged(let threadIds), .newMail(_, let threadIds):
            scheduleRefresh(touching: threadIds)
        case .accountState(let accountId, let state, let error):
            if let index = accounts.firstIndex(where: { $0.id == accountId }) {
                accounts[index].syncState = state
                accounts[index].syncError = error
            }
            if state == "idle" {
                Task { await reloadAccounts() }
            }
        case .syncProgress(let accountId, let folder, let phase, let done, let total):
            let email = accounts.first { $0.id == accountId }?.email ?? "account"
            syncNote = total > 0
                ? "\(email): \(phase) \(folder) \(done)/\(total)"
                : "\(email): \(phase) \(folder)"
            if total > 0, done >= total { syncNote = nil }
        case .sendState(_, let state, let error):
            if let error { errorMessage = "Send \(state): \(error)" }
        case .network:
            break
        }
    }

    /// Mail events arrive in bursts during sync; refresh at most twice a second.
    private func scheduleRefresh(touching threadIds: [Int64]) {
        if let thread = selectedThread, threadIds.isEmpty || threadIds.contains(thread) {
            loadBody()
        }
        guard refreshTask == nil else { return }
        refreshTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            refreshTask = nil
            reloadList(reset: false)
            await reloadAccounts()
        }
    }
}
