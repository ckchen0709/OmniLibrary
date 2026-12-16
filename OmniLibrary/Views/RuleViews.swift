import SwiftUI
import UniformTypeIdentifiers

final class RuleEditorState: ObservableObject {
    @Published var rule: SiteRule
    init(_ rule: SiteRule) {
        var editable = rule
        if editable.pages == nil { editable.pages = [] }
        self.rule = editable
    }
}
final class RuleListState: ObservableObject {
    @Published var editing: SiteRule?
    @Published var importing = false
    @Published var importError: String?
}
struct RuleListView: View {
    @ObservedObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @StateObject private var ui = RuleListState()
    @AppStorage("chineseConversion") private var chineseConversion = "original"
    var body: some View {
        NavigationStack {
            List {
                ForEach(store.rules) { rule in
                    HStack {
                        Button { store.select(rule.id); dismiss() } label: {
                            HStack { VStack(alignment: .leading) { Text(ChineseScript.convert(rule.name, mode: chineseConversion)); Text(rule.resolvedURL(rule.indexURL)?.host ?? rule.domain ?? rule.indexURL).font(.caption).foregroundStyle(.secondary).lineLimit(1) }; Spacer(); if store.selectedID == rule.id { Image(systemName: "checkmark") } }
                        }.buttonStyle(.plain)
                        Button { ui.editing = rule } label: { Image(systemName: "slider.horizontal.3") }.buttonStyle(.borderless).accessibilityLabel("Edit \(ChineseScript.convert(rule.name, mode: chineseConversion))")
                    }
                }.onDelete { offsets in
                    let ids = offsets.map { store.rules[$0].id }
                    for id in ids { store.remove(id) }
                }
                if store.rules.count == 1 { Text("Keep at least one source. Swipe left to delete other sources.") .font(.caption).foregroundStyle(.secondary) }
            }
            .navigationTitle("Website Sources")
            .alert("Rule Storage Error", isPresented: Binding(get: { store.storageError != nil }, set: { if !$0 { store.storageError = nil } })) { Button("OK") { store.storageError = nil } } message: { Text(store.storageError ?? "") }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }; ToolbarItem(placement: .primaryAction) { Menu { Button("Add Rule") { ui.editing = .blank() }; Button("Import site rule JSON") { ui.importing = true } } label: { Image(systemName: "plus") } } }
            .sheet(item: $ui.editing) { rule in RuleEditorView(rule: rule, store: store) }
            .fileImporter(isPresented: $ui.importing, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    let rule = try SiteRuleImporter.convert(Data(contentsOf: url))
                    ui.editing = rule
                } catch { ui.importError = error.localizedDescription }
            }
            .alert("Import Rule", isPresented: Binding(get: { ui.importError != nil }, set: { if !$0 { ui.importError = nil } })) { Button("OK") { ui.importError = nil } } message: { Text(ui.importError ?? "") }
        }
    }
}
struct RuleEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: Store
    @StateObject private var ui: RuleEditorState
    init(rule: SiteRule, store: Store) { self.store = store; _ui = StateObject(wrappedValue: RuleEditorState(rule)) }
    var body: some View {
        NavigationStack {
            Form {
                Section("Source") {
                    explainedField("Name", $ui.rule.name, "A label shown in the source list.", example: "Example: My Novels")
                    explainedField("Domain (required)", Binding(get: { ui.rule.domain ?? "" }, set: { ui.rule.domain = $0.isEmpty ? nil : $0 }), "The required website origin used to resolve relative paths.", example: "Example: https://example.com")
                    explainedField("List URL or path", $ui.rule.indexURL, "The source's default page containing books or articles.", example: "Example: /novel/list")
                    explainedField("Search URL (optional)", $ui.rule.searchURL, "Use {keyword} where the search term should be inserted.", example: "Example: /novel/list?keyword={keyword}")
                    Picker("Content Type", selection: $ui.rule.contentType) { ForEach(SiteRule.ContentType.allCases) { Text($0.label).tag($0) } }
                    if ui.rule.contentType == .images {
                        Picker("Image Reader", selection: Binding(get: { ui.rule.imageReaderMode ?? .native }, set: { ui.rule.imageReaderMode = $0 })) {
                            ForEach(SiteRule.ImageReaderMode.allCases) { Text($0.label).tag($0) }
                        }
                        Text("Website Reader uses the site's own rendering and shared sign-in session.").font(.caption).foregroundStyle(.secondary)
                        if ui.rule.usesWebsiteReader {
                            explainedField("Comic Container Selector", optionalBinding(\.websiteComicSelector), "Selects each comic page to show without the rest of the website.", example: "Example: .comic-page")
                        }
                    }
                    Text("Text reads paragraphs; Images displays chapter images.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Pages") {
                    if let pages = ui.rule.pages {
                        ForEach(Array(pages.enumerated()), id: \.element.id) { index, _ in
                            VStack(alignment: .leading, spacing: 8) {
                                explainedField("Page Name", pageBinding(index, keyPath: \.name), "The tab label.", example: "Example: Most Viewed")
                                explainedField("Page URL or path", pageBinding(index, keyPath: \.url), "The list page loaded when this tab is selected.", example: "Example: /novel/list?sort=3")
                            }
                        }.onDelete { offsets in ui.rule.pages?.remove(atOffsets: offsets) }
                    }
                    Button("Add Page") { ui.rule.pages?.append(SitePage(name: "", url: "https://")) }
                    Text("Pages share the list selectors below. Swipe left on a page to delete it. With no pages, the default list URL is used.").font(.caption).foregroundStyle(.secondary)
                }
                Section("List CSS Selectors") {
                    explainedField("Item", $ui.rule.itemSelector, "Selects each book or article on a list page.", example: "Example: .book-card")
                    explainedField("Title", $ui.rule.titleSelector, "Selects the title inside each item.", example: "Example: .title")
                    explainedField("Link", $ui.rule.linkSelector, "Selects the link to the detail page inside each item. Use this when the item itself is a link.", example: "Example: a or this")
                    explainedField("Cover (optional)", $ui.rule.coverSelector, "Selects the cover image inside each item.", example: "Example: img")
                    explainedField("Author (optional)", $ui.rule.authorSelector, "Selects the author inside each item.", example: "Example: .author")
                }
                Section("Detail Page CSS Selectors (Optional)") {
                    explainedField("Title", optionalBinding(\.detailTitleSelector), "Selects the book title on its detail page. Falls back to the list title.", example: "Example: h1")
                    explainedField("Cover", optionalBinding(\.detailCoverSelector), "Selects the detail-page cover image. Falls back to the list cover.", example: "Example: .cover img")
                    explainedField("Author", optionalBinding(\.detailAuthorSelector), "Selects the author on the detail page. Falls back to the list author.", example: "Example: .author")
                    explainedField("Description", optionalBinding(\.detailDescriptionSelector), "Selects the book summary on the detail page.", example: "Example: .description")
                }
                Section("Tags and Comments CSS Selectors (Optional)") {
                    explainedField("Tags", detailBinding(\.tagSelector), "Selects each tag on the detail page.", example: "Example: .tags a")
                    explainedField("Tag Exclusions (optional)", detailBinding(\.tagExcludeSelector), "Removes matching nested elements, such as tag counts, from tag names.", example: "Example: em")
                    explainedField("Comment Item", detailBinding(\.commentItemSelector), "Selects each comment on the detail page.", example: "Example: .comments > .comment")
                    explainedField("Comment Author", detailBinding(\.commentAuthorSelector), "Selects the author within each comment.", example: "Example: .author")
                    explainedField("Comment Text", detailBinding(\.commentTextSelector), "Selects the text within each comment.", example: "Example: .body")
                    explainedField("Comment Time", detailBinding(\.commentTimeSelector), "Selects the time within each comment.", example: "Example: .time")
                    explainedField("Comment Rating", detailBinding(\.commentRatingSelector), "Selects the rating within each comment.", example: "Example: .rating")
                }
                Section("Chapter List CSS Selectors") {
                    explainedField("Chapter Item", $ui.rule.chapterSelector, "Selects each chapter on the detail page.", example: "Example: .chapter")
                    explainedField("Chapter Title", $ui.rule.chapterTitleSelector, "Selects the title within each chapter item.", example: "Example: .chapter-title")
                    explainedField("Chapter Link", $ui.rule.chapterLinkSelector, "Selects the link to the chapter. Use this if the chapter item itself is a link.", example: "Example: a or this")
                    explainedField("Single Chapter Link (optional)", detailBinding(\.singleChapterSelector), "Used when the detail page has no chapter list.", example: "Example: a.reading")
                }
                Section("Reading Page CSS Selectors") {
                    explainedField("Title (optional)", $ui.rule.contentTitleSelector, "Selects the chapter title on the reading page.", example: "Example: h1")
                    if ui.rule.contentType == .text { explainedField("Text Paragraphs", $ui.rule.contentSelector, "Selects the paragraphs containing the chapter text.", example: "Example: .reader-body p") }
                    else if !ui.rule.usesWebsiteReader { explainedField("Image Elements", $ui.rule.imageSelector, "Selects the image elements, in reading order.", example: "Example: .reader img") }
                }
                Section { Text("Selectors use CSS. List and chapter fields are relative to each item; reading-page selectors apply to the whole page.").font(.caption).foregroundStyle(.secondary) }

            }
            .navigationTitle("Edit Site Rule")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("Save") { let reload = store.selectedID == ui.rule.id; if store.save(ui.rule) { dismiss(); if reload { Task { await store.list() } } } }.disabled(!ui.rule.isValid) } }
        }
    }
    private func detailBinding(_ keyPath: WritableKeyPath<DetailRule, String?>) -> Binding<String> {
        Binding(get: { ui.rule.detailRule?[keyPath: keyPath] ?? "" }, set: { value in
            if ui.rule.detailRule == nil { ui.rule.detailRule = DetailRule() }
            ui.rule.detailRule?[keyPath: keyPath] = value
        })
    }
    private func optionalBinding(_ keyPath: WritableKeyPath<SiteRule, String?>) -> Binding<String> {
        Binding(get: { ui.rule[keyPath: keyPath] ?? "" }, set: { ui.rule[keyPath: keyPath] = $0 })
    }
    private func pageBinding(_ index: Int, keyPath: WritableKeyPath<SitePage, String>) -> Binding<String> {
        Binding(get: { ui.rule.pages?[safe: index]?[keyPath: keyPath] ?? "" }, set: { value in
            guard let pages = ui.rule.pages, pages.indices.contains(index) else { return }
            ui.rule.pages?[index][keyPath: keyPath] = value
        })
    }
    private func explainedField(_ title: String, _ value: Binding<String>, _ description: String, example: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.medium))
            TextField(example, text: value).textInputAutocapitalization(.never).autocorrectionDisabled()
            Text(description).font(.caption).foregroundStyle(.secondary)
        }.padding(.vertical, 3)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
