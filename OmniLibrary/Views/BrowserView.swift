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
