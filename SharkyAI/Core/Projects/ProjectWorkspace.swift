import Foundation
import Observation

struct ProjectReference: Identifiable, Hashable {
    let id: String
    let name: String
    let url: URL
    let modifiedAt: Date
}

struct ProjectFile: Identifiable, Hashable {
    let relativePath: String
    let url: URL
    let size: Int
    let modifiedAt: Date

    var id: String { relativePath }
    var name: String { url.lastPathComponent }
}

struct ProjectSourceFile: Sendable {
    let path: String
    let contents: String
}

enum ProjectWorkspaceError: LocalizedError {
    case invalidName
    case duplicateProject
    case notAFolder
    case unsafePath
    case fileTooLarge
    case notText
    case missingFile
    case unsafeEdit
    case noChanges
    case emptyProject
    case projectTooLarge
    case tooManyFiles

    var errorDescription: String? {
        switch self {
        case .invalidName: "Choose a project name with at least one letter or number."
        case .duplicateProject: "A project with this name already exists."
        case .notAFolder: "Select a project folder."
        case .unsafePath: "This file path is outside the project or uses a symbolic link."
        case .fileTooLarge: "This file is too large to open safely in the editor."
        case .notText: "This file is not UTF-8 text."
        case .missingFile: "The selected file no longer exists."
        case .unsafeEdit: "The proposed edit no longer matches the file exactly. Nothing was changed."
        case .noChanges: "The agent did not propose any file changes."
        case .emptyProject: "The selected folder contains no importable text files."
        case .projectTooLarge: "The import exceeds the 100 MB project limit."
        case .tooManyFiles: "The project contains more than 5,000 files."
        }
    }
}

@MainActor
@Observable
final class ProjectWorkspace {
    private(set) var projects: [ProjectReference] = []
    private let fileManager = FileManager.default

