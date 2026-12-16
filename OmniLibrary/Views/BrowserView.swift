import SwiftUI
import WebKit

struct LoginView: View {
    let url: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack { BrowserView(url: url).navigationTitle("Website Sign-In").navigationBarTitleDisplayMode(.inline).toolbar { Button("Done") { dismiss() } } }
    }
}
struct BrowserView: UIViewRepresentable {
    let url: String
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration(); config.websiteDataStore = .default()
        let view = WKWebView(frame: .zero, configuration: config)
        if let target = URL(string: url) { view.load(URLRequest(url: target)) }
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

final class BrowserState: ObservableObject {
    @Published var address = "https://"
    @Published var requestedURL: URL?
    @Published var error: String?
    func open() {
        let value = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let input = value.contains("://") ? value : "https://" + value
        guard let url = URL(string: input), ["https", "http"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else { error = "Enter a valid URL"; return }
        error = nil; requestedURL = url
    }
}
struct SiteBrowserView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var state = BrowserState()
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack { TextField("Enter website URL", text: $state.address).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL).onSubmit { state.open() }; Button("Go") { state.open() } }.padding()
                if let error = state.error { Text(error).foregroundStyle(.red).font(.caption) }
                if let url = state.requestedURL { GeneralBrowser(url: url).id(url) }
                else { ContentUnavailableView("Browse Websites", systemImage: "globe", description: Text("Enter a novel, manga, or news website URL")) }
            }.navigationTitle("Web Browser").navigationBarTitleDisplayMode(.inline).toolbar { Button("Done") { dismiss() } }
        }
    }
}
struct GeneralBrowser: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration(); config.websiteDataStore = .default()
        let view = WKWebView(frame: .zero, configuration: config); view.allowsBackForwardNavigationGestures = true; view.load(URLRequest(url: url)); return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

struct ComicWebsiteView: UIViewRepresentable {
    let url: URL
    let selector: String
    @ObservedObject var state: ComicWebsiteState
    func makeCoordinator() -> Coordinator { Coordinator(selector: selector, state: state) }
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        context.coordinator.webView = webView
        let refresh = UIRefreshControl()
        refresh.addTarget(context.coordinator, action: #selector(Coordinator.refresh(_:)), for: .valueChanged)
        webView.scrollView.refreshControl = refresh
        webView.scrollView.alwaysBounceVertical = true
        webView.load(URLRequest(url: url))
        return webView
    }
    func updateUIView(_ webView: WKWebView, context: Context) {}

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
        weak var webView: WKWebView?
        let selector: String
        let state: ComicWebsiteState
        private var generation = UUID()
        init(selector: String, state: ComicWebsiteState) { self.selector = selector; self.state = state }
        @objc func refresh(_ sender: UIRefreshControl) {
            guard let webView else { sender.endRefreshing(); return }
            state.loading = true; state.error = nil
            webView.reloadFromOrigin()
        }
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            generation = UUID(); state.loading = true; state.error = nil
        }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.scrollView.refreshControl?.endRefreshing()
            let current = generation
            guard !selector.isEmpty else {
                state.loading = false
                state.error = "Set a comic container selector in the website rule."
                return
            }
            Task {
                do {
                    let ready = try await webView.callAsyncJavaScript("""
                    return await new Promise(resolve => {
                        let observer, timer, style;
                        const finish = result => { observer?.disconnect(); document.removeEventListener('load', check, true); clearTimeout(timer); resolve(result); };
                        const check = () => {
                            try {
                                const pages = Array.from(document.querySelectorAll(selector));
                                if (!pages.length) return;
                                if (!style) {
                                    pages.forEach(page => {
                                        page.classList.add('omni-reader-page');
                                        for (let parent = page.parentElement; parent && parent !== document.body; parent = parent.parentElement) parent.classList.add('omni-reader-path');
                                    });
                                    style = document.createElement('style');
                                    style.textContent = 'html,body{height:auto!important;overflow-y:auto!important} body *:not(.omni-reader-path):not(.omni-reader-page):not(.omni-reader-page *){display:none!important} .omni-reader-path{width:100%!important;max-width:none!important;margin:0!important;padding:0!important} .omni-reader-page{width:100%!important;max-width:100%!important;margin:0 auto!important} .omni-reader-page canvas,.omni-reader-page img{max-width:100%!important;height:auto!important}';
                                    document.head.appendChild(style);
                                }
                                const visible = pages.some(page => Array.from(page.querySelectorAll('canvas,img')).some(element => {
                                    const rendered = getComputedStyle(element).display !== 'none' && getComputedStyle(element).visibility !== 'hidden';
                                    return rendered && (element.tagName === 'CANVAS' ? element.width > 0 && element.height > 0 : element.complete && element.naturalWidth > 0);
                                }));
                                if (visible) finish(true);
                            } catch (_) { finish(false); }
                        };
                        observer = new MutationObserver(check);
                        observer.observe(document.documentElement, {childList:true,subtree:true,attributes:true,attributeFilter:['class','style','src','width','height']});
                        document.addEventListener('load', check, true);
                        timer = setTimeout(() => finish(false), 15000);
                        check();
                    });
                    """, arguments: ["selector": selector], in: nil, contentWorld: .page) as? Bool ?? false
                    guard current == generation else { return }
                    state.loading = false
                    state.error = ready ? nil : "No rendered comic pages were found. Check the website sign-in or verification, then pull down to retry."
                } catch {
                    guard current == generation else { return }
                    state.loading = false; state.error = error.localizedDescription
                }
            }
        }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error, webView) }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error, webView) }
        private func failed(_ error: Error, _ webView: WKWebView) {
            guard (error as NSError).code != NSURLErrorCancelled else { return }
            generation = UUID(); webView.scrollView.refreshControl?.endRefreshing()
            state.loading = false; state.error = error.localizedDescription
        }
    }
}
