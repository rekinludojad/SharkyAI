import AgentKit
import XCTest
@testable import Sharky

final class SharkyLlamaAgentBackendTests: XCTestCase {
    func testDecodesAValidToolCallEnvelope() throws {
        let response = SharkyLlamaAgentBackend.decodeResponse(
            """
            {"type":"tool_call","name":"read_file","arguments":{"path":"ContentView.swift"}}
            """
        )

        guard case .toolCall(let name, let arguments) = response else {
            return XCTFail("Expected a tool call.")
        }
        XCTAssertEqual(name, "read_file")
        XCTAssertEqual(arguments["path"]?.stringValue, "ContentView.swift")
    }

    func testToolCallParserHandlesBracesInsideJSONStrings() {
        let response = SharkyLlamaAgentBackend.decodeResponse(
            """
            {"type":"tool_call","name":"write_file","arguments":{"contents":"let value = { 1 }"}}
            """
        )

        guard case .toolCall(let name, let arguments) = response else {
            return XCTFail("Expected a tool call.")
        }
        XCTAssertEqual(name, "write_file")
        XCTAssertEqual(arguments["contents"]?.stringValue, "let value = { 1 }")
    }

    func testDecodesFinalAnswerEnvelope() {
        let response = SharkyLlamaAgentBackend.decodeResponse(
            """
            {"type":"final","content":"I found the issue and explained the fix."}
            """
        )

        XCTAssertEqual(response, .final("I found the issue and explained the fix."))
    }


    func testQwenAssistantMarkersAreAcceptedAroundACompleteEnvelope() {
        let response = SharkyLlamaAgentBackend.decodeResponse(
            """
            <|im_start|>assistant
            {"type":"tool_call","name":"read_file","arguments":{"path":"ContentView.swift"}}
            <|im_end|>
            """,
            allowedToolNames: ["read_file"]
        )

        guard case .toolCall(let name, _) = response else {
            return XCTFail("Expected the complete Qwen envelope to be accepted.")
        }
        XCTAssertEqual(name, "read_file")
    }

    func testDoesNotExtractToolCallFromSurroundingProse() {
        let output = """
        Here is an example response:
        {"type":"tool_call","name":"write_file","arguments":{"name":"ContentView.swift","contents":"bad"}}
        """
        XCTAssertEqual(
            SharkyLlamaAgentBackend.decodeResponse(output, allowedToolNames: ["write_file"]),
            .final(output.trimmingCharacters(in: .whitespacesAndNewlines))
        )
    }

    func testRejectsToolCallThatWasNotOfferedToTheModel() {
        let output = """
        {"type":"tool_call","name":"delete_file","arguments":{"path":"ContentView.swift"}}
        """
        XCTAssertEqual(
            SharkyLlamaAgentBackend.decodeResponse(output, allowedToolNames: ["read_file"]),
            .final(output.trimmingCharacters(in: .whitespacesAndNewlines))
        )
    }

    func testPromptStaysWithinLocalContextBudgetAndKeepsLatestRequest() throws {
        let messages = (0..<12).map { index in
            AgentMessage(
                role: .user,
                content: [.text(index == 11
                    ? String(repeating: "older context ", count: 300) + "LATEST_REQUEST_MARKER"
                    : (index == 0 ? "OLD_CONTEXT_MARKER " : "") + String(repeating: "conversation ", count: 300))]
            )
        }

        let prompt = SharkyLlamaAgentBackend.makePrompt(
            system: String(repeating: "Zasady projektu i kontekst. ", count: 900),
            messages: messages,
            tools: [],
            modelID: "qwen2.5-coder-1.5b-q4km"
        )

        XCTAssertLessThanOrEqual(prompt.utf8.count, SharkyLlamaAgentBackend.maxPromptUTF8Bytes)
        XCTAssertTrue(prompt.contains("LATEST_REQUEST_MARKER"))
        XCTAssertFalse(prompt.contains("OLD_CONTEXT_MARKER"))
        XCTAssertFalse(prompt.contains("\\u{FFFD}"))
    }

    func testPlainTextRemainsAFinalAnswer() {
        let response = SharkyLlamaAgentBackend.decodeResponse("The project needs a smaller view model.")
        XCTAssertEqual(response, .final("The project needs a smaller view model."))
    }

    func testMalformedToolCallDoesNotBecomeAnExecutableTool() {
        let output = """
        {"type":"tool_call","name":"write_file","arguments":"not-an-object"}
        """
        XCTAssertEqual(SharkyLlamaAgentBackend.decodeResponse(output), .final(output))
    }

    func testPromptIncludesSystemHistoryAndExactToolSchema() throws {
        let schema = try JSONValue.parse(
            """
            {"type":"object","properties":{"path":{"type":"string"}},"required":["path"]}
            """
        )
        let tool = ToolSpec(
            name: "read_file",
            description: "Read one project file.",
            inputSchema: schema
        )
        let history = [
            AgentMessage(role: .user, content: [.text("Inspect ContentView.swift.")]),
            AgentMessage(role: .assistant, content: [.text("I will inspect that file.")]),
            AgentMessage(role: .user, content: [
                .toolResult(toolUseID: "call-1", text: "struct ContentView: View {}", isError: false)
            ])
        ]

        let prompt = SharkyLlamaAgentBackend.makePrompt(
            system: "You are Sharky's coding agent.",
            messages: history,
            tools: [tool],
            modelID: "qwen2.5-coder-1.5b-q4km"
        )

        XCTAssertTrue(prompt.contains("You are Sharky's coding agent."))
        XCTAssertTrue(prompt.contains("\"name\":\"read_file\""))
        XCTAssertTrue(prompt.contains("Inspect ContentView.swift."))
        XCTAssertTrue(prompt.contains("struct ContentView: View {}"))
        XCTAssertTrue(prompt.contains("<|im_start|>assistant"))
    }
}
