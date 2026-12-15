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
