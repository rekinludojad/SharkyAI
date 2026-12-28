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
}
