import Foundation

/// File operations for a user-selected project directory.
/// The store deliberately rejects paths that escape the project root.
struct SharkyWorkspaceStore: Sendable {
    let project: SharkyProject

    func files(in directory: URL? = nil) throws -> [SharkyProjectFile] {
        let root = project.rootURL.standardizedFileURL
        let folder = (directory ?? root).standardizedFileURL
        guard isInsideProject(folder, root: root) else {
            throw SharkyWorkspaceError.fileOutsideProject
        }

        let urls = try FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.isDirectoryKey, .isHiddenKey],
            options: [.skipsHiddenFiles]
        )

        return try urls.map { url in
            let values = try url.resourceValues(forKeys: [.isDirectoryKey])
            return SharkyProjectFile(url: url, isDirectory: values.isDirectory ?? false)
        }
        .sorted {
            if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    func readTextFile(at url: URL) throws -> String {
        let safeURL = url.standardizedFileURL
        guard isInsideProject(safeURL, root: project.rootURL.standardizedFileURL) else {
            throw SharkyWorkspaceError.fileOutsideProject
        }
        let data = try Data(contentsOf: safeURL)
        guard let text = String(data: data, encoding: .utf8) else {
            throw SharkyWorkspaceError.unsupportedFileEncoding
        }
        return text
    }

    func writeTextFile(_ text: String, to url: URL) throws {
        let safeURL = url.standardizedFileURL
        guard isInsideProject(safeURL, root: project.rootURL.standardizedFileURL) else {
            throw SharkyWorkspaceError.fileOutsideProject
        }
        try Data(text.utf8).write(to: safeURL, options: .atomic)
    }

    private func isInsideProject(_ candidate: URL, root: URL) -> Bool {
        let rootPath = root.path.hasSuffix("/") ? root.path : root.path + "/"
        return candidate.path == root.path || candidate.path.hasPrefix(rootPath)
    }
}
