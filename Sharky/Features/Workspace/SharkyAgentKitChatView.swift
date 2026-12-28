import AgentKit
import AgentKitUI
import Observation
import SwiftUI

@MainActor
struct SharkyAgentKitChatView: View {
    let library: AppwrightProjectLibrary
    let projectID: UUID
    let modelStore: SharkyModelStore
    let onFilesChanged: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var session: AgentChatViewModel?
    @State private var host: SharkyAgentKitChatHost?
    @State private var setupError: String?
    @State private var isShowingProposalReview = false
    @State private var proposalSeed = ""
    @State private var relay = SharkyAgentKitChatRelay()

    private var selectedModelName: String {
        modelStore.selectedModel?.name ?? "No local model"
    }

    var body: some View {
        let pendingProposalReady = relay.pendingProposal != nil && session?.chat.isBusy == false
        let shouldShowProposalReview = isShowingProposalReview || pendingProposalReady
        return Group {
            if let session {
                AgentChatView(model: session, features: [.chatList]) {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Close") { dismiss() }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            let draft = session.draftText.trimmingCharacters(in: .whitespacesAndNewlines)
                            proposalSeed = draft.isEmpty
                                ? (session.chat.thread?.requests.last?.prompt ?? "")
                                : draft
                            isShowingProposalReview = true
                        } label: {
                            Image(systemName: "doc.badge.plus")
                        }
                        .accessibilityLabel("Propose reviewed project edits")
                        .disabled(session.chat.isBusy)
                    }
                } status: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(SharkyTheme.mint)
                            .frame(width: 6, height: 6)
                        Text("LOCAL GGUF · TEXT ONLY · \(selectedModelName)")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .tracking(0.5)
                            .foregroundStyle(SharkyTheme.secondary)
                        Spacer()
                        Text("REVIEW GATED · BUILD OFF")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundStyle(SharkyTheme.warning)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(SharkyTheme.surface)
                }
            } else if let setupError {
                ContentUnavailableView("Agent unavailable", systemImage: "exclamationmark.triangle", description: Text(setupError))
            } else {
                ProgressView("Preparing local agent…")
                    .tint(SharkyTheme.primary)
                    .foregroundStyle(SharkyTheme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(SharkyTheme.background)
            }
        }
        .preferredColorScheme(.dark)
        .tint(SharkyTheme.primary)
        .background(SharkyTheme.background.ignoresSafeArea())
        .task(perform: configure)
        .sheet(isPresented: Binding(
            get: { shouldShowProposalReview },
            set: { isPresented in
                if !isPresented {
                    isShowingProposalReview = false
                    relay.pendingProposal = nil
                }
            }
        )) {
            SharkyAgentProposalReviewView(
                library: library,
                projectID: projectID,
                modelStore: modelStore,
                initialRequest: proposalSeed,
                initialPlan: relay.pendingProposal,
                onFilesChanged: onFilesChanged
            )
            .presentationDetents([.large])
        }
    }

    private func configure() {
        guard modelStore.selectedModel != nil else {
            setupError = "Download or import a GGUF model in Models before opening the full project agent."
            return
        }

        guard let managedProject = try? library.load(projectID) else {
            setupError = "The managed Appwright project could not be loaded."
            return
        }
        let workspaceStore = SharkyWorkspaceStore(
            project: SharkyProject(
                id: managedProject.id,
                name: managedProject.name,
                rootURL: library.directory(for: managedProject)
            )
        )
        let relay = self.relay
        let host = SharkyAgentKitChatHost(modelStore: modelStore, onFilesChanged: onFilesChanged)
        let chat = AgentChat(
            store: library.store,
            projectID: projectID,
            builder: SharkyUnavailableAgentBuilder(),
            isKnownSymbol: { _ in false },
            backend: { model in
                if let installed = modelStore.installedModels.first(where: { $0.id == model.id }) {
                    return SharkyLlamaAgentBackend(
                        modelURL: installed.url,
                        modelID: model.id,
                        workspaceStore: workspaceStore,
                        proposalHandler: { plan in
                            Task { @MainActor in relay.presentProposal(plan) }
                        }
                    )
                }
                return SharkyUnavailableAgentBackend(modelID: model.id)
            },
            resolveModel: { provider, id in
                let installed = modelStore.installedModels.first(where: { $0.id == id })
                return AgentModel(
                    provider: provider,
                    id: id,
                    displayName: installed?.name ?? id,
                    contextWindow: 4_096,
                    prices: nil,
                    supportsImages: false,
                    isReasoning: false
                )
            },
            onDelta: { delta in relay.viewModel?.receive(delta) },
            policy: SharkyLocalAgentPolicy.policy,
            prefix: { SharkyLocalAgentPolicy.prefix() }
        )

        let viewModel = AgentChatViewModel(
            chat: chat,
            host: host,
            store: library.store,
            projectID: projectID
        )
        relay.viewModel = viewModel
        self.host = host
        session = viewModel
    }
}

