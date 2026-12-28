import EditRunKit
import Foundation
import Observation
import Security
import SwiftUI
import UIKit

/// Minimal, Sharky-owned launch contract around Appwright's embedded LiveContainer runtime.
/// The upstream runtime bridge and host shim remain pinned in Vendor/Appwright (AGPL-3.0-only).
struct SharkyGuestSignOutcome: Sendable {
    let error: String?
    let signatureValid: Bool
}

struct SharkyGuestLaunchSpec: Sendable {
    let guest: InstalledGuest
    let runID: String
}

enum SharkyGuestEvent: Sendable {
    case started(pid: Int32)
    case firstScene
    case failed(String)
    case exited
}

/// Adapted from Appwright's LCRuntimeBridge. It deliberately exposes only the launch and signing
/// surface Sharky currently needs; agent automation, screenshots and tests remain out of scope.
@MainActor
final class SharkyLiveContainerRuntime {
    private var host: ODSGuestHostViewController?
    nonisolated private static let signingLock = SigningLock()

    init() {
        ODSLCRuntime.prepareHost(withURLScheme: "sharky")
    }

    var extensionBundleID: String? { LCUtils.liveProcessBundleIdentifier() }
    var isRunning: Bool { host?.isRunning ?? false }

    nonisolated func readSigner(_ certificate: ImportedCertificate) -> SignerRead {
        Self.readSigner(certificate)
    }

    nonisolated static func readSigner(_ certificate: ImportedCertificate) -> SignerRead {
        if let teamID = LCUtils.getCertTeamId(withKeyData: certificate.p12, password: certificate.password) {
            return .teamId(teamID)
        }
        guard NSClassFromString("ZSigner") != nil else { return .signerUnavailable }
        var items: CFArray?
        let status = SecPKCS12Import(
            certificate.p12 as CFData,
            [kSecImportExportPassphrase as String: certificate.password] as CFDictionary,
            &items
        )
        return status == errSecAuthFailed ? .wrongPassword : .unreadable
    }

    func sign(_ guest: InstalledGuest, force: Bool) async -> SharkyGuestSignOutcome {
        await Self.signingLock.withLock { await signLocked(guest, force: force) }
    }

    private func signLocked(_ guest: InstalledGuest, force: Bool) async -> SharkyGuestSignOutcome {
        #if targetEnvironment(simulator)
        let executable = Self.executablePath(of: guest)
        let signed = ODSLCRuntime.adhocSign(
            atPath: executable,
            bundleId: (executable as NSString).lastPathComponent,
            entitlements: Data()
        )
        return SharkyGuestSignOutcome(error: signed ? nil : "Ad-hoc signing failed.", signatureValid: signed)
        #else
        guard let info = LCAppInfo(bundlePath: guest.appURL.path) else {
            return SharkyGuestSignOutcome(error: "LiveContainer could not inspect the built app.", signatureValid: false)
        }
        let error: String? = await withCheckedContinuation { continuation in
            info.patchExecAndSignIfNeed(
                completionHandler: { success, message in
                    continuation.resume(returning: success ? nil : (message ?? "Guest signing failed."))
                },
                progressHandler: { _ in },
                forceSign: force
            )
        }
        let valid = error == nil && ODSLCRuntime.checkCodeSignature(atPath: Self.executablePath(of: guest))
        return SharkyGuestSignOutcome(error: error ?? (valid ? nil : "The guest signature did not pass verification."), signatureValid: valid)
        #endif
    }

    func launch(_ spec: SharkyGuestLaunchSpec, onEvent: @escaping @MainActor (SharkyGuestEvent) -> Void) -> UIViewController {
        host?.killNow()
        let controller = ODSGuestHostViewController(
            folderName: spec.guest.folderName,
            dataUUID: spec.guest.dataUUID,
            runId: spec.runID,
            shotAtMs: nil,
            agentCheck: false,
            agentAccessibility: false,
            testRun: false,
            testFilter: nil,
            onStart: { pid in onEvent(.started(pid: pid)) },
            onFirstScene: { onEvent(.firstScene) },
            onError: { message in onEvent(.failed(message)) },
            onExit: { onEvent(.exited) }
        )
        host = controller
        return controller
    }

    func stop() { host?.terminate() }
    func kill() { host?.killNow() }

    private static func executablePath(of guest: InstalledGuest) -> String {
        let info = NSDictionary(contentsOf: guest.appURL.appendingPathComponent("Info.plist"))
        let name = info?["CFBundleExecutable"] as? String ?? guest.appURL.deletingPathExtension().lastPathComponent
        return guest.appURL.appendingPathComponent(name).path
    }
}

@MainActor
@Observable
final class SharkyRuntimeServices {
    static let shared = SharkyRuntimeServices()

    let runtime: SharkyLiveContainerRuntime
    private let keychain: CertificateKeychain
    private(set) var hasCertificate = false
    private(set) var teamID: String?

    private init() {
        runtime = SharkyLiveContainerRuntime()
        keychain = CertificateKeychain(items: SharkyKeychainItems())
        let store = keychain
        LCUtils.setCertificateProvider {
            guard let certificate = try? store.load() else { return nil }
            return LCCertificate(p12Data: certificate.p12, password: certificate.password)
        }
        refresh()
    }

