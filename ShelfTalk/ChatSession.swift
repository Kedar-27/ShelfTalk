import Observation
import UIKit
import WebKit

/// Owns the web view that runs AI Connect, and answers the page's tool calls with Swift.
@Observable
final class ChatSession: NSObject {
    private(set) var failure: String?
    /// Made when the screen first shows it. A web view made in `App.init`, before UIKit has started, crashes the
    /// app on its first touch.
    @ObservationIgnored private(set) lazy var webView = makeWebView()
    @ObservationIgnored private let tools: ShelfTools
    @ObservationIgnored private let server = PageServer(port: Config.port)
    @ObservationIgnored private var hasLoaded = false

    init(tools: ShelfTools) {
        self.tools = tools
        super.init()
    }

    private func makeWebView() -> WKWebView {
        let configuration = WKWebViewConfiguration()
        let content = configuration.userContentController
        content.addScriptMessageHandler(WeakToolHandler(self), contentWorld: .page, name: "shelfTools")
        if Config.usesDemoWallet, let url = Bundle.main.url(forResource: "demo-wallet", withExtension: "js"),
           let source = try? String(contentsOf: url, encoding: .utf8) {
            content.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.uiDelegate = self
        webView.navigationDelegate = self
        // The way back to the chat from a provider's sign in page.
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = false
        webView.backgroundColor = .clear
        #if DEBUG
        webView.isInspectable = true
        #endif
        return webView
    }

    /// Opens the chat the first time its screen appears.
    func start() {
        if !hasLoaded { resume() }
    }

    /// Opens the page's server, and loads the page the first time.
    func resume() {
        server.start { [weak self] result in
            guard let self else { return }
            switch result {
            case .success:
                failure = nil
                if !hasLoaded { load() }
            case .failure(let error):
                failure = error.localizedDescription
            }
        }
    }

    func load() {
        hasLoaded = true
        webView.load(URLRequest(url: URL(string: "http://localhost:\(Config.port)/")!))
    }

    /// The bridge stays installed while the web view shows a provider's sign in page, so only this app's
    /// own page, in the main frame, may call a tool.
    static func isOwnPage(scheme: String, host: String, port: Int, isMainFrame: Bool) -> Bool {
        isMainFrame && scheme == "http" && host == "localhost" && port == Int(Config.port)
    }

    fileprivate func answer(_ message: WKScriptMessage) -> (Any?, String?) {
        let origin = message.frameInfo.securityOrigin
        guard Self.isOwnPage(scheme: origin.protocol, host: origin.host, port: origin.port,
                             isMainFrame: message.frameInfo.isMainFrame) else {
            return (nil, "This page may not call the app's tools.")
        }
        guard let body = message.body as? [String: String], let name = body["name"], let arguments = body["arguments"]
        else { return (nil, ToolFailure.badArguments.localizedDescription) }
        do {
            return (try tools.call(name, arguments: Data(arguments.utf8)), nil)
        } catch {
            return (nil, error.localizedDescription)
        }
    }
}

/// The content controller keeps its handlers strongly, which would tie the session in a cycle.
private final class WeakToolHandler: NSObject, WKScriptMessageHandlerWithReply {
    private weak var session: ChatSession?

    init(_ session: ChatSession) {
        self.session = session
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        let (result, error) = session?.answer(message) ?? (nil, "The chat has closed.")
        replyHandler(result, error)
    }
}

extension ChatSession: WKUIDelegate {
    /// Returns nil and loads nothing in this web view. AI Connect opens an empty popup to sign in, and an app
    /// that loads that popup's address in the same view replaces the chat with about:blank, which loses the
    /// sign in (tensorpass/aiconnect#1487). With nil alone, the SDK goes to the sign in through the page itself.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.navigationType == .linkActivated, let url = action.request.url, url.scheme == "https" {
            UIApplication.shared.open(url)
        }
        return nil
    }
}

extension ChatSession: WKNavigationDelegate {
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        load()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        // A navigation replaced by a newer one is not a failure.
        guard (error as? URLError)?.code != .cancelled else { return }
        failure = error.localizedDescription
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        failure = nil
    }
}
