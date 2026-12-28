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
