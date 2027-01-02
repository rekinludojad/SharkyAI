import AgentKit
import EditRunKit
import SwiftUI
import UniformTypeIdentifiers

struct SharkyBuildActivityView: View {
    let project: Project
    @Bindable var coordinator: SharkyAppwrightBuildCoordinator
    let onInstallSDK: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var runCoordinator = SharkyGuestRunCoordinator()
    @State private var isShowingGuest = false
    @State private var isPickingCertificate = false
    @State private var isShowingCertificatePassword = false
    @State private var pendingCertificateData: Data?
    @State private var certificatePassword = ""
    @State private var certificateError: String?
    @State private var certificatePasswordError: String?
    @State private var isImportingCertificate = false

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
                        if let guest = outcome.guest, outcome.succeeded {
                            guestRuntimeCard(guest)
                        }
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
            .fileImporter(
                isPresented: $isPickingCertificate,
                allowedContentTypes: [.pkcs12, .data],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let url):
                    Task {
                        do {
                            pendingCertificateData = try await P12FileReader.read(url)
                            isShowingCertificatePassword = true
                        } catch {
                            certificateError = error.localizedDescription
                        }
                    }
                case .failure(let error):
                    if (error as? CocoaError)?.code != .userCancelled {
                        certificateError = error.localizedDescription
                    }
                }
            }
            .sheet(isPresented: $isShowingCertificatePassword) {
                certificatePasswordSheet
            }
            .fullScreenCover(isPresented: $isShowingGuest, onDismiss: { runCoordinator.stop() }) {
                ZStack(alignment: .topTrailing) {
                    if let controller = runCoordinator.controller {
                        SharkyGuestControllerHost(controller: controller)
                            .ignoresSafeArea()
                    } else {
                        ContentUnavailableView("App stopped", systemImage: "app")
                    }
                    Button {
                        isShowingGuest = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 28))
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(.white)
                            .padding(14)
                            .background(.black.opacity(0.35), in: Circle())
                    }
                    .accessibilityLabel("Stop app and return to Sharky")
                    .padding(.top, 8)
                    .padding(.trailing, 10)
                }
                .background(.black)
                .preferredColorScheme(.dark)
            }
            .alert("Certificate import", isPresented: Binding(
                get: { certificateError != nil },
                set: { if !$0 { certificateError = nil } }
            )) {
                Button("OK", role: .cancel) { certificateError = nil }
            } message: {
                Text(certificateError ?? "")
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
            Text("Compile and package a temporary .app locally. After importing your certificate, Sharky can install it into the embedded LiveContainer runtime and launch it here. IPA export is a later step.")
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
                    Text(String(describing: phase).capitalized)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SharkyTheme.primary)
                }
            }
            if let package = coordinator.packageProgress {
                Text(String(describing: package))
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
                Image(systemName: outcome.status == .succeeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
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
                    Text("Temporary app bundle created by the on-device compiler.")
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
                            Text("\(String(describing: diagnostic.severity).uppercased()) · \(diagnostic.file ?? "Project"):\(diagnostic.line):\(diagnostic.column)")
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


    private func guestRuntimeCard(_ guest: GuestPackage) -> some View {
        let services = SharkyRuntimeServices.shared
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: "play.rectangle.fill")
                    .foregroundStyle(SharkyTheme.accent)
                Text("RUN ON THIS IPHONE")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(0.9)
                    .foregroundStyle(SharkyTheme.secondary)
                Spacer()
                Text(services.hasCertificate ? "CERTIFICATE READY" : "CERTIFICATE NEEDED")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(services.hasCertificate ? SharkyTheme.mint : SharkyTheme.warning)
            }

            if services.hasCertificate {
                Text("Signing identity · Team \(services.teamID ?? "verified")")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(SharkyTheme.secondary)
                Button {
                    Task {
                        await runCoordinator.run(appPath: guest.appPath, bundleID: guest.bundleId)
                        if runCoordinator.controller != nil { isShowingGuest = true }
                    }
                } label: {
                    HStack {
                        if runCoordinator.isPreparing { ProgressView().tint(SharkyTheme.background) }
                        else { Image(systemName: "play.fill") }
                        Text(runCoordinator.isPreparing ? "Preparing app…" : "Run app")
                        Spacer()
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SharkyTheme.background)
                    .padding(.horizontal, 15)
                    .frame(height: 46)
                    .background(SharkyTheme.primary, in: Capsule())
                }
                .buttonStyle(SharkyPressStyle())
                .disabled(runCoordinator.isPreparing || services.runtime.extensionBundleID == nil)
            } else {
                Text("Import your own .p12 certificate directly on this iPhone. The file and password are stored in the device Keychain, never in the repository.")
                    .font(.system(size: 10))
                    .foregroundStyle(SharkyTheme.secondary)
                Button {
                    isPickingCertificate = true
                } label: {
                    Label("Import .p12 certificate", systemImage: "key.horizontal")
                        .frame(maxWidth: .infinity)
                        .frame(height: 43)
                }
                .buttonStyle(.bordered)
                .tint(SharkyTheme.primary)
            }

            if services.runtime.extensionBundleID == nil {
                Text("LiveProcess extension is missing from this build. The guest runtime cannot start until the extension target is embedded.")
                    .font(.system(size: 10))
                    .foregroundStyle(SharkyTheme.warning)
            }
            Text(runCoordinator.status)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(SharkyTheme.secondary)
            if let error = runCoordinator.error {
                Text(error)
                    .font(.system(size: 10))
                    .foregroundStyle(SharkyTheme.warning)
                    .textSelection(.enabled)
            }
        }
        .padding(15)
        .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 16))
    }

    private var certificatePasswordSheet: some View {
        NavigationStack {
            SwiftUI.Form {
                Section("Certificate password") {
                    SecureField("Password for .p12", text: $certificatePassword)
                        .textContentType(.password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .privacySensitive()
                        .submitLabel(.go)
                        .onSubmit(importCertificate)
                    if let error = certificatePasswordError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(SharkyTheme.warning)
                    }
                    Text("Leave this empty when the .p12 file has no password. The password is stored only with the certificate in this iPhone's Keychain.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section {
                    Button(action: importCertificate) {
                        HStack(spacing: 8) {
                            if isImportingCertificate { ProgressView() }
                            Text(isImportingCertificate ? "Validating certificate…" : "Validate and import")
                        }
                    }
                    .disabled(pendingCertificateData == nil || isImportingCertificate)
                }
            }
            .navigationTitle("Import signing certificate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        guard !isImportingCertificate else { return }
                        pendingCertificateData = nil
                        certificatePassword = ""
                        certificatePasswordError = nil
                        isShowingCertificatePassword = false
                    }
                    .disabled(isImportingCertificate)
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .onDisappear {
            certificatePassword = ""
            if !isImportingCertificate {
                pendingCertificateData = nil
                certificatePasswordError = nil
            }
        }
    }

    private func importCertificate() {
        guard !isImportingCertificate, let data = pendingCertificateData else { return }
        isImportingCertificate = true
        certificatePasswordError = nil
        Task {
            defer { isImportingCertificate = false }
            do {
                try await SharkyRuntimeServices.shared.importCertificate(
                    data: data,
                    password: certificatePassword
                )
                pendingCertificateData = nil
                certificatePassword = ""
                certificatePasswordError = nil
                isShowingCertificatePassword = false
            } catch {
                certificatePasswordError = error.localizedDescription
            }
        }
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
