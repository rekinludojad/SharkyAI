import EditRunKit
import SwiftUI
import WebKit

/// Apple's normal developer sign-in flow. The SDK download cookie is held in memory only by SDKLibrary.
struct SharkyAppleSignInSheet: View {
    let url: URL
    let onSignedIn: (AppleDownloadCookie) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            AppleDeveloperSignInWebView(url: url, isLoading: $isLoading, onSignedIn: onSignedIn)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("Sign in to Apple")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    if isLoading {
                        ToolbarItem(placement: .topBarTrailing) { ProgressView() }
                    }
                }
        }
        .preferredColorScheme(.dark)
    }
}

private struct AppleDeveloperSignInWebView: UIViewRepresentable {
    private static let cookieName = "ADCDownloadAuth"
    private static let downloadHost = "download.developer.apple.com"

    let url: URL
    @Binding var isLoading: Bool
    let onSignedIn: (AppleDownloadCookie) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        configuration.websiteDataStore.httpCookieStore.add(context.coordinator)
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.websiteDataStore.httpCookieStore.remove(coordinator)
        webView.stopLoading()
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKHTTPCookieStoreObserver {
        private let parent: AppleDeveloperSignInWebView
        private var isDone = false

        init(parent: AppleDeveloperSignInWebView) { self.parent = parent }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationResponse: WKNavigationResponse
        ) async -> WKNavigationResponsePolicy {
            guard navigationResponse.response.url?.host == AppleDeveloperSignInWebView.downloadHost else { return .allow }
            await harvest(from: webView.configuration.websiteDataStore.httpCookieStore)
            return .cancel
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            parent.isLoading = true
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            parent.isLoading = false
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            parent.isLoading = false
        }

        func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
            Task { @MainActor in await harvest(from: cookieStore) }
        }

        @MainActor
        private func harvest(from store: WKHTTPCookieStore) async {
            guard !isDone else { return }
            let cookies = await store.allCookies()
            guard let match = cookies.first(where: {
                $0.name == AppleDeveloperSignInWebView.cookieName && AppleDownloadCookie.isAppleDomain($0.domain)
            }),
            let cookie = AppleDownloadCookie(name: match.name, value: match.value) else { return }

            isDone = true
            parent.onSignedIn(cookie)
        }
    }
}
