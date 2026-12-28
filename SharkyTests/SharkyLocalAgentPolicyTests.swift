import AgentKit
import XCTest
@testable import Sharky

final class SharkyLocalAgentPolicyTests: XCTestCase {
    func testLocalAgentPolicyOffersOnlyInspectionAndReviewGatedEditTools() {
        let policy = SharkyLocalAgentPolicy.policy

        XCTAssertEqual(
            policy.offered,
            Set(["list_files", "read_file", "grep_files", "write_file", "edit_file", "build"])
        )
        XCTAssertTrue(policy.refusesUnoffered)
        XCTAssertEqual(policy.readOnlyPathPrefixes, ["agent/"])
        XCTAssertTrue(StrictToolCheck.problems(for: policy).isEmpty)
    }

    func testLocalAgentPrefixAdvertisesReviewGateAndBuildButNoOtherMutations() {
        let prefix = SharkyLocalAgentPolicy.prefix()
        let names = Set(prefix.tools.map(\.name))

        XCTAssertEqual(names, Set(["list_files", "read_file", "grep_files", "write_file", "edit_file", "build"]))
        XCTAssertTrue(prefix.tools.first(where: { $0.name == "write_file" })?.description.contains("NOT written automatically") == true)
        XCTAssertTrue(prefix.tools.first(where: { $0.name == "edit_file" })?.description.contains("opens a review") == true)
        XCTAssertFalse(names.contains("delete_file"))
        XCTAssertFalse(names.contains("write_asset"))
        XCTAssertFalse(names.contains("add_package"))
        XCTAssertTrue(names.contains("build"))
        XCTAssertTrue(prefix.tools.first(where: { $0.name == "build" })?.description.contains("temporary .app") == true)
        XCTAssertFalse(names.contains("run"))
        XCTAssertFalse(names.contains("test"))
        XCTAssertFalse(names.contains("web_search"))
    }
}
