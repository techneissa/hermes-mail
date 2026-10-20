import AppKit

/// Receives calls from the Rust core on its worker threads and hands them to
/// the main actor as an async stream.
final class CoreEvents: HostCallbacks {
    let stream: AsyncStream<HermesEvent>
    private let continuation: AsyncStream<HermesEvent>.Continuation

    init() {
        (stream, continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(512))
    }

    func onEvent(event: HermesEvent) {
        continuation.yield(event)
    }

    /// OAuth sign-in pages open in the default browser.
    func openUrl(url: String) -> Bool {
        guard let url = URL(string: url), url.scheme == "https" else { return false }
        DispatchQueue.main.async { NSWorkspace.shared.open(url) }
        return true
    }
}

extension Error {
    /// The core's message for a bridge error, else the system description.
    var userMessage: String {
        switch self as? HermesError {
        case .Core(_, let message)?: message
        case .Internal(let message)?: message
        case nil: localizedDescription
        }
    }
}
