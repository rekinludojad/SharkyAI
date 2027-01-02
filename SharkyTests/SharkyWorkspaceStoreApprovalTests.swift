import XCTest
@testable import Sharky

final class SharkyWorkspaceStoreApprovalTests: XCTestCase {
    func testOnlyApprovedChangesAreAppliedAndUndoRestoresThem() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let first = root.appendingPathComponent("First.swift")
        let second = root.appendingPathComponent("Second.swift")
        try "let value = 1\n".write(to: first, atomically: true, encoding: .utf8)
        try "let value = 2\n".write(to: second, atomically: true, encoding: .utf8)

        let store = SharkyWorkspaceStore(project: SharkyProject(name: "Approval Test", rootURL: root))
        let changes = [
            SharkyFileChange(relativePath: "First.swift", originalContent: "let value = 1\n",
                             proposedContent: "let value = 10\n", approval: .approved),
            SharkyFileChange(relativePath: "Second.swift", originalContent: "let value = 2\n",
                             proposedContent: "let value = 20\n", approval: .required)
        ]

        let backups = try store.applyApprovedChanges(changes)

        XCTAssertEqual(backups.map(\.relativePath), ["First.swift"])
        XCTAssertEqual(try String(contentsOf: first, encoding: .utf8), "let value = 10\n")
        XCTAssertEqual(try String(contentsOf: second, encoding: .utf8), "let value = 2\n")

        try store.rollback(backups)

