import XCTest
@testable import Sharky

final class SharkyLlamaEngineTests: XCTestCase {
    func testGenerationBudgetUsesOnlyRemainingContext() {
        XCTAssertEqual(
            SharkyLlamaEngine.boundedGenerationTokens(
                promptTokenCount: 4_000,
                contextTokenLimit: 4_096,
                requestedMaximum: 1_000
            ),
            96
        )
    }

    func testGenerationBudgetNeverExceedsRequestedMaximum() {
        XCTAssertEqual(
            SharkyLlamaEngine.boundedGenerationTokens(
                promptTokenCount: 1_000,
                contextTokenLimit: 4_096,
                requestedMaximum: 512
            ),
            512
        )
    }

    func testGenerationBudgetIsZeroWhenPromptConsumesContext() {
        XCTAssertEqual(
            SharkyLlamaEngine.boundedGenerationTokens(
                promptTokenCount: 4_096,
                contextTokenLimit: 4_096,
                requestedMaximum: 1_000
            ),
            0
        )
    }

    func testGenerationBudgetRejectsInvalidLimits() {
        XCTAssertEqual(
            SharkyLlamaEngine.boundedGenerationTokens(
                promptTokenCount: -1,
                contextTokenLimit: 4_096,
                requestedMaximum: 1_000
            ),
            0
        )
        XCTAssertEqual(
            SharkyLlamaEngine.boundedGenerationTokens(
                promptTokenCount: 10,
                contextTokenLimit: 4_096,
                requestedMaximum: 0
            ),
            0
        )
    }
}
