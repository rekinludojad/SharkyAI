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
        guard let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(Project.self, from: data) else { return nil }

        let library = AppwrightProjectLibrary(root: folder.deletingLastPathComponent())
        let expected = library.directory(for: manifest).standardizedFileURL.resolvingSymlinksInPath()
        let actual = folder.standardizedFileURL.resolvingSymlinksInPath()
        guard expected == actual,
              library.store.list().projects.contains(where: { $0.id == manifest.id }) else { return nil }
        return library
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

    func load(_ projectID: UUID) throws -> Project {
        try store.load(projectID)
    }

    func rename(_ projectID: UUID, to name: String) throws -> Project {
        try store.rename(projectID, to: name)
    }

    func setBuildSettings(_ settings: BuildSettings, for projectID: UUID) throws -> Project {
        try store.setBuildSettings(projectID, settings)
    }
}
