import SwiftUI
import UniformTypeIdentifiers

struct ProjectsScreen: View {
    @Environment(\.palette) private var palette
    @State private var workspace = ProjectWorkspace()
    @State private var importing = false
    @State private var creating = false
    @State private var projectName = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Projects")
                            .font(SharkyAIFont.largeTitle)
                            .foregroundStyle(palette.text)
                        Spacer()
                        Button {
                            importing = true
                        } label: {
                            Image(systemName: "folder.badge.plus")
                                .font(.system(size: 19, weight: .medium))
                                .foregroundStyle(palette.text)
                                .frame(width: 42, height: 42)
                                .background(palette.surface, in: Circle())
                        }
                        .accessibilityLabel("Import project folder")
                    }

                    Text("Your code stays in this app. Import a project folder or start with a clean workspace.")
                        .font(SharkyAIFont.subheadline)
                        .foregroundStyle(palette.text2)

                    HStack(spacing: 10) {
                        Button {
                            creating = true
                        } label: {
                            Label("New project", systemImage: "plus")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PrimaryButtonStyle())

                        Button {
                            importing = true
                        } label: {
                            Label("Import folder", systemImage: "square.and.arrow.down")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(QuietButtonStyle())
                    }

                    GroupTitle("Your workspace")
                    if workspace.projects.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Image(systemName: "curlybraces")
                                .font(.system(size: 28, weight: .light))
                                .foregroundStyle(palette.text2)
                            Text("No projects yet")
                                .font(SharkyAIFont.headline)
                                .foregroundStyle(palette.text)
                            Text("Create a project or import an existing Xcode/Swift folder.")
                                .font(SharkyAIFont.footnote)
                                .foregroundStyle(palette.text2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                        .background(palette.surface, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                    } else {
                        VStack(spacing: 0) {
                            ForEach(workspace.projects) { project in
                                NavigationLink {
                                    ProjectDetailScreen(workspace: workspace, project: project)
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: "folder")
                                            .font(.system(size: 20, weight: .medium))
                                            .foregroundStyle(palette.text2)
                                            .frame(width: 42, height: 42)
                                            .background(palette.surface, in: Circle())
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(project.name)
                                                .font(SharkyAIFont.callout)
                                                .foregroundStyle(palette.text)
                                            Text(project.url.lastPathComponent)
                                                .font(SharkyAIFont.footnote)
                                                .foregroundStyle(palette.text2)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.footnote.weight(.semibold))
                                            .foregroundStyle(palette.text2)
                                    }
                                    .padding(.vertical, 12)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                if project.id != workspace.projects.last?.id { Hairline() }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 22)
                .padding(.bottom, 40)
            }
            .background(palette.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .fileImporter(isPresented: $importing, allowedContentTypes: [.folder], allowsMultipleSelection: true) { result in
                do {
                    for url in try result.get() {
                        try workspace.importProject(from: url)
                    }
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            .alert("New project", isPresented: $creating) {
                TextField("Project name", text: $projectName)
                Button("Create") {
                    do {
                        try workspace.createProject(named: projectName)
                        projectName = ""
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                Button("Cancel", role: .cancel) { projectName = "" }
            }
            .alert("Project error", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .onAppear { workspace.reload() }
        }
    }
}

private struct ProjectDetailScreen: View {
    @Bindable var workspace: ProjectWorkspace
    let project: ProjectReference

    @Environment(\.palette) private var palette
    @State private var files: [ProjectFile] = []
    @State private var search = ""
    @State private var showingAgent = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Button {
                    showingAgent = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 20, weight: .medium))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Ask Sharky")
                                .font(SharkyAIFont.headline)
                            Text("Plan a task or prepare a reviewed code change")
                                .font(SharkyAIFont.footnote)
                                .opacity(0.75)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                    }
                    .foregroundStyle(palette.background)
                    .padding(16)
                    .background(palette.text, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                }
                .buttonStyle(PressableStyle(scale: 0.98))

                TextField("Search project files", text: $search)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(12)
                    .background(palette.surface, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))

                HStack {
                    Text("Files")
                        .font(SharkyAIFont.lead)
                        .foregroundStyle(palette.text)
                    Spacer()
                    Text("\(visibleFiles.count)")
                        .font(SharkyAIFont.monoSmall)
                        .foregroundStyle(palette.text2)
                }
                .padding(.top, 8)

                if visibleFiles.isEmpty {
                    Text(search.isEmpty ? "This project folder is empty." : "No files match your search.")
                        .font(SharkyAIFont.subheadline)
                        .foregroundStyle(palette.text2)
                        .padding(.vertical, 24)
                } else {
                    VStack(spacing: 0) {
                        ForEach(visibleFiles) { file in
                            NavigationLink {
                                ProjectFileEditor(workspace: workspace, project: project, file: file)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: file.url.pathExtension.lowercased() == "swift" ? "swift" : "doc.text")
                                        .font(.system(size: 17, weight: .medium))
                                        .foregroundStyle(palette.text2)
                                        .frame(width: 30)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(file.name)
                                            .font(SharkyAIFont.callout)
                                            .foregroundStyle(palette.text)
                                        Text(file.relativePath)
                                            .font(SharkyAIFont.caption)
                                            .foregroundStyle(palette.text2)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(palette.text2)
                                }
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Hairline()
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 20)
        }
        .background(palette.background.ignoresSafeArea())
        .navigationTitle(project.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingAgent = true
                } label: {
                    Image(systemName: "sparkles")
                }
                .accessibilityLabel("Ask Sharky")
            }
        }
        .sheet(isPresented: $showingAgent) {
            CodingAgentSheet(workspace: workspace, project: project)
        }
        .onAppear { reload() }
        .refreshable { reload() }
    }

    private var visibleFiles: [ProjectFile] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return files }
        return files.filter { $0.relativePath.localizedCaseInsensitiveContains(query) }
    }

    private func reload() {
        files = workspace.files(for: project)
    }
}

