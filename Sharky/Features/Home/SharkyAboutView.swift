import SwiftUI

struct SharkyAboutView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var notices: [String: String] = [:]
    @State private var thirdPartyLicenses: [BundledLicense] = []

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("SHARKY AI")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .tracking(2)
                            .foregroundStyle(SharkyTheme.accent)
                        Text("An iPhone-first app studio.")
                            .font(.system(size: 25, weight: .semibold, design: .rounded))
                            .foregroundStyle(SharkyTheme.primary)
                        Text("Local AI, native Swift projects, and an on-device build engine in progress.")
                            .font(.system(size: 13))
                            .lineSpacing(4)
                            .foregroundStyle(SharkyTheme.secondary)
                    }

                    VStack(alignment: .leading, spacing: 13) {
                        Text("OPEN-SOURCE CREDITS")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .tracking(1.1)
                            .foregroundStyle(SharkyTheme.secondary)

                        credit(
                            title: "QuietGPT",
                            subtitle: "Pepe • MIT License",
                            detail: "Visual language and selected interaction patterns. Sharky uses its own name, icon, and identity.",
                            url: "https://github.com/pdsdm/QuietGPT"
                        )
                        Rectangle().fill(SharkyTheme.line).frame(height: 1)
                        credit(
                            title: "Appwright",
                            subtitle: "Blackpaw Studio • AGPL-3.0-only",
                            detail: "Project model, build-core foundations, and the planned on-device compiler/runtime integration.",
                            url: "https://github.com/blackpaw-studio/appwright"
                        )
                    }
                    .padding(15)
                    .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(SharkyTheme.line, lineWidth: 1))

                    VStack(alignment: .leading, spacing: 12) {
                        Text("LICENSES & NOTICES")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .tracking(1.1)
                            .foregroundStyle(SharkyTheme.secondary)

                        noticeDisclosure("Sharky / Appwright license", key: "LICENSE")
                        noticeDisclosure("Upstream notice", key: "NOTICE")
                        noticeDisclosure("Third-party components", key: "THIRD_PARTY_NOTICES")
                        noticeDisclosure("QuietGPT MIT notice", key: "QuietGPT-MIT")

                        if !thirdPartyLicenses.isEmpty {
                            Rectangle().fill(SharkyTheme.line).frame(height: 1)
                                .padding(.vertical, 4)
                            Text("FULL THIRD-PARTY LICENSE TEXTS")
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .tracking(0.9)
                                .foregroundStyle(SharkyTheme.secondary)
                            ForEach(thirdPartyLicenses) { license in
                                DisclosureGroup(license.name) {
                                    Text(license.contents)
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(SharkyTheme.secondary)
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.top, 8)
                                }
                                .font(.system(size: 10, weight: .medium))
                                .tint(SharkyTheme.primary)
                            }
                        }
                    }
                    .padding(15)
                    .background(SharkyTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(SharkyTheme.line, lineWidth: 1))

                    Text("Sharky is an independent project and is not endorsed by QuietGPT or Appwright. Third-party components retain their own licenses.")
                        .font(.system(size: 10))
                        .lineSpacing(3)
                        .foregroundStyle(SharkyTheme.secondary)
                }
                .padding(18)
            }
            .background(SharkyTheme.background)
            .navigationTitle("About Sharky")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(SharkyTheme.primary)
                }
            }
        }
        .preferredColorScheme(.dark)
        .task { loadNotices() }
    }

    private func credit(title: String, subtitle: String, detail: String, url: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(SharkyTheme.primary)
                Spacer()
                if let sourceURL = URL(string: url) {
                    Link("Source", destination: sourceURL)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(SharkyTheme.accent)
                }
            }
            Text(subtitle)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(SharkyTheme.secondary)
            Text(detail)
                .font(.system(size: 11))
                .lineSpacing(3)
                .foregroundStyle(SharkyTheme.secondary)
        }
    }

    private func noticeDisclosure(_ title: String, key: String) -> some View {
        DisclosureGroup(title) {
            Text(notices[key] ?? "Loading notice…")
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(SharkyTheme.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
        }
        .font(.system(size: 11, weight: .semibold))
        .tint(SharkyTheme.primary)
    }

    private func loadNotices() {
        notices = [
            "LICENSE": resourceText("LICENSE"),
            "NOTICE": resourceText("NOTICE"),
            "THIRD_PARTY_NOTICES": resourceText("THIRD_PARTY_NOTICES", extension: "md"),
            "QuietGPT-MIT": resourceText("QuietGPT-MIT", extension: "txt")
        ]
        thirdPartyLicenses = bundledLicenseTexts()
    }

    private func bundledLicenseTexts() -> [BundledLicense] {
        let folders = ["third-party-licenses", "LICENSES"]
        var result: [BundledLicense] = []
        for folder in folders {
            guard let directory = Bundle.main.resourceURL?.appendingPathComponent(folder, isDirectory: true),
                  let urls = try? FileManager.default.contentsOfDirectory(
                    at: directory,
                    includingPropertiesForKeys: [.isRegularFileKey],
                    options: [.skipsHiddenFiles]
                  ) else { continue }

            for url in urls.sorted(by: { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }) {
                guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
                      let contents = try? String(contentsOf: url, encoding: .utf8) else { continue }
                result.append(BundledLicense(id: "\(folder)/\(url.lastPathComponent)",
                                             name: url.lastPathComponent,
                                             contents: contents))
            }
        }
        return result
    }

    private func resourceText(_ name: String, extension fileExtension: String? = nil) -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: fileExtension),
              let value = try? String(contentsOf: url, encoding: .utf8) else {
            return "This notice is included in the SharkyAI source repository but could not be loaded from the app bundle."
        }
        return value
    }
}


private struct BundledLicense: Identifiable {
    let id: String
    let name: String
    let contents: String
}
