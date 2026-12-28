import AgentKit
import EditRunKit
import Foundation
import Observation

@MainActor
@Observable
final class SharkyAppwrightBuildCoordinator {
    @ObservationIgnored private let service: BuildService
    @ObservationIgnored private let relay: BuildProgressRelay

    private(set) var isBuilding = false
    private(set) var currentPhase: BuildPhase?
    private(set) var packageProgress: PackageBuildProgress?
    private(set) var logs: [String] = []
    private(set) var outcome: BuildOutcome?

    init(service: BuildService = SharkyAppwrightBuildSupport.buildService()) {
        self.service = service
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
        let result = await service.build(
            projectID: project.id,
            buildNumber: BuildCounter.app.next(),
            mode: .app,
            progress: { [relay] phase in relay.receive(phase) },
            packageProgress: { [relay] progress in relay.receive(progress) },
            log: { [relay] line in relay.receive(line) }
        )
        outcome = result
        currentPhase = nil
        if let message = result.message { appendLog(message) }
        appendLog("Build result: \(result.status.rawValue)")
    }

    fileprivate func receive(_ phase: BuildPhase) {
        currentPhase = phase
        appendLog("Phase: \(phase.rawValue)")
    }

    fileprivate func receive(_ progress: PackageBuildProgress) {
        packageProgress = progress
        appendLog("Compiling \(progress.module) (\(progress.index)/\(progress.total))")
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
        Task { @MainActor [weak owner] in owner?.receive(phase) }
    }

    func receive(_ progress: PackageBuildProgress) {
        Task { @MainActor [weak owner] in owner?.receive(progress) }
    }

    func receive(_ line: String) {
        Task { @MainActor [weak owner] in owner?.receive(line) }
    }
}
