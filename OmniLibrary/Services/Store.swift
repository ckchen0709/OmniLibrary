import SwiftUI

struct RawBook: Decodable { let id: String; let title: String; let author: String; let cover: String }
struct RawChapter: Decodable { let id: String; let title: String }
struct RawText: Decodable { let title: String; let paragraphs: [String]; let images: [String] }

@MainActor
final class Store: ObservableObject {
    @Published private(set) var rules: [SiteRule]
    @Published var storageError: String?
    private let repository: RuleRepository
    private var storageAvailable = true
    @Published var selectedID: UUID { didSet { UserDefaults.standard.set(selectedID.uuidString, forKey: "selectedRule") } }
    @Published var books: [Book] = []
    @Published var chapters: [Chapter] = []
    @Published var paragraphs: [String] = []
    @Published var images: [String] = []
    @Published var chapterTitle = ""
    @Published var error: String?
    @Published var loading = false
    let loader = PageLoader()
    var selectedRule: SiteRule { rules.first(where: { $0.id == selectedID }) ?? rules[0] }
    init() {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let defaultsURL = Bundle.main.url(forResource: "DefaultRules", withExtension: "json")!
        let repository = RuleRepository(fileURL: directory.appendingPathComponent("rules.json"), defaultsURL: defaultsURL)
        self.repository = repository
        let initialRules: [SiteRule]
        do {
            initialRules = try repository.load()
        } catch {
            initialRules = (try? repository.loadDefaults()) ?? [SiteRule.blank()]
            storageAvailable = false
            storageError = "Could not load or save rules: \(error.localizedDescription). Existing data was not overwritten. Check the data and restart."
        }
        rules = initialRules
        let saved = UserDefaults.standard.string(forKey: "selectedRule").flatMap(UUID.init(uuidString:))
        selectedID = initialRules.first(where: { $0.id == saved })?.id ?? initialRules[0].id
    }
    @discardableResult func save(_ rule: SiteRule) -> Bool {
        var updated = rules
        if let index = updated.firstIndex(where: { $0.id == rule.id }) { updated[index] = rule } else { updated.append(rule) }
        return persist(updated)
    }
    func remove(_ id: UUID) {
        guard rules.count > 1 else { return }
        let updated = rules.filter { $0.id != id }
        if persist(updated), selectedID == id { selectedID = updated[0].id }
    }
    private func persist(_ updated: [SiteRule]) -> Bool {
        guard storageAvailable else { return false }
        do { try repository.save(updated); rules = updated; return true }
        catch { storageError = "Could not save rules: \(error.localizedDescription)"; return false }
    }
    func select(_ id: UUID) { selectedID = id; books = []; chapters = []; paragraphs = []; images = []; error = nil }
    private func js(_ value: String) -> String {
        let data = try! JSONEncoder().encode(value)
        return String(decoding: data, as: UTF8.self)
    }
    func list(_ keyword: String = "") async {
        let rule = selectedRule
        loading = true; error = nil; defer { loading = false }
        do {
            let address: String
            if keyword.isEmpty { address = rule.indexURL }
            else {
                guard rule.searchURL.contains("{keyword}") else { throw RuleError.searchUnsupported }
                let encoded = keyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=+#"))) ?? ""
                address = rule.searchURL.replacingOccurrences(of: "{keyword}", with: encoded)
            }
            guard let target = URL(string: address), ["http", "https"].contains(target.scheme?.lowercased() ?? ""), target.host != nil else { throw RuleError.invalidURL }
            try await loader.load(target)
            let script = """
            (() => { const get=(e,s)=>!s?null:(s==='this'?e:e.querySelector(s));
            return JSON.stringify(Array.from(document.querySelectorAll(\(js(rule.itemSelector)))).map(e=>({
            id:get(e,\(js(rule.linkSelector)))?.href || '',title:get(e,\(js(rule.titleSelector)))?.textContent.trim() || '',
            author:get(e,\(js(rule.authorSelector)))?.textContent.trim() || '',cover:get(e,\(js(rule.coverSelector)))?.src || ''})).filter(x=>x.id && x.title)); })()
            """
            let rows = try await loader.extract(script, as: [RawBook].self)
            guard !rows.isEmpty else { throw ReaderError.missingContent }
            books = rows.map { Book(id: $0.id, title: $0.title, author: $0.author, cover: $0.cover) }
        } catch { self.error = error.localizedDescription }
    }
    func openBook(_ book: Book) async {
        let rule = selectedRule
        loading = true; error = nil; chapters = []; defer { loading = false }
        do {
            guard let target = URL(string: book.id), ["http", "https"].contains(target.scheme?.lowercased() ?? "") else { throw RuleError.invalidURL }
            try await loader.load(target)
            let script = """
            (()=>{ const get=(e,s)=>!s?null:(s==='this'?e:e.querySelector(s)); return JSON.stringify(Array.from(document.querySelectorAll(\(js(rule.chapterSelector)))).map(e=>({id:get(e,\(js(rule.chapterLinkSelector)))?.href || '',title:get(e,\(js(rule.chapterTitleSelector)))?.textContent.trim() || ''})).filter(x=>x.id && x.title)); })()
            """
            let rows = try await loader.extract(script, as: [RawChapter].self)
            guard !rows.isEmpty else { throw ReaderError.missingContent }
            chapters = rows.map { Chapter(id: $0.id, title: $0.title) }
        } catch { self.error = error.localizedDescription }
    }
    func openChapter(_ chapter: Chapter) async {
        let rule = selectedRule
        loading = true; error = nil; paragraphs = []; images = []; chapterTitle = chapter.title; defer { loading = false }
        do {
            guard let target = URL(string: chapter.id), ["http", "https"].contains(target.scheme?.lowercased() ?? "") else { throw RuleError.invalidURL }
            try await loader.load(target)
            let script = """
            (()=>{const all=s=>s?Array.from(document.querySelectorAll(s)):[];return JSON.stringify({title:(all(\(js(rule.contentTitleSelector)))[0]?.textContent || '').trim(),paragraphs:all(\(js(rule.contentSelector))).map(p=>p.textContent.trim()).filter(Boolean),images:all(\(js(rule.imageSelector))).map(i=>i.currentSrc || i.src || '').filter(Boolean)});})()
            """
            let page = try await loader.extract(script, as: RawText.self)
            if rule.contentType == .text && page.paragraphs.isEmpty { throw ReaderError.missingContent }
            if rule.contentType == .images && page.images.isEmpty { throw ReaderError.missingContent }
            if !page.title.isEmpty { chapterTitle = page.title }
            paragraphs = page.paragraphs; images = page.images
        } catch { self.error = error.localizedDescription }
    }
}

enum RuleError: LocalizedError {
    case invalidURL, searchUnsupported
    var errorDescription: String? { self == .invalidURL ? "Invalid URL." : "This source does not have a search URL." }
}
