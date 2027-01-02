import AgentKit
import EditRunKit
import Foundation
import Observation

@MainActor
@Observable
final class SharkyAppwrightBuildCoordinator {
    @ObservationIgnored private let engine: SharkyAppwrightBuildEngine
    @ObservationIgnored private let relay: BuildProgressRelay

    private(set) var isBuilding = false
    private(set) var currentPhase: BuildPhase?
    private(set) var packageProgress: PackageBuildProgress?
    private(set) var logs: [String] = []
    private(set) var outcome: BuildOutcome?

    init(engine: SharkyAppwrightBuildEngine = SharkyAppwrightBuildSupport.sharedEngine) {
        self.engine = engine
        self.relay = BuildProgressRelay()
        self.relay.owner = self
    }

    func build(project: Project) async {
        guard !isBuilding else { return }
        isBuilding = true
        currentPhase = nil
        packageProgress = nil
        logs = []
        outcome = nil
        defer { isBuilding = false }

        appendLog("Preparing Appwright build for \(project.name)…")
        let result = await engine.build(
            projectID: project.id,
            mode: .app,
            progress: { [relay] phase in relay.receive(phase) },
            packageProgress: { [relay] progress in relay.receive(progress) },
            log: { [relay] line in relay.receive(line) }
        )
        outcome = result
        currentPhase = nil
        if let message = result.message { appendLog(message) }
        appendLog("Build result: \(String(describing: result.status))")
    }

    func noteAgentRepair(_ line: String) {
        appendLog("Agent: \(line)")
    }

    fileprivate func receive(_ phase: BuildPhase) {
        currentPhase = phase
        appendLog("Phase: \(String(describing: phase))")
    }

    fileprivate func receive(_ progress: PackageBuildProgress) {
        packageProgress = progress
        appendLog("Package progress: \(String(describing: progress))")
    }

    fileprivate func receive(_ line: String) {
        appendLog(line)
    }

    private func appendLog(_ line: String) {
        logs.append(line)
        if logs.count > 180 {
            logs.removeFirst(logs.count - 180)
        }
    }
}

private final class BuildProgressRelay: @unchecked Sendable {
    weak var owner: SharkyAppwrightBuildCoordinator?

    func receive(_ phase: BuildPhase) {
        Task { @MainActor [weak self] in self?.owner?.receive(phase) }
    }

    func receive(_ progress: PackageBuildProgress) {
        Task { @MainActor [weak self] in self?.owner?.receive(progress) }
    }

    func receive(_ line: String) {
        Task { @MainActor [weak self] in self?.owner?.receive(line) }
    }
}
