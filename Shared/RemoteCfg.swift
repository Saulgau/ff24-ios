import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 2026-10-23 User: „vieles ohne neue Version ändern können“. Einstellungen vom Server
/// (https://filmfrei24.com/app-config.json), zwischengespeichert, beim nächsten Start sofort aktiv.
/// Fehlt ein Wert oder ist der Server weg, gelten die eingebauten Werte.
///
/// 2026-12-27 Owner: „ohne Neuinstallation alles mögliche ändern wie die Großen“ → live statt erst beim Neustart:
/// - holt beim Öffnen, beim Zurückkehren in die App und alle `cfg.refreshS` Sekunden (Standard 300) neu;
///   ändert sich etwas, zeichnen sich alle Ansichten mit `@ObservedObject rc = RemoteCfg.live` sofort neu
/// - Schlüssel flach („ui.n.head.size“) ODER verschachtelt; „ios.“/„tvos.“ davor gilt nur für das Gerät und gewinnt
/// - `tx("Text")`: jeden Text der Oberfläche über "text": {"Original": "Neu"} ersetzen ("" = ausblenden, wo vorgesehen)
/// - `rcN("name", Standard)`: Maße (Abstände, Größen) über "ui.n.<name>"
/// - `RemoteCfg.color("color.<name>", Standard)`: Farben als "#RRGGBB" oder "#RRGGBBAA"
/// - `RemoteCfg.on("feature")`: Funktionen ein/aus über "feature.<name>"
enum RemoteCfg {
    private static let key = "ff24.remoteCfg"
    private static var raw: Data? = UserDefaults.standard.data(forKey: key)
    private static var o: [String: Any] = (raw.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }) ?? [:]
    static let live = RemoteLive()
    private static var started = false

    #if os(tvOS)
    static let plat = "tvos"
    #else
    static let plat = "ios"
    #endif

    static func refresh() {
        startAuto()
        guard let u = URL(string: "https://filmfrei24.com/app-config.json?t=\(Int(Date().timeIntervalSince1970 / 60))") else { return }
        var rq = URLRequest(url: u); rq.cachePolicy = .reloadIgnoringLocalCacheData; rq.timeoutInterval = 15
        URLSession.shared.dataTask(with: rq) { d, r, _ in
            guard let d, (r as? HTTPURLResponse)?.statusCode == 200, let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return }
            DispatchQueue.main.async {
                guard d != raw else { return }
                o = j; raw = d; UserDefaults.standard.set(d, forKey: key)
                live.rev += 1
            }
        }.resume()
    }

    /// einmalig: beim Zurückkehren in die App und regelmäßig neu holen
    private static func startAuto() {
        guard !started else { return }
        started = true
        DispatchQueue.main.async {
            #if canImport(UIKit)
            NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in refresh() }
            #endif
            func tick() {
                let s = max(30, num("cfg.refreshS", 300))
                DispatchQueue.main.asyncAfter(deadline: .now() + s) { refresh(); tick() }
            }
            tick()
        }
    }

    private static func lookup(_ path: String) -> Any? {
        if let v = o[path] { return v }   // flacher Schlüssel
        var cur: Any? = o
        for p in path.split(separator: ".") {
            guard let d = cur as? [String: Any] else { return nil }
            cur = d[String(p)]
        }
        return cur
    }
    static func val(_ path: String) -> Any? { lookup(plat + "." + path) ?? lookup(path) }

    static func num(_ path: String, _ def: Double) -> Double { (val(path) as? NSNumber)?.doubleValue ?? def }
    static func bool(_ path: String, _ def: Bool) -> Bool { (val(path) as? Bool) ?? def }
    static func str(_ path: String) -> String? { val(path) as? String }
    static func obj(_ path: String) -> [String: Any] { val(path) as? [String: Any] ?? [:] }
    static func strs(_ path: String) -> [String] { (val(path) as? [Any])?.compactMap { $0 as? String } ?? [] }
    static func str(_ path: String, _ def: String) -> String { (val(path) as? String) ?? def }
    static func list(_ path: String) -> [Any]? { val(path) as? [Any] }
    static func dict(_ path: String) -> [String: Any]? { val(path) as? [String: Any] }
    static func on(_ feature: String, _ def: Bool = true) -> Bool { bool("feature." + feature, def) }

    static func color(_ path: String, _ def: Color) -> Color {
        guard var s = val(path) as? String else { return def }
        s = s.replacingOccurrences(of: "#", with: "")
        guard let v = UInt64(s, radix: 16) else { return def }
        if s.count == 8 { return Color(.sRGB, red: Double((v >> 24) & 0xFF) / 255, green: Double((v >> 16) & 0xFF) / 255, blue: Double((v >> 8) & 0xFF) / 255, opacity: Double(v & 0xFF) / 255) }
        if s.count == 6 { return Color(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255, opacity: 1) }
        return def
    }

    static func text(_ s: String) -> String {
        if let d = lookup(plat + ".text") as? [String: Any], let t = d[s] as? String { return t }
        if let d = o["text"] as? [String: Any], let t = d[s] as? String { return t }
        return s
    }
}

/// Zähler, der bei jeder geänderten Server-Einstellung hochzählt → Ansichten zeichnen sich neu
final class RemoteLive: ObservableObject { @Published var rev = 0 }

/// Text der Oberfläche, vom Server ersetzbar ("text": {"ABSPIELEN": "LOS"})
func tx(_ s: String) -> String { RemoteCfg.text(s) }
/// Maß der Oberfläche, vom Server änderbar ("ui.n.<name>": Zahl)
func rcN(_ name: String, _ def: CGFloat) -> CGFloat { CGFloat(RemoteCfg.num("ui.n." + name, Double(def))) }
