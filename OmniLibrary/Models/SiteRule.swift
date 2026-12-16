import Foundation

struct SitePage: Codable, Hashable, Identifiable {
    var id: UUID
    var name: String
    var url: String

    init(id: UUID = UUID(), name: String, url: String) {
        self.id = id
        self.name = name
        self.url = url
    }

    private enum CodingKeys: String, CodingKey { case name, url }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = UUID()
        name = try values.decode(String.self, forKey: .name)
        url = try values.decode(String.self, forKey: .url)
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(name, forKey: .name)
        try values.encode(url, forKey: .url)
    }

    var hasName: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

struct IndexRule: Codable, Hashable {
    var indexURL: String
    var searchURL: String
    var itemSelector: String
    var titleSelector: String
    var linkSelector: String
    var coverSelector: String
    var authorSelector: String
}

struct DetailRule: Codable, Hashable {
    var titleSelector: String? = nil
    var coverSelector: String? = nil
    var authorSelector: String? = nil
    var descriptionSelector: String? = nil
    var chapterSelector: String? = nil
    var chapterTitleSelector: String? = nil
    var chapterLinkSelector: String? = nil
    var singleChapterSelector: String? = nil
    var tagSelector: String? = nil
    var tagExcludeSelector: String? = nil
    var commentItemSelector: String? = nil
    var commentAuthorSelector: String? = nil
    var commentTextSelector: String? = nil
    var commentTimeSelector: String? = nil
    var commentRatingSelector: String? = nil
}