private struct ProjectFileEditor: View {
    @Bindable var workspace: ProjectWorkspace
    let project: ProjectReference
    let file: ProjectFile

    @Environment(\.palette) private var palette
    @State private var contents = ""
    @State private var original = ""
    @State private var errorMessage: String?
    @State private var loaded = false

    private var changed: Bool { loaded && contents != original }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(file.name)
                        .font(SharkyAIFont.callout)
                        .foregroundStyle(palette.text)
                    Text(file.relativePath)
                        .font(SharkyAIFont.caption)
                        .foregroundStyle(palette.text2)
                        .lineLimit(1)
                }
                Spacer()
                if changed {
                    Button("Save") { save() }
                        .font(SharkyAIFont.callout)
                        .foregroundStyle(palette.text)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            Hairline()
            if loaded {
                TextEditor(text: $contents)
                    .font(.system(size: 13, weight: .regular, design: .monospaced))
                    .foregroundStyle(palette.text)
                    .scrollContentBackground(.hidden)
                    .padding(8)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(palette.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .task { load() }
        .alert("File error", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func load() {
        do {
            contents = try workspace.readText(file.relativePath, in: project)
            original = contents
            loaded = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save() {
        do {
            try workspace.writeText(contents, to: file.relativePath, in: project)
            original = contents
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct CodingAgentSheet: View {
    @Bindable var workspace: ProjectWorkspace
    let project: ProjectReference

    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var request = ""
    @State private var plan: CodingPlan?
    @State private var proposal: CodingEditProposal?
    @State private var proposalPaths: Set<String> = []
    @State private var working = false
    @State private var confirmApply = false
    @State private var status: String?
    private let engine = CodingAgentEngine()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("What should Sharky change?")
                        .font(SharkyAIFont.largeTitle)
                        .foregroundStyle(palette.text)
                    Text("The agent reads a small set of project files on this iPhone. It plans first and shows exact edits before anything is written.")
                        .font(SharkyAIFont.subheadline)
                        .foregroundStyle(palette.text2)

                    TextEditor(text: $request)
                        .font(SharkyAIFont.body)
                        .frame(minHeight: 110)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .background(palette.surface, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: Radius.medium, style: .continuous).strokeBorder(palette.line, lineWidth: 1) }

                    if !engine.isAvailable {
                        Text("Apple's on-device language model is not available. Check Apple Intelligence settings on this iPhone.")
                            .font(SharkyAIFont.footnote)
                            .foregroundStyle(palette.text2)
                    }

                    Button {
                        Task { await makePlan() }
                    } label: {
                        Label("Create plan", systemImage: "list.bullet.clipboard")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(working || request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !engine.isAvailable)

                    if let plan {
                        GroupTitle("Plan")
                        Text(plan.summary)
                            .font(SharkyAIFont.callout)
                            .foregroundStyle(palette.text)
                        ForEach(Array(plan.steps.enumerated()), id: \.offset) { index, step in
                            HStack(alignment: .top, spacing: 10) {
                                Text("\(index + 1)")
                                    .font(SharkyAIFont.monoSmall)
                                    .foregroundStyle(palette.text2)
                                Text(step)
                                    .font(SharkyAIFont.subheadline)
                                    .foregroundStyle(palette.text)
                            }
                        }
                        if !plan.relevantFiles.isEmpty {
                            Text("Relevant files: " + plan.relevantFiles.joined(separator: ", "))
                                .font(SharkyAIFont.caption)
                                .foregroundStyle(palette.text2)
                        }
                        Button {
                            Task { await makeProposal() }
                        } label: {
                            Label("Prepare code changes", systemImage: "curlybraces")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(QuietButtonStyle())
                        .disabled(working)
                    }

                    if let proposal {
                        GroupTitle("Review changes")
                        Text(proposal.summary)
                            .font(SharkyAIFont.callout)
                            .foregroundStyle(palette.text)
                        if proposal.changes.isEmpty {
                            Text("No safe exact edits were proposed. Nothing has been changed.")
                                .font(SharkyAIFont.footnote)
                                .foregroundStyle(palette.text2)
                        } else {
                            ForEach(Array(proposal.changes.enumerated()), id: \.offset) { _, change in
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(change.path)
                                        .font(SharkyAIFont.monoSmall)
                                        .foregroundStyle(palette.text)
                                    Text(change.reason)
                                        .font(SharkyAIFont.footnote)
                                        .foregroundStyle(palette.text2)
                                    Text("Replace")
                                        .font(SharkyAIFont.caption)
                                        .foregroundStyle(palette.text2)
                                    Text(change.expectedText)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(palette.text)
                                        .textSelection(.enabled)
                                    Text("With")
                                        .font(SharkyAIFont.caption)
                                        .foregroundStyle(palette.text2)
                                    Text(change.replacementText)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(palette.text)
                                        .textSelection(.enabled)
                                }
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(palette.surface, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                            }
                            Button("Apply reviewed changes") { confirmApply = true }
                                .buttonStyle(PrimaryButtonStyle())
                                .disabled(working)
                        }
                    }

                    if working { ProgressView("Sharky is thinking on this iPhone…").tint(palette.text) }
                    if let status {
                        Text(status)
                            .font(SharkyAIFont.footnote)
                            .foregroundStyle(palette.text2)
                    }
                }
                .padding(20)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(project.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
            .confirmationDialog("Apply these exact file edits?", isPresented: $confirmApply, titleVisibility: .visible) {
                Button("Apply changes", role: .destructive) { applyProposal() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Original files will be backed up in Sharky AI's private app storage before edits are written.")
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    @MainActor
    private func makePlan() async {
        working = true
        status = nil
        proposal = nil
        proposalPaths = []
        do {
            let sources = workspace.contextFiles(for: project, query: request)
            plan = try await engine.plan(task: request, project: project, sources: sources)
        } catch {
            status = error.localizedDescription
        }
        working = false
    }

    @MainActor
    private func makeProposal() async {
        working = true
        status = nil
        proposal = nil
        proposalPaths = []
        do {
            let sources = workspace.contextFiles(for: project, query: request)
            proposalPaths = Set(sources.map(\.path))
            proposal = try await engine.proposeEdits(task: request, project: project, sources: sources)
        } catch {
            proposalPaths = []
            status = error.localizedDescription
        }
        working = false
    }

    private func applyProposal() {
        guard let proposal else { return }
        do {
            let count = try workspace.apply(proposal, to: project, allowedPaths: proposalPaths)
            status = "Applied \(count) reviewed change(s). Backup copies are stored in Sharky AI's private app storage."
            self.proposal = nil
            proposalPaths = []
        } catch {
            status = error.localizedDescription
        }
    }
}
