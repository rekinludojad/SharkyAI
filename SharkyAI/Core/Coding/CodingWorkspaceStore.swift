import Foundation
import Observation

struct CodingProject: Identifiable, Codable, Hashable {
    let id: UUID
    let name: String
    let folderName: String
    let createdAt: Date
}

struct CodingFile: Identifiable, Hashable {
    var id: String { path }
    let path: String
    let size: Int
}

@MainActor
@Observable
final class CodingWorkspaceStore {
    private(set) var projects: [CodingProject] = []
    private(set) var selectedProjectID: UUID?
    private(set) var selectedFilePath: String?
    var content = ""
    var status: String?

    private let manager = FileManager.default
    private let maximumImportBytes = 40 * 1_024 * 1_024
    private let maximumFileBytes = 256 * 1_024
    private let excludedDirectories: Set<String> = [
        ".git", ".build", ".swiftpm", "DerivedData", "build", "node_modules",
        "Pods", "Carthage", "Vendor", "dist", "coverage", ".next"
    ]

    init() {
        try? manager.createDirectory(at: rootURL, withIntermediateDirectories: true)
        loadProjects()
        selectedProjectID = projects.first?.id
    }

    var selectedProject: CodingProject? {
        projects.first { $0.id == selectedProjectID }
    }

    var selectedFile: CodingFile? {
        files.first { $0.path == selectedFilePath }
    }

    var files: [CodingFile] {
        guard let projectURL else { return [] }
        guard let enumerator = manager.enumerator(
            at: projectURL,
            includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey],
            options: []
        ) else { return [] }

        var result: [CodingFile] = []
        while let url = enumerator.nextObject() as? URL {
            let name = url.lastPathComponent
            if excludedDirectories.contains(name) {
                enumerator.skipDescendants()
                continue
            }
            guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
                  values.isSymbolicLink != true,
                  values.isRegularFile == true,
                  let size = values.fileSize,
                  size <= maximumFileBytes else { continue }
            let relative = String(url.path.dropFirst(projectURL.path.count + 1))
            result.append(CodingFile(path: relative, size: size))
            if result.count >= 1_500 { break }
        }
        return result.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    func selectProject(_ project: CodingProject) {
        selectedProjectID = project.id
        selectedFilePath = nil
        content = ""
        status = nil
    }

    func selectFile(_ file: CodingFile) {
        guard let projectURL else { return }
        let url = projectURL.appendingPathComponent(file.path).standardizedFileURL
        guard isInsideProject(url, root: projectURL) else {
            status = "This file path is outside the project."
            return
        }
        do {
            let data = try Data(contentsOf: url)
            guard data.count <= maximumFileBytes, let text = String(data: data, encoding: .utf8) else {
                status = "This file is too large or is not UTF-8 text."
                return
            }
            selectedFilePath = file.path
            content = text
            status = nil
        } catch {
            status = "Could not open this file: \(error.localizedDescription)"
        }
    }

    func importProject(from source: URL) throws {
        let hasAccess = source.startAccessingSecurityScopedResource()
        defer { if hasAccess { source.stopAccessingSecurityScopedResource() } }

        let id = UUID()
        let folderName = id.uuidString
        let destination = rootURL.appendingPathComponent(folderName, isDirectory: true)
        try manager.createDirectory(at: destination, withIntermediateDirectories: true)
        do {
            var importedBytes = 0
            var importedFiles = 0
            try copyDirectory(source, to: destination, bytes: &importedBytes, files: &importedFiles)
            guard importedFiles > 0 else {
                throw WorkspaceError.emptyProject
            }
            let project = CodingProject(
                id: id,
                name: source.deletingPathExtension().lastPathComponent,
                folderName: folderName,
                createdAt: Date()
            )
            projects.insert(project, at: 0)
            selectedProjectID = id
            selectedFilePath = nil
            content = ""
            do {
                try saveProjects()
            } catch {
                projects.removeAll { $0.id == id }
                throw error
            }
            status = "Imported \(importedFiles) files."
        } catch {
            try? manager.removeItem(at: destination)
            throw error
        }
    }

