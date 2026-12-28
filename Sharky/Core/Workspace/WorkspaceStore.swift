import Foundation

/// A bounded text file included in the coding agent's project context.
struct SharkyProjectContextFile: Sendable {
    let relativePath: String
    let content: String
}

/// A reversible record for one file written by an approved agent transaction.
struct SharkyAppliedFileBackup: Identifiable, Sendable {
    var id: String { relativePath }
    let relativePath: String
    let originalContent: String
    let appliedContent: String
}

/// Model-aware limits for project context collection. Callers can tune these values
/// to the selected model and available device memory without changing workspace code.
struct SharkyProjectContextBudget: Sendable, Equatable {
    var maxFiles: Int
    var maxTotalBytes: Int
    var maxFileBytes: Int

    static let balanced = SharkyProjectContextBudget(
        maxFiles: 64,
        maxTotalBytes: 512_000,
        maxFileBytes: 64_000
    )

    init(maxFiles: Int, maxTotalBytes: Int, maxFileBytes: Int) {
        self.maxFiles = max(0, maxFiles)
        self.maxTotalBytes = max(0, maxTotalBytes)
        self.maxFileBytes = max(0, maxFileBytes)
    }
}

/// File operations for a user-selected project directory.
/// All paths are resolved through symlinks before they are accepted.
struct SharkyWorkspaceStore: Sendable {
    let project: SharkyProject

    private let textExtensions: Set<String> = [
        "swift", "md", "txt", "json", "yml", "yaml", "plist", "xml",
        "html", "css", "js", "ts", "tsx", "jsx", "py", "sh", "toml",
        "entitlements", "pbxproj", "strings", "xcconfig"
    ]

    private let excludedDirectories: Set<String> = [
        ".git", ".build", "build", "DerivedData", "Pods", "Carthage",
        "node_modules", "vendor", "Frameworks", ".swiftpm", "dist",
        ".app", ".framework", ".xcassets", ".bundle", ".xcarchive"
    ]

    func files(in directory: URL? = nil) throws -> [SharkyProjectFile] {
        let root = project.rootURL.standardizedFileURL.resolvingSymlinksInPath()
        let folder = (directory ?? root).standardizedFileURL.resolvingSymlinksInPath()
        guard isInsideProject(folder, root: root) else {
            throw SharkyWorkspaceError.fileOutsideProject
        }

        let urls = try FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.isDirectoryKey, .isHiddenKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        )

        return try urls
            .filter { isInsideProject($0, root: root) }
            .map { url in
                let resolvedURL = url.standardizedFileURL.resolvingSymlinksInPath()
                let values = try resolvedURL.resourceValues(forKeys: [.isDirectoryKey])
                return SharkyProjectFile(url: resolvedURL, isDirectory: values.isDirectory ?? false)
            }
            .sorted {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
    }

    func readTextFile(at url: URL) throws -> String {
        let safeURL = try validatedURL(for: url)
        let values = try safeURL.resourceValues(forKeys: [.isDirectoryKey])
        guard values.isDirectory != true else {
            throw SharkyWorkspaceError.unsupportedFileEncoding
        }
        let data = try Data(contentsOf: safeURL)
        guard let text = String(data: data, encoding: .utf8) else {
            throw SharkyWorkspaceError.unsupportedFileEncoding
        }
        return text
    }

    func writeTextFile(_ text: String, to url: URL) throws {
        let safeURL = try validatedURL(for: url)
        let values = try safeURL.resourceValues(forKeys: [.isDirectoryKey])
        guard values.isDirectory != true else {
            throw SharkyWorkspaceError.unsupportedFileEncoding
        }
        try Data(text.utf8).write(to: safeURL, options: .atomic)
    }

    /// Collect a deterministic, text-only project context using caller-selected limits.
    /// Candidate paths are ranked before reading so directory enumeration order cannot
    /// accidentally exclude the most useful Swift and project configuration files.
    func projectContext(
        budget: SharkyProjectContextBudget = .balanced
    ) throws -> [SharkyProjectContextFile] {
        let root = project.rootURL.standardizedFileURL.resolvingSymlinksInPath()
        guard FileManager.default.fileExists(atPath: root.path) else {
            throw SharkyWorkspaceError.projectNotFound
        }
        guard budget.maxFiles > 0, budget.maxTotalBytes > 0, budget.maxFileBytes > 0 else {
            return []
        }

        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            throw SharkyWorkspaceError.projectNotFound
        }

