import SwiftUI
import WebKit

// A single persistent WebKit store shares the normal website login with the reader.
@MainActor
final class PageLoader: NSObject, ObservableObject, WKNavigationDelegate {
    let webView: WKWebView
    private var continuation: CheckedContinuation<Void, Error>?
    private var timeoutTask: Task<Void, Never>?
    private var currentNavigation: WKNavigation?
    private(set) var mainFrameStatusCode: Int?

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
            self.mainFrameStatusCode = nil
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
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if navigationResponse.isForMainFrame { mainFrameStatusCode = (navigationResponse.response as? HTTPURLResponse)?.statusCode }
        decisionHandler(.allow)
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { if navigation === currentNavigation { finish() } }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { if navigation === currentNavigation { finish(error) } }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { if navigation === currentNavigation { finish(error) } }

    func waitForElement(_ selector: String, timeoutMilliseconds: Int = 8000) async {
        guard !selector.isEmpty else { return }
        _ = try? await webView.callAsyncJavaScript("""
        return await new Promise(resolve => {
            let observer, timer;
            const finish = value => { observer?.disconnect(); clearTimeout(timer); resolve(value); };
            const check = () => {
                try { if (document.querySelector(selector)) finish(true); }
                catch (_) { finish(false); }
            };
            observer = new MutationObserver(check);
            observer.observe(document.documentElement, { childList: true, subtree: true });
            timer = setTimeout(() => finish(false), timeout);
            check();
        });
        """, arguments: ["selector": selector, "timeout": timeoutMilliseconds], in: nil, contentWorld: .page)
    }

    func waitForListItems(item: String, title: String, link: String, timeoutMilliseconds: Int = 8000) async {
        _ = try? await webView.callAsyncJavaScript("""
        return await new Promise(resolve => {
            let observer, timer;
            const finish = value => { observer?.disconnect(); clearTimeout(timer); resolve(value); };
            const check = () => {
                try {
                    const get = (element, selector) => selector === 'this' ? element : element.querySelector(selector);
                    const ready = Array.from(document.querySelectorAll(item)).some(element => {
                        const titleElement = get(element, title), linkElement = get(element, link);
                        return titleElement?.textContent.trim() && linkElement?.href;
                    });
                    if (ready) finish(true);
                } catch (_) { finish(false); }
            };
            observer = new MutationObserver(check);
            observer.observe(document.documentElement, { childList: true, subtree: true, attributes: true });
            timer = setTimeout(() => finish(false), timeout);
            check();
        });
        """, arguments: ["item": item, "title": title, "link": link, "timeout": timeoutMilliseconds], in: nil, contentWorld: .page)
    }

    func extract<T: Decodable>(_ script: String, as: T.Type) async throws -> T {
        let value = try await webView.evaluateJavaScript(script)
        guard let json = value as? String, let data = json.data(using: .utf8) else { throw ReaderError.missingContent }
        return try JSONDecoder().decode(T.self, from: data)
    }
}