    func refresh() {
        guard let certificate = try? keychain.load(),
              case .teamId(let id) = runtime.readSigner(certificate),
              !id.isEmpty else {
            hasCertificate = false
            teamID = nil
            return
        }
        hasCertificate = true
        teamID = id
    }

    func importCertificate(data: Data, password: String) async throws {
        guard data.count <= 256 * 1024 else { throw SharkyRuntimeError.certificateTooLarge }
        guard PFXShape.looksLikePFX(data) else { throw SharkyRuntimeError.notPKCS12 }
        let certificate = ImportedCertificate(p12: data, password: password)
        let result = await Task.detached { SharkyLiveContainerRuntime.readSigner(certificate) }.value
        switch result {
        case .teamId(let id) where !id.isEmpty:
            try keychain.save(certificate)
            teamID = id
            hasCertificate = true
        case .wrongPassword:
            throw SharkyRuntimeError.wrongPassword
        case .signerUnavailable:
            throw SharkyRuntimeError.signerUnavailable
        default:
            throw SharkyRuntimeError.unreadableCertificate
        }
    }

    func deleteCertificate() throws {
        try keychain.delete()
        teamID = nil
        hasCertificate = false
    }
}

private enum SharkyRuntimeError: LocalizedError {
    case certificateTooLarge, notPKCS12, wrongPassword, signerUnavailable, unreadableCertificate
    var errorDescription: String? {
        switch self {
        case .certificateTooLarge: "The certificate file is larger than 256 KB."
        case .notPKCS12: "This file is not a valid PKCS#12 certificate."
        case .wrongPassword: "The certificate password is incorrect."
        case .signerUnavailable: "The embedded signing library could not be loaded."
        case .unreadableCertificate: "The certificate could not be opened or has no Apple Team ID."
        }
    }
}

private struct SharkyKeychainItems: KeychainItems {
    private static let service = "app.sharky.ios.signing-certificate"
    var lockIdentifier: String { Self.service }

    private func identity(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: Self.service,
         kSecAttrAccount as String: account]
    }

    func read(account: String) throws -> Data? {
        var query = identity(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        switch SecItemCopyMatching(query as CFDictionary, &item) {
        case errSecSuccess: return item as? Data
        case errSecItemNotFound: return nil
        case let status: throw KeychainError(status)
        }
    }

    func write(account: String, data: Data) throws {
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var status = SecItemUpdate(identity(account) as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(identity(account).merging(attributes) { _, new in new } as CFDictionary, nil)
            if status == errSecDuplicateItem {
                status = SecItemUpdate(identity(account) as CFDictionary, attributes as CFDictionary)
            }
        }
        guard status == errSecSuccess else { throw KeychainError(status) }
    }

    func remove(account: String) throws {
        let status = SecItemDelete(identity(account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status) }
    }

    private struct KeychainError: LocalizedError {
        let status: OSStatus
        init(_ status: OSStatus) { self.status = status }
        var errorDescription: String? {
            SecCopyErrorMessageString(status, nil) as String? ?? "Keychain error (\(status))."
        }
    }
}

@MainActor
@Observable
final class SharkyGuestRunCoordinator {
    private let services = SharkyRuntimeServices.shared
    private(set) var controller: UIViewController?
    private(set) var isPreparing = false
    private(set) var status = "Ready to run."
    private(set) var error: String?

    func run(appPath: String, bundleID: String) async {
        guard !isPreparing else { return }
        guard services.hasCertificate else {
            error = "Import your signing certificate first."
            return
        }
        guard services.runtime.extensionBundleID != nil else {
            error = "The LiveProcess runtime extension is not embedded in this build."
            return
        }
        isPreparing = true
        controller = nil
        error = nil
        status = "Installing the built app…"
        defer { isPreparing = false }
        do {
            let installer = GuestInstaller(root: .documentsDirectory)
            let guest = try installer.install(app: URL(fileURLWithPath: appPath), bundleId: bundleID)
            status = "Signing and verifying the app…"
            let signing = await services.runtime.sign(guest, force: true)
            guard signing.error == nil, signing.signatureValid else {
                throw NSError(domain: "SharkyGuestRun", code: 1, userInfo: [NSLocalizedDescriptionKey: signing.error ?? "Guest signature verification failed."])
            }
            status = "Starting the app…"
            let spec = SharkyGuestLaunchSpec(guest: guest, runID: UUID().uuidString.lowercased())
            controller = services.runtime.launch(spec) { [weak self] event in
                switch event {
                case .started(_):
                    self?.status = "App process started."
                case .firstScene:
                    self?.status = "App is running."
                case .failed(let message):
                    self?.error = message
                    self?.status = "Launch failed."
                    self?.controller = nil
                case .exited:
                    self?.status = "App closed."
                }
            }
        } catch {
            self.error = error.localizedDescription
            status = "Could not run the app."
        }
    }

    func stop() {
        services.runtime.stop()
        controller = nil
        status = "App stopped."
    }
}

struct SharkyGuestControllerHost: UIViewControllerRepresentable {
    let controller: UIViewController
    func makeUIViewController(context: Context) -> UIViewController { controller }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}
