import Foundation

/// A project opened in Sharky. Paths are always relative to the project root.
struct SharkyProject: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var name: String
    var rootURL: URL
    var createdAt: Date
    var lastOpenedAt: Date

    init(id: UUID = UUID(), name: String, rootURL: URL, createdAt: Date = .now, lastOpenedAt: Date = .now) {
        self.id = id
        self.name = name
        self.rootURL = rootURL
        self.createdAt = createdAt
        self.lastOpenedAt = lastOpenedAt
    }
}

struct SharkyProjectFile: Identifiable, Hashable, Sendable {
    let id: String
    let url: URL
    let name: String
    let fileExtension: String
    let isDirectory: Bool

    init(url: URL, isDirectory: Bool) {
        self.id = url.standardizedFileURL.path
        self.url = url
        self.name = url.lastPathComponent
        self.fileExtension = url.pathExtension.lowercased()
        self.isDirectory = isDirectory
    }
}

enum SharkyWorkspaceError: LocalizedError {
    case projectNotFound
    case fileOutsideProject
    case unsupportedFileEncoding

    var errorDescription: String? {
        switch self {
        case .projectNotFound: "The project folder could not be found."
        case .fileOutsideProject: "The selected file is outside the project folder."
        case .unsupportedFileEncoding: "This file is not valid UTF-8 text."
        }
    }
}
