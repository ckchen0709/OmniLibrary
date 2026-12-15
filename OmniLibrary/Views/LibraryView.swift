import SwiftUI

final class LibraryState: ObservableObject {
    @Published var query = ""
    @Published var showLogin = false
    @Published var showBrowser = false
    @Published var showRules = false
}

final class ReaderState: ObservableObject {
    @Published var selected: Chapter
    init(_ selected: Chapter) { self.selected = selected }
}

struct LibraryView: View {
    @StateObject private var store = Store()
    @StateObject private var ui = LibraryState()
    @AppStorage("chineseConversion") private var chineseConversion = "original"
    @AppStorage("appearance") private var appearance = "system"
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                pageTabs
                List(store.books) { book in
                    NavigationLink(value: book) {
                        HStack(spacing: 12) {
                            AsyncImage(url: URL(string: book.cover)) { image in image.resizable().scaledToFill() } placeholder: { Color.secondary.opacity(0.15) }
                                .frame(width: 58, height: 78).clipped().clipShape(RoundedRectangle(cornerRadius: 5))
                            VStack(alignment: .leading, spacing: 6) {
                                Text(ChineseScript.convert(book.title, mode: chineseConversion)).font(.headline)
                                Text(ChineseScript.convert(book.author, mode: chineseConversion)).font(.caption).foregroundStyle(.secondary)
                            }
                        }.padding(.vertical, 3)
                    }
                }
                .overlay {
                    if store.books.isEmpty {
                        if store.loading { ProgressView("Loading books…").allowsHitTesting(false) }
                        else { ContentUnavailableView("No books found", systemImage: "books.vertical", description: Text(store.error ?? "Pull down to refresh or sign in to the website.")).allowsHitTesting(false) }
                    }
                }
                .refreshable { await store.list(ui.query, refresh: true) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle(ChineseScript.convert(store.selectedRule.name, mode: chineseConversion))
            .searchable(text: $ui.query, prompt: "Search by title or author")
            .onSubmit(of: .search) { Task { await store.list(ui.query) } }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Website Sources") { ui.showRules = true } }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Sign In") { ui.showLogin = true }
                    Menu {
                        Picker("Chinese Script", selection: $chineseConversion) {
                            Text("Original").tag("original")
                            Text("Traditional Chinese").tag("traditional")
                            Text("Simplified Chinese").tag("simplified")
                        }
                        Picker("Appearance", selection: $appearance) {
                            Text("System").tag("system")
                            Text("Light").tag("light")
                            Text("Dark").tag("dark")
                        }
                        Button("Browse Website", systemImage: "globe") { ui.showBrowser = true }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .navigationDestination(for: Book.self) { BookView(book: $0, store: store) }
            .sheet(isPresented: $ui.showLogin) { LoginView(url: store.selectedRule.resolvedURL(store.selectedRule.indexURL)?.absoluteString ?? "") }
            .sheet(isPresented: $ui.showRules) { RuleListView(store: store) }
            .sheet(isPresented: $ui.showBrowser) { SiteBrowserView() }
            .task(id: store.selectedID) { await store.list() }
            .safeAreaInset(edge: .bottom) { if let error = store.error, !store.books.isEmpty { Text(error).font(.caption).foregroundStyle(.red).padding(8) } }
        }
    }
    @ViewBuilder private var pageTabs: some View {
        if let pages = store.selectedRule.pages, !pages.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(pages) { page in
                        let selected = (store.selectedPageID ?? pages.first?.id) == page.id
                        Button {
                            guard !selected || !ui.query.isEmpty else { return }
                            store.selectedPageID = page.id
                            ui.query = ""
                            store.books = []
                            Task { await store.list() }
                        } label: {
                            Text(ChineseScript.convert(page.name, mode: chineseConversion))
                                .font(.subheadline.weight(selected ? .semibold : .regular))
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(selected ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.10), in: Capsule())
                        }.buttonStyle(.plain)
                    }
                }.padding(.horizontal).padding(.vertical, 8)
            }
            .fixedSize(horizontal: false, vertical: true)
            .background(.bar)
        }
    }

}
