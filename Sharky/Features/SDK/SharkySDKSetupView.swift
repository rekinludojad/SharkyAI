import EditRunKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct SharkySDKSetupView: View {
    let library: SDKLibrary

    @Environment(\.dismiss) private var dismiss
    @State private var errorMessage: String?

    private var importBinding: Binding<Bool> {
        Binding(
            get: { library.isChoosingFile },
            set: { library.isChoosingFile = $0 }
        )
    }

    private var signInBinding: Binding<Bool> {
        Binding(
            get: { library.isSigningIn },
            set: { if !$0 { library.cancelSignIn() } }
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    intro
                    statusCard
                    ForEach(library.entries) { entry in
                        sdkCard(entry)
                    }
                    importCard
                    if let problem = library.importProblem {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(SharkyTheme.warning)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(problem.title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(SharkyTheme.primary)
                                Text(problem.message)
                                    .font(.system(size: 10))
                                    .foregroundStyle(SharkyTheme.secondary)
                                Button("Dismiss") { library.dismissImportProblem() }
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            Spacer()
                        }
                        .padding(13)
                        .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                    }
                }
                .padding(18)
            }
            .background(SharkyTheme.background)
            .navigationTitle("iOS SDKs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: importBinding,
                allowedContentTypes: [.zip],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    library.importChosen(.success(url))
                case .failure(let error):
                    library.importChosen(.failure(error))
                }
            }
            .sheet(isPresented: signInBinding) {
                if let version = library.signInVersion,
                   let url = library.entry(version)?.model.sizes?.signInURL {
                    SharkyAppleSignInSheet(url: url) { cookie in
                        library.signedIn(cookie)
                    }
                } else if library.signInVersion != nil {
                    VStack(spacing: 12) {
                        ProgressView()
                            .tint(SharkyTheme.primary)
                        Text("Preparing the Apple sign-in session…")
                            .font(.system(size: 11))
                            .foregroundStyle(SharkyTheme.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(30)
                    .background(SharkyTheme.background)
                } else {
                    ContentUnavailableView(
                        "Apple sign-in unavailable",
                        systemImage: "person.crop.circle.badge.exclamationmark",
                        description: Text("The SDK download request has no active sign-in version.")
                    )
                }
            }
            .alert("SDK action", isPresented: Binding(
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
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("ON-DEVICE TOOLCHAIN")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .tracking(1.2)
                .foregroundStyle(SharkyTheme.accent)
            Text("Install Apple's iOS SDK")
                .font(.system(size: 23, weight: .semibold, design: .rounded))
                .foregroundStyle(SharkyTheme.primary)
            Text("Appwright can fetch the pinned SDK directly from Apple after developer sign-in, or import an SDK slice ZIP. Once a compatible SDK is installed, Sharky can compile and package a temporary .app locally. Guest launch, signing and IPA export are separate features and are not enabled yet.")
                .font(.system(size: 11))
                .lineSpacing(3)
                .foregroundStyle(SharkyTheme.secondary)
        }
        .padding(16)
        .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var statusCard: some View {
        HStack(spacing: 10) {
            Image(systemName: library.isBuildAvailable ? "checkmark.circle.fill" : "arrow.down.circle")
                .font(.system(size: 21))
                .foregroundStyle(library.isBuildAvailable ? SharkyTheme.mint : SharkyTheme.secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(library.isBuildAvailable ? "Device SDK installed" : "No device SDK installed")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SharkyTheme.primary)
                Text(library.installedVersions.isEmpty
                     ? "Download an SDK or import a compatible slice."
                     : "Installed: \(library.installedVersions.joined(separator: ", "))")
                    .font(.system(size: 10))
                    .foregroundStyle(SharkyTheme.secondary)
            }
            Spacer()
        }
        .padding(14)
        .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 15))
    }

    private func sdkCard(_ entry: SDKLibrary.Entry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("iOS \(entry.pin.sdkVersion)")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(SharkyTheme.primary)
                Spacer()
                Text(library.defaultVersion == entry.pin.sdkVersion ? "DEFAULT" : "CATALOG")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(library.defaultVersion == entry.pin.sdkVersion ? SharkyTheme.mint : SharkyTheme.secondary)
            }

            phaseView(entry.model.phase, sizes: entry.model.sizes)

            switch entry.model.phase {
            case .missing, .outdated:
                Button {
                    library.download(entry.pin.sdkVersion)
                } label: {
                    Label("Download from Apple", systemImage: "apple.logo")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(SharkyTheme.primary)

            case .downloading(_, _, let isPaused):
                HStack {
                    Button(isPaused ? "Resume" : "Pause") {
                        if isPaused { entry.model.resume() } else { entry.model.pause() }
                    }
                    .buttonStyle(.bordered)
                    Button("Cancel", role: .destructive) { entry.model.cancel() }
                        .buttonStyle(.bordered)
                }

            case .importing:
                ProgressView()
                    .tint(SharkyTheme.primary)

            case .failed(let problem):
                failureActions(entry.model, problem: problem)

            case .installed:
                HStack {
                    if library.defaultVersion != entry.pin.sdkVersion {
                        Button("Make default") {
                            do { try library.makeDefault(entry.pin.sdkVersion) }
                            catch { errorMessage = error.localizedDescription }
                        }
                        .buttonStyle(.bordered)
                    }
                    Button("Delete", role: .destructive) {
                        do { try library.delete(entry.pin.sdkVersion) }
                        catch { errorMessage = error.localizedDescription }
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .padding(15)
        .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(SharkyTheme.line, lineWidth: 1))
    }

    @ViewBuilder
    private func phaseView(_ phase: SDKSetupModel.Phase, sizes: SDKSetupModel.Sizes?) -> some View {
        switch phase {
        case .missing:
            Text(sizes.map { "Download \(ByteCountFormatter.string(fromByteCount: Int64($0.download), countStyle: .file))" } ?? "Reading pinned SDK index…")
                .font(.system(size: 10))
                .foregroundStyle(SharkyTheme.secondary)
        case .outdated(let version):
            Text("An older SDK (\(version)) is installed. Download the pinned version to update.")
                .font(.system(size: 10))
                .foregroundStyle(SharkyTheme.secondary)
        case .downloading(let completed, let total, let isPaused):
            VStack(alignment: .leading, spacing: 7) {
                ProgressView(value: Double(completed), total: Double(max(total, 1)))
                    .tint(SharkyTheme.accent)
                Text("\(ByteCountFormatter.string(fromByteCount: Int64(completed), countStyle: .file)) of \(ByteCountFormatter.string(fromByteCount: Int64(total), countStyle: .file))\(isPaused ? " · paused" : "")")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(SharkyTheme.secondary)
            }
        case .importing(let completed, let total):
            VStack(alignment: .leading, spacing: 7) {
                ProgressView(value: Double(completed), total: Double(max(total, 1)))
                    .tint(SharkyTheme.accent)
                Text("Importing SDK slice…")
                    .font(.system(size: 9))
                    .foregroundStyle(SharkyTheme.secondary)
            }
        case .failed(let problem):
            VStack(alignment: .leading, spacing: 5) {
                Text(problem.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(SharkyTheme.warning)
                Text(problem.message)
                    .font(.system(size: 10))
                    .foregroundStyle(SharkyTheme.secondary)
            }
        case .installed(let version, let bytes):
            Text("Installed\(version.map { " · \($0)" } ?? "") · \(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))")
                .font(.system(size: 10))
                .foregroundStyle(SharkyTheme.mint)
        }
    }

    @ViewBuilder
    private func failureActions(_ model: SDKSetupModel, problem: SDKProblem) -> some View {
        switch problem.action {
        case .signIn:
            Button("Sign in again") { model.perform(.signIn) }
                .buttonStyle(.bordered)
        case .retry:
            Button("Retry download") { model.perform(.retry) }
                .buttonStyle(.bordered)
        case .chooseFile:
            Button("Choose SDK ZIP") { model.perform(.chooseFile) }
                .buttonStyle(.bordered)
        case .openAgreement(let url):
            Link("Review Apple agreement", destination: url)
                .font(.system(size: 11, weight: .semibold))
        case .none:
            Button("Dismiss error") { model.dismissFailure() }
                .buttonStyle(.bordered)
        }
    }

    private var importCard: some View {
        Button {
            library.chooseFile()
        } label: {
            Label("Import SDK slice ZIP from Files", systemImage: "doc.zipper")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(SharkyTheme.primary)
                .frame(maxWidth: .infinity)
                .padding(14)
                .background(SharkyTheme.elevated, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}
