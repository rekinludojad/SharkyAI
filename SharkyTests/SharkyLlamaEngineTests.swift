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

    func testDefaultGenerationBudgetScalesWithModelContext() {
        XCTAssertEqual(
            SharkyLlamaEngine.boundedGenerationTokens(
                promptTokenCount: 1_000,
                contextTokenLimit: 12_000
            ),
            4_000
        )
        XCTAssertEqual(
            SharkyLlamaEngine.boundedGenerationTokens(
                promptTokenCount: 1_000,
                contextTokenLimit: 6_000
            ),
            2_000
        )
    }

    func testDefaultGenerationBudgetUsesOnlyRemainingContext() {
        XCTAssertEqual(
            SharkyLlamaEngine.boundedGenerationTokens(
                promptTokenCount: 5_500,
                contextTokenLimit: 6_000
            ),
            500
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

    func testContextNeverExceedsTheModelTrainedLimit() {
        let context = SharkyLlamaEngine.recommendedContextTokens(
            trainedContextLimit: 8_192,
            embeddingDimension: 1_536,
            layerCount: 28,
            attentionHeadCount: 12,
            keyValueHeadCount: 2,
            physicalMemoryBytes: 16 * 1_024 * 1_024 * 1_024
        )

        XCTAssertEqual(context, 8_192)
    }

    func testContextAdaptsToAvailableDeviceMemory() {
        let context = SharkyLlamaEngine.recommendedContextTokens(
            trainedContextLimit: 32_768,
            embeddingDimension: 1_536,
            layerCount: 28,
            attentionHeadCount: 12,
            keyValueHeadCount: 2,
            physicalMemoryBytes: 1 * 1_024 * 1_024 * 1_024
        )

        XCTAssertGreaterThan(context, 0)
        XCTAssertLessThan(context, 32_768)
        XCTAssertEqual(context % 512, 0)
    }

    func testGroupedQueryModelsUseTheirSmallerKVCacheShape() {
        let groupedQuery = SharkyLlamaEngine.recommendedContextTokens(
            trainedContextLimit: 32_768,
            embeddingDimension: 1_536,
            layerCount: 28,
            attentionHeadCount: 12,
            keyValueHeadCount: 2,
            physicalMemoryBytes: 4 * 1_024 * 1_024 * 1_024
        )
        let multiHeadKV = SharkyLlamaEngine.recommendedContextTokens(
            trainedContextLimit: 32_768,
            embeddingDimension: 1_536,
            layerCount: 28,
            attentionHeadCount: 12,
            keyValueHeadCount: 12,
            physicalMemoryBytes: 4 * 1_024 * 1_024 * 1_024
        )

        XCTAssertGreaterThan(groupedQuery, multiHeadKV)
    }

    func testMissingModelShapeUsesConservativeFallback() {
        XCTAssertEqual(
            SharkyLlamaEngine.recommendedContextTokens(
                trainedContextLimit: 32_768,
                embeddingDimension: 0,
                layerCount: 0,
                attentionHeadCount: 0,
                keyValueHeadCount: 0,
                physicalMemoryBytes: 8 * 1_024 * 1_024 * 1_024
            ),
            4_096
        )
    }
}
