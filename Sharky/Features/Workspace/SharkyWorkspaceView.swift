import SwiftUI

struct SharkyWorkspaceView: View {
    @State private var project: SharkyProject?
    @State private var files: [SharkyProjectFile] = []
    @State private var selectedFile: SharkyProjectFile?
    @State private var fileContents = ""
    @State private var errorMessage: String?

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
                        // Project import is connected to the document picker in the next UI layer.
                    } label: {
                        Image(systemName: "folder.badge.plus")
                    }
                    .accessibilityLabel("Open project")
                    .disabled(true)
                }
            }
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
                        if file.fileExtension == "swift" || file.fileExtension == "md" || file.fileExtension == "txt" || file.fileExtension == "json" || file.fileExtension == "yml" {
                            ScrollView {
                                Text(fileContents)
                                    .font(.system(.footnote, design: .monospaced))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                                    .padding()
                            }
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
            }
        }
    }

    private func projectBrowser(_ project: SharkyProject) -> some View {
        List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "folder.fill")
                        .font(.title2)
                        .foregroundStyle(.tint)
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
        .listStyle(.insetGrouped)
        .task { refreshFiles() }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Your workspace", systemImage: "chevron.left.forwardslash.chevron.right")
        } description: {
            Text("Open an Xcode project or a folder to browse its source files.")
        } actions: {
            Text("Project import is the next connection to add.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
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

    private func icon(for fileExtension: String) -> String {
        switch fileExtension {
        case "swift": "swift"
        case "json", "yml", "yaml", "plist": "curlybraces"
        case "png", "jpg", "jpeg", "heic", "svg": "photo"
        default: "doc.text"
        }
    }
}
