import ImageIO
import WebKit

@MainActor
final class MarkdownDiagrams {
    private struct Request: Hashable {
        let source: String
        let dark: Bool
    }

    var onChange: (() -> Void)?
    private var previews: [Request: MarkdownImages.State] = [:]

    func retainPreviews(for sources: Set<String>) {
        previews = previews.filter { sources.contains($0.key.source) }
    }

    func preview(for source: String, dark: Bool) -> MarkdownImages.State {
        guard !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, source.utf8.count <= 32_768 else { return .unavailable }
        let request = Request(source: source, dark: dark)
        if let preview = previews[request] { return preview }
        previews[request] = .loading

        Task { [weak self] in
            guard case .loading? = self?.previews[request] else { return }
            let image = await MermaidRenderer.shared.render(source, dark: dark)
            guard let self, case .loading? = self.previews[request] else { return }
            self.previews[request] = image.map(MarkdownImages.State.image) ?? .unavailable
            self.onChange?()
        }
        return .loading
    }
}

@MainActor
private final class MermaidRenderer: NSObject, WKNavigationDelegate {
    static let shared = MermaidRenderer()

    private var webView: WKWebView?
    private var loaded = false
    private var waiters: [CheckedContinuation<Bool, Never>] = []

    func render(_ source: String, dark: Bool) async -> CGImage? {
        guard await load(), let webView else { return nil }
        let result = try? await webView.callAsyncJavaScript(
            "return await focusWriteMermaid(source, dark)", arguments: ["source": source, "dark": dark],
            in: nil, contentWorld: .defaultClient
        )
        guard let encoded = result as? String, let data = Data(base64Encoded: encoded),
              let image = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(image, 0, nil)
    }

    private func load() async -> Bool {
        if loaded { return true }
        if webView == nil {
            guard let libraryURL = MarkdownResources.url("mermaid.min", extension: "js"),
                  let scriptURL = MarkdownResources.url("render-mermaid", extension: "js"),
                  let library = try? String(contentsOf: libraryURL, encoding: .utf8),
                  let script = try? String(contentsOf: scriptURL, encoding: .utf8) else { return false }
            let configuration = WKWebViewConfiguration()
            configuration.websiteDataStore = .nonPersistent()
            configuration.userContentController.addUserScript(WKUserScript(
                source: library + "\n" + script, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient
            ))
            let view = WKWebView(frame: .zero, configuration: configuration)
            view.navigationDelegate = self
            webView = view
            view.loadHTMLString("""
                <!doctype html><meta charset="utf-8">
                <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data: blob:; style-src 'unsafe-inline'">
                """, baseURL: nil)
        }
        return await withCheckedContinuation { waiters.append($0) }
    }

    private func completeLoading(_ ready: Bool) {
        loaded = ready
        if !ready { webView = nil }
        let pending = waiters
        waiters.removeAll()
        for waiter in pending { waiter.resume(returning: ready) }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { completeLoading(true) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) { completeLoading(false) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) { completeLoading(false) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { completeLoading(false) }
}
