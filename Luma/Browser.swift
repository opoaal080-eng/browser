import SwiftUI
import WebKit

struct LinkItem: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var url: URL
    var icon: String?

    static let defaults: [LinkItem] = [
        ("Google", "google.com", "Google"), ("YouTube", "youtube.com", "YouTube"),
        ("Telegram", "web.telegram.org", "Telegram"), ("Википедия", "ru.wikipedia.org", "Wikipedia"),
        ("Яндекс", "ya.ru", "Yandex"), ("ВКонтакте", "vk.com", "VK"), ("Дзен", "dzen.ru", "Zen")
    ].map { LinkItem(title: $0.0, url: URL(string: "https://\($0.1)/")!, icon: $0.2) }
}

enum Engine: String, CaseIterable {
    case google = "Google", yandex = "Яндекс", duck = "DuckDuckGo"
    func resolve(_ input: String) -> URL? {
        let query = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nil }
        if let url = Self.address(query) { return url }
        guard !query.contains("://") else { return nil }
        let base: String
        switch self {
        case .google: base = "https://www.google.com/search"
        case .yandex: base = "https://ya.ru/search/"
        case .duck: base = "https://duckduckgo.com/"
        }
        var components = URLComponents(string: base)!
        components.queryItems = [URLQueryItem(name: self == .yandex ? "text" : "q", value: query)]
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url
    }

    static func address(_ input: String) -> URL? {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let explicit = s.contains("://")
        if !explicit && s.contains(where: { $0.isWhitespace }) { return nil }
        guard let url = URL(string: explicit ? s : "https://" + s),
              ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
              let host = url.host, !host.isEmpty, !host.contains(" "), url.user == nil,
              explicit || (host.contains(".") && !host.hasPrefix(".")) || host == "localhost"
        else { return nil }
        return url
    }
}

@MainActor
final class Browser: ObservableObject {
    @Published var tabs = [Page(store: .default())]
    @Published var index = 0
    @Published var isPrivate = false
    @Published var favorites = Browser.read("favorites") ?? LinkItem.defaults { didSet { write(favorites, "favorites") } }
    @Published var bookmarks = Browser.read("bookmarks") ?? [] { didSet { write(bookmarks, "bookmarks") } }
    @Published var history = Browser.read("history") ?? [] { didSet { write(history, "history") } }

    private var normal: ([Page], Int)?
    private var store = WKWebsiteDataStore.default()
    var current: Page { tabs[index] }

    init() { wire(current) }

    private static func read(_ key: String) -> [LinkItem]? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode([LinkItem].self, from: data)
    }
    private func write(_ items: [LinkItem], _ key: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(items), forKey: key)
    }
    private func wire(_ page: Page) {
        if !isPrivate {
            page.visited = { [weak self] item in
                guard let self else { return }
                self.history = [item] + Array(self.history.filter { $0.url != item.url }.prefix(199))
            }
        }
        page.openTab = { [weak self, weak page] url in
            guard let self, self.current === page else { return }
            self.add(url)
        }
    }
    func add(_ url: URL? = nil) {
        let page = Page(store: store)
        wire(page)
        tabs.append(page)
        index = tabs.count - 1
        if let url { page.load(url) }
    }
    func close(_ page: Page) {
        guard let i = tabs.firstIndex(where: { $0 === page }) else { return }
        page.stop()
        if tabs.count == 1 { add() }
        if index > i || index == tabs.count - 1 { index -= 1 }
        tabs.remove(at: i)
    }
    func switchMode() {
        if let normal {
            tabs.forEach { $0.stop() }
            store = .default()
            index = 0
            tabs = normal.0
            index = normal.1
            self.normal = nil
            isPrivate = false
        } else {
            normal = (tabs, index)
            isPrivate = true
            store = .nonPersistent()
            index = 0
            tabs = [Page(store: store)]
            wire(current)
        }
    }
    func toggleBookmark(_ item: LinkItem) {
        if bookmarks.contains(where: { $0.url == item.url }) {
            bookmarks.removeAll { $0.url == item.url }
        } else { bookmarks.insert(item, at: 0) }
    }
}

