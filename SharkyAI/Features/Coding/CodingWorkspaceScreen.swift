import SwiftUI
import UniformTypeIdentifiers

struct CodingWorkspaceScreen: View {
    @Environment(\.palette) private var palette
    @State private var store = CodingWorkspaceStore()
    @State private var engine = AppleCodingAgentEngine()
    @State private var prompt = ""
    @State private var proposal: CodingEditDraft?
    @State private var proposalPath: String?
    @State private var proposalProjectID: UUID?
    @State private var isGenerating = false
    @State private var isImporting = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section("Project") {
                    if store.projects.isEmpty {
                        ContentUnavailableView(
                            "No project yet",
                            systemImage: "folder.badge.plus",
                            description: Text("Import a Swift project or repository folder to start working with Sharky AI.")
                        )
                        Button {
                            isImporting = true
                        } label: {
                            Label("Import project folder", systemImage: "folder.badge.plus")
                        }
                    } else {
                        Menu {
                            ForEach(store.projects) { project in
                                Button {
                                    store.selectProject(project)
                                    proposal = nil
                                    proposalPath = nil
                                    proposalProjectID = nil
                                } label: {
                                    if project.id == store.selectedProjectID {
                                        Label(project.name, systemImage: "checkmark")
                                    } else {
                                        Text(project.name)
                                    }
                                }
                            }
                            Divider()
                            Button("Import another project", systemImage: "plus") {
                                isImporting = true
                            }
                        } label: {
                            HStack {
                                Image(systemName: "folder")
                                    .foregroundStyle(palette.text2)
                                Text(store.selectedProject?.name ?? "Choose project")
                                    .foregroundStyle(palette.text)
                                Spacer()
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.text2)
                            }
                            .contentShape(Rectangle())
                        }
                    }
                }

                if store.selectedProject != nil {
                    Section("Files") {
                        if store.files.isEmpty {
                            Text("No small text files found in this project.")
                                .foregroundStyle(palette.text2)
                        } else {
                            ForEach(Array(store.files.prefix(250))) { file in
                                Button {
                                    store.selectFile(file)
                                    proposal = nil
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: fileIcon(for: file.path))
                                            .foregroundStyle(palette.text2)
                                            .frame(width: 20)
                                        Text(file.path)
                                            .font(.system(.subheadline, design: .monospaced))
                                            .foregroundStyle(palette.text)
                                            .lineLimit(1)
                                        Spacer(minLength: 4)
                                        if store.selectedFilePath == file.path {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(palette.text)
                                        }
                                    }
                                }
                                .listRowBackground(store.selectedFilePath == file.path ? palette.surface : Color.clear)
                            }
                        }
                    }

                    if let file = store.selectedFile {
                        Section {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(file.path)
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(palette.text2)
                                TextEditor(text: $store.content)
                                    .font(.system(.footnote, design: .monospaced))
                                    .frame(minHeight: 240)
                                    .scrollContentBackground(.hidden)
                                    .foregroundStyle(palette.text)
                                    .padding(6)
                                    .background(palette.surface, in: RoundedRectangle(cornerRadius: 12))
                                Button {
                                    saveCurrentFile()
                                } label: {
                                    Label("Save file", systemImage: "square.and.arrow.down")
                                }
                                .disabled(store.content.utf8.count > 256 * 1_024)
                            }
                        } header: {
                            Text("Editor")
                        }

                        Section("Ask Sharky AI") {
                            TextField("Describe the code change you want…", text: $prompt, axis: .vertical)
                                .lineLimit(2...5)
                                .font(.subheadline)
                            Button {
                                Task { await generateProposal() }
                            } label: {
                                HStack {
                                    if isGenerating {
                                        ProgressView()
                                            .tint(palette.background)
                                    } else {
                                        Image(systemName: "sparkles")
                                    }
                                    Text(isGenerating ? "Thinking…" : "Prepare code change")
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .disabled(isGenerating || prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !engine.isAvailable)
                            if !engine.isAvailable {
                                Text("Apple Intelligence is unavailable. Turn it on in Settings to use the on-device coding assistant.")
                                    .font(.footnote)
                                    .foregroundStyle(palette.text2)
                            }
                        }
                    }
                }

                if let proposal {
                    Section("Proposed change") {
                        Text(proposal.summary)
                            .font(.headline)
                            .foregroundStyle(palette.text)
                        Text(proposal.explanation)
                            .font(.subheadline)
                            .foregroundStyle(palette.text2)
                        ScrollView {
                            Text(proposal.replacement)
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                        }
                        .frame(maxHeight: 280)
                        .background(palette.surface, in: RoundedRectangle(cornerRadius: 12))
                        Button {
                            applyProposal()
                        } label: {
                            Label("Apply change to file", systemImage: "checkmark")
                                .frame(maxWidth: .infinity)
                        }
                        Button("Discard proposal", role: .destructive) {
                            self.proposal = nil
                        }
                    }
                }

                if let status = store.status {
                    Section("Workspace status") {
                        Text(status)
                            .font(.footnote)
                            .foregroundStyle(palette.text2)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(palette.background)
            .navigationTitle("Code")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isImporting = true
                    } label: {
                        Image(systemName: "folder.badge.plus")
                    }
                    .accessibilityLabel("Import project")
                }
            }
            .fileImporter(
                isPresented: $isImporting,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    do {
                        try store.importProject(from: url)
                        proposal = nil
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                case .failure(let error):
                    errorMessage = error.localizedDescription
                }
            }
            .alert("Sharky AI", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .tint(palette.text)
    }

    private func generateProposal() async {
        guard let path = store.selectedFilePath,
              let projectID = store.selectedProject?.id,
              !store.content.isEmpty else { return }
        let source = store.content
        let request = prompt
        isGenerating = true
        proposal = nil
        proposalPath = nil
        proposalProjectID = nil
        defer { isGenerating = false }
        do {
            let result = try await engine.propose(instruction: request, path: path, source: source)
            proposal = result
            proposalPath = path
            proposalProjectID = projectID
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func applyProposal() {
        guard let proposal, let proposalPath, let proposalProjectID else { return }
        do {
            try store.accept(proposal, for: proposalPath, in: proposalProjectID)
            self.proposal = nil
            self.proposalPath = nil
            self.proposalProjectID = nil
            prompt = ""
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func saveCurrentFile() {
        do {
            try store.saveCurrentContent()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func fileIcon(for path: String) -> String {
        switch URL(fileURLWithPath: path).pathExtension.lowercased() {
        case "swift": "swift"
        case "json", "yml", "yaml", "toml": "curlybraces"
        case "md", "txt": "doc.text"
        case "png", "jpg", "jpeg", "webp": "photo"
        default: "doc"
        }
    }
}
