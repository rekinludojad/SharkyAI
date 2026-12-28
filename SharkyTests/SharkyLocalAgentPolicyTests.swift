import AgentKit
import XCTest
@testable import Sharky

final class SharkyLocalAgentPolicyTests: XCTestCase {
    func testUnavailableBuilderNeverClaimsBuildSuccess() async {
        let builder = SharkyUnavailableAgentBuilder()
        let result = await builder.build(projectID: UUID())

        guard case .unavailable(let reason) = result else {
            return XCTFail("The compiler is not integrated, so build must stay unavailable.")
        }
        XCTAssertFalse(reason.isEmpty)
    }

    func testLocalAgentPolicyOffersOnlyReadTools() {
        let policy = SharkyLocalAgentPolicy.policy

        XCTAssertEqual(policy.offered, Set(["list_files", "read_file", "grep_files"]))
        XCTAssertTrue(policy.refusesUnoffered)
        XCTAssertEqual(policy.readOnlyPathPrefixes, ["agent/"])
        XCTAssertTrue(StrictToolCheck.problems(for: policy).isEmpty)
    }

    func testLocalAgentPrefixDoesNotAdvertiseBuildOrNetwork() {
        let prefix = SharkyLocalAgentPolicy.prefix()
        let names = Set(prefix.tools.map(\.name))

        XCTAssertEqual(names, Set(["list_files", "read_file", "grep_files"]))
        XCTAssertFalse(names.contains("build"))
        XCTAssertFalse(names.contains("run"))
        XCTAssertFalse(names.contains("test"))
        XCTAssertFalse(names.contains("web_search"))
        XCTAssertFalse(names.contains("add_package"))
    }
}
