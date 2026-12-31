import Foundation
import Observation

// Cross-platform native WebView & WebPage API backed by:
// - Apple: WKWebView (via TepWebKit / WebKit)
// - Windows: Microsoft.UI.Xaml.Controls.WebView2
// - Android: android.webkit.WebView (via Compose AndroidView)
// - Linux: WebKitGTK (libwebkitgtk-6.0 loaded dynamically via dlopen, with graceful fallback)

/// Observable navigation and content controller for `WebView`.
@MainActor
@Observable
public final class WebPage {
    public struct Configuration: Sendable {
        public var defaultNavigationPreferences = NavigationPreferences()
        nonisolated public init() {}
    }

    public struct NavigationPreferences: Sendable {
        public var allowsContentJavaScript = true
        nonisolated public init() {}
    }

    public private(set) var url: URL?
    public private(set) var title = ""
    package private(set) var html: String?
    package private(set) var baseURL: URL?
    package private(set) var navigationGeneration = 0
    package let allowsJavaScript: Bool

    public init(configuration: Configuration = Configuration()) {
        allowsJavaScript = configuration.defaultNavigationPreferences.allowsContentJavaScript
    }

    public func load(_ url: URL?) {
        self.html = nil
        self.baseURL = nil
        self.url = url
        self.title = url.map { $0.host ?? $0.absoluteString } ?? ""
        self.navigationGeneration += 1
    }

    public func load(_ request: URLRequest) {
        if let requestURL = request.url {
            load(requestURL)
        }
    }

    public func load(html: String, baseURL: URL = URL(string: "about:blank")!) {
        self.url = nil
        self.html = html
        self.baseURL = baseURL
        self.navigationGeneration += 1
    }

    public func reload() {
        self.navigationGeneration += 1
    }
}

/// Cross-platform native web browser view (`WKWebView` / `WebView2` / `android.webkit.WebView` / `WebKitGTK`).
public struct WebView: View {
    private let staticURL: URL?
    private let page: WebPage?

    nonisolated public init(url: URL?) {
        self.staticURL = url
        self.page = nil
    }

    @MainActor
    public init(_ page: WebPage) {
        self.staticURL = nil
        self.page = page
    }

    public var body: some View {
        let resolvedURL: String?
        let resolvedHTML: String?
        let resolvedBase: String?
        let resolvedTitle: String?
        let resolvedJS: Bool
        if let page {
            // Read tracked @Observable properties inside `body` so WebPage mutations auto-reconcile.
            _ = page.navigationGeneration
            resolvedURL = page.url?.absoluteString
            resolvedHTML = page.html
            resolvedBase = page.baseURL?.absoluteString
            resolvedTitle = page.title.isEmpty ? nil : page.title
            resolvedJS = page.allowsJavaScript
        } else {
            resolvedURL = staticURL?.absoluteString
            resolvedHTML = nil
            resolvedBase = nil
            resolvedTitle = staticURL?.host
            resolvedJS = true
        }
        return _WebViewLeaf(
            urlString: resolvedURL,
            html: resolvedHTML,
            baseURL: resolvedBase,
            title: resolvedTitle,
            javaScriptEnabled: resolvedJS
        )
    }
}

private struct _WebViewLeaf: _BuiltinView {
    typealias Body = Never
    var body: Never { fatalError() }

    let urlString: String?
    let html: String?
    let baseURL: String?
    let title: String?
    let javaScriptEnabled: Bool

    func _reconcile(
        into node: ViewNode,
        reconciler: Reconciler,
        environment: EnvironmentValues,
        modifiers: ModifierContext
    ) {
        var props = WidgetProperties()
        props.urlString = urlString
        props.webHTML = html
        props.webBaseURL = baseURL
        props.title = title
        props.webJavaScriptEnabled = javaScriptEnabled
        modifiers.applying(to: &props, environment: environment)
        _ = reconciler.upsertWidget(
            on: node,
            descriptor: WidgetDescriptor(kind: .webView, properties: props)
        )
    }
}