        XCTAssertEqual(try String(contentsOf: first, encoding: .utf8), "let value = 1\n")
        XCTAssertEqual(try String(contentsOf: second, encoding: .utf8), "let value = 2\n")
    }

    func testStaleFileAbortsTheWholeApprovalBeforeAnyWrite() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let first = root.appendingPathComponent("First.swift")
        let second = root.appendingPathComponent("Second.swift")
        try "let value = 1\n".write(to: first, atomically: true, encoding: .utf8)
        try "let value = 99\n".write(to: second, atomically: true, encoding: .utf8)

        let store = SharkyWorkspaceStore(project: SharkyProject(name: "Stale Test", rootURL: root))
        let changes = [
            SharkyFileChange(relativePath: "First.swift", originalContent: "let value = 1\n",
                             proposedContent: "let value = 10\n", approval: .approved),
            SharkyFileChange(relativePath: "Second.swift", originalContent: "let value = 2\n",
                             proposedContent: "let value = 20\n", approval: .approved)
        ]

        XCTAssertThrowsError(try store.applyApprovedChanges(changes))
        XCTAssertEqual(try String(contentsOf: first, encoding: .utf8), "let value = 1\n")
        XCTAssertEqual(try String(contentsOf: second, encoding: .utf8), "let value = 99\n")
    }

    func testParentTraversalIsRejected() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let outside = root.deletingLastPathComponent().appendingPathComponent("Outside-\(UUID().uuidString).swift")
        defer { try? FileManager.default.removeItem(at: outside) }
        try "outside\n".write(to: outside, atomically: true, encoding: .utf8)

        let store = SharkyWorkspaceStore(project: SharkyProject(name: "Path Test", rootURL: root))
        let change = SharkyFileChange(relativePath: "../\(outside.lastPathComponent)",
                                      originalContent: "outside\n", proposedContent: "changed\n",
                                      approval: .approved)

        XCTAssertThrowsError(try store.applyApprovedChanges([change]))
        XCTAssertEqual(try String(contentsOf: outside, encoding: .utf8), "outside\n")
    }

    func testApprovedNewProjectSourcesAreRegisteredAndCanBeRolledBack() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let library = AppwrightProjectLibrary(
            root: root.appendingPathComponent("Projects", isDirectory: true)
        )
        let managedProject = try library.create(name: "Prompt Created App", template: .blank)
        let projectFolder = library.directory(for: managedProject)
        let project = SharkyProject(
            id: managedProject.id,
            name: managedProject.name,
            rootURL: projectFolder
        )
        let store = SharkyWorkspaceStore(project: project)
        let originalFileOrder = try library.persistedFileOrder(for: managedProject.id)
        let source = """
        import SwiftUI

        struct ContentView: View {
            var body: some View {
                Text("Created by Sharky")
            }
        }
        """
        let change = SharkyFileChange(
            relativePath: "ContentView.swift",
            originalContent: "",
            proposedContent: source,
            operation: .create,
            expectedManifestFileOrder: originalFileOrder,
            approval: .approved
        )

        let backups = try store.applyApprovedChanges([change])
        let savedProject = try library.load(managedProject.id)

        XCTAssertTrue(savedProject.fileOrder.contains("ContentView.swift"))
        XCTAssertEqual(
            try String(contentsOf: projectFolder.appendingPathComponent("ContentView.swift"), encoding: .utf8),
            source
        )

        try store.rollback(backups)
        let rolledBackProject = try library.load(managedProject.id)

        XCTAssertFalse(rolledBackProject.fileOrder.contains("ContentView.swift"))
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: projectFolder.appendingPathComponent("ContentView.swift").path
        ))
    }

    func testPromptCreatedAppCanReplaceStarterFilesAndAddSupportSources() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let library = AppwrightProjectLibrary(
            root: root.appendingPathComponent("Projects", isDirectory: true)
        )
        let managedProject = try library.create(name: "Prompt Created App", template: .blank)
        let projectFolder = library.directory(for: managedProject)
        let store = SharkyWorkspaceStore(
            project: SharkyProject(
                id: managedProject.id,
                name: managedProject.name,
                rootURL: projectFolder
            )
        )
        let originalFileOrder = try library.persistedFileOrder(for: managedProject.id)
        let originalApp = try store.readProjectFile(relativePath: "App.swift")
        let originalView = try store.readProjectFile(relativePath: "ContentView.swift")
        let replacementApp = """
        import SwiftUI

        @main
        struct GeneratedApp: App {
            var body: some Scene {
                WindowGroup { ContentView() }
            }
        }
        """
        let replacementView = """
        import SwiftUI

        struct ContentView: View {
            var body: some View {
                VStack {
                    Text("Created from the prompt")
                    DashboardView()
                }
            }
        }
        """
        let supportSource = """
        import SwiftUI

        struct DashboardView: View {
            var body: some View {
                Text("Support source")
            }
        }
        """
        let changes = [
            SharkyFileChange(
                relativePath: "App.swift",
                originalContent: originalApp,
                proposedContent: replacementApp,
                operation: .replace,
                approval: .approved
            ),
            SharkyFileChange(
                relativePath: "ContentView.swift",
                originalContent: originalView,
                proposedContent: replacementView,
                operation: .replace,
                approval: .approved
            ),
            SharkyFileChange(
                relativePath: "DashboardView.swift",
                originalContent: "",
                proposedContent: supportSource,
                operation: .create,
                expectedManifestFileOrder: originalFileOrder,
                approval: .approved
            )
        ]

        let backups = try store.applyApprovedChanges(changes)
        let savedProject = try library.load(managedProject.id)

        XCTAssertTrue(savedProject.fileOrder.contains("DashboardView.swift"))
        XCTAssertEqual(
            try store.readProjectFile(relativePath: "App.swift"),
            replacementApp
        )
        XCTAssertEqual(
            try store.readProjectFile(relativePath: "ContentView.swift"),
            replacementView
        )
        XCTAssertEqual(
            try store.readProjectFile(relativePath: "DashboardView.swift"),
            supportSource
        )

        try store.rollback(backups)
        let rolledBackProject = try library.load(managedProject.id)

        XCTAssertEqual(rolledBackProject.fileOrder, originalFileOrder)
        XCTAssertEqual(try store.readProjectFile(relativePath: "App.swift"), originalApp)
        XCTAssertEqual(try store.readProjectFile(relativePath: "ContentView.swift"), originalView)
        XCTAssertThrowsError(try store.readProjectFile(relativePath: "DashboardView.swift"))
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Sharky-Workspace-Approval-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
