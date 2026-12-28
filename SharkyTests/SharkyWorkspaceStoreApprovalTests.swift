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

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Sharky-Workspace-Approval-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