@MainActor
private final class SharkyAgentKitChatHost: AgentChatHost {
    private let modelStore: SharkyModelStore
    private let onFilesChanged: () -> Void

    init(modelStore: SharkyModelStore, onFilesChanged: @escaping () -> Void) {
        self.modelStore = modelStore
        self.onFilesChanged = onFilesChanged
    }

    var defaultModel: AgentModel? {
        guard let model = modelStore.selectedModel else { return nil }
        return AgentModel(
            provider: .custom,
            id: model.id,
            displayName: model.name,
            contextWindow: 4_096,
            prices: nil,
            supportsImages: false,
            isReasoning: false
        )
    }

    func resolveModel(_ ref: ModelRef) -> AgentModel {
        let model = modelStore.installedModels.first(where: { $0.id == ref.id })
        return AgentModel(
            provider: .custom,
            id: ref.id,
            displayName: model?.name ?? ref.id,
            contextWindow: 4_096,
            prices: nil,
            supportsImages: false,
            isReasoning: false
        )
    }

    func hasKey(for ref: ModelRef) -> Bool { true }

    func projectFilesChanged() {
        onFilesChanged()
    }

    func requestDidFinish(_ summary: AgentRequestSummary?) async {
        onFilesChanged()
    }
}

private struct SharkyUnavailableBuildAdapter: AgentBuilding {
    func build(projectID: UUID) async -> AgentBuildResult {
        .unavailable("The Appwright compiler and ToolchainKit runtime have not been integrated into Sharky yet. File edits are available, but this project cannot be built or launched from the agent.")
    }
}

private struct SharkyUnavailableAgentBackend: AgentBackend {
    let modelID: String

    func turn(
        system: String,
        messages: [AgentMessage],
        tools: [ToolSpec],
        onDelta: @Sendable (AgentDelta) -> Void
    ) async throws -> AgentTurn {
        try await turn(system: system, messages: messages, tools: tools, dropMismatchedThinking: false, onDelta: onDelta)
    }

    func turn(
        system: String,
        messages: [AgentMessage],
        tools: [ToolSpec],
        dropMismatchedThinking: Bool,
        onDelta: @Sendable (AgentDelta) -> Void
    ) async throws -> AgentTurn {
        _ = system
        _ = messages
        _ = tools
        _ = dropMismatchedThinking
        let text = "The local model \(modelID) is no longer installed. Select an installed GGUF model in Sharky's Models tab, then start a new agent chat."
        onDelta(.text(text))
        return AgentTurn(
            content: [.text(text)],
            stopReason: .endTurn,
            usage: TokenUsage(),
            servedModel: modelID,
            usageMissing: true
        )
    }
}

@Observable
@MainActor
private final class SharkyAgentKitChatRelay {
    weak var viewModel: AgentChatViewModel?
    var pendingProposal: SharkyMultiFilePlan?

    func presentProposal(_ plan: SharkyMultiFilePlan) {
        pendingProposal = plan
    }
}
