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
    let operation: SharkyFileChangeOperation

    init(
        relativePath: String,
        originalContent: String,
        appliedContent: String,
        operation: SharkyFileChangeOperation = .replace
    ) {
        self.relativePath = relativePath
        self.originalContent = originalContent
        self.appliedContent = appliedContent
        self.operation = operation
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

    private var excludedDirectories: Set<String> {
        var names: Set<String> = [
            ".git", ".build", "build", "DerivedData", "Pods", "Carthage",
            "node_modules", "vendor", "Frameworks", ".swiftpm", "dist",
            ".app", ".framework", ".xcassets", ".bundle", ".xcarchive"
        ]
        return Set(names.map { $0.lowercased() })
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
                return !excludedDirectories.contains(url.lastPathComponent.lowercased()) && !isAppwrightAgentDirectory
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

    /// Returns the contents of a registered app source, or nil when the name is safe for a new app source.
    /// Orphaned on-disk files are rejected instead of being silently adopted into the manifest.
    func newSourceManifestSnapshot(relativePath: String) throws -> [String] {
        let (_, library) = try validatedNewAppwrightFile(relativePath)
        return try persistedManifest(for: library).fileOrder
    }

    func readProjectFileOrNil(relativePath: String) throws -> String? {
        guard !relativePath.contains("/") else { throw SharkyWorkspaceError.fileOutsideProject }
        let url = try validatedRelativeURL(relativePath, requiringManifestMember: false)

        guard let library = AppwrightProjectLibrary.locate(at: project.rootURL) else {
            // Ordinary workspace folders still support reviewed replacement edits. Only
            // source creation requires an Appwright manifest so the build target can be updated.
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw SharkyWorkspaceError.appwrightProjectRequiredForCreation
            }
            return try readTextFile(at: url)
        }

        let manifest = try persistedManifest(for: library)
        if manifest.fileOrder.contains(relativePath) {
            return try readTextFile(at: url)
        }
        if manifest.fileOrder.contains(where: { $0.caseInsensitiveCompare(relativePath) == .orderedSame }) {
            throw SharkyWorkspaceError.fileNotInProjectManifest(relativePath)
        }
        guard !FileManager.default.fileExists(atPath: url.path) else {
            throw SharkyWorkspaceError.fileNotInProjectManifest(relativePath)
        }
        guard case .app = try library.store.projectPath(relativePath) else {
            throw SharkyWorkspaceError.fileOutsideProject
        }
        try ensureNoUntrackedSwiftSources(in: library, manifest: manifest)
        return nil
    }

    func writeTextFile(_ text: String, to url: URL) throws {
        let safeURL = try validatedURL(for: url)
        let values = try safeURL.resourceValues(forKeys: [.isDirectoryKey])
        guard values.isDirectory != true else {
            throw SharkyWorkspaceError.unsupportedFileEncoding
        }
        try Data(text.utf8).write(to: safeURL, options: .atomic)
    }

    /// Indexes every eligible text source and ranks candidates before loading the best-fitting
    /// complete files. The full project is scanned, but source contents are not all retained in memory.
    func projectContext(matching request: String, maxTotalBytes: Int = 32_000) throws -> [SharkyProjectContextFile] {
        let byteBudget = max(0, maxTotalBytes)
        guard byteBudget > 0 else { return [] }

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
        let requestTerms = Set(
            request.lowercased()
                .split { !$0.isLetter && !$0.isNumber }
                .map(String.init)
                .filter { $0.count >= 3 }
        )

        struct Candidate {
            let url: URL
            let relativePath: String
            let byteCount: Int
            let score: Int
        }

        var candidates: [Candidate] = []

        while let candidateURL = enumerator.nextObject() as? URL {
            let values = try? candidateURL.resourceValues(
                forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]
            )

            if values?.isSymbolicLink == true {
                enumerator.skipDescendants()
                continue
            }

            if values?.isDirectory == true {
                if excludedDirectories.contains(candidateURL.lastPathComponent.lowercased())
                    || (isManagedAppwrightProject && candidateURL.standardizedFileURL == agentStateDirectory) {
                    enumerator.skipDescendants()
                }
                continue
            }

            guard textExtensions.contains(candidateURL.pathExtension.lowercased()) else { continue }
            let parent = candidateURL.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath()
            guard !(parent == root && managedFiles.contains(candidateURL.lastPathComponent)) else { continue }

            let declaredSize = values?.fileSize ?? 0
            guard declaredSize > 0, declaredSize <= byteBudget else { continue }

            let safeURL = candidateURL.standardizedFileURL.resolvingSymlinksInPath()
            guard isInsideProject(safeURL, root: root),
                  let text = try? readTextFile(at: safeURL) else { continue }

            let actualSize = text.utf8.count
            guard actualSize > 0, actualSize <= byteBudget else { continue }

            let rootPrefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
            guard safeURL.path.hasPrefix(rootPrefix) else { continue }
            let relativePath = String(safeURL.path.dropFirst(rootPrefix.count))
            guard !relativePath.isEmpty else { continue }

            let pathLowercased = relativePath.lowercased()
            let contentLowercased = text.lowercased()
            let pathMatches = requestTerms.reduce(into: 0) { count, term in
                if pathLowercased.contains(term) { count += 1 }
            }
            let contentMatches = requestTerms.reduce(into: 0) { count, term in
                if contentLowercased.contains(term) { count += 1 }
            }
            let score = (pathMatches * 100) + (contentMatches * 8) + max(0, 30 - contextPriority(relativePath) * 10)

            candidates.append(
                Candidate(
                    url: safeURL,
                    relativePath: relativePath,
                    byteCount: actualSize,
                    score: score
                )
            )
        }

        candidates.sort {
            if $0.score != $1.score { return $0.score > $1.score }
            let lhsPriority = contextPriority($0.relativePath)
            let rhsPriority = contextPriority($1.relativePath)
            if lhsPriority != rhsPriority { return lhsPriority < rhsPriority }
            return $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending
        }

        var selected: [SharkyProjectContextFile] = []
        var consumedBytes = 0
        for candidate in candidates {
            guard candidate.byteCount <= byteBudget - consumedBytes,
                  let text = try? readTextFile(at: candidate.url) else { continue }
            let actualSize = text.utf8.count
            guard actualSize > 0, actualSize <= byteBudget - consumedBytes else { continue }

            selected.append(
                SharkyProjectContextFile(relativePath: candidate.relativePath, content: text)
            )
            consumedBytes += actualSize
            if consumedBytes == byteBudget { break }
        }

        return selected
    }

    /// Apply only explicitly approved changes. Existing contents and new-file collisions are checked before the first write.
    /// New sources are inserted through Appwright's ProjectStore so project.json remains authoritative.
    func applyApprovedChanges(_ changes: [SharkyFileChange]) throws -> [SharkyAppliedFileBackup] {
        let approved = changes.filter { $0.approval == .approved && $0.hasChanges }
        guard !approved.isEmpty else { throw SharkyWorkspaceError.noApprovedChanges }

        var seenPaths = Set<String>()
        var prepared: [(change: SharkyFileChange, url: URL, library: AppwrightProjectLibrary?)] = []
        for change in approved {
            guard seenPaths.insert(change.relativePath.lowercased()).inserted else {
                throw SharkyWorkspaceError.duplicateChangePath
            }
            switch change.operation {
            case .replace:
                let url = try validatedRelativeURL(change.relativePath)
                let current = try readTextFile(at: url)
                guard current == change.originalContent else {
                    throw SharkyWorkspaceError.projectChangedSincePlan(change.relativePath)
                }
                prepared.append((change, url, nil))

            case .create:
                guard change.originalContent.isEmpty,
                      let expectedManifestFileOrder = change.expectedManifestFileOrder else {
                    throw SharkyWorkspaceError.projectChangedSincePlan(ProjectStore.manifestName)
                }
                let (url, library) = try validatedNewAppwrightFile(
                    change.relativePath,
                    expectedManifestFileOrder: expectedManifestFileOrder
                )
                prepared.append((change, url, library))
            }
        }

        let createSnapshots = prepared.compactMap { item in
            item.change.operation == .create ? item.change.expectedManifestFileOrder : nil
        }
        if let firstSnapshot = createSnapshots.first,
           createSnapshots.contains(where: { $0 != firstSnapshot }) {
            throw SharkyWorkspaceError.projectChangedSincePlan(ProjectStore.manifestName)
        }
        var currentManifestFileOrder = createSnapshots.first

        var backups: [SharkyAppliedFileBackup] = []
        do {
            for item in prepared {
                switch item.change.operation {
                case .replace:
                    try writeTextFile(item.change.proposedContent, to: item.url)
                    backups.append(
                        SharkyAppliedFileBackup(
                            relativePath: item.change.relativePath,
                            originalContent: item.change.originalContent,
                            appliedContent: item.change.proposedContent,
                            operation: .replace
                        )
                    )

                case .create:
                    guard let library = item.library else {
                        throw SharkyWorkspaceError.appwrightProjectRequiredForCreation
                    }
                    guard let expectedManifestFileOrder = currentManifestFileOrder else {
                        throw SharkyWorkspaceError.projectChangedSincePlan(ProjectStore.manifestName)
                    }
                    try library.addReviewedFile(
                        item.change.relativePath,
                        contents: item.change.proposedContent,
                        to: project.id,
                        expectedFileOrder: expectedManifestFileOrder
                    )
                    currentManifestFileOrder = expectedManifestFileOrder + [item.change.relativePath]
                    backups.append(
                        SharkyAppliedFileBackup(
                            relativePath: item.change.relativePath,
                            originalContent: "",
                            appliedContent: item.change.proposedContent,
                            operation: .create
                        )
                    )
                }
            }
        } catch {
            for backup in backups.reversed() {
                switch backup.operation {
                case .replace:
                    if let url = try? validatedRelativeURL(backup.relativePath) {
                        try? writeTextFile(backup.originalContent, to: url)
                    }
                case .create:
                    if let (url, library) = try? registeredAppwrightFile(backup.relativePath),
                       (try? readTextFile(at: url)) == backup.appliedContent {
                        try? library.deleteReviewedFile(
                            backup.relativePath,
                            appliedContents: backup.appliedContent,
                            from: project.id
                        )
                    }
                }
            }
            throw SharkyWorkspaceError.transactionFailed(error.localizedDescription)
        }
        return backups
    }

    /// Restore the previous state only if no one has changed the applied file since.
    func rollback(_ backups: [SharkyAppliedFileBackup]) throws {
        var prepared: [(backup: SharkyAppliedFileBackup, url: URL, library: AppwrightProjectLibrary?)] = []
        for backup in backups.reversed() {
            switch backup.operation {
            case .replace:
                let url = try validatedRelativeURL(backup.relativePath)
                let current = try readTextFile(at: url)
                guard current == backup.appliedContent else {
                    throw SharkyWorkspaceError.rollbackConflict(backup.relativePath)
                }
                prepared.append((backup, url, nil))

            case .create:
                let (url, library) = try registeredAppwrightFile(backup.relativePath)
                let current = try readTextFile(at: url)
                guard current == backup.appliedContent else {
                    throw SharkyWorkspaceError.rollbackConflict(backup.relativePath)
                }
                prepared.append((backup, url, library))
            }
        }

        var restored: [SharkyAppliedFileBackup] = []
        do {
            for item in prepared {
                switch item.backup.operation {
                case .replace:
                    try writeTextFile(item.backup.originalContent, to: item.url)
                case .create:
                    guard let library = item.library else {
                        throw SharkyWorkspaceError.appwrightProjectRequiredForCreation
                    }
                    try library.deleteReviewedFile(
                        item.backup.relativePath,
                        appliedContents: item.backup.appliedContent,
                        from: project.id
                    )
                }
                restored.append(item.backup)
            }
        } catch {
            for backup in restored.reversed() {
                switch backup.operation {
                case .replace:
                    if let url = try? validatedRelativeURL(backup.relativePath) {
                        try? writeTextFile(backup.appliedContent, to: url)
                    }
                case .create:
                    if let library = AppwrightProjectLibrary.locate(at: project.rootURL) {
                        if let order = try? library.persistedFileOrder(for: project.id) {
                            try? library.addReviewedFile(
                                backup.relativePath,
                                contents: backup.appliedContent,
                                to: project.id,
                                expectedFileOrder: order
                            )
                        }
                    }
                }
            }
            throw SharkyWorkspaceError.transactionFailed(error.localizedDescription)
        }
    }

    private func validatedRelativeURL(
        _ relativePath: String,
        requiringManifestMember: Bool = true
    ) throws -> URL {
        try validateRelativePathSyntax(relativePath)
        let root = project.rootURL.standardizedFileURL.resolvingSymlinksInPath()
        let entries = try FileManager.default.contentsOfDirectory(atPath: root.path)
        let hasManifestEntry = entries.contains(ProjectStore.manifestName)
        var library: AppwrightProjectLibrary?
        if hasManifestEntry {
            let manifestURL = root.appendingPathComponent(ProjectStore.manifestName)
            let attributes = try FileManager.default.attributesOfItem(atPath: manifestURL.path)
            guard (attributes[.type] as? FileAttributeType) == .typeRegular,
                  let located = AppwrightProjectLibrary.locate(at: root) else {
                throw SharkyWorkspaceError.fileNotInProjectManifest(relativePath)
            }
            library = located
        }

        if requiringManifestMember, let library {
            let manifest = try persistedManifest(for: library)
            guard !relativePath.contains("/"),
                  manifest.fileOrder.contains(relativePath) else {
                throw SharkyWorkspaceError.fileNotInProjectManifest(relativePath)
            }
        }

        let candidate = URL(fileURLWithPath: relativePath, relativeTo: root).standardizedFileURL
        let attributes = try? FileManager.default.attributesOfItem(atPath: candidate.path)
        if let fileType = attributes?[.type] as? FileAttributeType, fileType == .typeSymbolicLink {
            throw SharkyWorkspaceError.fileOutsideProject
        }
        return try validatedURL(for: candidate)
    }

    /// ProjectStore.load() adopts every root-level .swift file into fileOrder.
    /// Refuse to call its add/delete methods while orphaned sources exist, so a tool call cannot
    /// turn an unrelated file into a managed build input as a side effect.
    private func ensureNoUntrackedSwiftSources(
        in library: AppwrightProjectLibrary,
        manifest: Project
    ) throws {
        let root = project.rootURL.standardizedFileURL.resolvingSymlinksInPath()
        guard library.directory(for: manifest).standardizedFileURL.resolvingSymlinksInPath() == root else {
            throw SharkyWorkspaceError.projectNotFound
        }
        let onDisk = try FileManager.default.contentsOfDirectory(atPath: root.path)
            .filter { $0.hasSuffix(".swift") && !$0.hasPrefix(".") }
        let registered = Set(manifest.fileOrder)
        if let orphan = onDisk.first(where: { !registered.contains($0) }) {
            throw SharkyWorkspaceError.fileNotInProjectManifest(orphan)
        }
        if let missing = manifest.fileOrder.first(where: { !onDisk.contains($0) }) {
            throw SharkyWorkspaceError.projectChangedSincePlan(missing)
        }
        guard onDisk.count == manifest.fileOrder.count else {
            throw SharkyWorkspaceError.projectChangedSincePlan(ProjectStore.manifestName)
        }
    }

    private func validatedNewAppwrightFile(
        _ relativePath: String,
        expectedManifestFileOrder: [String]? = nil
    ) throws -> (URL, AppwrightProjectLibrary) {
        try validateRelativePathSyntax(relativePath)
        guard !relativePath.contains("/") else {
            throw SharkyWorkspaceError.fileOutsideProject
        }
        let root = project.rootURL.standardizedFileURL.resolvingSymlinksInPath()
        guard let library = AppwrightProjectLibrary.locate(at: root) else {
            throw SharkyWorkspaceError.appwrightProjectRequiredForCreation
        }
        let manifest = try persistedManifest(for: library)
        try ensureNoUntrackedSwiftSources(in: library, manifest: manifest)
        if let expectedManifestFileOrder, manifest.fileOrder != expectedManifestFileOrder {
            throw SharkyWorkspaceError.projectChangedSincePlan(ProjectStore.manifestName)
        }
        try ProjectStore.validateFileName(
            relativePath,
            existing: manifest.fileOrder,
            reserved: library.store.reservedFileNames
        )
        guard case .app = try library.store.projectPath(relativePath) else {
            throw SharkyWorkspaceError.fileOutsideProject
        }
        let entries = try FileManager.default.contentsOfDirectory(atPath: root.path)
        guard !entries.contains(where: { $0.caseInsensitiveCompare(relativePath) == .orderedSame }) else {
            throw SharkyWorkspaceError.projectFileAlreadyExists(relativePath)
        }
        let url = try validatedRelativeURL(relativePath, requiringManifestMember: false)
        return (url, library)
    }

    private func registeredAppwrightFile(_ relativePath: String) throws -> (URL, AppwrightProjectLibrary) {
        let url = try validatedRelativeURL(relativePath)
        guard let library = AppwrightProjectLibrary.locate(at: project.rootURL) else {
            throw SharkyWorkspaceError.appwrightProjectRequiredForCreation
        }
        let manifest = try persistedManifest(for: library)
        try ensureNoUntrackedSwiftSources(in: library, manifest: manifest)
        return (url, library)
    }

    private func persistedManifest(for library: AppwrightProjectLibrary) throws -> Project {
        let root = project.rootURL.standardizedFileURL.resolvingSymlinksInPath()
        let manifestURL = root.appendingPathComponent(ProjectStore.manifestName)
        let attributes = try FileManager.default.attributesOfItem(atPath: manifestURL.path)
        guard (attributes[.type] as? FileAttributeType) == .typeRegular else {
            throw SharkyWorkspaceError.fileNotInProjectManifest(ProjectStore.manifestName)
        }
        let data = try Data(contentsOf: manifestURL)
        let manifest = try JSONDecoder().decode(Project.self, from: data)
        guard manifest.id == project.id,
              library.directory(for: manifest).standardizedFileURL.resolvingSymlinksInPath() == root else {
            throw SharkyWorkspaceError.projectNotFound
        }
        return manifest
    }

    private func validateRelativePathSyntax(_ relativePath: String) throws {
        let components = relativePath.split(separator: "/", omittingEmptySubsequences: false)
        guard !relativePath.isEmpty,
              !relativePath.hasPrefix("/"),
              !relativePath.contains("\\"),
              !relativePath.contains("\0"),
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            throw SharkyWorkspaceError.fileOutsideProject
        }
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
