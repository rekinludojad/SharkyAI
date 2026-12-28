import AgentKit
import SwiftUI

struct AppwrightProjectSettingsView: View {
    let library: AppwrightProjectLibrary
    let projectID: UUID
    let supportedSDKVersions: [String]

    @Environment(\.dismiss) private var dismiss
    @State private var project: Project?
    @State private var projectName = ""
    @State private var sdkVersion = BuildSettings.legacySDKVersion
    @State private var swiftMode: SwiftLanguageMode = .five
    @State private var strictConcurrency: StrictConcurrency = .minimal
    @State private var optimization: Optimization = .debug
    @State private var customFlags = ""
    @State private var errorMessage: String?
    @State private var isSaving = false

    private var sdkOptions: [String] {
        var versions = supportedSDKVersions
        if !sdkVersion.isEmpty && !versions.contains(sdkVersion) {
            versions.append(sdkVersion)
        }
        return Array(Set(versions)).sorted {
            $0.localizedStandardCompare($1) == .orderedDescending
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("App identity") {
                    TextField("Project name", text: $projectName)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()

                    if let project {
                        LabeledContent("Bundle ID") {
                            Text(project.bundleID)
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)
                        }
                        LabeledContent("Project ID") {
                            Text(project.id.uuidString.lowercased())
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                    }
                }

                Section("Target SDK") {
                    if sdkOptions.isEmpty {
                        Text("No iOS SDK versions are available in the Appwright catalog yet.")
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("iOS SDK", selection: $sdkVersion) {
                            ForEach(sdkOptions, id: \.self) { version in
                                Text("iOS \(version)").tag(version)
                            }
                        }
                    }
                }

                Section("Swift compiler") {
                    Picker("Language mode", selection: $swiftMode) {
                        Text("Swift 5").tag(SwiftLanguageMode.five)
                        Text("Swift 6").tag(SwiftLanguageMode.six)
                    }

                    Picker("Strict concurrency", selection: $strictConcurrency) {
                        ForEach(StrictConcurrency.allCases, id: \.rawValue) { mode in
                            Text(mode.rawValue.capitalized).tag(mode)
                        }
                    }
                    .disabled(swiftMode == .six)

                    if swiftMode == .six {
                        Text("Swift 6 always uses complete strict concurrency checking. Your previous preference is kept and restored if you switch back to Swift 5.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    Picker("Optimization", selection: $optimization) {
                        ForEach(Optimization.allCases, id: \.rawValue) { mode in
                            Text(mode.rawValue.capitalized).tag(mode)
                        }
                    }

                    TextField("Custom flags, comma separated", text: $customFlags, axis: .vertical)
                        .lineLimit(1...3)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                }

                Section {
                    Text("These settings are saved in Appwright's project manifest and are used by the on-device compiler when you build this project.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Project settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .fontWeight(.semibold)
                        .disabled(project == nil || projectName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                }
            }
            .alert("Project settings", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.large])
        .task(perform: load)
    }

    private func load() {
        do {
            let loaded = try library.load(projectID)
            project = loaded
            projectName = loaded.name
            sdkVersion = loaded.build.sdkVersion
            swiftMode = loaded.build.swiftMode
            strictConcurrency = loaded.build.strictConcurrency
            optimization = loaded.build.optimization
            customFlags = loaded.build.customFlags.joined(separator: ", ")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save() {
        guard let project else { return }
        isSaving = true
        defer { isSaving = false }

        do {
            let flags = try BuildSettings.default.setting(.customFlags, to: customFlags).customFlags
            let settings = BuildSettings(
                swiftMode: swiftMode,
                strictConcurrency: strictConcurrency,
                optimization: optimization,
                customFlags: flags,
                sdkVersion: sdkVersion
            )
            let trimmedName = projectName.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedName != project.name {
                _ = try library.rename(projectID, to: trimmedName)
            }
            _ = try library.setBuildSettings(settings, for: projectID)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