    func saveCurrentContent() throws {
        guard let projectURL, let selectedFilePath else {
            throw WorkspaceError.noSelectedFile
        }
        let target = projectURL.appendingPathComponent(selectedFilePath).standardizedFileURL
        guard isInsideProject(target, root: projectURL) else {
            throw WorkspaceError.invalidPath
        }
        guard content.utf8.count <= maximumFileBytes else {
            throw WorkspaceError.fileTooLarge
        }
        let values = try target.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else {
            throw WorkspaceError.invalidPath
        }
        try Data(content.utf8).write(to: target, options: .atomic)
        status = "Saved \\(selectedFilePath)."
    }

    func accept(_ proposal: CodingEditDraft, for path: String, in projectID: UUID) throws {
        guard selectedProjectID == projectID,
              let project = projects.first(where: { $0.id == projectID }) else {
            throw WorkspaceError.projectChanged
        }
        let projectURL = rootURL.appendingPathComponent(project.folderName, isDirectory: true)
        let target = projectURL.appendingPathComponent(path).standardizedFileURL
        guard isInsideProject(target, root: projectURL) else {
            throw WorkspaceError.invalidPath
        }
        let values = try target.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else {
            throw WorkspaceError.invalidPath
        }
        guard proposal.replacement.utf8.count <= maximumFileBytes else {
            throw WorkspaceError.fileTooLarge
        }
        try Data(proposal.replacement.utf8).write(to: target, options: .atomic)
        if selectedFilePath == path { content = proposal.replacement }
        status = "Changes saved to \\(path)."
    }

    private var rootURL: URL {
        manager.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SharkyProjects", isDirectory: true)
    }

    private var projectURL: URL? {
        guard let project = selectedProject else { return nil }
        return rootURL.appendingPathComponent(project.folderName, isDirectory: true)
    }

    private var metadataURL: URL {
        rootURL.appendingPathComponent("projects.json")
    }

    private func loadProjects() {
        guard let data = try? Data(contentsOf: metadataURL),
              let saved = try? JSONDecoder().decode([CodingProject].self, from: data) else { return }
        projects = saved.filter { manager.fileExists(atPath: rootURL.appendingPathComponent($0.folderName).path) }
    }

    private func saveProjects() throws {
        let data = try JSONEncoder().encode(projects)
        try data.write(to: metadataURL, options: .atomic)
    }

    private func copyDirectory(_ source: URL, to destination: URL, bytes: inout Int, files: inout Int) throws {
        for child in try manager.contentsOfDirectory(
            at: source,
            includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey],
            options: []
        ) {
            let name = child.lastPathComponent
            if name == ".DS_Store" || excludedDirectories.contains(name) { continue }
            let values = try child.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            guard values.isSymbolicLink != true else { continue }
            let target = destination.appendingPathComponent(name)
            if values.isDirectory == true {
                try manager.createDirectory(at: target, withIntermediateDirectories: true)
                try copyDirectory(child, to: target, bytes: &bytes, files: &files)
            } else if values.isRegularFile == true {
                let size = values.fileSize ?? 0
                guard size <= maximumFileBytes else { continue }
                bytes += size
                guard bytes <= maximumImportBytes else { throw WorkspaceError.projectTooLarge }
                try manager.copyItem(at: child, to: target)
                files += 1
                guard files <= 5_000 else { throw WorkspaceError.tooManyFiles }
            }
        }
    }

    private func isInsideProject(_ url: URL, root: URL) -> Bool {
        url.path.hasPrefix(root.standardizedFileURL.path + "/")
    }

    enum WorkspaceError: LocalizedError {
        case emptyProject, noSelectedFile, invalidPath, fileTooLarge, projectTooLarge, tooManyFiles, projectChanged

        var errorDescription: String? {
            switch self {
            case .emptyProject: "The selected folder contains no importable files."
            case .noSelectedFile: "Select a file first."
            case .invalidPath: "The requested file path is not valid."
            case .fileTooLarge: "The generated file is too large to save."
            case .projectTooLarge: "This project exceeds the 40 MB import limit."
            case .tooManyFiles: "This project contains more than 5,000 files."
            case .projectChanged: "The active project changed while the proposal was being generated. Generate it again for the selected project."
            }
        }
    }
}
