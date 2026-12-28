import XCTest
@testable import Sharky

final class SharkyProjectContextTests: XCTestCase {
    func testContextHasNoFixedEightFileLimit() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        for index in 0..<12 {
            let file = root.appendingPathComponent("Feature\(index).swift")
            try "struct Feature\(index) {}\n".write(to: file, atomically: true, encoding: .utf8)
        }

        let store = SharkyWorkspaceStore(project: SharkyProject(name: "Many Files", rootURL: root))
        let context = try store.projectContext(matching: "feature module", maxTotalBytes: 16_000)

        XCTAssertEqual(context.count, 12)
    }

    func testContextIncludesFilesLargerThanFiveKilobytes() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let file = root.appendingPathComponent("LargeFeature.swift")
        let content = "let source = \"" + String(repeating: "x", count: 6_000) + "\"\n"
        try content.write(to: file, atomically: true, encoding: .utf8)

        let store = SharkyWorkspaceStore(project: SharkyProject(name: "Large File", rootURL: root))
        let context = try store.projectContext(matching: "large feature", maxTotalBytes: 12_000)

        XCTAssertEqual(context.count, 1)
        XCTAssertEqual(context.first?.content, content)
    }

    func testRelevantFilesAreRankedAheadOfGenericFiles() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let generic = root.appendingPathComponent("General.swift")
        let relevant = root.appendingPathComponent("ProfileSettingsView.swift")
        try "struct GeneralView {}\n".write(to: generic, atomically: true, encoding: .utf8)
        try "struct ProfileSettingsView {}\n".write(to: relevant, atomically: true, encoding: .utf8)

        let store = SharkyWorkspaceStore(project: SharkyProject(name: "Ranking", rootURL: root))
        let context = try store.projectContext(matching: "profile settings screen", maxTotalBytes: 12_000)

        XCTAssertEqual(context.first?.relativePath, "ProfileSettingsView.swift")
    }

    func testVendorDirectoryIsExcludedRegardlessOfCapitalization() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let vendor = root.appendingPathComponent("Vendor", isDirectory: true)
        try FileManager.default.createDirectory(at: vendor, withIntermediateDirectories: true)
        let thirdParty = vendor.appendingPathComponent("ThirdParty.swift")
        try "struct ThirdParty {}\\n".write(to: thirdParty, atomically: true, encoding: .utf8)

        let store = SharkyWorkspaceStore(project: SharkyProject(name: "Vendor Exclusion", rootURL: root))
        let context = try store.projectContext(matching: "third party", maxTotalBytes: 12_000)

        XCTAssertFalse(context.contains { $0.relativePath.localizedCaseInsensitiveContains("Vendor") })
    }

    func testSelectedContextNeverExceedsRequestedByteBudget() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let first = root.appendingPathComponent("Alpha.swift")
        let second = root.appendingPathComponent("Beta.swift")
        let content = "let payload = \"" + String(repeating: "a", count: 6_000) + "\"\n"
        try content.write(to: first, atomically: true, encoding: .utf8)
        try content.write(to: second, atomically: true, encoding: .utf8)

        let store = SharkyWorkspaceStore(project: SharkyProject(name: "Budget", rootURL: root))
        let context = try store.projectContext(matching: "unmatched request", maxTotalBytes: 8_000)

        XCTAssertLessThanOrEqual(context.reduce(0) { $0 + $1.content.utf8.count }, 8_000)
        XCTAssertEqual(context.count, 1)
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Sharky-Project-Context-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
