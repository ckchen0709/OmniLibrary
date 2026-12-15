import Foundation

/// Persists the complete rule collection as an atomic JSON file.
struct RuleRepository {
    let fileURL: URL
    let defaultsURL: URL
    let defaults: UserDefaults
    let fileManager: FileManager

    init(fileURL: URL, defaultsURL: URL, defaults: UserDefaults = .standard, fileManager: FileManager = .default) {
        self.fileURL = fileURL
        self.defaultsURL = defaultsURL
        self.defaults = defaults
        self.fileManager = fileManager
    }

    func loadDefaults() throws -> [SiteRule] {
        try decode(Data(contentsOf: defaultsURL))
    }

    func load() throws -> [SiteRule] {
        if fileManager.fileExists(atPath: fileURL.path) {
            let data = try Data(contentsOf: fileURL)
            migrateSelection(from: data)
            let stored = try decode(data)
            let updated = try mergeDefaultPages(into: stored)
            if updated != stored || containsLegacyIDs(data) || containsLegacyDetailFields(data) || containsLegacyIndexFields(data) { try save(updated) }
            return updated
        }
        if let previous = defaults.data(forKey: "siteRules") {
            migrateSelection(from: previous)
            let migrated = try mergeDefaultPages(into: decode(previous))
            try save(migrated)
            defaults.removeObject(forKey: "siteRules")
            return migrated
        }
        let initial = try loadDefaults()
        try save(initial)
        return initial
    }

    private func mergeDefaultPages(into rules: [SiteRule]) throws -> [SiteRule] {
        let bundled = try loadDefaults()
        return rules.map { rule in
            guard let original = bundled.first(where: { $0.resolvedURL($0.indexURL) == rule.resolvedURL(rule.indexURL) }) else { return rule }
            var updated = rule
            if updated.pages == nil, let pages = original.pages, !pages.isEmpty {
                if updated.domain == nil { updated.domain = original.domain }
                updated.pages = pages
            }
            if updated.detailTitleSelector == nil || updated.detailTitleSelector == "h1.nd-t2" { updated.detailTitleSelector = original.detailTitleSelector }
            if updated.detailCoverSelector == nil { updated.detailCoverSelector = original.detailCoverSelector }
            if updated.detailDescriptionSelector == nil { updated.detailDescriptionSelector = original.detailDescriptionSelector }
            if updated.detailRule?.tagSelector == nil { updated.detailRule?.tagSelector = original.detailRule?.tagSelector }
            if updated.detailRule?.commentItemSelector == nil { updated.detailRule?.commentItemSelector = original.detailRule?.commentItemSelector }
            if updated.detailRule?.commentAuthorSelector == nil { updated.detailRule?.commentAuthorSelector = original.detailRule?.commentAuthorSelector }
            if updated.detailRule?.commentTextSelector == nil { updated.detailRule?.commentTextSelector = original.detailRule?.commentTextSelector }
            if updated.detailRule?.commentTimeSelector == nil { updated.detailRule?.commentTimeSelector = original.detailRule?.commentTimeSelector }
            if updated.detailRule?.commentRatingSelector == nil { updated.detailRule?.commentRatingSelector = original.detailRule?.commentRatingSelector }
            return updated
        }
    }

    private func containsLegacyIDs(_ data: Data) -> Bool {
        guard let rules = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return false }
        return rules.contains { rule in
            if rule["id"] != nil { return true }
            return (rule["pages"] as? [[String: Any]] ?? []).contains { $0["id"] != nil }
        }
    }

    private func migrateSelection(from data: Data) {
        guard defaults.string(forKey: "selectedRuleURL") == nil,
              let selected = defaults.string(forKey: "selectedRule"),
              let rules = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]],
              let match = rules.first(where: { ($0["id"] as? String)?.lowercased() == selected.lowercased() }),
              let url = (match["indexRule"] as? [String: Any])?["indexURL"] as? String ?? match["indexURL"] as? String else { return }
        let domain = match["domain"] as? String ?? ""
        let expanded = url.replacingOccurrences(of: "{domain:}", with: domain)
        let resolved = URL(string: expanded, relativeTo: URL(string: domain))?.absoluteURL.absoluteString ?? url
        defaults.set((match["name"] as? String ?? "") + "\n" + resolved, forKey: "selectedRuleURL")
    }

    private static let legacyDetailKeys = [
        "detailTitleSelector": "titleSelector", "detailCoverSelector": "coverSelector",
        "detailAuthorSelector": "authorSelector", "detailDescriptionSelector": "descriptionSelector",
        "chapterSelector": "chapterSelector", "chapterTitleSelector": "chapterTitleSelector", "chapterLinkSelector": "chapterLinkSelector"
    ]

    private static let legacyIndexKeys = ["indexURL", "searchURL", "itemSelector", "titleSelector", "linkSelector", "coverSelector", "authorSelector"]

    private func containsLegacyIndexFields(_ data: Data) -> Bool {
        guard let rules = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return false }
        return rules.contains { rule in Self.legacyIndexKeys.contains { rule[$0] != nil } }
    }

    private func containsLegacyDetailFields(_ data: Data) -> Bool {
        guard let rules = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return false }
        return rules.contains { rule in Self.legacyDetailKeys.keys.contains { rule[$0] != nil } }
    }

    func save(_ rules: [SiteRule]) throws {
        guard !rules.isEmpty, rules.allSatisfy(\.isValid), Set(rules.map(\.id)).count == rules.count else {
            throw RuleStorageError.invalidData
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(rules)
        try fileManager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .atomic)
    }

    private func decode(_ data: Data) throws -> [SiteRule] {
        guard var objects = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { throw RuleStorageError.invalidData }
        for index in objects.indices {
            var list = objects[index]["indexRule"] as? [String: Any] ?? [:]
            for key in Self.legacyIndexKeys {
                if let value = objects[index].removeValue(forKey: key), list[key] == nil { list[key] = value }
            }
            if !list.isEmpty { objects[index]["indexRule"] = list }
            var detail = objects[index]["detailRule"] as? [String: Any] ?? [:]
            for (old, new) in Self.legacyDetailKeys {
                if let value = objects[index].removeValue(forKey: old), detail[new] == nil { detail[new] = value }
            }
            if !detail.isEmpty { objects[index]["detailRule"] = detail }
        }
        let normalized = try JSONSerialization.data(withJSONObject: objects)
        let rules = try JSONDecoder().decode([SiteRule].self, from: normalized)
        guard !rules.isEmpty, rules.allSatisfy(\.isValid), Set(rules.map(\.id)).count == rules.count else {
            throw RuleStorageError.invalidData
        }
        return rules
    }
}

