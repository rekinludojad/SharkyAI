import AgentKit
import XCTest
@testable import Sharky

final class SharkyAppwrightAgentBuilderTests: XCTestCase {
    func testSuccessfulBuildMapsToAgentKitSuccess() {
        XCTAssertEqual(
            SharkyAppwrightAgentBuilder.map(status: .succeeded, diagnostics: [], message: nil),
            .succeeded
        )
    }

    func testCompileFailurePassesDiagnosticsBackToAgent() {
        let diagnostic = Diagnostic(
            file: "ContentView.swift",
            line: 12,
            column: 8,
            severity: .error,
            message: "Cannot find 'missingValue' in scope"
        )

        let result = SharkyAppwrightAgentBuilder.map(
            status: .compileFailed,
            diagnostics: [diagnostic],
            message: "Compilation failed"
        )

        XCTAssertEqual(result, .failed([diagnostic]))
    }

    func testLinkFailureBecomesAnAgentBuildFailure() {
        let result = SharkyAppwrightAgentBuilder.map(
            status: .linkFailed,
            diagnostics: [],
            message: "Link failed (code 1)"
        )

        guard case .failed(let diagnostics) = result else {
            return XCTFail("Link failures must be returned to AgentKit as diagnostics.")
        }
        XCTAssertFalse(diagnostics.isEmpty)
        XCTAssertTrue(diagnostics[0].message.contains("Link failed"))
    }

    func testMissingSDKNeverLooksLikeSuccessfulBuild() {
        let result = SharkyAppwrightAgentBuilder.map(
            status: .sdkMissing,
            diagnostics: [],
            message: "Install iOS SDK 27.3"
        )

        guard case .unavailable(let reason) = result else {
            return XCTFail("Missing SDK must not be reported as a successful build.")
        }
        XCTAssertTrue(reason.contains("Install iOS SDK 27.3"))
    }

    func testBusyBuildNeverLooksLikeSuccessfulBuild() {
        let result = SharkyAppwrightAgentBuilder.map(
            status: .busy,
            diagnostics: [],
            message: "Another build is already running."
        )

        guard case .unavailable(let reason) = result else {
            return XCTFail("A busy compiler must not be reported as a successful build.")
        }
        XCTAssertTrue(reason.contains("already running"))
    }
}
