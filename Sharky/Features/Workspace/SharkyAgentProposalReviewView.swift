import EditRunKit
import SwiftUI

/// A proposal-only editing surface embedded in the Appwright chat.
/// AgentKit write/edit calls are intercepted by Sharky's local backend and approved through the guarded workspace store.
@MainActor
struct SharkyAgentProposalReviewView: View {
    let library: AppwrightProjectLibrary
    let projectID: UUID
    let modelStore: SharkyModelStore
    let initialRequest: String
    let initialPlan: SharkyMultiFilePlan?
    let onFilesChanged: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var request = ""
    @State private var isGenerating = false
    @State private var plan: SharkyMultiFilePlan?
    @State private var selectedPaths: Set<String> = []
    @State private var appliedBackups: [SharkyAppliedFileBackup] = []
    @State private var errorMessage: String?
    @State private var statusMessage: String?

    private var selectedModelName: String {
        modelStore.selectedModel?.name ?? "No local model"
    }

    private var selectedCount: Int {
        plan?.changes.filter { selectedPaths.contains($0.relativePath) }.count ?? 0
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header

                    VStack(alignment: .leading, spacing: 9) {
                        Text("CHANGE REQUEST")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .tracking(0.9)
                            .foregroundStyle(SharkyTheme.secondary)

                        TextField("Describe what should change across the project…", text: $request, axis: .vertical)
                            .font(.system(size: 13))
                            .lineLimit(3...6)
                            .foregroundStyle(SharkyTheme.primary)
                            .tint(SharkyTheme.accent)
                            .padding(12)
                            .background(SharkyTheme.elevated, in: RoundedRectangle(cornerRadius: 13, style: .continuous))

                        Button {
                            Task { await generateProposal() }
                        } label: {
                            HStack(spacing: 8) {
                                if isGenerating {
                                    ProgressView().tint(SharkyTheme.background)
                                } else {
                                    Image(systemName: "sparkles")
                                }
                                Text(isGenerating ? "PREPARING PROPOSAL" : "GENERATE PROJECT PROPOSAL")
                                Spacer()
                                Image(systemName: "arrow.right")
                            }
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(SharkyTheme.background)
                            .padding(.horizontal, 14)
                            .frame(height: 42)
                            .background(SharkyTheme.primary, in: Capsule())
                        }
                        .buttonStyle(SharkyPressStyle())
                        .disabled(isGenerating || modelStore.selectedModel == nil || request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Text("Uses the selected GGUF model locally. Sharky scans the project and ranks relevant source files for the model. There is no fixed file-count limit; the proposal is bounded by the selected model context and device memory.")
                            .font(.system(size: 10))
                            .foregroundStyle(SharkyTheme.secondary)
                    }
                    .padding(14)
                    .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SharkyTheme.line, lineWidth: 1))

                    if modelStore.selectedModel == nil {
                        ContentUnavailableView(
                            "Local model required",
                            systemImage: "cpu",
                            description: Text("Download or select a GGUF model in Models before generating project edits.")
                        )
                    }

                    if let plan {
                        proposalReview(plan)
                    }

