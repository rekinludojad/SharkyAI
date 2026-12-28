import AgentKit
import Foundation

/// Deliberately unavailable until Sharky has a verified on-device compiler adapter.
/// Returning an explicit unavailable result lets AgentKit continue the conversation
/// without falsely claiming that a project was built.
struct SharkyUnavailableAgentBuilder: AgentBuilding {
    let reason: String

    init(reason: String = "The on-device iOS toolchain is not integrated in this Sharky build yet.") {
        self.reason = reason
    }

    func build(projectID: UUID) async -> AgentBuildResult {
        .unavailable(reason)
    }
}

/// Conservative local-agent capabilities. File inspection is available directly.
/// write_file and edit_file are offered only because Sharky intercepts them in the
/// local GGUF backend and converts them into pending proposals before AgentKit's executor.
/// Delete, assets, packages, network, build, test and launch remain unavailable.
enum SharkyLocalAgentPolicy {
    static let policy = ToolPolicy(
        offered: ["list_files", "read_file", "grep_files", "write_file", "edit_file"],
        refusesUnoffered: true,
        readOnlyPathPrefixes: ["agent/"]
    )

    static func prefix(identity: AgentIdentity = AgentIdentity()) -> AgentPrefix {
        let base = AgentPrefix.current(
            webSearch: false,
            buildAvailable: false,
            prompt: AgentPromptConfig(),
            policy: policy,
            identity: identity
        )
        let tools = base.tools.map { tool -> ToolSpec in
            switch tool.name {
            case "write_file":
                return ToolSpec(
                    name: tool.name,
                    description: "Propose a complete replacement for an existing Swift app source, or propose a new root-level Swift app source file. Sharky intercepts this request and opens a review; it is NOT written automatically. New files are added to Appwright's project manifest only after explicit approval.",
                    inputSchema: tool.inputSchema
                )
            case "edit_file":
                return ToolSpec(
                    name: tool.name,
                    description: "Propose exact text replacements in an EXISTING Swift source file. Sharky intercepts this request and opens a review; it is NOT written automatically. Use read_file first so old_text matches the current source exactly.",
                    inputSchema: tool.inputSchema
                )
            default:
                return tool
            }
        }
        let reviewInstructions = """
        SHARKY REVIEW GATE:
        write_file and edit_file are proposal tools, not direct file operations.
        They are intercepted by Sharky's local backend before AgentKit's project executor.
        Only propose changes to root-level Swift app source files. write_file may propose a new source file; Sharky adds it through Appwright's ProjectStore only after explicit approval.
        Never say a change was saved or applied until the user explicitly approves it.
        Do not use any delete, package, asset, network, build, test or run capability.
        """
        return AgentPrefix(
            system: base.system + "\n\n" + reviewInstructions,
            tools: tools,
            policy: policy,
            prompt: base.prompt
        )
    }
}
