import AgentKit
import EditRunKit
import Foundation
import ToolchainKit

/// Sharky's first Appwright engine adapter uses Appwright's project model, SDK locator,
/// in-process compiler, linker and guest bundle packager. It intentionally does not launch guests.
enum SharkyAppwrightBuildSupport {
    static func buildService() -> BuildService {
        BuildService(paths: .live(), target: .ios)
    }
}