                    if !appliedBackups.isEmpty {
                        Button {
                            undoLastApply()
                        } label: {
                            Label("Undo last approved change · \(appliedBackups.count) files", systemImage: "arrow.uturn.backward")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(SharkyTheme.warning)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }

                    if let statusMessage {
                        Label(statusMessage, systemImage: "checkmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(SharkyTheme.mint)
                    }

                    Text("Nothing is written while the proposal is generated or previewed. Apply is a separate, explicit action. Sharky rechecks every original file before writing and keeps an Undo snapshot.")
                        .font(.system(size: 10))
                        .lineSpacing(3)
                        .foregroundStyle(SharkyTheme.secondary)
                        .padding(.horizontal, 3)
                }
                .padding(16)
            }
            .scrollIndicators(.hidden)
            .background(SharkyTheme.background)
            .navigationTitle("Review project edits")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }
                }
            }
            .alert("Project proposal", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .preferredColorScheme(.dark)
        .tint(SharkyTheme.primary)
        .onAppear {
            if request.isEmpty {
                request = initialRequest
            }
            if plan == nil, let initialPlan {
                plan = initialPlan
                selectedPaths = Set(initialPlan.changes.map(\.relativePath))
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Image(systemName: "shield.lefthalf.filled")
                    .foregroundStyle(SharkyTheme.mint)
                Text("SHARKY REVIEW GATE")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(1)
                    .foregroundStyle(SharkyTheme.mint)
                Spacer()
                Text(selectedModelName.uppercased())
                    .font(.system(size: 8, weight: .semibold, design: .monospaced))
                    .foregroundStyle(SharkyTheme.secondary)
                    .lineLimit(1)
            }
            Text("Turn a chat idea into a reviewed multi-file change.")
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(SharkyTheme.primary)
            Text("AgentKit write/edit calls become proposals first. Only an explicit approval writes project files.")
                .font(.system(size: 11))
                .lineSpacing(3)
                .foregroundStyle(SharkyTheme.secondary)
        }
    }

    private func proposalReview(_ plan: SharkyMultiFilePlan) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            VStack(alignment: .leading, spacing: 5) {
                Text(plan.summary)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(SharkyTheme.primary)
                Text(plan.explanation)
                    .font(.system(size: 11))
                    .lineSpacing(3)
                    .foregroundStyle(SharkyTheme.secondary)
            }

            HStack {
                Text("FILES TO REVIEW")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(SharkyTheme.secondary)
                Spacer()
                Button("All") { selectedPaths = Set(plan.changes.map(\.relativePath)) }
                Button("None") { selectedPaths = [] }
            }
            .font(.system(size: 10, weight: .semibold))

            ForEach(plan.changes) { change in
                VStack(alignment: .leading, spacing: 9) {
                    Button {
                        if selectedPaths.contains(change.relativePath) {
                            selectedPaths.remove(change.relativePath)
                        } else {
                            selectedPaths.insert(change.relativePath)
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 9) {
                            Image(systemName: selectedPaths.contains(change.relativePath) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selectedPaths.contains(change.relativePath) ? SharkyTheme.mint : SharkyTheme.secondary)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(change.relativePath)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(SharkyTheme.primary)
                                    .multilineTextAlignment(.leading)
                                if change.operation == .create {
                                    Text("NEW SOURCE · \(change.proposedContent.split(separator: "\n", omittingEmptySubsequences: false).count) lines")
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(SharkyTheme.mint)
                                } else {
                                    Text("\(change.originalContent.split(separator: "\n", omittingEmptySubsequences: false).count) → \(change.proposedContent.split(separator: "\n", omittingEmptySubsequences: false).count) lines")
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(SharkyTheme.secondary)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if change.operation == .create {
                        sourcePreview(title: "NEW SOURCE · NOT WRITTEN", content: change.proposedContent)
                    } else {
                        DisclosureGroup("Preview original and proposed source") {
                            VStack(alignment: .leading, spacing: 7) {
                                sourcePreview(title: "CURRENT", content: change.originalContent)
                                sourcePreview(title: "PROPOSED", content: change.proposedContent)
                            }
                            .padding(.top, 8)
                        }
                        .font(.system(size: 10, weight: .medium))
                        .tint(SharkyTheme.accent)
                    }
                }
                .padding(11)
                .background(SharkyTheme.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(SharkyTheme.line, lineWidth: 1))
            }

            Button {
                applySelectedChanges()
            } label: {
                HStack {
                    Text("APPLY \(selectedCount) APPROVED FILES")
                    Spacer()
                    Image(systemName: "checkmark.shield.fill")
                }
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(SharkyTheme.background)
                .padding(.horizontal, 14)
                .frame(height: 42)
                .background(SharkyTheme.mint, in: Capsule())
            }
            .buttonStyle(SharkyPressStyle())
            .disabled(selectedCount == 0 || isGenerating)
        }
        .padding(14)
        .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SharkyTheme.line, lineWidth: 1))
    }

    private func sourcePreview(title: String, content: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .tracking(0.8)
                .foregroundStyle(SharkyTheme.secondary)
            ScrollView([.horizontal, .vertical]) {
                Text(content)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(SharkyTheme.primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 150)
            .padding(8)
            .background(SharkyTheme.elevated, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
    }

    private func workspaceStore() throws -> SharkyWorkspaceStore {
        let manifest = try library.load(projectID)
        let root = library.directory(for: manifest)
        return SharkyWorkspaceStore(
            project: SharkyProject(id: manifest.id, name: manifest.name, rootURL: root)
        )
    }

    private func generateProposal() async {
        let instruction = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !instruction.isEmpty, let model = modelStore.selectedModel else { return }

        isGenerating = true
        plan = nil
        selectedPaths = []
        statusMessage = nil
        defer { isGenerating = false }

        do {
            let store = try workspaceStore()
            let context = try store.projectContext(matching: instruction, maxTotalBytes: 32_000)
            let generated = try await SharkyMultiFileCodingAgent().propose(
                request: instruction,
                context: context,
                model: model
            )
            guard !Task.isCancelled else { return }
            plan = generated
            selectedPaths = Set(generated.changes.map(\.relativePath))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func applySelectedChanges() {
        guard let plan else { return }
        let approved = plan.changes
            .filter { selectedPaths.contains($0.relativePath) }
            .map { change -> SharkyFileChange in
                var approvedChange = change
                approvedChange.approval = .approved
                return approvedChange
            }

        do {
            appliedBackups = try workspaceStore().applyApprovedChanges(approved)
            self.plan = nil
            selectedPaths = []
            statusMessage = "Applied \(appliedBackups.count) file changes. You can undo them below."
            onFilesChanged()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func undoLastApply() {
        do {
            try workspaceStore().rollback(appliedBackups)
            let restoredCount = appliedBackups.count
            appliedBackups = []
            statusMessage = "Restored \(restoredCount) files to their previous contents."
            onFilesChanged()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