@MainActor
final class Page: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    let web: WKWebView
    @Published var home = true
    @Published var url: URL?
    @Published var title = ""
    @Published var forward = false
    @Published var loading = false
    @Published var progress = 0.0
    @Published var failure: String?
    var visited: ((LinkItem) -> Void)?
    var openTab: ((URL) -> Void)?
    private var observations: [NSKeyValueObservation] = []
    @Published private(set) var requested: URL?
    var item: LinkItem? {
        guard let url else { return nil }
        return LinkItem(title: title.isEmpty ? url.host ?? url.absoluteString : title, url: url)
    }

    init(store: WKWebsiteDataStore) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = store
        config.allowsInlineMediaPlayback = true
        web = WKWebView(frame: .zero, configuration: config)
        super.init()
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        observations = [observeValue(\.url), observeValue(\.title), observeValue(\.isLoading),
                        observeValue(\.estimatedProgress), observeValue(\.canGoForward)]
    }

    private func observeValue<T>(_ key: KeyPath<WKWebView, T>) -> NSKeyValueObservation {
        web.observe(key) { [weak self] _, _ in
            Task { @MainActor in self?.sync() }
        }
    }
    private func sync() {
        progress = web.estimatedProgress
        loading = web.isLoading
        forward = web.canGoForward
        if failure == nil {
            url = requested ?? web.url
            title = requested == nil ? web.title ?? "" : ""
        }
    }
    func load(_ target: URL) {
        home = false
        failure = nil
        requested = target
        url = target
        title = ""
        web.load(URLRequest(url: target))
    }
    func stop() {
        web.stopLoading()
        requested = nil
        sync()
        if web.url == nil { home = true }
    }
    func goBack() {
        if failure != nil {
            failure = nil
            requested = nil
            sync()
            if web.url == nil { home = true }
        } else if web.canGoBack { web.goBack() }
        else { home = true }
    }
    func goForward() {
        if home { home = false }
        else { web.goForward() }
    }
    func refresh() {
        if loading { stop() }
        else if failure == nil && web.url != nil { web.reload() }
        else if let url { load(url) }
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        requested = nil
        failure = nil
        sync()
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        requested = nil
        sync()
        if let item { visited?(item) }
    }
    private func fail(_ error: Error) {
        let ns = error as NSError
        if ns.code == NSURLErrorCancelled || (ns.domain == "WebKitErrorDomain" && ns.code == 102) { return }
        failure = ns.localizedDescription
        url = ns.userInfo[NSURLErrorFailingURLErrorKey] as? URL ?? requested ?? web.url
        title = ""
        requested = nil
        loading = false
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { fail(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { fail(error) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard navigationAction.targetFrame?.isMainFrame != false else { decisionHandler(.allow); return }
        let target = navigationAction.request.url
        guard let target, ["https", "http"].contains(target.scheme?.lowercased() ?? "") else {
            decisionHandler(.cancel)
            return
        }
        if navigationAction.targetFrame == nil {
            decisionHandler(.cancel)
            openTab?(target)
        } else { decisionHandler(.allow) }
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if navigationResponse.isForMainFrame && !navigationResponse.canShowMIMEType {
            failure = "Этот формат файла не поддерживается."
            url = navigationResponse.response.url
            requested = nil
            decisionHandler(.cancel)
        } else { decisionHandler(.allow) }
    }
}


// Use the origin supplied by WebKit, never a site-provided label, for the dialog title.
extension Page {
    private func dialog(_ frame: WKFrameInfo, _ message: String) -> UIAlertController? {
        guard let controller = web.window?.rootViewController,
              controller.presentedViewController == nil, !home else { return nil }
        return UIAlertController(title: frame.securityOrigin.host, message: message, preferredStyle: .alert)
    }
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        guard let alert = dialog(frame, message) else { completionHandler(); return }
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        web.window?.rootViewController?.present(alert, animated: true)
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        guard let alert = dialog(frame, message) else { completionHandler(false); return }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        web.window?.rootViewController?.present(alert, animated: true)
    }
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (String?) -> Void) {
        guard let alert = dialog(frame, prompt) else { completionHandler(nil); return }
        alert.addTextField { $0.text = defaultText }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak alert] _ in
            completionHandler(alert?.textFields?.first?.text)
        })
        web.window?.rootViewController?.present(alert, animated: true)
    }
}
