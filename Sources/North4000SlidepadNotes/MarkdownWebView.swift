import SwiftUI
import WebKit
import AppKit

/// Builds a self-contained HTML page that renders markdown with marked and sanitises with DOMPurify.
enum MarkdownRenderer {
    static func html(markdown: String, dark: Bool, fontSize: Double) -> String {
        let text = dark ? "#EDEDF2" : "#1C1C22"
        let secondary = dark ? "rgba(237,237,242,0.65)" : "rgba(28,28,34,0.65)"
        let rule = dark ? "rgba(255,255,255,0.14)" : "rgba(0,0,0,0.12)"
        let codeBg = dark ? "rgba(255,255,255,0.08)" : "rgba(0,0,0,0.05)"
        let accent = dark ? "#8AB4FF" : "#2F6BFF"
        let json = jsString(markdown)

        return """
        <!doctype html>
        <html><head><meta charset="utf-8">
        <style>
        html, body { margin: 0; padding: 0; background: transparent; }
        body {
            font: \(fontSize)px/1.6 -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
            color: \(text); -webkit-font-smoothing: antialiased; overflow-wrap: anywhere;
        }
        article { padding: 2px 4px 16px; }
        h1, h2, h3, h4 { line-height: 1.25; margin: 1.1em 0 0.4em; font-weight: 700; }
        h1 { font-size: 1.6em; } h2 { font-size: 1.35em; } h3 { font-size: 1.15em; }
        p { margin: 0.5em 0; }
        a { color: \(accent); text-decoration: none; }
        code { font-family: ui-monospace, Menlo, monospace; font-size: 0.88em; background: \(codeBg); padding: 0.1em 0.35em; border-radius: 5px; }
        pre { background: \(codeBg); padding: 12px 14px; border-radius: 10px; overflow-x: auto; }
        pre code { background: none; padding: 0; }
        blockquote { margin: 0.6em 0; padding-left: 12px; border-left: 3px solid \(rule); color: \(secondary); }
        table { border-collapse: collapse; margin: 0.6em 0; width: 100%; }
        th, td { border: 1px solid \(rule); padding: 6px 8px; text-align: left; }
        img { max-width: 100%; border-radius: 8px; }
        hr { border: none; border-top: 1px solid \(rule); margin: 1em 0; }
        ul, ol { padding-left: 1.4em; }
        li input[type=checkbox] { margin-right: 6px; }
        </style></head>
        <body><article id="c"></article>
        <script>\(VendoredJS.marked)</script>
        <script>\(VendoredJS.purify)</script>
        <script>
        (function () {
            var src = \(json);
            var html = marked.parse(src, { gfm: true, breaks: true });
            document.getElementById('c').innerHTML = DOMPurify.sanitize(html);
        })();
        </script>
        </body></html>
        """
    }

    /// Encodes a Swift string as a JavaScript string literal, safe inside a <script> tag.
    static func jsString(_ s: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [s]),
              let wrapped = String(data: data, encoding: .utf8) else { return "\"\"" }
        let literal = String(wrapped.dropFirst().dropLast())
        return literal.replacingOccurrences(of: "</", with: "<\\/")
    }
}

/// Renders markdown in a WKWebView. Links open in the default browser.
struct MarkdownWebView: NSViewRepresentable {
    let markdown: String
    var dark: Bool
    var fontSize: Double

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let web = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        web.setValue(false, forKey: "drawsBackground")
        web.navigationDelegate = context.coordinator
        return web
    }

    func updateNSView(_ web: WKWebView, context: Context) {
        let html = MarkdownRenderer.html(markdown: markdown, dark: dark, fontSize: fontSize)
        guard html != context.coordinator.lastHTML else { return }
        context.coordinator.lastHTML = html
        web.loadHTMLString(html, baseURL: nil)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var lastHTML = ""

        func webView(_ webView: WKWebView,
                     decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if action.navigationType == .linkActivated, let url = action.request.url {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }
    }
}