    private var rootURL: URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("SharkyAI/Projects", isDirectory: true)
    }

    init() {
        reload()
    }

    func reload() {
        do {
            try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
            let urls = try fileManager.contentsOfDirectory(
                at: rootURL,
                includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            )
            projects = urls.compactMap { url in
                guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey]),
                      values.isDirectory == true
                else { return nil }
                return ProjectReference(
                    id: url.lastPathComponent,
                    name: url.lastPathComponent,
                    url: url,
                    modifiedAt: values.contentModificationDate ?? .distantPast
                )
            }
            .sorted { $0.modifiedAt > $1.modifiedAt }
        } catch {
            projects = []
        }
    }

    @discardableResult
    func createProject(named rawName: String) throws -> ProjectReference {
        let name = Self.safeName(rawName)
        guard !name.isEmpty else { throw ProjectWorkspaceError.invalidName }
        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let url = rootURL.appendingPathComponent(name, isDirectory: true)
        guard !fileManager.fileExists(atPath: url.path) else { throw ProjectWorkspaceError.duplicateProject }
        try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        let project = ProjectReference(id: name, name: name, url: url, modifiedAt: .now)
        reload()
        return project
    }

    @discardableResult
    func importProject(from sourceURL: URL) throws -> ProjectReference {
        let hasAccess = sourceURL.startAccessingSecurityScopedResource()
        defer { if hasAccess { sourceURL.stopAccessingSecurityScopedResource() } }

        let values = try sourceURL.resourceValues(forKeys: [.isDirectoryKey])
        guard values.isDirectory == true else { throw ProjectWorkspaceError.notAFolder }
        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)

        let name = Self.safeName(sourceURL.deletingPathExtension().lastPathComponent)
        guard !name.isEmpty else { throw ProjectWorkspaceError.invalidName }
        let destination = uniqueURL(named: name)
        try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)
        do {
            var bytes = 0
            var count = 0
            try copyDirectory(sourceURL, to: destination, bytes: &bytes, count: &count)
            guard count > 0 else { throw ProjectWorkspaceError.emptyProject }
        } catch {
            try? fileManager.removeItem(at: destination)
            throw error
        }

        let project = ProjectReference(id: destination.lastPathComponent, name: destination.lastPathComponent, url: destination, modifiedAt: .now)
        reload()
        return project
    }

    func files(for project: ProjectReference) -> [ProjectFile] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        guard let enumerator = fileManager.enumerator(at: project.url, includingPropertiesForKeys: keys, options: []) else {
            return []
        }
        let ignored: Set<String> = [".git", ".build", ".sharkyai", "DerivedData", "node_modules", "Pods", "Carthage", "build", "Vendor", "dist", "coverage", ".next", ".DS_Store"]
        var result: [ProjectFile] = []

        while let url = enumerator.nextObject() as? URL {
            let name = url.lastPathComponent
            if ignored.contains(name) {
                enumerator.skipDescendants()
                continue
            }
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isSymbolicLink != true else { continue }
            if values.isDirectory == true { continue }
            guard (values.fileSize ?? 0) <= 512_000,
                  Self.textExtensions.contains(url.pathExtension.lowercased()) else { continue }
            let relative = String(url.path.dropFirst(project.url.path.count + 1))
            guard !relative.isEmpty else { continue }
            result.append(ProjectFile(relativePath: relative, url: url, size: values.fileSize ?? 0, modifiedAt: values.contentModificationDate ?? .distantPast))
        }
        return result.sorted { $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending }
    }

    func readText(_ relativePath: String, in project: ProjectReference) throws -> String {
        let url = try safeURL(relativePath, in: project)
        guard fileManager.fileExists(atPath: url.path) else { throw ProjectWorkspaceError.missingFile }
        let attributes = try fileManager.attributesOfItem(atPath: url.path)
        let size = (attributes[.size] as? NSNumber)?.intValue ?? 0
        guard size <= 512_000 else { throw ProjectWorkspaceError.fileTooLarge }
        let data = try Data(contentsOf: url, options: [.mappedIfSafe])
        guard let text = String(data: data, encoding: .utf8) else { throw ProjectWorkspaceError.notText }
        return text
    }

    func writeText(_ text: String, to relativePath: String, in project: ProjectReference) throws {
        let url = try safeURL(relativePath, in: project)
        guard fileManager.fileExists(atPath: url.path) else { throw ProjectWorkspaceError.missingFile }
        guard text.utf8.count <= 512_000 else { throw ProjectWorkspaceError.fileTooLarge }
        try Data(text.utf8).write(to: url, options: .atomic)
        reload()
    }

    func contextFiles(for project: ProjectReference, query: String = "", limit: Int = 8, characterBudget: Int = 24_000) -> [ProjectSourceFile] {
        let allowed: Set<String> = ["swift", "yml", "yaml", "json", "plist", "xcconfig", "md", "py", "sh", "metal", "pbxproj", "xcscheme"]
        let tokens = query.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).filter { $0.count > 2 }
        func priority(_ file: ProjectFile) -> Int {
            let path = file.relativePath.lowercased()
            let extensionName = file.url.pathExtension.lowercased()
            let matches = tokens.filter { path.contains($0) }.count
            if matches > 0 { return max(0, 3 - matches) }
            if path == "readme.md" || path == "project.yml" || path == "package.swift" { return 4 }
            if extensionName == "swift" && (path.contains("/app/") || path.contains("/core/") || path.contains("/features/")) { return 5 }
            if extensionName == "swift" { return 6 }
            return 7
        }
        let candidates = files(for: project)
            .filter { allowed.contains($0.url.pathExtension.lowercased()) && $0.size <= 32_000 }
            .sorted {
                let left = priority($0), right = priority($1)
                return left == right
                    ? $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending
                    : left < right
            }

        var remaining = characterBudget
        var context: [ProjectSourceFile] = []
        for file in candidates {
            guard context.count < limit, remaining > 500,
                  let text = try? readText(file.relativePath, in: project) else { continue }
            let clipped = String(text.prefix(min(7_000, remaining)))
            guard !clipped.isEmpty else { continue }
            context.append(ProjectSourceFile(path: file.relativePath, contents: clipped))
            remaining -= clipped.count
        }
        return context
    }

    @discardableResult
    func apply(_ proposal: CodingEditProposal, to project: ProjectReference, allowedPaths: Set<String>) throws -> Int {
        guard !proposal.changes.isEmpty else { throw ProjectWorkspaceError.noChanges }
        guard proposal.changes.count <= 12 else { throw ProjectWorkspaceError.unsafeEdit }

        struct PreparedEdit {
            let path: String
            let url: URL
            let original: String
            let updated: String
        }

        var seen = Set<String>()
        var prepared: [PreparedEdit] = []

        for edit in proposal.changes {
            guard allowedPaths.contains(edit.path),
                  seen.insert(edit.path).inserted,
                  !edit.expectedText.isEmpty else { throw ProjectWorkspaceError.unsafeEdit }
            let url = try safeURL(edit.path, in: project)
            let original = try readText(edit.path, in: project)
            let occurrences = original.components(separatedBy: edit.expectedText).count - 1
            guard occurrences == 1 else { throw ProjectWorkspaceError.unsafeEdit }
            guard edit.replacementText.utf8.count <= 512_000 else { throw ProjectWorkspaceError.fileTooLarge }
            let updated = original.replacingOccurrences(of: edit.expectedText, with: edit.replacementText)
            guard updated.utf8.count <= 512_000 else { throw ProjectWorkspaceError.fileTooLarge }
            prepared.append(PreparedEdit(path: edit.path, url: url, original: original, updated: updated))
        }

        let backupBase = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let backupRoot = backupBase
            .appendingPathComponent("SharkyAI/Backups", isDirectory: true)
            .appendingPathComponent(project.id, isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: backupRoot, withIntermediateDirectories: true)
        for edit in prepared {
            let backupURL = backupRoot.appendingPathComponent(edit.path)
            try fileManager.createDirectory(at: backupURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(edit.original.utf8).write(to: backupURL, options: .atomic)
        }

        var written: [PreparedEdit] = []
        do {
            for edit in prepared {
                try Data(edit.updated.utf8).write(to: edit.url, options: .atomic)
                written.append(edit)
            }
        } catch {
            for edit in written {
                try? Data(edit.original.utf8).write(to: edit.url, options: .atomic)
            }
            throw error
        }

        reload()
        return prepared.count
    }

    private func safeURL(_ relativePath: String, in project: ProjectReference) throws -> URL {
        let components = relativePath.split(separator: "/", omittingEmptySubsequences: false)
        guard !relativePath.isEmpty,
              !relativePath.hasPrefix("/"),
              !components.isEmpty,
              !components.contains(".."),
              !components.contains(".")
        else { throw ProjectWorkspaceError.unsafePath }

        let base = project.url.standardizedFileURL
        let url = base.appendingPathComponent(relativePath).standardizedFileURL
        guard url.path.hasPrefix(base.path + "/"),
              Self.textExtensions.contains(url.pathExtension.lowercased()) else {
            throw ProjectWorkspaceError.unsafePath
        }

        var cursor = base
        for component in components {
            cursor.appendPathComponent(String(component))
            if let values = try? cursor.resourceValues(forKeys: [.isSymbolicLinkKey]), values.isSymbolicLink == true {
                throw ProjectWorkspaceError.unsafePath
            }
        }
        return url
    }

    private static let textExtensions: Set<String> = [
        "swift", "yml", "yaml", "json", "plist", "xcconfig", "xcstrings", "xcprivacy",
        "entitlements", "md", "txt", "py", "sh", "metal", "toml", "xml", "strings", "csv",
        "pbxproj", "xcworkspacedata", "xcscheme", "xcsettings"
    ]

    private func copyDirectory(_ source: URL, to destination: URL, bytes: inout Int, count: inout Int) throws {
        let ignored: Set<String> = [
            ".git", ".build", ".swiftpm", "DerivedData", "node_modules", "Pods",
            "Carthage", "build", "Vendor", "dist", "coverage", ".next", ".DS_Store",
            ".app", ".framework", ".xcframework", ".dSYM", ".mlmodelc",
            ".ssh", ".aws", ".azure", ".gnupg", "secrets", "credentials", "certificates"
        ]
        let sensitiveFileNames: Set<String> = [
            "id_rsa", "id_ed25519", "id_ecdsa", "id_dsa", ".netrc", "netrc",
            ".npmrc", ".pypirc", ".dockercfg", "auth.json", "credentials.json",
            "secrets.json", "service-account.json"
        ]
        let blockedExtensions: Set<String> = [
            "p12", "p8", "mobileprovision", "provisionprofile", "cer", "crt", "key", "pem",
            "env", "ipa", "zip", "tar", "gz", "7z", "rar", "dmg", "pkg", "gguf", "mlmodelc",
            "app", "framework", "xcframework", "dsym"
        ]
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        for child in try fileManager.contentsOfDirectory(at: source, includingPropertiesForKeys: keys, options: []) {
            let name = child.lastPathComponent
            let lowerName = name.lowercased()
            let ext = child.pathExtension.lowercased()
            let looksLikeSecret = sensitiveFileNames.contains(lowerName)
                || lowerName.hasSuffix(".token")
                || lowerName.hasSuffix(".secret")
                || lowerName.contains("service-account")
                || lowerName.contains("firebase-adminsdk")
                || lowerName.contains("_credentials.")
                || lowerName.contains("_secret.")
            if ignored.contains(name) || name.hasPrefix(".env") || blockedExtensions.contains(ext) || looksLikeSecret { continue }
            let values = try child.resourceValues(forKeys: Set(keys))
            guard values.isSymbolicLink != true else { continue }
            let target = destination.appendingPathComponent(name)
            if values.isDirectory == true {
                try fileManager.createDirectory(at: target, withIntermediateDirectories: true)
                try copyDirectory(child, to: target, bytes: &bytes, count: &count)
            } else if values.isRegularFile == true {
                let size = values.fileSize ?? 0
                guard size <= 10 * 1_024 * 1_024 else { continue }
                bytes += size
                guard bytes <= 100 * 1_024 * 1_024 else { throw ProjectWorkspaceError.projectTooLarge }
                try fileManager.copyItem(at: child, to: target)
                count += 1
                guard count <= 5_000 else { throw ProjectWorkspaceError.tooManyFiles }
            }
        }
    }

    private func uniqueURL(named name: String) -> URL {
        var candidate = rootURL.appendingPathComponent(name, isDirectory: true)
        var suffix = 2
        while fileManager.fileExists(atPath: candidate.path) {
            candidate = rootURL.appendingPathComponent("\(name)-\(suffix)", isDirectory: true)
            suffix += 1
        }
        return candidate
    }

    private static func safeName(_ input: String) -> String {
        let characters = input.trimmingCharacters(in: .whitespacesAndNewlines).map { character -> Character in
            character.isLetter || character.isNumber || "-_.".contains(character) ? character : "-"
        }
        return String(characters).trimmingCharacters(in: CharacterSet(charactersIn: ".-"))
    }
}
