import SwiftUI
import CryptoKit

struct RawBook: Codable { let id: String; let title: String; let author: String; let cover: String }
struct RawChapter: Codable { let id: String; let title: String }
struct RawComment: Codable { let author: String; let text: String; let time: String; let rating: String }
struct RawDetail: Codable { let title: String; let cover: String; let author: String; let description: String; let tags: [String]?; let comments: [RawComment]? }
struct RawText: Codable { let title: String; let paragraphs: [String]; let images: [String] }

struct CachedBookPage: Codable { let detail: RawDetail; let chapters: [RawChapter] }

struct PageCache {
    let directory: URL
    init(directory: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("ParsedPages", isDirectory: true)) { self.directory = directory }
    func fileURL(rule: SiteRule, kind: String, url: URL) -> URL? {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(rule) else { return nil }
        let key = Data("\(kind)\n\(url.absoluteString)\n".utf8) + data
        let digest = SHA256.hash(data: key).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(digest + ".json")
    }
    func read<T: Decodable>(_ type: T.Type, rule: SiteRule, kind: String, url: URL) -> T? {
        guard let path = fileURL(rule: rule, kind: kind, url: url), let data = try? Data(contentsOf: path) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
    func write<T: Encodable>(_ value: T, rule: SiteRule, kind: String, url: URL) {
        guard let path = fileURL(rule: rule, kind: kind, url: url), let data = try? JSONEncoder().encode(value) else { return }
        do { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true); try data.write(to: path, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        catch { /* A cache write failure must not prevent reading the fetched page. */ }
    }
}

@MainActor
final class Store: ObservableObject {
    @Published private(set) var rules: [SiteRule]
    @Published var storageError: String?
    private let repository: RuleRepository
    private var storageAvailable = true
    @Published var selectedID: UUID
    @Published var selectedPageID: UUID?
    @Published var books: [Book] = []
    @Published var chapters: [Chapter] = []
    @Published var detailTitle = ""
    @Published var detailCover = ""
    @Published var detailAuthor = ""
    @Published var detailDescription = ""
    @Published var detailTags: [String] = []
    @Published var detailComments: [RawComment] = []
    @Published var paragraphs: [String] = []
    @Published var images: [String] = []
    @Published var chapterTitle = ""
    @Published var error: String?
    @Published var loading = false
    let loader = PageLoader()
    private let cache = PageCache()
    private var listRequestID = UUID()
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
        let saved = UserDefaults.standard.string(forKey: "selectedRuleURL")
        selectedID = initialRules.first(where: { $0.selectionKey == saved })?.id ?? initialRules[0].id
    }
    @discardableResult func save(_ rule: SiteRule) -> Bool {
        var updated = rules
        if let index = updated.firstIndex(where: { $0.id == rule.id }) { updated[index] = rule } else { updated.append(rule) }
        return persist(updated)
    }
    func remove(_ id: UUID) {
        guard rules.count > 1 else { return }
        let updated = rules.filter { $0.id != id }
        if persist(updated), selectedID == id { selectedID = updated[0].id; UserDefaults.standard.set(updated[0].selectionKey, forKey: "selectedRuleURL") }
    }
    private func persist(_ updated: [SiteRule]) -> Bool {
        guard storageAvailable else { return false }
        do {
            try repository.save(updated); rules = updated
            if let selected = updated.first(where: { $0.id == selectedID }) { UserDefaults.standard.set(selected.selectionKey, forKey: "selectedRuleURL") }
            return true
        }
        catch { storageError = "Could not save rules: \(error.localizedDescription)"; return false }
    }
    func select(_ id: UUID) { selectedPageID = nil; selectedID = id; if let rule = rules.first(where: { $0.id == id }) { UserDefaults.standard.set(rule.selectionKey, forKey: "selectedRuleURL") }; books = []; chapters = []; paragraphs = []; images = []; error = nil }
    private func js(_ value: String) -> String {
        let data = try! JSONEncoder().encode(value)
        return String(decoding: data, as: UTF8.self)
    }
    func list(_ keyword: String = "", refresh: Bool = false) async {
        let rule = selectedRule
        let requestID = UUID()
        listRequestID = requestID
        loading = true; error = nil
        defer { if listRequestID == requestID { loading = false } }
        do {
            let address: String
            if keyword.isEmpty { address = rule.pages?.first(where: { $0.id == selectedPageID })?.url ?? rule.pages?.first?.url ?? rule.indexURL }
            else {
                guard rule.searchURL.contains("{keyword}") else { throw RuleError.searchUnsupported }
                let encoded = keyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=+#"))) ?? ""
                address = rule.searchURL.replacingOccurrences(of: "{keyword}", with: encoded)
            }
            guard let target = rule.resolvedURL(address) else { throw RuleError.invalidURL }
            if !refresh, let cached = cache.read([RawBook].self, rule: rule, kind: "list", url: target) {
                books = cached.map { Book(id: $0.id, title: $0.title, author: $0.author, cover: $0.cover) }
                return
            }
            try await loader.load(target, refresh: refresh)
            await loader.waitForListItems(item: rule.itemSelector, title: rule.titleSelector, link: rule.linkSelector)
            guard listRequestID == requestID else { return }
            let script = """
            (() => { const get=(e,s)=>!s?null:(s==='this'?e:e.querySelector(s));
            return JSON.stringify(Array.from(document.querySelectorAll(\(js(rule.itemSelector)))).map(e=>({
            id:get(e,\(js(rule.linkSelector)))?.href || '',title:get(e,\(js(rule.titleSelector)))?.textContent.trim() || '',
            author:get(e,\(js(rule.authorSelector)))?.textContent.trim() || '',cover:(()=>{ const img=get(e,\(js(rule.coverSelector))); if (!img) return ''; const value=img.getAttribute('data-original') || img.getAttribute('data-src') || img.getAttribute('src') || ''; try { return value ? new URL(value, document.baseURI).href : ''; } catch (_) { return ''; } })()})).filter(x=>x.id && x.title)); })()
            """
            let rows = try await loader.extract(script, as: [RawBook].self)
            guard !rows.isEmpty else {
                let title = (try? await loader.webView.evaluateJavaScript("document.title") as? String) ?? ""
                throw RuleError.listUnavailable(status: loader.mainFrameStatusCode, title: title)
            }
            guard listRequestID == requestID else { return }
            books = rows.map { Book(id: $0.id, title: $0.title, author: $0.author, cover: $0.cover) }
            cache.write(rows, rule: rule, kind: "list", url: target)
        } catch { if listRequestID == requestID { self.error = error.localizedDescription } }
    }
    func openBook(_ book: Book, refresh: Bool = false) async {
        let rule = selectedRule
        loading = true; error = nil
        if !refresh { chapters = []; detailTitle = book.title; detailCover = book.cover; detailAuthor = book.author; detailDescription = ""; detailTags = []; detailComments = [] }
        defer { loading = false }
        do {
            guard let target = URL(string: book.id), ["http", "https"].contains(target.scheme?.lowercased() ?? "") else { throw RuleError.invalidURL }
            if !refresh, let cached = cache.read(CachedBookPage.self, rule: rule, kind: "detail-v2", url: target) {
                applyDetail(cached, book: book)
                return
            }
            try await loader.load(target, refresh: refresh)
            await loader.waitForElement(rule.detailRule?.commentItemSelector ?? "")
            let detailScript = """
            (()=>{ const get=s=>s?document.querySelector(s):null; return JSON.stringify({
            title:get(\(js(rule.detailTitleSelector ?? "")))?.textContent.trim() || '',
            cover:get(\(js(rule.detailCoverSelector ?? "")))?.src || '',
            author:get(\(js(rule.detailAuthorSelector ?? "")))?.textContent.trim() || '',
            description:get(\(js(rule.detailDescriptionSelector ?? "")))?.textContent.trim() || '',
            tags:(\(js(rule.detailRule?.tagSelector ?? "")) ? Array.from(document.querySelectorAll(\(js(rule.detailRule?.tagSelector ?? "")))).map(e => {
                const copy = e.cloneNode(true);
                const exclude = \(js(rule.detailRule?.tagExcludeSelector ?? ""));
                if (exclude) copy.querySelectorAll(exclude).forEach(node => node.remove());
                return copy.textContent.trim();
            }).filter(Boolean) : []),
            comments:(\(js(rule.detailRule?.commentItemSelector ?? "")) ? Array.from(document.querySelectorAll(\(js(rule.detailRule?.commentItemSelector ?? "")))).map(e => {
                const text = s => s ? (e.querySelector(s)?.textContent.trim() || '') : '';
                return {author:text(\(js(rule.detailRule?.commentAuthorSelector ?? ""))), text:text(\(js(rule.detailRule?.commentTextSelector ?? ""))), time:text(\(js(rule.detailRule?.commentTimeSelector ?? ""))), rating:text(\(js(rule.detailRule?.commentRatingSelector ?? "")))};
            }).filter(c => c.text) : [])}); })()
            """
            let detail = try await loader.extract(detailScript, as: RawDetail.self)
            let script = """
            (()=>{ const get=(e,s)=>!s?null:(s==='this'?e:e.querySelector(s));
            const chapters=Array.from(document.querySelectorAll(\(js(rule.chapterSelector)))).map(e=>({id:get(e,\(js(rule.chapterLinkSelector)))?.href || '',title:get(e,\(js(rule.chapterTitleSelector)))?.textContent.trim() || ''})).filter(x=>x.id && x.title);
            if (!chapters.length) { const selector=\(js(rule.detailRule?.singleChapterSelector ?? "")); const link=selector ? document.querySelector(selector) : null; if (link?.href) chapters.push({id:link.href, title:link.textContent.trim() || 'Read'}); }
            return JSON.stringify(chapters); })()
            """
            let rows = try await loader.extract(script, as: [RawChapter].self)
            let page = CachedBookPage(detail: detail, chapters: rows)
            applyDetail(page, book: book)
            cache.write(page, rule: rule, kind: "detail-v2", url: target)
        } catch { self.error = error.localizedDescription }
    }
    private func applyDetail(_ page: CachedBookPage, book: Book) {
        detailTitle = page.detail.title.isEmpty ? book.title : page.detail.title
        detailCover = page.detail.cover.isEmpty ? book.cover : page.detail.cover
        detailAuthor = page.detail.author.isEmpty ? book.author : page.detail.author
        detailDescription = page.detail.description
        detailTags = page.detail.tags ?? []
        detailComments = page.detail.comments ?? []
        chapters = page.chapters.map { Chapter(id: $0.id, title: $0.title) }
    }
    func openChapter(_ chapter: Chapter, refresh: Bool = false) async {
        let rule = selectedRule
        loading = true; error = nil
        if !refresh { paragraphs = []; images = []; chapterTitle = chapter.title }
        defer { loading = false }
        do {
            guard let target = URL(string: chapter.id), ["http", "https"].contains(target.scheme?.lowercased() ?? "") else { throw RuleError.invalidURL }
            if !refresh, let cached = cache.read(RawText.self, rule: rule, kind: "chapter", url: target) {
                applyChapter(cached, chapter: chapter)
                return
            }
            try await loader.load(target, refresh: refresh)
            let script = """
            (()=>{const all=s=>s?Array.from(document.querySelectorAll(s)):[];return JSON.stringify({title:(all(\(js(rule.contentTitleSelector)))[0]?.textContent || '').trim(),paragraphs:all(\(js(rule.contentSelector))).map(p=>p.textContent.trim()).filter(Boolean),images:all(\(js(rule.imageSelector))).map(i=>i.currentSrc || i.src || '').filter(Boolean)});})()
            """
            let page = try await loader.extract(script, as: RawText.self)
            if rule.contentType == .text && page.paragraphs.isEmpty { throw ReaderError.missingContent }
            if rule.contentType == .images && page.images.isEmpty { throw ReaderError.missingContent }
            applyChapter(page, chapter: chapter)
            cache.write(page, rule: rule, kind: "chapter", url: target)
        } catch { self.error = error.localizedDescription }
    }
    private func applyChapter(_ page: RawText, chapter: Chapter) {
        chapterTitle = page.title.isEmpty ? chapter.title : page.title
        paragraphs = page.paragraphs; images = page.images
    }
}

enum RuleError: LocalizedError {
    case invalidURL, searchUnsupported
    case listUnavailable(status: Int?, title: String)
    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid URL."
        case .searchUnsupported: return "This source does not have a search URL."
        case let .listUnavailable(status, title):
            let http = status.map { "HTTP \($0). " } ?? ""
            let page = title.isEmpty ? "" : "Page: \(title). "
            return "\(http)\(page)No matching items were found. Open Sign In to check for a login or verification page, then pull down to refresh."
        }
    }
}
