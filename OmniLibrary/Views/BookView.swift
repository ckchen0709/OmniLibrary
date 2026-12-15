import SwiftUI

struct BookView: View {
    let book: Book
    @ObservedObject var store: Store
    var body: some View {
        Group {
            if store.loading && store.chapters.isEmpty { ProgressView("Loading chapters…") }
            else if store.chapters.isEmpty { ContentUnavailableView("Unable to load chapters", systemImage: "book.closed", description: Text(store.error ?? "Please try again later.")) }
            else { List(store.chapters) { chapter in NavigationLink(chapter.title) { ReaderView(chapter: chapter, chapters: store.chapters, store: store) } } }
        }.navigationTitle(book.title).navigationBarTitleDisplayMode(.inline)
            .task(id: book.id) { await store.openBook(book) }
    }
}
