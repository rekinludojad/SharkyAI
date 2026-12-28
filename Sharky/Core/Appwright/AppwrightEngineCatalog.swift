import EditRunKit
import Foundation

/// Narrow Sharky-facing adapter over Appwright's reusable build-core APIs.
/// The compiler/build service is connected; guest launch and runtime integration remain separate stages.
enum AppwrightEngineCatalog {
    static var defaultDeviceSDKVersion: String {
        SDKCatalog.iphoneos.first?.sdkVersion ?? "27.2"
    }

    static var supportedIOSSDKVersions: [String] {
        SDKCatalog.iphoneos.map(\.sdkVersion)
    }

    static var supportedSigningStores: [String] {
        SigningStore.allCases.map(\.displayName)
    }

    static func testsBundleIdentifier(for appBundleIdentifier: String) -> String {
        BuildMode.testsBundleID(for: appBundleIdentifier)
    }

    static func previewBundleIdentifier(for appBundleIdentifier: String) -> String {
        BuildMode.previewBundleID(for: appBundleIdentifier)
    }
}
