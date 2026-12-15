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
    var body: some View {
        NavigationStack {
            Group {
                if store.loading && store.books.isEmpty { ProgressView("Loading books…") }
                else if store.books.isEmpty { ContentUnavailableView("No books found", systemImage: "books.vertical", description: Text(store.error ?? "Reload or sign in to the website.")) }
                else {
                    List(store.books) { book in
                        NavigationLink(value: book) {
                            HStack(spacing: 12) {
                                AsyncImage(url: URL(string: book.cover)) { image in image.resizable().scaledToFill() } placeholder: { Color.secondary.opacity(0.15) }
                                    .frame(width: 58, height: 78).clipped().clipShape(RoundedRectangle(cornerRadius: 5))
                                VStack(alignment: .leading, spacing: 6) { Text(book.title).font(.headline); Text(book.author).font(.caption).foregroundStyle(.secondary) }
                            }.padding(.vertical, 3)
                        }
                    }
                }
            }
            .navigationTitle(store.selectedRule.name)
            .searchable(text: $ui.query, prompt: "Search by title or author")
            .onSubmit(of: .search) { Task { await store.list(ui.query) } }
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Website Sources") { ui.showRules = true } }; ToolbarItemGroup(placement: .topBarTrailing) { Button { ui.showBrowser = true } label: { Image(systemName: "globe") }; Button { ui.showLogin = true } label: { Image(systemName: "person.crop.circle") }; Button { Task { await store.list(ui.query) } } label: { Image(systemName: "arrow.clockwise") } } }
            .navigationDestination(for: Book.self) { BookView(book: $0, store: store) }
            .sheet(isPresented: $ui.showLogin) { LoginView(url: store.selectedRule.indexURL) }
            .sheet(isPresented: $ui.showRules) { RuleListView(store: store) }
            .sheet(isPresented: $ui.showBrowser) { SiteBrowserView() }
            .task(id: store.selectedID) { await store.list() }
            .safeAreaInset(edge: .bottom) { if let error = store.error, !store.books.isEmpty { Text(error).font(.caption).foregroundStyle(.red).padding(8) } }
        }
    }
}
