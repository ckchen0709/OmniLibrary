import SwiftUI
import WebKit

// A single persistent WebKit store shares the normal website login with the reader.
@MainActor
final class PageLoader: NSObject, ObservableObject, WKNavigationDelegate {
    let webView: WKWebView
    private var continuation: CheckedContinuation<Void, Error>?
    private var timeoutTask: Task<Void, Never>?
    private var currentNavigation: WKNavigation?

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.navigationDelegate = self
    }

    func load(_ url: URL, refresh: Bool = false) async throws {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation?.resume(throwing: CancellationError())
            self.timeoutTask?.cancel()
            self.continuation = continuation
            self.currentNavigation = self.webView.load(URLRequest(url: url, cachePolicy: refresh ? .reloadIgnoringLocalCacheData : .useProtocolCachePolicy))
            self.timeoutTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled else { return }
                self?.finish(URLError(.timedOut))
            }
        }
    }
    private func finish(_ error: Error? = nil) {
        timeoutTask?.cancel(); timeoutTask = nil
        guard let continuation else { return }
        self.continuation = nil; currentNavigation = nil
        if let error { continuation.resume(throwing: error) } else { continuation.resume() }
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { if navigation === currentNavigation { finish() } }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { if navigation === currentNavigation { finish(error) } }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { if navigation === currentNavigation { finish(error) } }

    func extract<T: Decodable>(_ script: String, as: T.Type) async throws -> T {
        let value = try await webView.evaluateJavaScript(script)
        guard let json = value as? String, let data = json.data(using: .utf8) else { throw ReaderError.missingContent }
        return try JSONDecoder().decode(T.self, from: data)
    }
}
