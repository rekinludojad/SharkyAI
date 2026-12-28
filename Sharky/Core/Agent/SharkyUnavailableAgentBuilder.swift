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

/// Conservative capabilities for the first local coding-agent milestone.
/// File reads and project search are enabled; mutation, network, package, build,
/// test and launch tools remain unavailable until their host handlers are wired.
enum SharkyLocalAgentPolicy {
    static let policy = ToolPolicy(
        offered: ["list_files", "read_file", "grep_files"],
        refusesUnoffered: true,
        readOnlyPathPrefixes: ["agent/"]
    )

    static func prefix(identity: AgentIdentity = AgentIdentity()) -> AgentPrefix {
        AgentPrefix.current(
            webSearch: false,
            buildAvailable: false,
            prompt: AgentPromptConfig(),
            policy: policy,
            identity: identity
        )
    }
}
