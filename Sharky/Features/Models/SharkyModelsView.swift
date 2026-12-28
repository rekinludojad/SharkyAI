import SwiftUI
import UniformTypeIdentifiers

struct SharkyModelsView: View {
    @Bindable var modelStore: SharkyModelStore
    @State private var isImporting = false

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    introCard

                    if let status = modelStore.statusMessage {
                        HStack(alignment: .top, spacing: 9) {
                            if modelStore.isDownloading {
                                ProgressView().tint(SharkyTheme.mint)
                            } else {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(SharkyTheme.mint)
                            }
                            Text(status)
                                .font(.system(size: 10))
                                .foregroundStyle(SharkyTheme.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }

                    if !modelStore.installedModels.isEmpty {
                        VStack(alignment: .leading, spacing: 11) {
                            sectionTitle("INSTALLED ON THIS IPHONE")
                            ForEach(modelStore.installedModels) { model in
                                installedModelCard(model)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 11) {
                        sectionTitle("FREE MODEL LIBRARY")
                        ForEach(SharkyModelStore.catalog) { descriptor in
                            catalogCard(descriptor)
                        }
                    }

                    Button {
                        isImporting = true
                    } label: {
                        Label("Import a GGUF model from Files", systemImage: "square.and.arrow.down")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SharkyTheme.primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SharkyTheme.line, lineWidth: 1))
                    }
                    .buttonStyle(SharkyPressStyle())

                    Text("Model weights are stored separately from the app. Download them once, then inference works offline. Models retain their own licenses and terms.")
                        .font(.system(size: 10))
                        .lineSpacing(4)
                        .foregroundStyle(SharkyTheme.secondary)
                        .padding(.bottom, 20)
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
            }
            .background(SharkyTheme.background)
            .navigationTitle("Local AI")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        modelStore.refreshInstalledModels()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("Refresh installed models")
                }
            }
            .fileImporter(
                isPresented: $isImporting,
                allowedContentTypes: [.data],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first { modelStore.importModel(from: url) }
                case .failure(let error):
                    modelStore.setError(error.localizedDescription)
                }
            }
            .alert("Local models", isPresented: Binding(
                get: { modelStore.errorMessage != nil },
                set: { if !$0 { modelStore.clearError() } }
            )) {
                Button("OK", role: .cancel) { modelStore.clearError() }
            } message: {
                Text(modelStore.errorMessage ?? "")
            }
        }
        .tint(SharkyTheme.accent)
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "cpu")
                    .foregroundStyle(SharkyTheme.mint)
                Text("LLAMA.CPP RUNTIME")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(1)
                    .foregroundStyle(SharkyTheme.secondary)
                Spacer()
                Text("NO API")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(SharkyTheme.mint)
            }

            Text("Your models. Your device.")
                .font(.system(size: 23, weight: .semibold, design: .rounded))
                .foregroundStyle(SharkyTheme.primary)

            Text("Sharky runs GGUF models directly on the iPhone through llama.cpp. No account, API key, subscription or cloud inference.")
                .font(.system(size: 12))
                .lineSpacing(4)
                .foregroundStyle(SharkyTheme.secondary)

            HStack(spacing: 7) {
                Image(systemName: "wifi.slash")
                Text("Offline after model download")
                Spacer()
                Image(systemName: "internaldrive")
                Text("Stored on device")
            }
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .foregroundStyle(SharkyTheme.mint)
            .padding(.top, 2)
        }
        .padding(17)
        .background(
            LinearGradient(colors: [SharkyTheme.elevated, SharkyTheme.surface], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 21, style: .continuous)
        )
        .overlay(RoundedRectangle(cornerRadius: 21, style: .continuous).stroke(SharkyTheme.line, lineWidth: 1))
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 9, weight: .semibold, design: .monospaced))
            .tracking(1.1)
            .foregroundStyle(SharkyTheme.secondary)
    }

    private func installedModelCard(_ model: SharkyInstalledModel) -> some View {
        let isSelected = modelStore.selectedModelID == model.id
        return HStack(spacing: 11) {
            Button {
                modelStore.select(model)
            } label: {
                HStack(spacing: 11) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 20))
                        .foregroundStyle(isSelected ? SharkyTheme.mint : SharkyTheme.secondary)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(model.name)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(SharkyTheme.primary)
                        Text("\(model.sizeDescription) • Local GGUF")
                            .font(.system(size: 10))
                            .foregroundStyle(SharkyTheme.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(role: .destructive) {
                modelStore.remove(model)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(SharkyTheme.secondary)
                    .frame(width: 34, height: 34)
                    .background(SharkyTheme.elevated, in: Circle())
            }
            .buttonStyle(SharkyPressStyle())
            .accessibilityLabel("Remove \(model.name)")
        }
        .padding(13)
        .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(isSelected ? SharkyTheme.mint.opacity(0.55) : SharkyTheme.line, lineWidth: 1))
    }

    private func catalogCard(_ descriptor: SharkyModelDescriptor) -> some View {
        let isInstalled = modelStore.installedModels.contains { $0.id == descriptor.id }
        let isDownloading = modelStore.activeDownloadID == descriptor.id

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(descriptor.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(SharkyTheme.primary)
                    Text(descriptor.description)
                        .font(.system(size: 10))
                        .lineSpacing(3)
                        .foregroundStyle(SharkyTheme.secondary)
                }
                Spacer(minLength: 6)
                Text(descriptor.sizeText)
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(SharkyTheme.accent)
            }

            HStack {
                Text("GGUF • \(descriptor.license)")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(SharkyTheme.secondary)
                Spacer()
                if isInstalled {
                    Label("INSTALLED", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(SharkyTheme.mint)
                } else {
                    Button {
                        Task { await modelStore.download(descriptor) }
                    } label: {
                        HStack(spacing: 6) {
                            if isDownloading {
                                ProgressView().tint(SharkyTheme.background).scaleEffect(0.8)
                            } else {
                                Image(systemName: "arrow.down.circle")
                            }
                            Text(isDownloading ? "DOWNLOADING" : "DOWNLOAD")
                        }
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(SharkyTheme.background)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(SharkyTheme.primary, in: Capsule())
                    }
                    .buttonStyle(SharkyPressStyle())
                    .disabled(modelStore.isDownloading)
                }
            }
        }
        .padding(14)
        .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(SharkyTheme.line, lineWidth: 1))
    }
}