import AgentKit
import Foundation

/// Local capabilities for the Appwright-backed chat.
enum SharkyLocalAgentPolicy {
    static let policy = ToolPolicy(
        offered: ["list_files", "read_file", "grep_files", "write_file", "edit_file", "build"],
        refusesUnoffered: true,
        readOnlyPathPrefixes: ["agent/"]
    )

    static func prefix(identity: AgentIdentity = AgentIdentity()) -> AgentPrefix {
        let base = AgentPrefix.current(
            webSearch: false,
            buildAvailable: true,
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
            case "build":
                return ToolSpec(
                    name: tool.name,
                    description: "Compile and link the current managed Appwright project and package a temporary .app for diagnostics. Sharky runs Appwright's local BuildService. This does not launch, sign, or export an IPA.",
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
        Only propose changes to root-level Swift app source files. write_file may propose a new source file; Sharky adds it through a guarded Appwright manifest adapter only after explicit approval. It rejects stale project.json snapshots and refuses orphaned source files instead of letting ProjectStore.load() silently adopt them.
        The build tool runs Appwright's local compiler, linker and temporary .app packaging. It does not launch, sign or export an IPA.
        Never say a source change was saved or applied until the user explicitly approves it.
        Do not use delete, package, asset, network, test or run capabilities.
        """
        return AgentPrefix(
            system: base.system + "\n\n" + reviewInstructions,
            tools: tools,
            policy: policy,
            prompt: base.prompt
        )
    }
}
