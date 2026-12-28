import AgentKit
import XCTest
@testable import Sharky

final class AppwrightProjectLibraryTests: XCTestCase {
    func testCreateAndManageSwiftFilesUpdatesTheManifest() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let library = AppwrightProjectLibrary(root: root.appendingPathComponent("Projects", isDirectory: true))
        let project = try library.create(name: "Regression App", template: .blank)
        let projectFolder = library.directory(for: project)

        XCTAssertNotNil(AppwrightProjectLibrary.locate(at: projectFolder))

        try library.addFile("Widget.swift", to: project.id)
        var saved = try library.store.load(project.id)
        XCTAssertTrue(saved.fileOrder.contains("Widget.swift"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: projectFolder.appendingPathComponent("Widget.swift").path))

        try library.renameFile("Widget.swift", to: "ProjectWidget.swift", in: project.id)
        saved = try library.store.load(project.id)
        XCTAssertFalse(saved.fileOrder.contains("Widget.swift"))
        XCTAssertTrue(saved.fileOrder.contains("ProjectWidget.swift"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: projectFolder.appendingPathComponent("Widget.swift").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: projectFolder.appendingPathComponent("ProjectWidget.swift").path))

        try library.deleteFile("ProjectWidget.swift", from: project.id)
        saved = try library.store.load(project.id)
        XCTAssertFalse(saved.fileOrder.contains("ProjectWidget.swift"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: projectFolder.appendingPathComponent("ProjectWidget.swift").path))
        XCTAssertNotNil(AppwrightProjectLibrary.locate(at: projectFolder))
    }


    func testBuildSettingsAndProjectNamePersistInTheManifest() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let library = AppwrightProjectLibrary(root: root.appendingPathComponent("Projects", isDirectory: true))
        let project = try library.create(name: "Settings App", template: .blank)

        let settings = BuildSettings(
            swiftMode: .six,
            strictConcurrency: .targeted,
            optimization: .release,
            customFlags: ["FEATURE_FLAG", "INTERNAL_BUILD"],
            sdkVersion: "27.2"
        )
        _ = try library.setBuildSettings(settings, for: project.id)
        _ = try library.rename(project.id, to: "Settings App Renamed")

        let reloaded = try library.load(project.id)
        XCTAssertEqual(reloaded.name, "Settings App Renamed")
        XCTAssertEqual(reloaded.displayName, "Settings App Renamed")
        XCTAssertEqual(reloaded.build, settings)
    }

    func testForeignFolderWithCopiedManifestIsNotTreatedAsManagedProject() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let projects = root.appendingPathComponent("Projects", isDirectory: true)
        let library = AppwrightProjectLibrary(root: projects)
        let project = try library.create(name: "Owned App", template: .blank)
        let originalFolder = library.directory(for: project)
        let foreignFolder = root.appendingPathComponent("ForeignFolder", isDirectory: true)
        try FileManager.default.copyItem(at: originalFolder, to: foreignFolder)

        XCTAssertNotNil(AppwrightProjectLibrary.locate(at: originalFolder))
        XCTAssertNil(AppwrightProjectLibrary.locate(at: foreignFolder))
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Sharky-Appwright-Tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
