import AgentKit
import EditRunKit
import Foundation

/// Owns the Appwright-format project library inside Sharky's app container.
struct AppwrightProjectLibrary {
    let store: ProjectStore

    init(root: URL = URL.documentsDirectory.appendingPathComponent("Projects", isDirectory: true)) {
        store = ProjectStore(
            root: root,
            defaultSDKVersion: { AppwrightEngineCatalog.defaultDeviceSDKVersion }
        )
    }

    func list() -> [Project] {
        store.list().projects
    }

    func create(name: String, template: ProjectTemplate) throws -> Project {
        try store.create(name: name, template: template)
    }

    func directory(for project: Project) -> URL {
        store.directory(project.id)
    }

    /// Finds a project at its canonical <library>/<UUID> location. A random project.json
    /// in an ordinary folder is not enough to claim Appwright ownership.
    static func locate(at folder: URL) -> AppwrightProjectLibrary? {
        let manifestURL = folder.appendingPathComponent(ProjectStore.manifestName)
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: manifestURL.path),
              (attributes[.type] as? FileAttributeType) == .typeRegular,
              let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(Project.self, from: data) else { return nil }

        let library = AppwrightProjectLibrary(root: folder.deletingLastPathComponent())
        let expected = library.directory(for: manifest).standardizedFileURL.resolvingSymlinksInPath()
        let actual = folder.standardizedFileURL.resolvingSymlinksInPath()
        guard expected == actual,
              library.store.list().projects.contains(where: { $0.id == manifest.id }) else { return nil }
        return library
    }

    /// Adds a reviewed app source without invoking ProjectStore.load()'s automatic
    /// reconciliation. The proposal's fileOrder snapshot must still be current.
    func addReviewedFile(
        _ name: String,
        contents: String,
        to projectID: UUID,
        expectedFileOrder: [String]
    ) throws {
        let directory = store.directory(projectID).standardizedFileURL.resolvingSymlinksInPath()
        let manifestURL = directory.appendingPathComponent(ProjectStore.manifestName)
        let originalData = try Data(contentsOf: manifestURL)
        let original = try decodeManifest(originalData, expectedID: projectID, directory: directory)
        guard original.fileOrder == expectedFileOrder else {
            throw SharkyWorkspaceError.projectChangedSincePlan(ProjectStore.manifestName)
        }
        try ensureCleanSourceInventory(original, in: directory)
        try ProjectStore.validateFileName(name, existing: original.fileOrder, reserved: store.reservedFileNames)
        guard case .app = try store.projectPath(name) else {
            throw SharkyWorkspaceError.fileOutsideProject
        }

        let target = directory.appendingPathComponent(name)
        var updated = original
        updated.fileOrder.append(name)
        let updatedData = try encodeManifest(updated)

        // ProjectStore.addFile() calls load(), which can auto-adopt another root-level Swift
        // file created after review. Write a hidden staging file, then move it into place without
        // overwriting a source that appeared after preflight.
        let staged = directory.appendingPathComponent(".sharky-create-\(UUID().uuidString).tmp")
        do {
            try Data(contents.utf8).write(to: staged, options: .atomic)
            try FileManager.default.moveItem(at: staged, to: target)
        } catch {
            try? FileManager.default.removeItem(at: staged)
            throw error
        }
        do {
            guard try Data(contentsOf: manifestURL) == originalData else {
                throw SharkyWorkspaceError.projectChangedSincePlan(ProjectStore.manifestName)
            }
            let expected = expectedFileOrder + [name]
            try ensureExactSourceInventory(expected, in: directory)
            try updatedData.write(to: manifestURL, options: .atomic)

            let savedData = try Data(contentsOf: manifestURL)
            let saved = try decodeManifest(savedData, expectedID: projectID, directory: directory)
            try ensureExactSourceInventory(expected, in: directory)
            guard saved.fileOrder == expected else {
                if savedData == updatedData {
                    try originalData.write(to: manifestURL, options: .atomic)
                    try? removeFileIfContentsMatch(target, contents)
                }
                throw SharkyWorkspaceError.projectChangedSincePlan(ProjectStore.manifestName)
            }
        } catch {
            if let currentData = try? Data(contentsOf: manifestURL) {
                if currentData == updatedData {
                    // The manifest write succeeded but a later verification/read failed.
                    // Roll back only while the manifest is still exactly our own version.
                    try? originalData.write(to: manifestURL, options: .atomic)
                    try? removeFileIfContentsMatch(target, contents)
                } else if currentData == originalData {
                    // The manifest never committed; remove only the file created by this call.
                    try? removeFileIfContentsMatch(target, contents)
                } else if let currentManifest = try? decodeManifest(
                    currentData,
                    expectedID: projectID,
                    directory: directory
                ), !currentManifest.fileOrder.contains(name) {
                    // A concurrent manifest change won the race before our registration. Clean
                    // up our source if it is still our exact file, but preserve adopted files.
                    try? removeFileIfContentsMatch(target, contents)
                }
            }
            throw error
        }
    }

    /// Removes an agent-created source only while its reviewed contents and manifest membership match.
    func deleteReviewedFile(
        _ name: String,
        appliedContents: String,
        from projectID: UUID
    ) throws {
        let directory = store.directory(projectID).standardizedFileURL.resolvingSymlinksInPath()
        let manifestURL = directory.appendingPathComponent(ProjectStore.manifestName)
        let originalData = try Data(contentsOf: manifestURL)
        let original = try decodeManifest(originalData, expectedID: projectID, directory: directory)
        try ensureCleanSourceInventory(original, in: directory)
        guard original.fileOrder.contains(name) else {
            throw SharkyWorkspaceError.fileNotInProjectManifest(name)
        }

        let target = directory.appendingPathComponent(name)
        let attributes = try FileManager.default.attributesOfItem(atPath: target.path)
        guard (attributes[.type] as? FileAttributeType) == .typeRegular else {
            throw SharkyWorkspaceError.fileOutsideProject
        }
        let current = try String(contentsOf: target, encoding: .utf8)
        guard current == appliedContents else {
            throw SharkyWorkspaceError.rollbackConflict(name)
        }
        guard try Data(contentsOf: manifestURL) == originalData else {
            throw SharkyWorkspaceError.projectChangedSincePlan(ProjectStore.manifestName)
        }

        // Stage the file outside the source inventory, then remove only its manifest entry.
        // ProjectStore.deleteFile() calls load() and could otherwise adopt an unrelated orphan.
        let staged = directory.appendingPathComponent(".sharky-undo-\(UUID().uuidString).tmp")
        try FileManager.default.moveItem(at: target, to: staged)
        var committedManifestData: Data?
        do {
            let stagedContents = try String(contentsOf: staged, encoding: .utf8)
            guard stagedContents == appliedContents else {
                throw SharkyWorkspaceError.rollbackConflict(name)
            }
            var updated = original
            updated.fileOrder.removeAll { $0 == name }
            let expected = original.fileOrder.filter { $0 != name }
            try ensureExactSourceInventory(expected, in: directory)
            let updatedData = try encodeManifest(updated)
            guard try Data(contentsOf: manifestURL) == originalData else {
                throw SharkyWorkspaceError.projectChangedSincePlan(ProjectStore.manifestName)
            }

            try updatedData.write(to: manifestURL, options: .atomic)
            committedManifestData = updatedData
            let savedData = try Data(contentsOf: manifestURL)
            let saved = try decodeManifest(savedData, expectedID: projectID, directory: directory)
            try ensureExactSourceInventory(expected, in: directory)
            guard saved.fileOrder == expected else {
                throw SharkyWorkspaceError.projectChangedSincePlan(ProjectStore.manifestName)
            }
            try FileManager.default.removeItem(at: staged)
        } catch {
            if let committedManifestData,
               (try? Data(contentsOf: manifestURL)) == committedManifestData {
                try? originalData.write(to: manifestURL, options: .atomic)
            }
            if FileManager.default.fileExists(atPath: staged.path),
               !FileManager.default.fileExists(atPath: target.path) {
                try? FileManager.default.moveItem(at: staged, to: target)
            }
            throw error
        }
    }

    func persistedFileOrder(for projectID: UUID) throws -> [String] {
        let directory = store.directory(projectID).standardizedFileURL.resolvingSymlinksInPath()
        let data = try Data(contentsOf: directory.appendingPathComponent(ProjectStore.manifestName))
        return try decodeManifest(data, expectedID: projectID, directory: directory).fileOrder
    }

    private func decodeManifest(_ data: Data, expectedID: UUID, directory: URL) throws -> Project {
        let manifestURL = directory.appendingPathComponent(ProjectStore.manifestName)
        let attributes = try FileManager.default.attributesOfItem(atPath: manifestURL.path)
        guard (attributes[.type] as? FileAttributeType) == .typeRegular else {
            throw SharkyWorkspaceError.fileNotInProjectManifest(ProjectStore.manifestName)
        }
        let manifest = try JSONDecoder().decode(Project.self, from: data)
        let expectedDirectory = store.directory(expectedID).standardizedFileURL.resolvingSymlinksInPath()
        guard manifest.id == expectedID, expectedDirectory == directory else {
            throw SharkyWorkspaceError.fileNotInProjectManifest(ProjectStore.manifestName)
        }
        return manifest
    }

    private func encodeManifest(_ project: Project) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(project)
    }

    private func sourceNames(in directory: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasSuffix(".swift") && !$0.hasPrefix(".") }
    }

    private func ensureCleanSourceInventory(_ project: Project, in directory: URL) throws {
        try ensureExactSourceInventory(project.fileOrder, in: directory)
    }

    private func ensureExactSourceInventory(_ expected: [String], in directory: URL) throws {
        let actual = try sourceNames(in: directory)
        guard actual.count == expected.count, Set(actual) == Set(expected) else {
            if let orphan = actual.first(where: { !expected.contains($0) }) {
                throw SharkyWorkspaceError.fileNotInProjectManifest(orphan)
            }
            let missing = expected.first(where: { !actual.contains($0) }) ?? ProjectStore.manifestName
            throw SharkyWorkspaceError.projectChangedSincePlan(missing)
        }
    }

    private func removeFileIfContentsMatch(_ url: URL, _ contents: String) throws {
        guard let current = try? String(contentsOf: url, encoding: .utf8), current == contents else {
            return
        }
        try FileManager.default.removeItem(at: url)
    }

    func addFile(_ name: String, to projectID: UUID) throws {
        _ = try store.addFile(projectID, name: name)
    }

    func renameFile(_ oldName: String, to newName: String, in projectID: UUID) throws {
        _ = try store.renameFile(projectID, from: oldName, to: newName)
    }

    func deleteFile(_ name: String, from projectID: UUID) throws {
        _ = try store.deleteFile(projectID, name: name)
    }

    /// Loads a managed project only when its persisted Swift source inventory is already
    /// consistent. ProjectStore.load() reconciles disk files into fileOrder, so call it only
    /// after a non-mutating manifest/inventory preflight and verify that it did not adopt a
    /// source that appeared between the preflight and load.
    func load(_ projectID: UUID) throws -> Project {
        let directory = store.directory(projectID).standardizedFileURL.resolvingSymlinksInPath()
        let manifestURL = directory.appendingPathComponent(ProjectStore.manifestName)
        let originalData = try Data(contentsOf: manifestURL)
        let original = try decodeManifest(originalData, expectedID: projectID, directory: directory)
        try ensureCleanSourceInventory(original, in: directory)

        let loaded = try store.load(projectID)
        let reconciledData = try Data(contentsOf: manifestURL)
        let reconciled = try decodeManifest(reconciledData, expectedID: projectID, directory: directory)
        guard reconciled.fileOrder == original.fileOrder else {
            // load() may have reconciled a source that appeared during the operation. Restore
            // only our own just-written reconciliation, never a later concurrent manifest edit.
            if (try? Data(contentsOf: manifestURL)) == reconciledData {
                try? originalData.write(to: manifestURL, options: .atomic)
            }
            throw SharkyWorkspaceError.projectChangedSincePlan(ProjectStore.manifestName)
        }
        try ensureCleanSourceInventory(reconciled, in: directory)
        return loaded
    }

    func rename(_ projectID: UUID, to name: String) throws -> Project {
        try store.rename(projectID, to: name)
    }

    func setBuildSettings(_ settings: BuildSettings, for projectID: UUID) throws -> Project {
        try store.setBuildSettings(projectID, settings)
    }
}