struct SiteRule: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var indexRule: IndexRule
    var indexURL: String { get { indexRule.indexURL } set { indexRule.indexURL = newValue } }
    var searchURL: String { get { indexRule.searchURL } set { indexRule.searchURL = newValue } }
    var itemSelector: String { get { indexRule.itemSelector } set { indexRule.itemSelector = newValue } }
    var titleSelector: String { get { indexRule.titleSelector } set { indexRule.titleSelector = newValue } }
    var linkSelector: String { get { indexRule.linkSelector } set { indexRule.linkSelector = newValue } }
    var coverSelector: String { get { indexRule.coverSelector } set { indexRule.coverSelector = newValue } }
    var authorSelector: String { get { indexRule.authorSelector } set { indexRule.authorSelector = newValue } }
    var chapterSelector: String {
        get { detailRule?.chapterSelector ?? "" }
        set { if detailRule == nil { detailRule = DetailRule() }; detailRule?.chapterSelector = newValue }
    }
    var chapterTitleSelector: String {
        get { detailRule?.chapterTitleSelector ?? "" }
        set { if detailRule == nil { detailRule = DetailRule() }; detailRule?.chapterTitleSelector = newValue }
    }
    var chapterLinkSelector: String {
        get { detailRule?.chapterLinkSelector ?? "" }
        set { if detailRule == nil { detailRule = DetailRule() }; detailRule?.chapterLinkSelector = newValue }
    }
    var contentTitleSelector: String
    var contentSelector: String
    var imageSelector: String
    var contentType: ContentType
    var pages: [SitePage]? = nil
    var domain: String? = nil
    var detailRule: DetailRule? = nil
    var imageReaderMode: ImageReaderMode? = nil
    var websiteComicSelector: String? = nil
    enum ImageReaderMode: String, Codable, CaseIterable, Identifiable {
        case native, website
        var id: String { rawValue }
        var label: String { self == .native ? "Native Images" : "Website Reader" }
    }
    var usesWebsiteReader: Bool { contentType == .images && imageReaderMode == .website }
    var detailTitleSelector: String? {
        get { detailRule?.titleSelector }
        set { if detailRule == nil { detailRule = DetailRule() }; detailRule?.titleSelector = newValue }
    }
    var detailCoverSelector: String? {
        get { detailRule?.coverSelector }
        set { if detailRule == nil { detailRule = DetailRule() }; detailRule?.coverSelector = newValue }
    }
    var detailAuthorSelector: String? {
        get { detailRule?.authorSelector }
        set { if detailRule == nil { detailRule = DetailRule() }; detailRule?.authorSelector = newValue }
    }
    var detailDescriptionSelector: String? {
        get { detailRule?.descriptionSelector }
        set { if detailRule == nil { detailRule = DetailRule() }; detailRule?.descriptionSelector = newValue }
    }
    private enum CodingKeys: String, CodingKey {
        case name, indexRule, contentTitleSelector, contentSelector, imageSelector, contentType, pages, domain, detailRule, imageReaderMode, websiteComicSelector
    }
    enum ContentType: String, Codable, CaseIterable, Identifiable {
        case text, images
        var id: String { rawValue }
        var label: String { self == .text ? "Text" : "Images" }
    }
    init(id: UUID = UUID(), name: String, indexURL: String, searchURL: String, itemSelector: String, titleSelector: String, linkSelector: String, coverSelector: String, authorSelector: String, chapterSelector: String, chapterTitleSelector: String, chapterLinkSelector: String, contentTitleSelector: String, contentSelector: String, imageSelector: String, contentType: ContentType, pages: [SitePage]? = nil, domain: String? = nil) {
        self.id = id; self.name = name
        self.indexRule = IndexRule(indexURL: indexURL, searchURL: searchURL, itemSelector: itemSelector, titleSelector: titleSelector, linkSelector: linkSelector, coverSelector: coverSelector, authorSelector: authorSelector)
        self.contentTitleSelector = contentTitleSelector; self.contentSelector = contentSelector
        self.imageSelector = imageSelector; self.contentType = contentType; self.pages = pages; self.domain = domain
        self.detailRule = DetailRule(chapterSelector: chapterSelector, chapterTitleSelector: chapterTitleSelector, chapterLinkSelector: chapterLinkSelector)
    }
    static func blank() -> SiteRule { SiteRule(name: "", indexURL: "https://", searchURL: "", itemSelector: "", titleSelector: "", linkSelector: "this", coverSelector: "", authorSelector: "", chapterSelector: "", chapterTitleSelector: "", chapterLinkSelector: "this", contentTitleSelector: "", contentSelector: "", imageSelector: "", contentType: .text) }
    var selectionKey: String { name + "\n" + (resolvedURL(indexURL)?.absoluteString ?? indexURL) }
    func resolvedURL(_ value: String) -> URL? {
        let base: URL?
        if let domain, !domain.isEmpty {
            guard let candidate = URL(string: domain),
                  ["http", "https"].contains(candidate.scheme?.lowercased() ?? ""),
                  candidate.host != nil, candidate.user == nil, candidate.password == nil,
                  candidate.query == nil, candidate.fragment == nil,
                  candidate.path.isEmpty || candidate.path == "/" else { return nil }
            base = candidate
        } else { base = nil }
        let expanded = value.replacingOccurrences(of: "{domain:}", with: domain ?? "")
        guard !expanded.hasPrefix("//"),
              let url = URL(string: expanded, relativeTo: base)?.absoluteURL,
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              url.host != nil else { return nil }
        return url
    }
    var isValid: Bool {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let domain, !domain.isEmpty,
              resolvedURL(domain) != nil, resolvedURL(indexURL) != nil,
              !itemSelector.isEmpty, !titleSelector.isEmpty, !linkSelector.isEmpty,
              !chapterSelector.isEmpty, !chapterTitleSelector.isEmpty, !chapterLinkSelector.isEmpty else { return false }
        guard (pages ?? []).allSatisfy({ $0.hasName && resolvedURL($0.url) != nil }), Set((pages ?? []).map(\.id)).count == (pages ?? []).count else { return false }
        return contentType == .text ? !contentSelector.isEmpty : (usesWebsiteReader || !imageSelector.isEmpty)
    }
}
