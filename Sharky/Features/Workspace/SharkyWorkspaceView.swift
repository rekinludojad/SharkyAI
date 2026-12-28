import SwiftUI
import UniformTypeIdentifiers

struct SharkyWorkspaceView: View {
    @State private var project: SharkyProject?
    @State private var files: [SharkyProjectFile] = []
    @State private var selectedFile: SharkyProjectFile?
    @State private var fileContents = ""
    @State private var errorMessage: String?
    @State private var isImporting = false
    @State private var hasSecurityScopedAccess = false

    private var store: SharkyWorkspaceStore? {
        project.map(SharkyWorkspaceStore.init(project:))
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
            .sheet(item: $selectedFile) { file in
                NavigationStack {
                    Group {
                        if isPreviewable(file) {
                            ScrollView {
                                Text(fileContents)
                                    .font(.system(.footnote, design: .monospaced))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                                    .padding()
                            }
                            .background(SharkyTheme.background)
                        } else {
                            ContentUnavailableView("Preview unavailable", systemImage: "doc", description: Text("This file type is not previewed yet."))
                        }
                    }
                    .navigationTitle(file.name)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") { selectedFile = nil }
                        }
                    }
                }
                .preferredColorScheme(.dark)
            }
            .onDisappear(perform: releaseProjectAccess)
        }
        .tint(SharkyTheme.primary)
    }

    private func projectBrowser(_ project: SharkyProject) -> some View {
        List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "folder.fill")
                        .font(.title2)
                        .foregroundStyle(SharkyTheme.accent)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(project.name).font(.headline)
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
                            open(file)
                        } label: {
                            Label(file.name, systemImage: file.isDirectory ? "folder" : icon(for: file.fileExtension))
                                .foregroundStyle(.primary)
                        }
                        .disabled(file.isDirectory)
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
            let didStartAccess = url.startAccessingSecurityScopedResource()
            hasSecurityScopedAccess = didStartAccess
            project = SharkyProject(name: url.lastPathComponent, rootURL: url)
            selectedFile = nil
            fileContents = ""
            refreshFiles()
        case .failure(let error):
            errorMessage = error.localizedDescription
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
            files = try store?.files() ?? []
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func open(_ file: SharkyProjectFile) {
        do {
            fileContents = try store?.readTextFile(at: file.url) ?? ""
            selectedFile = file
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func isPreviewable(_ file: SharkyProjectFile) -> Bool {
        ["swift", "md", "txt", "json", "yml", "yaml", "plist", "xml"].contains(file.fileExtension)
    }

    private func icon(for fileExtension: String) -> String {
        switch fileExtension {
        case "swift": "swift"
        case "json", "yml", "yaml", "plist", "xml": "curlybraces"
        case "png", "jpg", "jpeg", "heic", "svg": "photo"
        default: "doc.text"
        }
    }
}
