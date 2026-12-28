import AgentKit
import EditRunKit
import Foundation
import ToolchainKit

/// Sharky's first Appwright engine adapter uses Appwright's project model, SDK locator,
/// in-process compiler, linker and guest bundle packager. It intentionally does not launch guests.
actor SharkyAppwrightBuildEngine {
    private let service: BuildService

    init(service: BuildService = SharkyAppwrightBuildSupport.buildService()) {
        self.service = service
    }

    /// One shared build number sequence and one BuildService slot for Workspace and AgentKit.
    func build(
        projectID: UUID,
        mode: BuildMode = .app,
        progress: @escaping @Sendable (BuildPhase) -> Void = { _ in },
        packageProgress: @escaping @Sendable (PackageBuildProgress) -> Void = { _ in },
        log: @escaping @Sendable (String) -> Void = { _ in }
    ) async -> BuildOutcome {
        await service.build(
            projectID: projectID,
            buildNumber: BuildCounter.app.next(),
            mode: mode,
            progress: progress,
            packageProgress: packageProgress,
            log: log
        )
    }
}

enum SharkyAppwrightBuildSupport {
    static let sharedEngine = SharkyAppwrightBuildEngine()

    static func buildService() -> BuildService {
        BuildService(paths: .live(), target: BuildPaths.target)
    }
}
