import Foundation

/// File operations for a user-selected project directory.
/// All paths are resolved through symlinks before they are accepted.
struct SharkyWorkspaceStore: Sendable {
    let project: SharkyProject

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
        let root = project.rootURL.standardizedFileURL.resolvingSymlinksInPath()
        let safeURL = url.standardizedFileURL.resolvingSymlinksInPath()
        guard isInsideProject(safeURL, root: root) else {
            throw SharkyWorkspaceError.fileOutsideProject
        }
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
        let root = project.rootURL.standardizedFileURL.resolvingSymlinksInPath()
        let safeURL = url.standardizedFileURL.resolvingSymlinksInPath()
        guard isInsideProject(safeURL, root: root) else {
            throw SharkyWorkspaceError.fileOutsideProject
        }
        let values = try safeURL.resourceValues(forKeys: [.isDirectoryKey])
        guard values.isDirectory != true else {
            throw SharkyWorkspaceError.unsupportedFileEncoding
        }
        try Data(text.utf8).write(to: safeURL, options: .atomic)
    }

    private func isInsideProject(_ candidate: URL, root: URL) -> Bool {
        let candidatePath = candidate.standardizedFileURL.resolvingSymlinksInPath().path
        let rootPath = root.standardizedFileURL.resolvingSymlinksInPath().path
        let rootPrefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        return candidatePath == rootPath || candidatePath.hasPrefix(rootPrefix)
    }
}
