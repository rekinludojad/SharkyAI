import SwiftUI

@main
struct SharkyApp: App {
    init() {
        // Appwright's child-process probe must exit before SwiftUI creates the main scene.
        SpawnProbe.exitIfChild()
    }

    var body: some Scene {
        WindowGroup {
            SharkyRootView()
                .preferredColorScheme(.dark)
        }
    }
}
