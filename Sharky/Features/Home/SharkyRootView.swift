import EditRunKit
import SwiftUI

@MainActor
struct SharkyRootView: View {
    @State private var selectedTab: SharkyTab = .build
    @State private var prompt = ""
    @State private var pendingProjectPrompt: String?
    @State private var modelStore = SharkyModelStore()
    @State private var showAbout = false
    @State private var showSDKSetup = false
    @State private var sdkLibrary: SDKLibrary

    init() {
        _sdkLibrary = State(initialValue: SharkyAppwrightSDKLibrary.make())
    }

    var body: some View {
        ZStack {
            SharkyTheme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                Group {
                    switch selectedTab {
                    case .build: buildHome
                    case .projects: SharkyWorkspaceView(modelStore: modelStore, pendingProjectPrompt: $pendingProjectPrompt, onInstallSDK: { showSDKSetup = true })
                    case .models: SharkyModelsView(modelStore: modelStore)
                    case .activity:
                        ContentUnavailableView("Build activity", systemImage: "waveform.path", description: Text("Build output and agent actions are available from the project workspace. Open a project to inspect its local build results."))
                            .foregroundStyle(SharkyTheme.secondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                tabBar
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showAbout) { SharkyAboutView() }
        .sheet(isPresented: $showSDKSetup) { SharkySDKSetupView(library: sdkLibrary) }
    }

    private var header: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(SharkyTheme.elevated)
                    .frame(width: 38, height: 38)
                Image(systemName: "command")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(SharkyTheme.primary)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("SHARKY")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .tracking(2.2)
                    .foregroundStyle(SharkyTheme.primary)
                Text("AI APP STUDIO")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .tracking(1.3)
                    .foregroundStyle(SharkyTheme.secondary)
            }
            Spacer()
            HStack(spacing: 6) {
                Circle().fill(SharkyTheme.mint).frame(width: 6, height: 6)
                Text(modelStore.selectedModel == nil ? "LOCAL AI" : "MODEL SELECTED")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(0.7)
                    .foregroundStyle(SharkyTheme.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(SharkyTheme.surface, in: Capsule())
            .overlay(Capsule().stroke(SharkyTheme.line, lineWidth: 1))

            Button {
                showAbout = true
            } label: {
                Image(systemName: "info.circle")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(SharkyTheme.secondary)
                    .frame(width: 34, height: 34)
                    .background(SharkyTheme.surface, in: Circle())
                    .overlay(Circle().stroke(SharkyTheme.line, lineWidth: 1))
            }
            .buttonStyle(SharkyPressStyle())
            .accessibilityLabel("About Sharky and open-source licenses")
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 18)
    }

    private var buildHome: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Your next idea,")
                        .foregroundStyle(SharkyTheme.primary)
                    Text("built here.")
                        .foregroundStyle(SharkyTheme.secondary)
                }
                .font(.system(size: 37, weight: .semibold, design: .rounded))
                .tracking(-1.6)
                .padding(.top, 22)

                Text("Describe an iOS app. Sharky will turn the brief into a real project you can inspect, edit and build.")
                    .font(.system(size: 15))
                    .lineSpacing(5)
                    .foregroundStyle(SharkyTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                promptCard

                engineFoundation

                HStack {
                    Text("YOUR WORKSPACE")
                    Spacer()
                    Text("CORE TOOLS")
                }
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .tracking(1.2)
                .foregroundStyle(SharkyTheme.secondary)
                .padding(.top, 3)

                VStack(spacing: 0) {
                    featureRow(icon: "folder", title: "Project workspace", detail: "Browse and inspect source files", status: "IN PROGRESS")
                    separator
                    featureRow(icon: "cpu", title: "Local AI models", detail: "llama.cpp • GGUF • offline inference", status: modelStore.selectedModel == nil ? "SETUP" : "READY")
                    separator
                    featureRow(icon: "wand.and.stars", title: "Coding agent", detail: "Creates starter files automatically; reviews later edits", status: modelStore.selectedModel == nil ? "SETUP" : "READY")
                    separator
                    featureRow(icon: "hammer", title: "iOS build pipeline", detail: "Compile, link and package a temporary .app", status: "BUILD CORE")
                    separator
                    featureRow(icon: "arrow.triangle.branch", title: "GitHub sync", detail: "Keep projects and source in sync", status: "PLANNED")
                }
                .padding(.horizontal, 15)
                .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(SharkyTheme.line, lineWidth: 1))

                HStack(spacing: 8) {
                    Image(systemName: "lock.shield").foregroundStyle(SharkyTheme.mint)
                    Text("Free-first architecture. No paid API keys required.")
                        .foregroundStyle(SharkyTheme.secondary)
                }
                .font(.system(size: 11, weight: .medium))
                .padding(.bottom, 22)
            }
            .padding(.horizontal, 20)
        }
    }


    private var engineFoundation: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 10) {
                Image(systemName: "hammer.circle.fill")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundStyle(SharkyTheme.mint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("APPWRIGHT BUILD CORE")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .tracking(1)
                        .foregroundStyle(SharkyTheme.primary)
                    Text("EditRunKit linked to the Sharky app target")
                        .font(.system(size: 11))
                        .foregroundStyle(SharkyTheme.secondary)
                }
                Spacer()
                Text("CONNECTED")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .tracking(0.5)
                    .foregroundStyle(SharkyTheme.mint)
            }

            Rectangle().fill(SharkyTheme.line).frame(height: 1)

            VStack(alignment: .leading, spacing: 7) {
                Text("SDK VERSIONS IN UPSTREAM CATALOG")
                    .font(.system(size: 8, weight: .semibold, design: .monospaced))
                    .tracking(0.8)
                    .foregroundStyle(SharkyTheme.secondary)
                HStack(spacing: 7) {
                    ForEach(AppwrightEngineCatalog.supportedIOSSDKVersions, id: \.self) { version in
                        Text("iOS \(version)")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(SharkyTheme.primary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(SharkyTheme.elevated, in: Capsule())
                    }
                }
            }

            Text("Sharky can compile, link and package a temporary .app. Guest launch, signing and IPA export still need to be integrated. Manage the Apple SDK here.")
                .font(.system(size: 10))
                .lineSpacing(3)
                .foregroundStyle(SharkyTheme.secondary)

            Button {
                showSDKSetup = true
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "arrow.down.to.line")
                        .font(.system(size: 11, weight: .semibold))
                    Text(sdkLibrary.isBuildAvailable ? "Manage installed iOS SDKs" : "Install iOS SDK on this iPhone")
                        .font(.system(size: 11, weight: .semibold))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(SharkyTheme.primary)
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(SharkyTheme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(SharkyPressStyle())
        }
        .padding(15)
        .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).stroke(SharkyTheme.line, lineWidth: 1))
    }

    private var promptCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 7) {
                Image(systemName: "sparkle").foregroundStyle(SharkyTheme.accent)
                Text("NEW PROJECT")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(1.3)
                    .foregroundStyle(SharkyTheme.secondary)
                Spacer()
                Text("SWIFTUI")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(SharkyTheme.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(SharkyTheme.accent.opacity(0.1), in: Capsule())
            }
            TextField("I want to build an app that…", text: $prompt, axis: .vertical)
                .font(.system(size: 16))
                .foregroundStyle(SharkyTheme.primary)
                .lineLimit(3...6)
                .tint(SharkyTheme.accent)
                .padding(.vertical, 5)
            HStack {
                Text("Local AI writes files • Appwright starts the build")
                    .font(.system(size: 10))
                    .foregroundStyle(SharkyTheme.secondary)
                Spacer()
                Button {
                    let request = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !request.isEmpty else {
                        withAnimation(SharkyTheme.soft) { selectedTab = .projects }
                        return
                    }
                    pendingProjectPrompt = request
                    prompt = ""
                    withAnimation(SharkyTheme.soft) { selectedTab = .projects }
                } label: {
                    HStack(spacing: 7) {
                        Text("Build app")
                        Image(systemName: "arrow.right")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SharkyTheme.background)
                    .padding(.horizontal, 14)
                    .frame(height: 38)
                    .background(SharkyTheme.primary, in: Capsule())
                }
                .buttonStyle(SharkyPressStyle())
                .disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(17)
        .background(
            LinearGradient(colors: [SharkyTheme.elevated, SharkyTheme.surface], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 23, style: .continuous)
        )
        .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).stroke(SharkyTheme.line, lineWidth: 1))
    }

    private var separator: some View {
        Rectangle().fill(SharkyTheme.line).frame(height: 1).padding(.leading, 51)
    }

    private func featureRow(icon: String, title: String, detail: String, status: String) -> some View {
        HStack(spacing: 13) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(SharkyTheme.primary)
                .frame(width: 38, height: 38)
                .background(SharkyTheme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(SharkyTheme.primary)
                Text(detail).font(.system(size: 11)).foregroundStyle(SharkyTheme.secondary)
            }
            Spacer(minLength: 4)
            Text(status)
                .font(.system(size: 8, weight: .semibold, design: .monospaced))
                .tracking(0.4)
                .foregroundStyle(status == "IN PROGRESS" || status == "READY" || status == "CORE LINKED" || status == "BUILD CORE" ? SharkyTheme.mint : SharkyTheme.secondary)
        }
        .padding(.vertical, 13)
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            tabButton(.build, icon: "sparkles", title: "Build")
            tabButton(.projects, icon: "folder", title: "Projects")
            tabButton(.models, icon: "cpu", title: "Models")
            tabButton(.activity, icon: "waveform.path", title: "Activity")
        }
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(SharkyTheme.background.opacity(0.97))
        .overlay(alignment: .top) { Rectangle().fill(SharkyTheme.line).frame(height: 1) }
    }

    private func tabButton(_ tab: SharkyTab, icon: String, title: String) -> some View {
        Button {
            withAnimation(SharkyTheme.soft) { selectedTab = tab }
        } label: {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 17, weight: .medium))
                Text(title).font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(selectedTab == tab ? SharkyTheme.primary : SharkyTheme.secondary)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(SharkyPressStyle())
    }
}

private enum SharkyTab {
    case build
    case projects
    case models
    case activity
}
