import Foundation

struct SiteRule: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var indexURL: String
    var searchURL: String
    var itemSelector: String
    var titleSelector: String
    var linkSelector: String
    var coverSelector: String
    var authorSelector: String
    var chapterSelector: String
    var chapterTitleSelector: String
    var chapterLinkSelector: String
    var contentTitleSelector: String
    var contentSelector: String
    var imageSelector: String
    var contentType: ContentType
    enum ContentType: String, Codable, CaseIterable, Identifiable {
        case text, images
        var id: String { rawValue }
        var label: String { self == .text ? "Text" : "Images" }
    }
    static func blank() -> SiteRule { SiteRule(name: "", indexURL: "https://", searchURL: "", itemSelector: "", titleSelector: "", linkSelector: "this", coverSelector: "", authorSelector: "", chapterSelector: "", chapterTitleSelector: "", chapterLinkSelector: "this", contentTitleSelector: "", contentSelector: "", imageSelector: "", contentType: .text) }
    var isValid: Bool {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let url = URL(string: indexURL), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil,
              !itemSelector.isEmpty, !titleSelector.isEmpty, !linkSelector.isEmpty,
              !chapterSelector.isEmpty, !chapterTitleSelector.isEmpty, !chapterLinkSelector.isEmpty else { return false }
        return contentType == .text ? !contentSelector.isEmpty : !imageSelector.isEmpty
    }
}
