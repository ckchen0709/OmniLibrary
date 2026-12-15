import Foundation

struct Book: Identifiable, Hashable {
    let id: String
    let title: String
    let author: String
    let cover: String
}

struct Chapter: Identifiable, Hashable {
    let id: String
    let title: String
}

enum ReaderError: LocalizedError {
    case missingContent
    var errorDescription: String? { "Unable to load content. Sign in to the website and check for verification prompts." }
}

enum ChineseScript {
    static func convert(_ text: String, mode: String) -> String {
        let transform: String
        switch mode {
        case "traditional": transform = "Hans-Hant"
        case "simplified": transform = "Hant-Hans"
        default: return text
        }
        return text.applyingTransform(StringTransform(transform), reverse: false) ?? text
    }
}
