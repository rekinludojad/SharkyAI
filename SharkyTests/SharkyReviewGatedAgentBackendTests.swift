import AgentKit
import XCTest
@testable import Sharky

final class SharkyReviewGatedAgentBackendTests: XCTestCase {
    func testWriteFileBecomesPendingProposalWithoutChangingDisk() throws {
        let (root, store) = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }

        let source = "struct ContentView { let title = \"Old\" }\n"
        let file = root.appendingPathComponent("ContentView.swift")
        try source.write(to: file, atomically: true, encoding: .utf8)

        let backend = SharkyLlamaAgentBackend(
            modelURL: root.appendingPathComponent("unused.gguf"),
            modelID: "test-model",
            workspaceStore: store
        )
        let replacement = "struct ContentView { let title = \"New\" }\n"
        let arguments = JSONValue.object([
            "name": .string("ContentView.swift"),
            "contents": .string(replacement)
        ])

        let proposal = try backend.makeProposal(toolName: "write_file", arguments: arguments)

        XCTAssertEqual(proposal.relativePath, "ContentView.swift")
        XCTAssertEqual(proposal.originalContent, source)
        XCTAssertEqual(proposal.proposedContent, replacement)
        XCTAssertEqual(proposal.approval, .required)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), source)
    }

    func testEditFileUsesAgentKitExactReplacementValidatorAndCreatesReviewProposal() throws {
        let (root, store) = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }

        let source = "struct ContentView { var title = \"Old\" }\n"
        let file = root.appendingPathComponent("ContentView.swift")
        try source.write(to: file, atomically: true, encoding: .utf8)

        let backend = SharkyLlamaAgentBackend(
            modelURL: root.appendingPathComponent("unused.gguf"),
            modelID: "test-model",
            workspaceStore: store
        )
        let arguments = JSONValue.object([
            "name": .string("ContentView.swift"),
            "edits": .array([
                .object([
                    "old_text": .string("Old"),
                    "new_text": .string("New"),
                    "replace_all": .bool(false)
                ])
            ])
        ])

        let proposal = try backend.makeProposal(toolName: "edit_file", arguments: arguments)

        XCTAssertEqual(proposal.originalContent, source)
        XCTAssertEqual(proposal.proposedContent, "struct ContentView { var title = \"New\" }\n")
        XCTAssertEqual(proposal.approval, .required)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), source)
    }

    func testRejectsPathTraversalBeforeReadingAnyProjectFile() throws {
        let (root, store) = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }

        let backend = SharkyLlamaAgentBackend(
            modelURL: root.appendingPathComponent("unused.gguf"),
            modelID: "test-model",
            workspaceStore: store
        )
        let arguments = JSONValue.object([
            "name": .string("../Outside.swift"),
            "contents": .string("unsafe")
        ])

        XCTAssertThrowsError(try backend.makeProposal(toolName: "write_file", arguments: arguments))
    }

    func testLibraryLoadRefusesOrphanWithoutAdoptingIt() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("Sharky-Load-Orphan-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let library = AppwrightProjectLibrary(root: root.appendingPathComponent("Projects", isDirectory: true))
        let project = try library.create(name: "Load Orphan Test", template: .blank)
        let projectRoot = library.directory(for: project)
        let orphan = projectRoot.appendingPathComponent("UntrackedBeforeOpen.swift")
        let contents = "struct UntrackedBeforeOpen {}"
        try contents.write(to: orphan, atomically: true, encoding: .utf8)

        XCTAssertThrowsError(try library.load(project.id))

        let manifestData = try Data(contentsOf: projectRoot.appendingPathComponent(ProjectStore.manifestName))
        let manifest = try JSONDecoder().decode(Project.self, from: manifestData)
        XCTAssertFalse(manifest.fileOrder.contains("UntrackedBeforeOpen.swift"))
        XCTAssertEqual(try String(contentsOf: orphan, encoding: .utf8), contents)
    }

    func testWriteFileForNewAppwrightSourceCreatesOnlyAfterApprovalAndSupportsUndo() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("Sharky-New-Source-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let library = AppwrightProjectLibrary(root: root.appendingPathComponent("Projects", isDirectory: true))
        let project = try library.create(name: "New Source Test", template: .blank)
        let projectRoot = library.directory(for: project)
        let store = SharkyWorkspaceStore(
            project: SharkyProject(id: project.id, name: project.name, rootURL: projectRoot)
        )
        let backend = SharkyLlamaAgentBackend(
            modelURL: root.appendingPathComponent("unused.gguf"),
            modelID: "test-model",
            workspaceStore: store
        )
        let name = "FeatureView.swift"
        let source = "import SwiftUI\nstruct FeatureView: View { var body: some View { Text(\"Hello\") } }\n"
        let fileURL = projectRoot.appendingPathComponent(name)
        let args = JSONValue.object([
            "name": .string(name),
            "contents": .string(source)
        ])

        let proposal = try backend.makeProposal(toolName: "write_file", arguments: args)
        XCTAssertEqual(proposal.operation, .create)
        XCTAssertEqual(proposal.expectedManifestFileOrder, project.fileOrder)
        XCTAssertEqual(proposal.originalContent, "")
        XCTAssertEqual(proposal.proposedContent, source)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fileURL.path))

        var approved = proposal
        approved.approval = .approved
        let backups = try store.applyApprovedChanges([approved])
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))
        XCTAssertEqual(try String(contentsOf: fileURL, encoding: .utf8), source)
        XCTAssertTrue(try library.load(project.id).fileOrder.contains(name))

        try store.rollback(backups)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fileURL.path))
        let listedProject = try XCTUnwrap(library.store.list().projects.first(where: { $0.id == project.id }))
        XCTAssertFalse(listedProject.fileOrder.contains(name))
    }


    func testNewSourceApprovalRejectsOrphanAddedAfterProposalWithoutAdoptingIt() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("Sharky-Late-Orphan-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let library = AppwrightProjectLibrary(root: root.appendingPathComponent("Projects", isDirectory: true))
        let project = try library.create(name: "Late Orphan Test", template: .blank)
        let projectRoot = library.directory(for: project)
        let store = SharkyWorkspaceStore(
            project: SharkyProject(id: project.id, name: project.name, rootURL: projectRoot)
        )
        let backend = SharkyLlamaAgentBackend(
            modelURL: root.appendingPathComponent("unused.gguf"),
            modelID: "test-model",
            workspaceStore: store
        )
        let target = projectRoot.appendingPathComponent("GeneratedView.swift")
        var proposal = try backend.makeProposal(
            toolName: "write_file",
            arguments: .object([
                "name": .string("GeneratedView.swift"),
                "contents": .string("struct GeneratedView {}")
            ])
        )
        proposal.approval = .approved

        let orphan = projectRoot.appendingPathComponent("UntrackedAfterReview.swift")
        let orphanContents = "struct UntrackedAfterReview {}"
        try orphanContents.write(to: orphan, atomically: true, encoding: .utf8)

        XCTAssertThrowsError(try store.applyApprovedChanges([proposal]))
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
        XCTAssertEqual(
            try XCTUnwrap(library.store.list().projects.first(where: { $0.id == project.id })).fileOrder,
            project.fileOrder
        )
        XCTAssertEqual(try String(contentsOf: orphan, encoding: .utf8), orphanContents)
    }

    func testNewSourceApprovalRejectsAChangedManifestSnapshot() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("Sharky-Stale-Manifest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let library = AppwrightProjectLibrary(root: root.appendingPathComponent("Projects", isDirectory: true))
        let project = try library.create(name: "Stale Manifest Test", template: .blank)
        let projectRoot = library.directory(for: project)
        let store = SharkyWorkspaceStore(
            project: SharkyProject(id: project.id, name: project.name, rootURL: projectRoot)
        )
        let backend = SharkyLlamaAgentBackend(
            modelURL: root.appendingPathComponent("unused.gguf"),
            modelID: "test-model",
            workspaceStore: store
        )
        var proposal = try backend.makeProposal(
            toolName: "write_file",
            arguments: .object([
                "name": .string("GeneratedView.swift"),
                "contents": .string("struct GeneratedView {}")
            ])
        )
        proposal.approval = .approved

        try library.addFile("AddedAfterReview.swift", to: project.id)

        XCTAssertThrowsError(try store.applyApprovedChanges([proposal]))
        XCTAssertFalse(FileManager.default.fileExists(atPath: projectRoot.appendingPathComponent("GeneratedView.swift").path))
        XCTAssertTrue(try XCTUnwrap(library.store.list().projects.first(where: { $0.id == project.id }))
            .fileOrder.contains("AddedAfterReview.swift"))
    }

    func testMultipleNewSourceProposalsShareOneReviewedManifestSnapshot() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("Sharky-Multiple-New-Sources-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let library = AppwrightProjectLibrary(root: root.appendingPathComponent("Projects", isDirectory: true))
        let project = try library.create(name: "Multiple Source Test", template: .blank)
        let projectRoot = library.directory(for: project.id)
        let store = SharkyWorkspaceStore(
            project: SharkyProject(id: project.id, name: project.name, rootURL: projectRoot)
        )
        let backend = SharkyLlamaAgentBackend(
            modelURL: root.appendingPathComponent("unused.gguf"),
            modelID: "test-model",
            workspaceStore: store
        )

        var first = try backend.makeProposal(
            toolName: "write_file",
            arguments: .object([
                "name": .string("FirstGenerated.swift"),
                "contents": .string("struct FirstGenerated {}")
            ])
        )
        var second = try backend.makeProposal(
            toolName: "write_file",
            arguments: .object([
                "name": .string("SecondGenerated.swift"),
                "contents": .string("struct SecondGenerated {}")
            ])
        )
        XCTAssertEqual(first.expectedManifestFileOrder, project.fileOrder)
        XCTAssertEqual(second.expectedManifestFileOrder, project.fileOrder)
        first.approval = .approved
        second.approval = .approved

        let backups = try store.applyApprovedChanges([first, second])
        XCTAssertEqual(try String(contentsOf: projectRoot.appendingPathComponent("FirstGenerated.swift"), encoding: .utf8),
                       "struct FirstGenerated {}")
        XCTAssertEqual(try String(contentsOf: projectRoot.appendingPathComponent("SecondGenerated.swift"), encoding: .utf8),
                       "struct SecondGenerated {}")
        let applied = try XCTUnwrap(library.store.list().projects.first(where: { $0.id == project.id }))
        XCTAssertTrue(applied.fileOrder.contains("FirstGenerated.swift"))
        XCTAssertTrue(applied.fileOrder.contains("SecondGenerated.swift"))

        try store.rollback(backups)
        XCTAssertFalse(FileManager.default.fileExists(atPath: projectRoot.appendingPathComponent("FirstGenerated.swift").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: projectRoot.appendingPathComponent("SecondGenerated.swift").path))
        let undone = try XCTUnwrap(library.store.list().projects.first(where: { $0.id == project.id }))
        XCTAssertEqual(undone.fileOrder, project.fileOrder)
    }

    func testNewFilesRequireAManagedAppwrightProject() throws {
        let (root, store) = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }

        let backend = SharkyLlamaAgentBackend(
            modelURL: root.appendingPathComponent("unused.gguf"),
            modelID: "test-model",
            workspaceStore: store
        )
        let target = root.appendingPathComponent("GeneratedView.swift")
        XCTAssertThrowsError(
            try backend.makeProposal(
                toolName: "write_file",
                arguments: .object([
                    "name": .string("GeneratedView.swift"),
                    "contents": .string("struct GeneratedView {}")
                ])
            )
        )
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
    }

    func testMalformedManifestCannotFallBackToPlainFolderCreation() throws {
        let (root, store) = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }

        let manifest = root.appendingPathComponent(ProjectStore.manifestName)
        try "{ invalid".write(to: manifest, atomically: true, encoding: .utf8)

        let backend = SharkyLlamaAgentBackend(
            modelURL: root.appendingPathComponent("unused.gguf"),
            modelID: "test-model",
            workspaceStore: store
        )
        let target = root.appendingPathComponent("GeneratedView.swift")

        XCTAssertThrowsError(
            try backend.makeProposal(
                toolName: "write_file",
                arguments: .object([
                    "name": .string("GeneratedView.swift"),
                    "contents": .string("struct GeneratedView {}")
                ])
            )
        )
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
    }

    func testRejectsExistingNonSwiftProjectFiles() throws {
        let (root, store) = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }

        let original = "<?xml version=\"1.0\"?><plist/>"
        let file = root.appendingPathComponent("Info.plist")
        try original.write(to: file, atomically: true, encoding: .utf8)

        let backend = SharkyLlamaAgentBackend(
            modelURL: root.appendingPathComponent("unused.gguf"),
            modelID: "test-model",
            workspaceStore: store
        )
        let arguments = JSONValue.object([
            "name": .string("Info.plist"),
            "contents": .string("<plist><dict/></plist>")
        ])

        XCTAssertThrowsError(try backend.makeProposal(toolName: "write_file", arguments: arguments))
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), original)
    }

    func testRejectsAmbiguousEditInsteadOfGuessingWhichOccurrenceToReplace() throws {
        let (root, store) = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }

        let source = "let title = \"Old\"\nlet subtitle = \"Old\"\n"
        let file = root.appendingPathComponent("ContentView.swift")
        try source.write(to: file, atomically: true, encoding: .utf8)

        let backend = SharkyLlamaAgentBackend(
            modelURL: root.appendingPathComponent("unused.gguf"),
            modelID: "test-model",
            workspaceStore: store
        )
        let arguments = JSONValue.object([
            "name": .string("ContentView.swift"),
            "edits": .array([
                .object([
                    "old_text": .string("Old"),
                    "new_text": .string("New"),
                    "replace_all": .bool(false)
                ])
            ])
        ])

        XCTAssertThrowsError(try backend.makeProposal(toolName: "edit_file", arguments: arguments))
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), source)
    }


    func testManagedAppwrightProjectAllowsManifestFilesAndRejectsOrphans() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("Sharky-Manifest-Gate-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let library = AppwrightProjectLibrary(root: root.appendingPathComponent("Projects", isDirectory: true))
        let project = try library.create(name: "Manifest Gate Test", template: .blank)
        let projectRoot = library.directory(for: project)
        let manifest = try library.load(project.id)
        let trackedName = try XCTUnwrap(manifest.fileOrder.first)
        let trackedURL = projectRoot.appendingPathComponent(trackedName)
        let trackedOriginal = try String(contentsOf: trackedURL, encoding: .utf8)

        let store = SharkyWorkspaceStore(
            project: SharkyProject(id: project.id, name: project.name, rootURL: projectRoot)
        )
        let backend = SharkyLlamaAgentBackend(
            modelURL: root.appendingPathComponent("unused.gguf"),
            modelID: "test-model",
            workspaceStore: store
        )

        let trackedProposal = try backend.makeProposal(
            toolName: "write_file",
            arguments: .object([
                "name": .string(trackedName),
                "contents": .string(trackedOriginal + "\n// reviewed proposal")
            ])
        )
        XCTAssertEqual(trackedProposal.relativePath, trackedName)

        let orphan = projectRoot.appendingPathComponent("Untracked.swift")
        let orphanContents = "struct UntrackedView {}"
        try orphanContents.write(to: orphan, atomically: true, encoding: .utf8)

        // Read the persisted snapshot directly: ProjectStore.load would reconcile this orphan into fileOrder.
        let manifestData = try Data(contentsOf: projectRoot.appendingPathComponent(ProjectStore.manifestName))
        let persistedManifest = try JSONDecoder().decode(Project.self, from: manifestData)
        XCTAssertFalse(persistedManifest.fileOrder.contains("Untracked.swift"))

        XCTAssertThrowsError(
            try backend.makeProposal(
                toolName: "write_file",
                arguments: .object([
                    "name": .string("Untracked.swift"),
                    "contents": .string("struct UntrackedView { var changed = true }")
                ])
            )
        )
        XCTAssertEqual(try String(contentsOf: orphan, encoding: .utf8), orphanContents)

        let newSourceArguments = JSONValue.object([
            "name": .string("NewFeature.swift"),
            "contents": .string("struct NewFeature {}")
        ])
        XCTAssertThrowsError(try backend.makeProposal(toolName: "write_file", arguments: newSourceArguments))
        let manifestAfterRejectedCreate = try JSONDecoder().decode(
            Project.self,
            from: Data(contentsOf: projectRoot.appendingPathComponent(ProjectStore.manifestName))
        )
        XCTAssertFalse(manifestAfterRejectedCreate.fileOrder.contains("Untracked.swift"))
        XCTAssertFalse(manifestAfterRejectedCreate.fileOrder.contains("NewFeature.swift"))

        let bypassAttempt = SharkyFileChange(
            relativePath: "Untracked.swift",
            originalContent: orphanContents,
            proposedContent: "struct UntrackedView { var bypassed = true }",
            approval: .approved
        )
        XCTAssertThrowsError(try store.applyApprovedChanges([bypassAttempt]))
        XCTAssertEqual(try String(contentsOf: orphan, encoding: .utf8), orphanContents)

        var approved = trackedProposal
        approved.approval = .approved
        try store.applyApprovedChanges([approved])
        XCTAssertTrue(try String(contentsOf: trackedURL, encoding: .utf8).hasSuffix("// reviewed proposal"))
    }


    private func makeWorkspace() throws -> (URL, SharkyWorkspaceStore) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("Sharky-Review-Gate-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return (root, SharkyWorkspaceStore(project: SharkyProject(name: "Review Gate Test", rootURL: root)))
    }
}
