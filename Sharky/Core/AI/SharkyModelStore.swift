import Foundation
import Observation

struct SharkyModelDescriptor: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let description: String
    let fileName: String
    let sizeText: String
    let license: String
    let downloadURL: URL
}

struct SharkyInstalledModel: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let url: URL
    let sizeInBytes: Int64

    var sizeDescription: String {
        ByteCountFormatter.string(fromByteCount: sizeInBytes, countStyle: .file)
    }
}

@Observable
@MainActor
final class SharkyModelStore {
    static let catalog: [SharkyModelDescriptor] = [
        SharkyModelDescriptor(
            id: "qwen2.5-coder-1.5b-q4km",
            name: "Qwen 2.5 Coder 1.5B",
            description: "Mały model do Swift, kodu i poprawek. Dobry punkt startowy na iPhonie.",
            fileName: "qwen2.5-coder-1.5b-instruct-q4_k_m.gguf",
            sizeText: "około 1,12 GB",
            license: "Apache 2.0",
            downloadURL: URL(string: "https://huggingface.co/Qwen/Qwen2.5-Coder-1.5B-Instruct-GGUF/resolve/main/qwen2.5-coder-1.5b-instruct-q4_k_m.gguf?download=true")!
        )
    ]

    private(set) var installedModels: [SharkyInstalledModel] = []
    private(set) var activeDownloadID: String?
    private(set) var statusMessage: String?
    private(set) var errorMessage: String?

    var selectedModelID: String? {
        didSet {
            UserDefaults.standard.set(selectedModelID, forKey: Self.selectedModelDefaultsKey)
        }
    }

    var selectedModel: SharkyInstalledModel? {
        installedModels.first { $0.id == selectedModelID }
    }

    var selectedModelURL: URL? { selectedModel?.url }
    var isDownloading: Bool { activeDownloadID != nil }

    private static let selectedModelDefaultsKey = "Sharky.localAI.selectedModel"
    private let fileManager = FileManager.default

    private var modelsDirectory: URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("SharkyAI/Models", isDirectory: true)
    }

    init() {
        selectedModelID = UserDefaults.standard.string(forKey: Self.selectedModelDefaultsKey)
        refreshInstalledModels()
    }

    func refreshInstalledModels() {
        do {
            try fileManager.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
            let urls = try fileManager.contentsOfDirectory(
                at: modelsDirectory,
                includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
                options: [.skipsHiddenFiles]
            )

            installedModels = urls.compactMap { url in
                guard url.pathExtension.lowercased() == "gguf",
                      let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                      values.isRegularFile == true else { return nil }

                let fileName = url.lastPathComponent
                let descriptor = Self.catalog.first { $0.fileName == fileName }
                return SharkyInstalledModel(
                    id: descriptor?.id ?? url.deletingPathExtension().lastPathComponent,
                    name: descriptor?.name ?? url.deletingPathExtension().lastPathComponent,
                    url: url,
                    sizeInBytes: Int64(values.fileSize ?? 0)
                )
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

            if let selectedModelID,
               !installedModels.contains(where: { $0.id == selectedModelID }) {
                self.selectedModelID = installedModels.first?.id
            } else if selectedModelID == nil {
                selectedModelID = installedModels.first?.id
            }
        } catch {
            installedModels = []
            errorMessage = "Could not read the local model folder: \(error.localizedDescription)"
        }
    }

    func select(_ model: SharkyInstalledModel) {
        selectedModelID = model.id
        statusMessage = "\(model.name) is selected for local inference."
    }

    func download(_ descriptor: SharkyModelDescriptor) async {
        guard activeDownloadID == nil else { return }
        activeDownloadID = descriptor.id
        statusMessage = "Downloading \(descriptor.name). The file is large, so keep Sharky open."
        errorMessage = nil
        defer { activeDownloadID = nil }

        do {
            let (temporaryURL, response) = try await URLSession.shared.download(from: descriptor.downloadURL)
            if let httpResponse = response as? HTTPURLResponse,
               !(200...299).contains(httpResponse.statusCode) {
                throw SharkyModelStoreError.downloadFailed(httpResponse.statusCode)
            }

            try validateGGUF(at: temporaryURL)
            try fileManager.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
            let destination = modelsDirectory.appendingPathComponent(descriptor.fileName)
            if fileManager.fileExists(atPath: destination.path) {
                try fileManager.removeItem(at: destination)
            }
            try fileManager.moveItem(at: temporaryURL, to: destination)
            excludeFromBackup(destination)
            refreshInstalledModels()
            if let model = installedModels.first(where: { $0.id == descriptor.id }) {
                select(model)
            }
            statusMessage = "Model downloaded and ready. It works offline on this iPhone."
        } catch {
            statusMessage = nil
            errorMessage = error.localizedDescription
        }
    }

    func importModel(from sourceURL: URL) {
        let hasAccess = sourceURL.startAccessingSecurityScopedResource()
        defer { if hasAccess { sourceURL.stopAccessingSecurityScopedResource() } }

        do {
            guard sourceURL.pathExtension.lowercased() == "gguf" else {
                throw SharkyModelStoreError.notGGUF
            }
            try validateGGUF(at: sourceURL)
            try fileManager.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)

            let baseName = sourceURL.deletingPathExtension().lastPathComponent
                .replacingOccurrences(of: "/", with: "-")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            var destination = modelsDirectory.appendingPathComponent("\(baseName).gguf")
            var suffix = 2
            while fileManager.fileExists(atPath: destination.path) {
                destination = modelsDirectory.appendingPathComponent("\(baseName)-\(suffix).gguf")
                suffix += 1
            }

            try fileManager.copyItem(at: sourceURL, to: destination)
            excludeFromBackup(destination)
            refreshInstalledModels()
            if let imported = installedModels.first(where: { $0.url == destination }) {
                select(imported)
            }
            statusMessage = "GGUF model imported. It is stored locally on this iPhone."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func remove(_ model: SharkyInstalledModel) {
        do {
            try fileManager.removeItem(at: model.url)
            if selectedModelID == model.id {
                selectedModelID = nil
            }
            refreshInstalledModels()
            statusMessage = "Model removed from this iPhone."
        } catch {
            errorMessage = "Could not remove the model: \(error.localizedDescription)"
        }
    }

    func setError(_ message: String) {
        errorMessage = message
    }

    func clearError() {
        errorMessage = nil
    }

    private func validateGGUF(at url: URL) throws {
        let attributes = try fileManager.attributesOfItem(atPath: url.path)
        let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
        guard size > 4 else { throw SharkyModelStoreError.invalidGGUF }

        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let signature = try handle.read(upToCount: 4)
        guard signature == Data("GGUF".utf8) else {
            throw SharkyModelStoreError.invalidGGUF
        }
    }

    private func excludeFromBackup(_ url: URL) {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutableURL = url
        try? mutableURL.setResourceValues(values)
    }
}

private enum SharkyModelStoreError: LocalizedError {
    case notGGUF
    case invalidGGUF
    case downloadFailed(Int)

    var errorDescription: String? {
        switch self {
        case .notGGUF:
            "Choose a .gguf model file."
        case .invalidGGUF:
            "This file is not a valid GGUF model or the download is incomplete."
        case .downloadFailed(let status):
            "The model download failed (HTTP \(status)). Try again later."
        }
    }
}