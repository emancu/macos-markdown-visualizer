import SwiftUI
import WebKit

struct MarkdownWebView: NSViewRepresentable {
    let markdown: String
    let theme: String
    let showRaw: Bool
    let onCheckboxToggle: (Int, Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCheckboxToggle: onCheckboxToggle)
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.preferences.setValue(true, forKey: "developerExtrasEnabled")

        // Allow loading external resources (needed for Mermaid CDN)
        config.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")
        config.setValue(true, forKey: "allowUniversalAccessFromFileURLs")

        // Add message handler for checkbox toggles
        config.userContentController.add(context.coordinator, name: "checkboxToggle")

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        webView.navigationDelegate = context.coordinator

        // Store weak reference to userContentController for cleanup
        context.coordinator.userContentController = config.userContentController

        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        let html = showRaw
            ? MarkdownRenderer.renderRawToHTML(markdown, theme: theme)
            : MarkdownRenderer.renderToHTML(markdown, theme: theme)

        // Only reload if content actually changed
        guard html != context.coordinator.lastLoadedHTML else { return }
        context.coordinator.lastLoadedHTML = html

        // Use https baseURL to allow loading CDN resources
        webView.loadHTMLString(html, baseURL: URL(string: "https://localhost/"))
    }

    static func dismantleNSView(_ nsView: WKWebView, coordinator: Coordinator) {
        // Critical: Remove message handler before view is deallocated
        coordinator.cleanup()
        nsView.navigationDelegate = nil
        nsView.stopLoading()
    }

    class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        let onCheckboxToggle: (Int, Bool) -> Void
        weak var userContentController: WKUserContentController?
        private var isCleanedUp = false
        var lastLoadedHTML: String?

        init(onCheckboxToggle: @escaping (Int, Bool) -> Void) {
            self.onCheckboxToggle = onCheckboxToggle
            super.init()
        }

        func cleanup() {
            guard !isCleanedUp else { return }
            isCleanedUp = true

            // Remove script message handler to break retain cycle
            userContentController?.removeScriptMessageHandler(forName: "checkboxToggle")
            userContentController = nil
        }

        deinit {
            cleanup()
        }

        // Handle checkbox toggle messages from JavaScript
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard !isCleanedUp else { return }

            guard message.name == "checkboxToggle",
                  let body = message.body as? [String: Any],
                  let line = body["line"] as? Int,
                  let checked = body["checked"] as? Bool else { return }

            onCheckboxToggle(line, checked)
        }

        // Handle link clicks - open in default browser
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }
    }
}
