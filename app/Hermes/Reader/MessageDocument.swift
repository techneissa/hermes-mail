import Foundation

/// The HTML page the reader loads for one message. The page carries its own
/// Content-Security-Policy as a second fence behind the WebKit rule list: no
/// script ever, and remote images, styles and fonts only when the reader
/// allows remote content for this message.
enum MessageDocument {
    static func html(for message: MessageBody, allowRemote: Bool) -> String {
        let remote = allowRemote ? " https: http:" : ""
        let csp = [
            "default-src 'none'",
            "img-src cid: data:\(remote)",
            "style-src 'unsafe-inline'\(remote)",
            "font-src data:\(remote)",
            "media-src cid: data:\(remote)",
        ].joined(separator: "; ")
        let content: String
        let scheme: String
        if let html = message.html, !html.isEmpty {
            content = html
            scheme = "light"
        } else {
            content = "<pre class=\"hermes-text\">\(escape(message.text ?? ""))</pre>"
            scheme = "light dark"
        }
        return """
        <!doctype html><html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="\(csp)">
        <meta http-equiv="x-dns-prefetch-control" content="off">
        <meta name="referrer" content="no-referrer">
        <meta name="color-scheme" content="\(scheme)">
        <style>
        html { background: Canvas; color: CanvasText; }
        body { margin: 20px 24px; font: 14px -apple-system, system-ui, sans-serif;
               overflow-wrap: anywhere; }
        img { max-width: 100%; height: auto; }
        pre.hermes-text { white-space: pre-wrap; font: 14px -apple-system, system-ui, sans-serif; margin: 0; }
        </style></head><body>\(content)</body></html>
        """
    }

    /// True when the message asks for anything over the network.
    static func hasRemoteContent(_ message: MessageBody) -> Bool {
        guard let html = message.html?.lowercased() else { return false }
        return html.contains("src=\"http") || html.contains("src='http")
            || html.contains("src=http") || html.contains("url(http")
            || html.contains("url('http") || html.contains("url(\"http")
            || html.contains("srcset=") || html.contains("background=\"http")
            || html.contains("@import") || html.contains("rel=\"stylesheet\"")
    }

    static func escape(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for character in text {
            switch character {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            default: out.append(character)
            }
        }
        return out
    }
}
