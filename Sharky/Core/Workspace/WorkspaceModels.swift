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
    case fileNotInProjectManifest(String)
    case appwrightProjectRequiredForCreation
    case projectFileAlreadyExists(String)
    case unsupportedFileEncoding
    case noApprovedChanges
    case duplicateChangePath
    case projectChangedSincePlan(String)
    case transactionFailed(String)
    case rollbackConflict(String)

    var errorDescription: String? {
        switch self {
        case .projectNotFound: "The project folder could not be found."
        case .fileOutsideProject: "The selected file is outside the project folder."
        case .fileNotInProjectManifest(let path): "The file \(path) is not listed as a source file in the Appwright project manifest."
        case .appwrightProjectRequiredForCreation: "New source files can only be created in a managed Appwright project."
        case .projectFileAlreadyExists(let path): "A file named \(path) already exists or is already registered in this project."
        case .unsupportedFileEncoding: "This file is not valid UTF-8 text."
        case .noApprovedChanges: "Select at least one proposed edit before applying the plan."
        case .duplicateChangePath: "The plan contains the same file more than once. No files were changed."
        case .projectChangedSincePlan(let path):
            "The file \(path) changed after the plan was generated. Review the project again before applying."
        case .transactionFailed(let reason):
            "The project edit failed and Sharky attempted to restore earlier files. \(reason)"
        case .rollbackConflict(let path):
            "Sharky did not undo \(path) because it has changed since the agent applied it."
        }
    }
}
