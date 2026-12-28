import AgentKit
import EditRunKit
import Foundation

/// Adapts Appwright's real on-device compiler result to AgentKit's build tool.
/// The result represents compile/link/package only. It never launches, signs, or exports the guest.
struct SharkyAppwrightAgentBuilder: AgentBuilding {
    let engine: SharkyAppwrightBuildEngine

    init(engine: SharkyAppwrightBuildEngine = SharkyAppwrightBuildSupport.sharedEngine) {
        self.engine = engine
    }

    func build(projectID: UUID) async -> AgentBuildResult {
        await buildReport(projectID: projectID).result
    }

    func buildReport(projectID: UUID) async -> AgentBuildReport {
        let outcome = await engine.build(projectID: projectID, mode: .app)
        return AgentBuildReport(
            result: Self.map(
                status: outcome.status,
                diagnostics: outcome.diagnosticsForModel,
                message: outcome.modelMessage ?? outcome.message
            ),
            compiled: outcome.compiledPackages ?? []
        )
    }

    static func map(
        status: BuildStatus,
        diagnostics: [Diagnostic],
        message: String?
    ) -> AgentBuildResult {
        switch status {
        case .succeeded:
            .succeeded
        case .compileFailed:
            AgentBuildMapping.result(kind: .compileFailed, diagnostics: diagnostics, message: message)
        case .linkFailed:
            AgentBuildMapping.result(kind: .linkFailed, diagnostics: diagnostics, message: message)
        case .packageFailed:
            AgentBuildMapping.result(kind: .packageFailed, diagnostics: diagnostics, message: message)
        case .dependencyFailed:
            AgentBuildMapping.result(kind: .dependencyFailed, diagnostics: diagnostics, message: message)
        case .needsRestart:
            AgentBuildMapping.result(kind: .needsRestart, diagnostics: diagnostics, message: message)
        case .busy:
            AgentBuildMapping.result(kind: .busy, diagnostics: diagnostics, message: message)
        case .setupFailed:
            AgentBuildMapping.result(kind: .setupFailed, diagnostics: diagnostics, message: message)
        case .sdkMissing:
            .unavailable(message ?? "The project's iOS SDK is missing. Install it in Sharky and retry the build.")
        }
    }
}
