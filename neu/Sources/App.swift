// FF24 Neu – private Test-App (2026-12-21). Zeigt die neue Oberfläche https://filmfrei24.com/neu/ im Vollbild,
// damit App und Website 1:1 gleich sind (Owner-Wunsch). Handy → /neu/mobile/, iPad → große Version (?pc=1).
import SwiftUI
import WebKit
import AVFoundation
import SafariServices

let FF24_HOSTS = ["filmfrei24.com", "www.filmfrei24.com", "tv.filmfrei24.com"]
let FF24_BG = UIColor(red: 0, green: 5/255, blue: 13/255, alpha: 1)   // #00050D wie Splash der neuen Seite

func startURL() -> URL {
    let pad = UIDevice.current.userInterfaceIdiom == .pad
    return URL(string: pad ? "https://filmfrei24.com/neu/?pc=1&app=ios" : "https://filmfrei24.com/neu/mobile/?app=ios")!
}

@main
struct FF24NeuApp: App {
    init() { try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback) }
    var body: some Scene {
        WindowGroup { WebView().ignoresSafeArea().background(Color(FF24_BG)).preferredColorScheme(.dark) }
    }
}

struct WebView: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        cfg.allowsInlineMediaPlayback = true
        cfg.allowsAirPlayForMediaPlayback = true
        cfg.allowsPictureInPictureMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        // Safari-Kennung, damit Google-Login und Seitenweichen (Handy/iPad) wie im Browser greifen
        cfg.applicationNameForUserAgent = "Version/18.0 Mobile/15E148 Safari/604.1 FF24NeuApp"
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.navigationDelegate = context.coordinator
        wv.uiDelegate = context.coordinator
        wv.allowsBackForwardNavigationGestures = true
        wv.isOpaque = false
        wv.backgroundColor = FF24_BG
        wv.scrollView.backgroundColor = FF24_BG
        wv.scrollView.contentInsetAdjustmentBehavior = .never
        wv.scrollView.bounces = false
        if #available(iOS 16.4, *) { wv.isInspectable = true }
        context.coordinator.web = wv
        wv.load(URLRequest(url: startURL()))
        return wv
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        weak var web: WKWebView?

        // Eigene Seiten, Google-Login und Stripe bleiben in der App; alles andere (Discord, Mail …) öffnet Safari
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url, let scheme = url.scheme?.lowercased() else { decisionHandler(.allow); return }
            if scheme == "about" || scheme == "blob" || scheme == "data" { decisionHandler(.allow); return }
            if scheme != "http" && scheme != "https" { UIApplication.shared.open(url); decisionHandler(.cancel); return }
            let host = url.host?.lowercased() ?? ""
            let inApp = FF24_HOSTS.contains(host) || host.hasSuffix(".google.com") || host == "accounts.google.com"
                || host.hasSuffix("stripe.com") || host.hasSuffix("googleusercontent.com") || host.hasSuffix("gstatic.com")
            if !inApp && action.targetFrame?.isMainFrame != false && action.navigationType == .linkActivated {
                UIApplication.shared.open(url); decisionHandler(.cancel); return
            }
            decisionHandler(.allow)
        }
        // target=_blank / window.open → in derselben Ansicht laden
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = action.request.url {
                let host = url.host?.lowercased() ?? ""
                if FF24_HOSTS.contains(host) || host.hasSuffix("stripe.com") || host.hasSuffix("google.com") { webView.load(action.request) }
                else { UIApplication.shared.open(url) }
            }
            return nil
        }
        // Seite nicht erreichbar → einfache Fehlerseite mit „Erneut versuchen“
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { offline(webView, error) }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { offline(webView, error) }
        }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }
        private func offline(_ wv: WKWebView, _ error: Error) {
            if (error as NSError).code == NSURLErrorCancelled { return }
            let html = """
            <html><head><meta name=viewport content="width=device-width,initial-scale=1"></head>
            <body style="background:#00050D;color:#fff;font-family:-apple-system;display:flex;align-items:center;justify-content:center;height:100vh;margin:0;text-align:center">
            <div><h2>Keine Verbindung</h2><p style="color:#9aa">FilmFrei24 ist gerade nicht erreichbar.</p>
            <a href="\(startURL().absoluteString)" style="display:inline-block;margin-top:12px;padding:12px 22px;border-radius:10px;background:#fff;color:#000;text-decoration:none;font-weight:600">Erneut versuchen</a></div></body></html>
            """
            wv.loadHTMLString(html, baseURL: nil)
        }

        // alert()/confirm()/prompt() der Seite
        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
            if !present(a) { completionHandler() }
        }
        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "Abbrechen", style: .cancel) { _ in completionHandler(false) })
            a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
            if !present(a) { completionHandler(false) }
        }
        func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
            let a = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
            a.addTextField { $0.text = defaultText }
            a.addAction(UIAlertAction(title: "Abbrechen", style: .cancel) { _ in completionHandler(nil) })
            a.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(a.textFields?.first?.text) })
            if !present(a) { completionHandler(nil) }
        }
        @discardableResult private func present(_ vc: UIViewController) -> Bool {
            guard var top = web?.window?.rootViewController else { return false }
            while let p = top.presentedViewController { top = p }
            top.present(vc, animated: true); return true
        }
    }
}