        var candidates: [(url: URL, relativePath: String, fileSize: Int)] = []
        let rootPrefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
        while let candidate = enumerator.nextObject() as? URL {
            let values = try? candidate.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey])
            if values?.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }
            if values?.isDirectory == true {
                if excludedDirectories.contains(candidate.lastPathComponent) {
                    enumerator.skipDescendants()
                }
                continue
            }
            guard textExtensions.contains(candidate.pathExtension.lowercased()) else { continue }
            let safeURL = candidate.standardizedFileURL.resolvingSymlinksInPath()
            guard isInsideProject(safeURL, root: root), safeURL.path.hasPrefix(rootPrefix) else { continue }
            let relativePath = String(safeURL.path.dropFirst(rootPrefix.count))
            guard !relativePath.isEmpty else { continue }
            candidates.append((safeURL, relativePath, values?.fileSize ?? 0))
        }

        candidates.sort {
            let lhsPriority = contextPriority($0.relativePath)
            let rhsPriority = contextPriority($1.relativePath)
            if lhsPriority != rhsPriority { return lhsPriority < rhsPriority }
            return $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending
        }

        var collected: [SharkyProjectContextFile] = []
        var consumedBytes = 0
        for candidate in candidates {
            guard collected.count < budget.maxFiles,
                  candidate.fileSize > 0,
                  candidate.fileSize <= budget.maxFileBytes,
                  consumedBytes + candidate.fileSize <= budget.maxTotalBytes else { continue }
            guard let text = try? readTextFile(at: candidate.url),
                  text.utf8.count <= budget.maxFileBytes,
                  consumedBytes + text.utf8.count <= budget.maxTotalBytes else { continue }
            collected.append(SharkyProjectContextFile(relativePath: candidate.relativePath, content: text))
            consumedBytes += text.utf8.count
        }
        return collected
    }

    /// Apply only explicitly approved edits. Existing contents are checked before any write.
    /// If one write fails, all earlier writes in this transaction are restored.
    func applyApprovedChanges(_ changes: [SharkyFileChange]) throws -> [SharkyAppliedFileBackup] {
        let approved = changes.filter { $0.approval == .approved && $0.hasChanges }
        guard !approved.isEmpty else { throw SharkyWorkspaceError.noApprovedChanges }

        var seenPaths = Set<String>()
        var prepared: [(change: SharkyFileChange, url: URL)] = []
        for change in approved {
            guard seenPaths.insert(change.relativePath).inserted else {
                throw SharkyWorkspaceError.duplicateChangePath
            }
            let url = try validatedRelativeURL(change.relativePath)
            let current = try readTextFile(at: url)
            guard current == change.originalContent else {
                throw SharkyWorkspaceError.projectChangedSincePlan(change.relativePath)
            }
            prepared.append((change, url))
        }

        var backups: [SharkyAppliedFileBackup] = []
        do {
            for item in prepared {
                try writeTextFile(item.change.proposedContent, to: item.url)
                backups.append(
                    SharkyAppliedFileBackup(
                        relativePath: item.change.relativePath,
                        originalContent: item.change.originalContent,
                        appliedContent: item.change.proposedContent
                    )
                )
            }
        } catch {
            for backup in backups.reversed() {
                if let url = try? validatedRelativeURL(backup.relativePath) {
                    try? writeTextFile(backup.originalContent, to: url)
                }
            }
            throw SharkyWorkspaceError.transactionFailed(error.localizedDescription)
        }
        return backups
    }

    /// Restore the previous version only if no one has changed the applied file since.
    func rollback(_ backups: [SharkyAppliedFileBackup]) throws {
        var prepared: [(backup: SharkyAppliedFileBackup, url: URL)] = []
        for backup in backups.reversed() {
            let url = try validatedRelativeURL(backup.relativePath)
            let current = try readTextFile(at: url)
            guard current == backup.appliedContent else {
                throw SharkyWorkspaceError.rollbackConflict(backup.relativePath)
            }
            prepared.append((backup, url))
        }

        var restored: [SharkyAppliedFileBackup] = []
        do {
            for item in prepared {
                try writeTextFile(item.backup.originalContent, to: item.url)
                restored.append(item.backup)
            }
        } catch {
            for backup in restored.reversed() {
                if let item = prepared.first(where: { $0.backup.relativePath == backup.relativePath }) {
                    try? writeTextFile(backup.appliedContent, to: item.url)
                }
            }
            throw SharkyWorkspaceError.transactionFailed(error.localizedDescription)
        }
    }

    private func validatedRelativeURL(_ relativePath: String) throws -> URL {
        let components = relativePath.split(separator: "/", omittingEmptySubsequences: false)
        guard !relativePath.isEmpty,
              !relativePath.hasPrefix("/"),
              !relativePath.contains("\\"),
              !relativePath.contains("\0"),
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            throw SharkyWorkspaceError.fileOutsideProject
        }
        let root = project.rootURL.standardizedFileURL.resolvingSymlinksInPath()
        let candidate = URL(fileURLWithPath: relativePath, relativeTo: root).standardizedFileURL
        return try validatedURL(for: candidate)
    }

    private func validatedURL(for url: URL) throws -> URL {
        let root = project.rootURL.standardizedFileURL.resolvingSymlinksInPath()
        let safeURL = url.standardizedFileURL.resolvingSymlinksInPath()
        guard isInsideProject(safeURL, root: root) else {
            throw SharkyWorkspaceError.fileOutsideProject
        }
        return safeURL
    }

    private func isInsideProject(_ candidate: URL, root: URL) -> Bool {
        let candidatePath = candidate.standardizedFileURL.resolvingSymlinksInPath().path
        let rootPath = root.standardizedFileURL.resolvingSymlinksInPath().path
        let rootPrefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        return candidatePath == rootPath || candidatePath.hasPrefix(rootPrefix)
    }

    private func contextPriority(_ path: String) -> Int {
        let name = URL(fileURLWithPath: path).lastPathComponent.lowercased()
        if ["readme.md", "project.yml", "package.swift", "info.plist"].contains(name) { return 0 }
        if name.hasSuffix(".swift") { return 1 }
        if name.hasSuffix(".yml") || name.hasSuffix(".yaml") || name.hasSuffix(".json") { return 2 }
        return 3
    }
}
