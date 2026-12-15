import SwiftUI
import UniformTypeIdentifiers

final class RuleEditorState: ObservableObject {
    @Published var rule: SiteRule
    init(_ rule: SiteRule) { self.rule = rule }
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
    var body: some View {
        NavigationStack {
            List {
                ForEach(store.rules) { rule in
                    HStack {
                        Button { store.select(rule.id); dismiss() } label: {
                            HStack { VStack(alignment: .leading) { Text(rule.name); Text(rule.indexURL).font(.caption).foregroundStyle(.secondary).lineLimit(1) }; Spacer(); if store.selectedID == rule.id { Image(systemName: "checkmark") } }
                        }.buttonStyle(.plain)
                        Button { ui.editing = rule } label: { Image(systemName: "slider.horizontal.3") }.buttonStyle(.borderless).accessibilityLabel("Edit \(rule.name)")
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
                    TextField("Name", text: $ui.rule.name)
                    field("List URL", $ui.rule.indexURL)
                    field("Search URL ({keyword} for the query)", $ui.rule.searchURL)
                    Picker("Content Type", selection: $ui.rule.contentType) { ForEach(SiteRule.ContentType.allCases) { Text($0.label).tag($0) } }
                }
                Section("List CSS Selectors") {
                    field("Item", $ui.rule.itemSelector); field("Title", $ui.rule.titleSelector); field("Link", $ui.rule.linkSelector)
                    field("Cover (optional)", $ui.rule.coverSelector); field("Author (optional)", $ui.rule.authorSelector)
                    Text("Use this for the item’s own href. Other selectors are relative to the item.") .font(.caption).foregroundStyle(.secondary)
                }
                Section("Chapter List CSS Selectors") {
                    field("Chapter Item", $ui.rule.chapterSelector); field("Chapter Title", $ui.rule.chapterTitleSelector); field("Chapter Link", $ui.rule.chapterLinkSelector)
                }
                Section("Reading Page CSS Selectors") {
                    field("Title (optional)", $ui.rule.contentTitleSelector)
                    if ui.rule.contentType == .text { field("Text Paragraphs", $ui.rule.contentSelector) }
                    else { field("Image Elements", $ui.rule.imageSelector) }
                }
                Section { Text("Pages must provide HTML selectable with CSS. Only some site rule JSON fields are supported; review settings after import.") .font(.caption).foregroundStyle(.secondary) }
            }
            .navigationTitle("Edit Site Rule")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("Save") { let reload = store.selectedID == ui.rule.id; if store.save(ui.rule) { dismiss(); if reload { Task { await store.list() } } } }.disabled(!ui.rule.isValid) } }
        }
    }
    private func field(_ title: String, _ value: Binding<String>) -> some View {
        TextField(title, text: value).textInputAutocapitalization(.never).autocorrectionDisabled()
    }
}
