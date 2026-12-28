import SwiftUI
import UniformTypeIdentifiers

struct SharkyWorkspaceView: View {
    @State private var project: SharkyProject?
    @State private var files: [SharkyProjectFile] = []
    @State private var directoryURLs: [URL] = []
    @State private var selectedFile: SharkyProjectFile?
    @State private var fileContents = ""
    @State private var originalContents = ""
    @State private var errorMessage: String?
    @State private var isImporting = false
    @State private var hasSecurityScopedAccess = false
    @State private var isSaving = false
    @State private var showDiscardConfirmation = false
    @AppStorage("Sharky.workspace.bookmark") private var savedProjectBookmark: Data = Data()

    private var store: SharkyWorkspaceStore? {
        project.map(SharkyWorkspaceStore.init(project:))
    }

    private var hasUnsavedChanges: Bool {
        fileContents != originalContents
    }

    var body: some View {
        NavigationStack {
            Group {
                if let project {
                    projectBrowser(project)
                } else {
                    emptyState
                }
            }
            .navigationTitle("Workspace")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !directoryURLs.isEmpty {
                        Button {
                            directoryURLs.removeLast()
                            refreshFiles()
                        } label: {
                            Image(systemName: "chevron.left")
                        }
                        .accessibilityLabel("Go to parent folder")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isImporting = true
                    } label: {
                        Image(systemName: "folder.badge.plus")
                    }
                    .accessibilityLabel("Open project folder")
                }
            }
            .fileImporter(
                isPresented: $isImporting,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: false,
                onCompletion: importFolder
            )
            .alert("Workspace", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .sheet(item: $selectedFile, onDismiss: resetEditor) { file in
                editor(for: file)
                    .preferredColorScheme(.dark)
                    .interactiveDismissDisabled(hasUnsavedChanges)
            }
        }
        .tint(SharkyTheme.primary)
        .onAppear(perform: restoreProject)
        .onDisappear(perform: releaseProjectAccess)
    }

    private func editor(for file: SharkyProjectFile) -> some View {
        NavigationStack {
            VStack(spacing: 0) {
                if isEditable(file) {
                    TextEditor(text: $fileContents)
                        .font(.system(size: 13, weight: .regular, design: .monospaced))
                        .foregroundStyle(SharkyTheme.primary)
                        .tint(SharkyTheme.accent)
                        .scrollContentBackground(.hidden)
                        .background(SharkyTheme.background)
                        .padding(.horizontal, 8)
                } else {
                    ContentUnavailableView("Preview unavailable", systemImage: "doc", description: Text("Sharky can currently edit text-based source and configuration files."))
                        .foregroundStyle(SharkyTheme.secondary)
                }

                HStack(spacing: 12) {
                    Text(file.fileExtension.uppercased().isEmpty ? "TEXT" : file.fileExtension.uppercased())
                    Text("\(fileContents.split(separator: "\n", omittingEmptySubsequences: false).count) LINES")
                    Spacer()
                    if hasUnsavedChanges {
                        Circle().fill(SharkyTheme.warning).frame(width: 6, height: 6)
                        Text("UNSAVED")
                            .foregroundStyle(SharkyTheme.warning)
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(SharkyTheme.mint)
                        Text("SAVED")
                            .foregroundStyle(SharkyTheme.secondary)
                    }
                }
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .tracking(0.7)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(SharkyTheme.surface)
                .overlay(alignment: .top) {
                    Rectangle().fill(SharkyTheme.line).frame(height: 1)
                }
            }
            .background(SharkyTheme.background)
            .navigationTitle(file.name)
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Discard unsaved changes?", isPresented: $showDiscardConfirmation, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) {
                    selectedFile = nil
                }
                Button("Keep editing", role: .cancel) {}
            } message: {
                Text("Your edits have not been saved.")
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") {
                        if hasUnsavedChanges {
                            showDiscardConfirmation = true
                        } else {
                            selectedFile = nil
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        save(file)
                    } label: {
                        if isSaving {
                            ProgressView()
                        } else {
                            Text("Save")
                                .fontWeight(.semibold)
                        }
                    }
                    .disabled(!hasUnsavedChanges || !isEditable(file) || isSaving)
                }
            }
        }
    }

    private func projectBrowser(_ project: SharkyProject) -> some View {
        List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "folder.fill")
                        .font(.title2)
                        .foregroundStyle(SharkyTheme.accent)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(directoryURLs.last?.lastPathComponent ?? project.name).font(.headline)
                        Text(project.rootURL.lastPathComponent)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 6)
            }

            Section("Files") {
                if files.isEmpty {
                    ContentUnavailableView("No files", systemImage: "doc", description: Text("This project folder is empty."))
                } else {
                    ForEach(files) { file in
                        Button {
                            if file.isDirectory {
                                directoryURLs.append(file.url)
                                refreshFiles()
                            } else {
                                open(file)
                            }
                        } label: {
                            Label(file.name, systemImage: file.isDirectory ? "folder" : icon(for: file.fileExtension))
                                .foregroundStyle(.primary)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(SharkyTheme.background)
        .task { refreshFiles() }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Your workspace", systemImage: "chevron.left.forwardslash.chevron.right")
        } description: {
            Text("Open an Xcode project or a folder from the Files app to browse its source files.")
        } actions: {
            Button("Choose project folder") { isImporting = true }
                .buttonStyle(.borderedProminent)
                .tint(SharkyTheme.elevated)
        }
    }

    private func importFolder(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            releaseProjectAccess()
            do {
                savedProjectBookmark = try url.bookmarkData()
            } catch {
                errorMessage = "Sharky could not save access to this folder: \(error.localizedDescription)"
                return
            }
            let didStartAccess = url.startAccessingSecurityScopedResource()
            hasSecurityScopedAccess = didStartAccess
            project = SharkyProject(name: url.lastPathComponent, rootURL: url)
            directoryURLs = []
            selectedFile = nil
            fileContents = ""
            originalContents = ""
            refreshFiles()
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }

    private func restoreProject() {
        if let project {
            if !hasSecurityScopedAccess {
                hasSecurityScopedAccess = project.rootURL.startAccessingSecurityScopedResource()
                refreshFiles()
            }
            return
        }
        guard !savedProjectBookmark.isEmpty else { return }
        do {
            var isStale = false
            let url = try URL(
                resolvingBookmarkData: savedProjectBookmark,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            if isStale {
                savedProjectBookmark = try url.bookmarkData()
            }
            hasSecurityScopedAccess = url.startAccessingSecurityScopedResource()
            project = SharkyProject(name: url.lastPathComponent, rootURL: url)
            directoryURLs = []
            refreshFiles()
        } catch {
            savedProjectBookmark = Data()
            errorMessage = "The saved project folder is no longer available. Please open it again."
        }
    }

    private func releaseProjectAccess() {
        if hasSecurityScopedAccess, let url = project?.rootURL {
            url.stopAccessingSecurityScopedResource()
        }
        hasSecurityScopedAccess = false
    }

    private func refreshFiles() {
        do {
            files = try store?.files(in: directoryURLs.last) ?? []
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func open(_ file: SharkyProjectFile) {
        guard isEditable(file) else {
            errorMessage = "This file type is not supported by the text editor yet."
            return
        }
        do {
            let text = try store?.readTextFile(at: file.url) ?? ""
            fileContents = text
            originalContents = text
            selectedFile = file
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save(_ file: SharkyProjectFile) {
        guard let store else {
            errorMessage = "No project is currently open."
            return
        }
        isSaving = true
        do {
            try store.writeTextFile(fileContents, to: file.url)
            originalContents = fileContents
            isSaving = false
        } catch {
            isSaving = false
            errorMessage = error.localizedDescription
        }
    }

    private func resetEditor() {
        fileContents = ""
        originalContents = ""
        isSaving = false
    }

    private func isEditable(_ file: SharkyProjectFile) -> Bool {
        ["swift", "md", "txt", "json", "yml", "yaml", "plist", "xml", "html", "css", "js", "ts", "py", "sh", "toml", "entitlements"].contains(file.fileExtension)
    }

    private func icon(for fileExtension: String) -> String {
        switch fileExtension {
        case "swift": "swift"
        case "json", "yml", "yaml", "plist", "xml", "toml": "curlybraces"
        case "png", "jpg", "jpeg", "heic", "svg": "photo"
        default: "doc.text"
        }
    }
}
