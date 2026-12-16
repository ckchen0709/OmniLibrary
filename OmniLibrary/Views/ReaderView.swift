import SwiftUI

struct ReaderView: View {
    let chapter: Chapter
    let chapters: [Chapter]
    @ObservedObject var store: Store
    @StateObject private var ui: ReaderState
    @AppStorage("fontSize") private var fontSize: Double = 20
    @AppStorage("chineseConversion") private var chineseConversion = "original"
    init(chapter: Chapter, chapters: [Chapter], store: Store) {
        self.chapter = chapter; self.chapters = chapters; self.store = store
        _ui = StateObject(wrappedValue: ReaderState(chapter))
    }
    var position: Int { chapters.firstIndex(of: ui.selected) ?? 0 }
    var body: some View {
        Group {
            if store.selectedRule.usesWebsiteReader {
                WebsiteComicReader(chapter: ui.selected, selector: store.selectedRule.websiteComicSelector ?? "", onPrevious: { moveWebsite(-1) }, onNext: { moveWebsite(1) }, hasPrevious: position > 0, hasNext: position + 1 < chapters.count).id(ui.selected.id)
            } else {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(ChineseScript.convert(store.chapterTitle, mode: chineseConversion)).font(.title2.bold()).id("top")
                    if store.loading && store.paragraphs.isEmpty && store.images.isEmpty { ProgressView("Loading content…") }
                    if let error = store.error { Text(error).foregroundStyle(.red) }
                    if store.selectedRule.contentType == .text { ForEach(Array(store.paragraphs.enumerated()), id: \.offset) { _, paragraph in Text(ChineseScript.convert(paragraph, mode: chineseConversion)).font(.system(size: fontSize)).lineSpacing(9).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) } }
                    else { ForEach(Array(store.images.enumerated()), id: \.offset) { _, url in AsyncImage(url: URL(string: url)) { image in image.resizable().scaledToFit() } placeholder: { ProgressView() }.frame(maxWidth: .infinity) } }
                    HStack { Button("Previous Chapter") { move(-1, proxy) }.disabled(position == 0 || store.loading); Spacer(); Button("Next Chapter") { move(1, proxy) }.disabled(position + 1 >= chapters.count || store.loading) }.padding(.top, 24)
                }.padding(22).frame(maxWidth: 760)
            }.refreshable { await store.openChapter(ui.selected, refresh: true) }
                .background(Color(uiColor: .systemBackground))
        }
        .navigationTitle("Read").navigationBarTitleDisplayMode(.inline)
        .toolbar { Menu { Button("Increase Text Size") { fontSize = min(fontSize + 2, 36) }; Button("Decrease Text Size") { fontSize = max(fontSize - 2, 14) } } label: { Image(systemName: "textformat.size") } }
        .task(id: ui.selected.id) { await store.openChapter(ui.selected) }
            }
        }
    }
    private func moveWebsite(_ offset: Int) {
        let next = position + offset
        guard chapters.indices.contains(next) else { return }
        ui.selected = chapters[next]
    }
    private func move(_ offset: Int, _ proxy: ScrollViewProxy) { let next = position + offset; guard chapters.indices.contains(next) else { return }; ui.selected = chapters[next]; proxy.scrollTo("top", anchor: .top) }
}

final class ComicWebsiteState: ObservableObject {
    @Published var loading = true
    @Published var error: String?
}

struct WebsiteComicReader: View {
    let chapter: Chapter
    let selector: String
    @StateObject private var state = ComicWebsiteState()
    @AppStorage("chineseConversion") private var chineseConversion = "original"
    let onPrevious: () -> Void
    let onNext: () -> Void
    let hasPrevious: Bool
    let hasNext: Bool

    var body: some View {
        VStack(spacing: 0) {
            if let url = URL(string: chapter.id), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil {
                ZStack {
                    ComicWebsiteView(url: url, selector: selector, state: state).id(url)
                        .opacity(state.loading || state.error != nil ? 0 : 1)
                    if state.loading { ProgressView("Loading comic…") }
                    else if let error = state.error {
                        ContentUnavailableView("Unable to Load Comic", systemImage: "exclamationmark.triangle", description: Text(error)).allowsHitTesting(false)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView("Invalid Chapter URL", systemImage: "exclamationmark.triangle")
            }
            HStack {
                Button("Previous Chapter", action: onPrevious).disabled(!hasPrevious)
                Spacer()
                Button("Next Chapter", action: onNext).disabled(!hasNext)
            }.padding().background(.bar)
        }
        .navigationTitle(ChineseScript.convert(chapter.title, mode: chineseConversion)).navigationBarTitleDisplayMode(.inline)
    }
}
