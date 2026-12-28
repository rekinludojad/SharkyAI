import AgentKit
import EditRunKit
import SwiftUI

struct SharkyBuildActivityView: View {
    let project: Project
    @Bindable var coordinator: SharkyAppwrightBuildCoordinator
    let onInstallSDK: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    intro
                    buildControl
                    if coordinator.isBuilding || coordinator.outcome != nil {
                        progressCard
                    }
                    if let outcome = coordinator.outcome {
                        outcomeCard(outcome)
                    }
                    if !coordinator.logs.isEmpty {
                        logCard
                    }
                }
                .padding(18)
            }
            .background(SharkyTheme.background)
            .navigationTitle("Local build")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("APPWRIGHT · ON-DEVICE COMPILER")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .tracking(1)
                .foregroundStyle(SharkyTheme.accent)
            Text("Build \(project.name)")
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .foregroundStyle(SharkyTheme.primary)
            Text("This runs Swift compilation, linking and temporary .app packaging on this iPhone. It does not launch the app, sign it or export an IPA.")
                .font(.system(size: 11))
                .lineSpacing(3)
                .foregroundStyle(SharkyTheme.secondary)
        }
        .padding(16)
        .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var buildControl: some View {
        Button {
            Task { await coordinator.build(project: project) }
        } label: {
            HStack(spacing: 9) {
                if coordinator.isBuilding {
                    ProgressView().tint(SharkyTheme.background)
                } else {
                    Image(systemName: "hammer.fill")
                }
                Text(coordinator.isBuilding ? "Building…" : "Build on this iPhone")
                Spacer()
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(SharkyTheme.background)
            .padding(.horizontal, 15)
            .frame(height: 48)
            .background(SharkyTheme.primary, in: Capsule())
        }
        .buttonStyle(SharkyPressStyle())
        .disabled(coordinator.isBuilding)
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(coordinator.isBuilding ? "BUILD IN PROGRESS" : "BUILD FINISHED")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(0.9)
                    .foregroundStyle(SharkyTheme.secondary)
                Spacer()
                if coordinator.isBuilding {
                    ProgressView().tint(SharkyTheme.accent)
                }
            }
            if let phase = coordinator.currentPhase {
                HStack(spacing: 8) {
                    Image(systemName: "gearshape.2")
                        .foregroundStyle(SharkyTheme.accent)
                    Text(phase.rawValue.capitalized)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SharkyTheme.primary)
                }
            }
            if let package = coordinator.packageProgress {
                Text("\(package.package) · \(package.module) · \(package.index)/\(package.total)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(SharkyTheme.secondary)
            }
            if coordinator.isBuilding {
                ProgressView().tint(SharkyTheme.accent)
            }
        }
        .padding(15)
        .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 16))
    }

    private func outcomeCard(_ outcome: BuildOutcome) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: outcome.succeeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(outcome.succeeded ? SharkyTheme.mint : SharkyTheme.warning)
                Text(outcome.succeeded ? "App bundle created" : statusTitle(outcome.status))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SharkyTheme.primary)
            }
            if let message = outcome.message {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(SharkyTheme.secondary)
                    .textSelection(.enabled)
            }
            if outcome.status == .sdkMissing {
                Button("Install iOS SDK") { onInstallSDK() }
                    .font(.system(size: 11, weight: .semibold))
                    .buttonStyle(.bordered)
            }
            if let guest = outcome.guest {
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(guest.appName).app")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SharkyTheme.primary)
                    Text(guest.appPath)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(SharkyTheme.secondary)
                        .textSelection(.enabled)
                    Text("Temporary build output only. Launch and signing are not enabled.")
                        .font(.system(size: 10))
                        .foregroundStyle(SharkyTheme.secondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SharkyTheme.elevated, in: RoundedRectangle(cornerRadius: 12))
            }
            if !outcome.diagnostics.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("DIAGNOSTICS")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(SharkyTheme.secondary)
                    ForEach(Array(outcome.diagnostics.enumerated()), id: \.offset) { _, diagnostic in
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(diagnostic.severity.rawValue.uppercased()) · \(diagnostic.file ?? "Project"):\(diagnostic.line):\(diagnostic.column)")
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(diagnostic.severity == .error ? SharkyTheme.warning : SharkyTheme.secondary)
                            Text(diagnostic.message)
                                .font(.system(size: 10))
                                .foregroundStyle(SharkyTheme.primary)
                                .textSelection(.enabled)
                        }
                    }
                }
            }
        }
        .padding(15)
        .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 16))
    }

    private var logCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("BUILD LOG")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .tracking(0.9)
                .foregroundStyle(SharkyTheme.secondary)
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(coordinator.logs.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(SharkyTheme.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(12)
            .background(SharkyTheme.background, in: RoundedRectangle(cornerRadius: 12))
        }
        .padding(15)
        .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 16))
    }

    private func statusTitle(_ status: BuildStatus) -> String {
        switch status {
        case .succeeded: "Build succeeded"
        case .compileFailed: "Swift compilation failed"
        case .linkFailed: "Link failed"
        case .packageFailed: "App packaging failed"
        case .dependencyFailed: "Dependency build failed"
        case .needsRestart: "Restart Sharky to continue"
        case .busy: "Compiler is busy"
        case .setupFailed: "Build setup failed"
        case .sdkMissing: "iOS SDK is missing"
        }
    }
}
