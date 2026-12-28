import AgentKit
import EditRunKit
import Foundation
import UIKit

/// Creates Appwright's real iOS SDK installer from the pinned SDK indexes bundled by the Xcode build phase.
/// SDK installation uses the same process-wide ToolchainLock gate as Appwright builds, preventing SDK mutation during compilation.
@MainActor
enum SharkyAppwrightSDKLibrary {
    static func make() -> SDKLibrary {
        let catalog = AppCatalog.shared
        let resources = Bundle.main.resourceURL ?? Bundle.main.bundleURL
        let indexDirectory = resources.appendingPathComponent("SDKIndex", isDirectory: true)
        let locator = SDKLocator(
            sdkRoot: SDKLocator.defaultRoot(),
            bundleResources: resources,
            catalog: catalog
        )

        func loader(_ pin: SDKCatalog.Pin) -> SDKIndexLoader {
            SDKIndexLoader(
                bundled: FileIndexSource(url: indexDirectory.appendingPathComponent("\(pin.resourceName).json")),
                remote: nil,
                pin: pin
            )
        }

        return SDKLibrary(
            catalog: catalog,
            locator: locator,
            buildPlatform: .device,
            defaults: SDKDefaults(storage: .standard, catalog: catalog),
            makeInstaller: { pin, session in
                SDKInstaller.live(
                    loader: loader(pin),
                    testingLoader: SDKCatalog.testing(for: pin).map(loader),
                    session: session,
                    sdkRoot: locator.sdkRoot,
                    toolchain: ToolchainLock.gate
                )
            },
            loadSizes: { pin in
                guard let sdk = try? await loader(pin).load() else { return nil }
                var testing: SDKIndex?
                if let testingPin = SDKCatalog.testing(for: pin) {
                    testing = try? await loader(testingPin).load()
                }
                return SDKSetupModel.Sizes(
                    download: sdk.totals.downloadBytes + (testing?.totals.downloadBytes ?? 0),
                    installed: sdk.totals.installedBytes + (testing?.totals.installedBytes ?? 0),
                    xipURL: sdk.xip.url,
                    testingDownload: testing?.totals.downloadBytes ?? 0
                )
            },
            projectsUsing: { version in
                ProjectStore(root: URL.documentsDirectory.appendingPathComponent("Projects", isDirectory: true))
                    .projects(usingSDK: version)
                    .map(\.name)
            },
            setIdleTimerDisabled: { UIApplication.shared.isIdleTimerDisabled = $0 },
            testingPin: SDKCatalog.testing
        )
    }
}
