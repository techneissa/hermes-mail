import SwiftUI
import WebKit

/// A locked-down WebKit view for one message: JavaScript off, a fresh
/// non-persistent data store, every network load blocked by a content rule
/// list unless the user allows remote content for this message, `cid:`
/// images served from the core's cache, and no navigation inside the view
/// (links open in the default browser).
struct MessageWebView: NSViewRepresentable {
    let message: MessageBody
    let allowRemote: Bool
    let fetchImage: @MainActor (Int64, String) async -> InlineImage?

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.preferences.isElementFullscreenEnabled = false
        configuration.setURLSchemeHandler(context.coordinator.cid, forURLScheme: "cid")
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.allowsBackForwardNavigationGestures = false
        web.allowsLinkPreview = false
        return web
    }

    func updateNSView(_ web: WKWebView, context: Context) {
        context.coordinator.cid.fetch = fetchImage
        context.coordinator.show(message, allowRemote: allowRemote, in: web)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let cid = CidSchemeHandler()
        private var shown: (id: Int64, html: Int, remote: Bool)?
        private var generation = 0

        func show(_ message: MessageBody, allowRemote: Bool, in web: WKWebView) {
            let key = (id: message.messageId, html: (message.html ?? message.text ?? "").hashValue, remote: allowRemote)
            if let shown, shown == key { return }
            shown = key
            generation += 1
            let current = generation
            cid.messageId = message.messageId
            let page = MessageDocument.html(for: message, allowRemote: allowRemote)
            Task {
                // Fail closed: without the rule list nothing is loaded.
                guard let rules = await RemoteContentBlocker.rules() else { return }
                guard current == generation else { return }
                let controller = web.configuration.userContentController
                controller.removeAllContentRuleLists()
                if !allowRemote { controller.add(rules) }
                web.loadHTMLString(page, baseURL: nil)
            }
        }

        func webView(
            _ webView: WKWebView, decidePolicyFor action: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            guard let url = action.request.url else { return .cancel }
            if action.navigationType == .linkActivated {
                Self.openOutside(url)
                return .cancel
            }
            // Our own document (loadHTMLString) and srcdoc frames.
            return url.scheme == "about" ? .allow : .cancel
        }

        func webView(
            _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
            for action: WKNavigationAction, windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let url = action.request.url { Self.openOutside(url) }
            return nil
        }

        private static func openOutside(_ url: URL) {
            guard let scheme = url.scheme?.lowercased(), ["http", "https", "mailto"].contains(scheme) else { return }
            NSWorkspace.shared.open(url)
        }
    }
}

/// Serves `cid:` images for the message on screen from the core's cache.
@MainActor
final class CidSchemeHandler: NSObject, WKURLSchemeHandler {
    var messageId: Int64?
    var fetch: (@MainActor (Int64, String) async -> InlineImage?)?
    private var running = Set<ObjectIdentifier>()

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        let key = ObjectIdentifier(task)
        guard let url = task.request.url, let messageId, let fetch else {
            task.didFailWithError(URLError(.resourceUnavailable))
            return
        }
        let raw = String(url.absoluteString.dropFirst("cid:".count))
        let contentId = raw.removingPercentEncoding ?? raw
        running.insert(key)
        Task {
            let image = await fetch(messageId, contentId)
            guard running.remove(key) != nil else { return }
            guard let image else {
                task.didFailWithError(URLError(.fileDoesNotExist))
                return
            }
            task.didReceive(URLResponse(
                url: url, mimeType: image.mimeType,
                expectedContentLength: image.data.count, textEncodingName: nil))
            task.didReceive(image.data)
            task.didFinish()
        }
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {
        running.remove(ObjectIdentifier(task))
    }
}

/// One compiled WebKit rule list: block every load except our own document,
/// inline `data:` and `cid:` images.
@MainActor
enum RemoteContentBlocker {
    private static var compiled: WKContentRuleList?

    private static let source = """
    [
      {"trigger": {"url-filter": ".*"}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "^about:"}, "action": {"type": "ignore-previous-rules"}},
      {"trigger": {"url-filter": "^data:"}, "action": {"type": "ignore-previous-rules"}},
      {"trigger": {"url-filter": "^cid:"}, "action": {"type": "ignore-previous-rules"}}
    ]
    """

    static func rules() async -> WKContentRuleList? {
        if let compiled { return compiled }
        let list = try? await WKContentRuleListStore.default()
            .compileContentRuleList(forIdentifier: "hermes-block-remote", encodedContentRuleList: source)
        compiled = list
        return list
    }
}
