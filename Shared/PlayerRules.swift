import Foundation
import JavaScriptCore

// 2026-12-30 Owner: „Wann kommt was im Player“ komplett vom Server steuern (wie Netflix), ohne App-Update.
// Jede Situation im Player ist ein Ereignis. Für jedes Ereignis entscheidet (in dieser Reihenfolge):
//   1. Skript vom Server  https://filmfrei24.com/app-player.js  → function onEvent(ereignis, lage) { return {…} }
//   2. app-config.json   player.rules.<ereignis> = { show, focus, hideMs, action }
//   3. eingebaute Netflix-Vorgabe (unten)
// Ergebnis-Felder (alle optional): show (Steuerung ein/aus), focus ("play","seek","skip","next","rw","ff","restart",
// "cc","set","close","keep"), hideMs (wie lange sichtbar), action ("skip","next","toggle","close","none").
// Ereignisse: start, next, skipAppear, skip, credits, ended, pause, resume, paused (Pause von außen), seek, ok, updown, back.
// Die FSK-Einblendung oben ist davon unabhängig und kommt immer (Owner 30.12.).

struct PRAction {
    var show: Bool? = nil
    var focus: String? = nil
    var hideMs: Double? = nil
    var action: String? = nil
    static let none = PRAction()
}

enum PlayerRules {
    private static let key = "ff24.playerjs"
    private static var ctx: JSContext?
    private static var loadedSrc = ""

    /// Skript vom Server holen (wie app-config: beim Start, zwischengespeichert, beim nächsten Player aktiv)
    static func refresh() {
        guard let u = URL(string: "https://filmfrei24.com/app-player.js?t=\(Int(Date().timeIntervalSince1970 / 600))") else { return }
        URLSession.shared.dataTask(with: u) { d, r, _ in
            guard let d, (r as? HTTPURLResponse)?.statusCode == 200, let s = String(data: d, encoding: .utf8) else { return }
            DispatchQueue.main.async { UserDefaults.standard.set(s, forKey: key) }
        }.resume()
    }

    private static func js() -> JSContext? {
        let src = UserDefaults.standard.string(forKey: key) ?? ""
        if src.isEmpty { return nil }
        if src == loadedSrc, let c = ctx { return c }
        guard let c = JSContext() else { return nil }
        c.exceptionHandler = { _, e in NSLog("app-player.js: %@", e?.toString() ?? "?") }
        c.evaluateScript(src)
        ctx = c; loadedSrc = src
        return c
    }

    private static func parse(_ o: [String: Any]) -> PRAction {
        var a = PRAction()
        if let v = o["show"] as? Bool { a.show = v } else if let v = o["show"] as? NSNumber { a.show = v.boolValue }
        if let v = o["focus"] as? String, !v.isEmpty { a.focus = v }
        if let v = o["hideMs"] as? NSNumber { a.hideMs = v.doubleValue }
        if let v = o["action"] as? String, !v.isEmpty { a.action = v }
        return a
    }

    /// Entscheidung für ein Ereignis. `lage` = aktueller Zustand (Plattform, Position, Folge, sichtbar, …).
    static func decide(_ event: String, _ lage: [String: Any], def: PRAction) -> PRAction {
        if let c = js(), let f = c.objectForKeyedSubscript("onEvent"), !f.isUndefined,
           let r = f.call(withArguments: [event, lage]), !r.isUndefined, !r.isNull, let o = r.toDictionary() as? [String: Any] {
            let a = parse(o)
            // Skript darf einzelne Felder offen lassen → Rest aus Konfiguration/Vorgabe
            let b = fromCfg(event, def: def)
            return PRAction(show: a.show ?? b.show, focus: a.focus ?? b.focus, hideMs: a.hideMs ?? b.hideMs, action: a.action ?? b.action)
        }
        return fromCfg(event, def: def)
    }

    private static func fromCfg(_ event: String, def: PRAction) -> PRAction {
        let o = RemoteCfg.obj("player.rules." + event)
        if o.isEmpty { return def }
        let a = parse(o)
        return PRAction(show: a.show ?? def.show, focus: a.focus ?? def.focus, hideMs: a.hideMs ?? def.hideMs, action: a.action ?? def.action)
    }

    /// Eingebaute Vorgabe wie Netflix: Steuerung nur, wenn man sie wirklich braucht.
    static func netflix(_ event: String) -> PRAction {
        switch event {
        case "start": return PRAction(show: RemoteCfg.bool("player.ui.showOnStart", true), focus: "play")
        case "next": return PRAction(show: RemoteCfg.bool("player.ui.showOnNext", false), focus: "play")
        case "skip": return PRAction(show: RemoteCfg.bool("player.ui.showOnSkip", false), focus: "play")
        case "skipAppear": return PRAction(show: nil, focus: "skip", action: RemoteCfg.bool("player.ui.autoSkip", false) ? "skip" : nil)
        case "credits": return PRAction(show: nil)
        case "ended": return PRAction(show: false, focus: "next")
        case "pause", "paused": return PRAction(show: true)
        case "resume": return PRAction(show: RemoteCfg.bool("player.ui.showOnResume", false))
        default: return .none
        }
    }
}
