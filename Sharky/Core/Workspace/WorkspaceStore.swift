import AgentKit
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

/// File operations for a user-selected project directory.
/// All paths are resolved through symlinks before they are accepted.
struct SharkyWorkspaceStore: Sendable {
    let project: SharkyProject

    private let textExtensions: Set<String> = [
        "swift", "md", "txt", "json", "yml", "yaml", "plist", "xml",
        "html", "css", "js", "ts", "tsx", "jsx", "py", "sh", "toml",
        "entitlements", "pbxproj", "strings", "xcconfig"
    ]

    private var excludedDirectories: Set<String> {
        var names: Set<String> = [
            ".git", ".build", "build", "DerivedData", "Pods", "Carthage",
            "node_modules", "vendor", "Frameworks", ".swiftpm", "dist",
            ".app", ".framework", ".xcassets", ".bundle", ".xcarchive"
        ]
        return names
    }

    func files(in directory: URL? = nil) throws -> [SharkyProjectFile] {
        let root = project.rootURL.standardizedFileURL.resolvingSymlinksInPath()
        let folder = (directory ?? root).standardizedFileURL.resolvingSymlinksInPath()
        let isManagedAppwrightProject = AppwrightProjectLibrary.locate(at: root) != nil
        let managedFiles: Set<String> = isManagedAppwrightProject
            ? ["project.json", "last-build.json", "last-launch.json", "Packages.resolved"]
            : []
        let agentStateDirectory = root.appendingPathComponent("agent", isDirectory: true).standardizedFileURL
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
            .filter { url in
                let parent = url.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath()
                return !(parent == root && managedFiles.contains(url.lastPathComponent))
            }
            .filter { url in
                guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey]), values.isDirectory == true else { return true }
                let isAppwrightAgentDirectory = isManagedAppwrightProject && url.standardizedFileURL == agentStateDirectory
                return !excludedDirectories.contains(url.lastPathComponent) && !isAppwrightAgentDirectory
            }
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

    /// Reads an existing project-relative text file after path, symlink and Appwright-manifest checks.
    /// AgentKit's proposed mutations use this read-only entry point to capture the original version.
    func readProjectFile(relativePath: String) throws -> String {
        let url = try validatedRelativeURL(relativePath)
        return try readTextFile(at: url)
    }

    func writeTextFile(_ text: String, to url: URL) throws {
        let safeURL = try validatedURL(for: url)
        let values = try safeURL.resourceValues(forKeys: [.isDirectoryKey])
        guard values.isDirectory != true else {
            throw SharkyWorkspaceError.unsupportedFileEncoding
        }
        try Data(text.utf8).write(to: safeURL, options: .atomic)
    }

    /// Collect a small, deterministic, text-only slice of the project for local inference.
    func projectContext(maxFiles: Int = 8, maxTotalBytes: Int = 16_000) throws -> [SharkyProjectContextFile] {
        let root = project.rootURL.standardizedFileURL.resolvingSymlinksInPath()
        guard FileManager.default.fileExists(atPath: root.path) else {
            throw SharkyWorkspaceError.projectNotFound
        }

        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            throw SharkyWorkspaceError.projectNotFound
        }

        let isManagedAppwrightProject = AppwrightProjectLibrary.locate(at: root) != nil
        let managedFiles: Set<String> = isManagedAppwrightProject
            ? ["project.json", "last-build.json", "last-launch.json", "Packages.resolved"]
            : []
        let agentStateDirectory = root.appendingPathComponent("agent", isDirectory: true).standardizedFileURL
        var collected: [SharkyProjectContextFile] = []
        var consumedBytes = 0

        while let candidate = enumerator.nextObject() as? URL {
            let values = try? candidate.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey])
            if values?.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }

            if values?.isDirectory == true {
                if excludedDirectories.contains(candidate.lastPathComponent) || (isManagedAppwrightProject && candidate.standardizedFileURL == agentStateDirectory) {
                    enumerator.skipDescendants()
                }
                continue
            }

            let parent = candidate.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath()
            let isManagedRootFile = parent == root && managedFiles.contains(candidate.lastPathComponent)
            guard !isManagedRootFile, textExtensions.contains(candidate.pathExtension.lowercased()) else { continue }
            let safeURL = candidate.standardizedFileURL.resolvingSymlinksInPath()
            guard isInsideProject(safeURL, root: root) else { continue }

            let fileSize = values?.fileSize ?? 0
            guard fileSize > 0, fileSize <= 5_000,
                  consumedBytes + fileSize <= maxTotalBytes else { continue }

            guard let text = try? readTextFile(at: safeURL),
                  text.utf8.count <= 5_000 else { continue }

            let rootPrefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
            guard safeURL.path.hasPrefix(rootPrefix) else { continue }
            let relativePath = String(safeURL.path.dropFirst(rootPrefix.count))
            guard !relativePath.isEmpty else { continue }
            collected.append(SharkyProjectContextFile(relativePath: relativePath, content: text))
            consumedBytes += text.utf8.count

            if collected.count >= maxFiles { break }
        }

        return collected.sorted {
            let lhsPriority = contextPriority($0.relativePath)
            let rhsPriority = contextPriority($1.relativePath)
            if lhsPriority != rhsPriority { return lhsPriority < rhsPriority }
            return $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending
        }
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
        if let library = AppwrightProjectLibrary.locate(at: root) {
            // Do not call ProjectStore.load here. Appwright load() reconciles all on-disk
            // Swift files into fileOrder, which would silently adopt an orphan before
            // the approval check. Read the persisted manifest snapshot instead.
            let manifestURL = root.appendingPathComponent(ProjectStore.manifestName)
            let data = try Data(contentsOf: manifestURL)
            let manifest = try JSONDecoder().decode(Project.self, from: data)
            guard manifest.id == project.id,
                  library.directory(for: manifest).standardizedFileURL.resolvingSymlinksInPath() == root,
                  !relativePath.contains("/"),
                  manifest.fileOrder.contains(relativePath) else {
                throw SharkyWorkspaceError.fileNotInProjectManifest(relativePath)
            }
        }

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