enum RuleStorageError: LocalizedError {
    case invalidData
    var errorDescription: String? { "The rules file is empty, contains invalid rules, or has duplicate IDs." }
}

/// Converts a deliberately limited subset of the Site/Rule/Selector JSON format.
enum SiteRuleImporter {
    enum ImportError: LocalizedError {
        case unsupported(String)
        var errorDescription: String? {
            if case let .unsupported(reason) = self { return "Import failed: \(reason)" }
            return nil
        }
    }

    static func convert(_ data: Data) throws -> SiteRule {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ImportError.unsupported("Expected a single site rule JSON object.") }
        func object(_ value: Any?, _ name: String) throws -> [String: Any] {
            guard let result = value as? [String: Any] else { throw ImportError.unsupported("Missing \(name).") }
            return result
        }
        func selector(_ parent: [String: Any], _ key: String, allowed: Set<String>, attribute: String? = nil, required: Bool = true) throws -> String {
            guard let raw = parent[key] else { if required { throw ImportError.unsupported("Missing \(key) selector.") }; return "" }
            let data = try object(raw, key)
            guard let css = data["selector"] as? String, !css.isEmpty, !css.hasPrefix("$") else { throw ImportError.unsupported("\(key) must be a CSS selector.") }
            if data["regex"] != nil || data["replacement"] != nil { throw ImportError.unsupported("\(key) uses regex or replacement, which is not supported.") }
            if let function = data["function"] as? String, !function.isEmpty, !allowed.contains(function) { throw ImportError.unsupported("\(key) uses an unsupported function: \(function).") }
            if let attribute {
                guard data["function"] as? String == "attr", data["param"] as? String == attribute else {
                    throw ImportError.unsupported("\(key) must use attr / \(attribute).")
                }
            }
            return css
        }
        guard let name = root["name"] as? String, let index = root["indexUrl"] as? String else { throw ImportError.unsupported("Missing name or indexUrl.") }
        if index.contains("{") { throw ImportError.unsupported("The list URL contains pagination or other placeholders.") }
        if let flags = root["flags"] as? String, !flags.isEmpty, flags.lowercased() != "default" { throw ImportError.unsupported("This rule uses unsupported flags.") }
        if let pages = root["pages"] as? [Any], !pages.isEmpty { throw ImportError.unsupported("Multiple-page rules are not supported.") }
        let list = try object(root["indexRule"], "indexRule")
        let detail = try object(root["detailRule"], "detailRule")
        let chapter = try object(detail["chapterRule"], "chapterRule")
        let gallery = try object(root["galleryRule"], "galleryRule")
        let item = try selector(list, "item", allowed: [])
        let title = try selector(list, "title", allowed: ["text"])
        // Omni Library follows hrefs directly; ID templates and regex need a separate interpreter.
        let link = try selector(list, "idCode", allowed: ["attr"], attribute: "href")
        if root["detailUrl"] != nil { throw ImportError.unsupported("detailUrl templates are not supported; list links must point directly to detail pages.") }
        let chapterItem = try selector(chapter, "item", allowed: [])
        let chapterTitle = try selector(chapter, "title", allowed: ["text"])
        let chapterLink = try selector(chapter, "url", allowed: ["attr"], attribute: "href")
        if root["galleryUrl"] != nil { throw ImportError.unsupported("galleryUrl templates are not supported; chapter links must point directly to reading pages.") }
        let cover = try selector(list, "cover", allowed: ["attr"], attribute: "src", required: false)
        let author = try selector(list, "author", allowed: ["text"], required: false)
        let content = try selector(gallery, "item", allowed: [])
        let image = try selector(gallery, "image", allowed: ["attr"], attribute: "src")
        let imageCSS = image == "this" ? content : "\(content) \(image)"
        let search = (root["searchUrl"] as? String ?? "").replacingOccurrences(of: "{keyword:}", with: "{keyword}")
        if search.replacingOccurrences(of: "{keyword}", with: "").contains("{") { throw ImportError.unsupported("The search URL contains unsupported placeholders.") }
        let rule = SiteRule(name: name, indexURL: index, searchURL: search, itemSelector: item, titleSelector: title, linkSelector: link, coverSelector: cover, authorSelector: author, chapterSelector: chapterItem, chapterTitleSelector: chapterTitle, chapterLinkSelector: chapterLink, contentTitleSelector: "", contentSelector: "", imageSelector: imageCSS, contentType: .images)
        guard rule.isValid else { throw ImportError.unsupported("The site rule is incomplete.") }
        return rule
    }
}
