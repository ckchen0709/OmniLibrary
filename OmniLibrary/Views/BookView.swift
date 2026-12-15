import SwiftUI

final class BookDetailState: ObservableObject {
    @Published var selectedTab = "details"
}

struct BookView: View {
    let book: Book
    @ObservedObject var store: Store
    @StateObject private var ui = BookDetailState()
    @AppStorage("chineseConversion") private var chineseConversion = "original"

    private func converted(_ text: String) -> String { ChineseScript.convert(text, mode: chineseConversion) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top, spacing: 16) {
                    AsyncImage(url: URL(string: store.detailCover)) { image in
                        image.resizable().scaledToFill()
                    } placeholder: { Color.secondary.opacity(0.15) }
                    .frame(width: 110, height: 150).clipped().clipShape(RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 10) {
                        Text(converted(store.detailTitle.isEmpty ? book.title : store.detailTitle)).font(.title2.bold())
                        let author = store.detailAuthor.isEmpty ? book.author : store.detailAuthor
                        if !author.isEmpty { Text(converted(author)).foregroundStyle(.secondary) }
                    }
                    Spacer(minLength: 0)
                }
                if store.loading && store.chapters.isEmpty { ProgressView("Loading book details…") }
                if let error = store.error {
                    Text(error).foregroundStyle(.red)
                    Text("Pull down to refresh.").foregroundStyle(.secondary)
                }
                if !store.loading && store.error == nil && store.chapters.isEmpty {
                    Text("No chapters found.").foregroundStyle(.secondary)
                }
                if !store.chapters.isEmpty {
                    NavigationLink {
                        ChapterListView(book: book, store: store)
                    } label: {
                        HStack { Label("Chapters", systemImage: "list.bullet"); Spacer(); Text("\(store.chapters.count)").foregroundStyle(.secondary); Image(systemName: "chevron.right").foregroundStyle(.tertiary) }
                    }.buttonStyle(.bordered).controlSize(.large)
                }
                Picker("Book Information", selection: $ui.selectedTab) {
                    Text("Details").tag("details")
                    Text("Comments").tag("comments")
                }.pickerStyle(.segmented)
                if ui.selectedTab == "details" {
                    if !store.detailDescription.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Description").font(.headline)
                            Text(converted(store.detailDescription)).textSelection(.enabled)
                        }
                    }
                    if !store.detailTags.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Tags").font(.headline)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack { ForEach(Array(store.detailTags.enumerated()), id: \.offset) { _, tag in
                                    Text(converted(tag)).font(.caption).padding(.horizontal, 10).padding(.vertical, 6).background(.quaternary, in: Capsule())
                                } }
                            }
                        }
                    }
                } else {
                    if store.detailComments.isEmpty {
                        Text("No comments available.").foregroundStyle(.secondary)
                    } else {
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(Array(store.detailComments.enumerated()), id: \.offset) { _, comment in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(converted(comment.author.isEmpty ? "Anonymous" : comment.author)).font(.subheadline.bold())
                                        Spacer()
                                        if !comment.rating.isEmpty { Text(comment.rating).font(.caption).foregroundStyle(.secondary) }
                                        Text(converted(comment.time)).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Text(converted(comment.text)).textSelection(.enabled)
                                }
                                Divider()
                            }
                        }
                        Text("Only comments loaded on the detail page are shown.").font(.caption).foregroundStyle(.secondary)
                    }
                }

            }.padding().frame(maxWidth: 760, alignment: .leading)
        }
        .refreshable { await store.openBook(book, refresh: true) }
        .navigationTitle("Details").navigationBarTitleDisplayMode(.inline)
        .task(id: book.id) { await store.openBook(book) }
    }
}

struct ChapterListView: View {
    let book: Book
    @ObservedObject var store: Store
    @AppStorage("chineseConversion") private var chineseConversion = "original"
    @AppStorage("chapterDescending") private var chapterDescending = false
    private var displayedChapters: [Chapter] {
        chapterDescending ? Array(store.chapters.reversed()) : store.chapters
    }
    var body: some View {
        List(displayedChapters) { chapter in
            NavigationLink(ChineseScript.convert(chapter.title, mode: chineseConversion)) {
                ReaderView(chapter: chapter, chapters: store.chapters, store: store)
            }
        }
        .refreshable { await store.openBook(book, refresh: true) }
        .safeAreaInset(edge: .bottom) { if let error = store.error { Text(error).font(.caption).foregroundStyle(.red).padding(8) } }
        .navigationTitle(ChineseScript.convert(book.title, mode: chineseConversion))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    chapterDescending.toggle()
                } label: {
                    Image(systemName: chapterDescending ? "arrow.down" : "arrow.up")
                }
                .accessibilityLabel("Chapter order")
                .accessibilityValue(chapterDescending ? "Reverse website order" : "Website order")
                .accessibilityHint("Double-tap to reverse the chapter order")
            }
        }
    }
}
