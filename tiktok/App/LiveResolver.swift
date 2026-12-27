// LiveResolver (2026-12-27): TikTok sperrt den Server fuer Live-Streams. Deshalb loest das HANDY die Live auf
// (echte TikTok-Seite in einem unsichtbaren WKWebView, Handy-IP wird nicht geblockt), zieht die saubere
// HLS-Stream-Adresse aus der Seite und spielt sie direkt. Die gefundene Adresse kann spaeter auch dem Server
// fuers Aufnehmen gegeben werden.
import Foundation
import WebKit

struct ResolvedLive {
    let hls: URL
    let title: String
    let diag: String
}

@MainActor
final class LiveResolver: NSObject, WKNavigationDelegate {
    private var webView: WKWebView?
    private var cont: CheckedContinuation<ResolvedLive, Error>?
    private var done = false

    /// Eingabe: @Name, tiktok.com-Link oder geteilter vm.tiktok.com-Link.
    func resolve(_ input: String) async throws -> ResolvedLive {
        let page = Self.pageURL(for: input)
        guard let url = URL(string: page) else { throw TTError(msg: "Ungültige Adresse.") }
        return try await withCheckedThrowingContinuation { c in
            self.cont = c
            let cfg = WKWebViewConfiguration()
            cfg.allowsInlineMediaPlayback = true
            cfg.mediaTypesRequiringUserActionForPlayback = []
            let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 414, height: 896), configuration: cfg)
            wv.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"
            wv.navigationDelegate = self
            self.webView = wv
            wv.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25))
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 28_000_000_000)
                self.finish(.failure(TTError(msg: "Zeitüberschreitung – TikTok hat die Seite nicht geladen.")))
            }
        }
    }

    static func pageURL(for input: String) -> String {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.lowercased().contains("tiktok.com") {           // geteilter Link (auch vm.tiktok.com) -> direkt laden, TikTok leitet auf /live
            return s.hasPrefix("http") ? s : "https://" + s
        }
        let u = LiveModel.clean(s)
        return "https://www.tiktok.com/@\(u)/live"
    }

    private func finish(_ r: Result<ResolvedLive, Error>) {
        guard !done else { return }
        done = true
        webView?.stopLoading()
        webView?.navigationDelegate = nil
        webView = nil
        cont?.resume(with: r)
        cont = nil
    }

    func webView(_ wv: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            for _ in 0..<10 {                                 // bis zu ~15 s auf die Stream-Adresse warten (SPA laedt nach)
                if done { return }
                if let r = await self.extract(wv) {
                    self.finish(.success(r)); return
                }
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
            let d = await self.diagnostic(wv)
            self.finish(.failure(TTError(msg: d)))
        }
    }

    func webView(_ wv: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(.failure(TTError(msg: "Laden fehlgeschlagen: \(error.localizedDescription)")))
    }
    func webView(_ wv: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(.failure(TTError(msg: "Laden fehlgeschlagen: \(error.localizedDescription)")))
    }

    private static let js = #"""
    (function(){
      try{
        var h = document.documentElement.outerHTML;
        try{ h += JSON.stringify(window.__UNIVERSAL_DATA_FOR_REHYDRATION__); }catch(e){}
        try{ h += JSON.stringify(window.SIGI_STATE); }catch(e){}
        var d = h.replace(/\\u002[fF]/g,'/').replace(/\\\//g,'/');
        var urls = (d.match(/https?:\/\/[^\s"'<>\\]+\.m3u8[^\s"'<>\\]*/g) || []);
        urls = Array.from(new Set(urls));
        var pull = urls.filter(function(u){return /pull|live|webcast/i.test(u);});
        var pick = pull[0] || urls[0] || "";
        var off = /isn't live|went offline|LIVE has ended|live has ended|nicht mehr live|ended the LIVE|wasn't found|couldn't find this account/i.test(d);
        return JSON.stringify({u:pick, n:urls.length, title:(document.title||"").slice(0,80), off:off});
      }catch(e){ return JSON.stringify({u:"",n:0,err:String(e).slice(0,120)}); }
    })()
    """#

    private func extract(_ wv: WKWebView) async -> ResolvedLive? {
        guard let raw = try? await wv.evaluateJavaScript(Self.js), let s = raw as? String,
              let data = s.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let u = obj["u"] as? String, !u.isEmpty, let url = URL(string: u) else {
            return nil
        }
        return ResolvedLive(hls: url, title: (obj["title"] as? String) ?? "", diag: "")
    }

    private func diagnostic(_ wv: WKWebView) async -> String {
        guard let raw = try? await wv.evaluateJavaScript(Self.js), let s = raw as? String,
              let data = s.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return "Kein Live-Stream gefunden."
        }
        if (obj["off"] as? Bool) == true { return "Der Account ist gerade nicht live (oder die Live ist zu Ende)." }
        let title = (obj["title"] as? String) ?? ""
        if title.lowercased().contains("log in") || title.lowercased().contains("anmeld") {
            return "TikTok verlangt hier eine Anmeldung – melde dich einmal in Safari bei TikTok an und versuch es erneut."
        }
        let n = (obj["n"] as? Int) ?? 0
        return "Kein Live-Stream gefunden (\(n) Treffer, Seite: \(title.isEmpty ? "—" : title))."
    }
}
