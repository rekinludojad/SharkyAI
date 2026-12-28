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

    func testDoesNotAllowWriteFileToCreateANewFile() throws {
        let (root, store) = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: root) }

        let backend = SharkyLlamaAgentBackend(
            modelURL: root.appendingPathComponent("unused.gguf"),
            modelID: "test-model",
            workspaceStore: store
        )
        let arguments = JSONValue.object([
            "name": .string("NewView.swift"),
            "contents": .string("struct NewView {}")
        ])

        XCTAssertThrowsError(try backend.makeProposal(toolName: "write_file", arguments: arguments))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("NewView.swift").path))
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

    private func makeWorkspace() throws -> (URL, SharkyWorkspaceStore) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("Sharky-Review-Gate-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return (root, SharkyWorkspaceStore(project: SharkyProject(name: "Review Gate Test", rootURL: root)))
    }
}
