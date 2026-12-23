import Foundation
import SwiftUI
import CryptoKit

/// 2026-12-23 (Owner, Ticket Andy „nur für Kids“): Kinder-Modus pro Gerät, auch ohne Anmeldung – wie Website/Android.
/// Nur Titel bis zur gewählten FSK (max(FSK, Kinder-KI „ka“), Editor-Sperre „nk“, kein Horror, ohne FSK nie),
/// Wünsche/Nachrichten aus, Beenden nur mit 4-stelliger PIN (SHA-256 wie Website: "ff24-kids:" + PIN).
/// Angemeldet: Cookie ff24kids=1 → eigenes Kinder-Profil (Weiterschauen/Angeschaut/Merkliste) auf dem Server.
/// Zustand ohne MainActor (Katalog wird auch außerhalb des Hauptthreads gebaut)
enum KidsCfg {
    static var active = UserDefaults.standard.bool(forKey: "ff24.kids.on") && !(UserDefaults.standard.string(forKey: "ff24.kids.pin") ?? "").isEmpty
    static var max = UserDefaults.standard.object(forKey: "ff24.kids.max") as? Int ?? 6
    static func ok(_ it: Item) -> Bool {
        if it.nk { return false }
        guard let f = Int(it.fsk) else { return false }
        return Swift.max(f, it.ka) <= max && !it.genres.contains("Horror")
    }
}

@MainActor
final class Kids: ObservableObject {
    static let shared = Kids()
    @Published private(set) var on: Bool
    private(set) var max: Int
    private var pin: String
    static var activeNow: Bool { KidsCfg.active }
    static let blocked: Set<String> = ["wuensche", "nachrichten", "iptv"]

    private init() {
        let d = UserDefaults.standard
        pin = d.string(forKey: "ff24.kids.pin") ?? ""
        max = d.object(forKey: "ff24.kids.max") as? Int ?? 6
        on = d.bool(forKey: "ff24.kids.on") && !pin.isEmpty
        KidsCfg.active = on; KidsCfg.max = max
        Kids.syncCookie(on)
    }

    static func hash(_ p: String) -> String {
        SHA256.hash(data: Data(("ff24-kids:" + p).utf8)).map { String(format: "%02x", $0) }.joined()
    }


    static func syncCookie(_ on: Bool) {
        var p: [HTTPCookiePropertyKey: Any] = [.name: "ff24kids", .value: "1", .domain: ".filmfrei24.com", .path: "/", .secure: "TRUE"]
        if on {
            p[.expires] = Date().addingTimeInterval(365 * 86400)
            if let c = HTTPCookie(properties: p) { HTTPCookieStorage.shared.setCookie(c) }
        } else {
            for c in HTTPCookieStorage.shared.cookies ?? [] where c.name == "ff24kids" { HTTPCookieStorage.shared.deleteCookie(c) }
        }
    }

    func enable(max m: Int, pin p: String) {
        max = m; pin = Kids.hash(p); on = true
        let d = UserDefaults.standard
        d.set(true, forKey: "ff24.kids.on"); d.set(m, forKey: "ff24.kids.max"); d.set(pin, forKey: "ff24.kids.pin")
        KidsCfg.active = true; KidsCfg.max = m; Kids.syncCookie(true)
        Store.shared.kidsChanged()
    }

    /// true = PIN richtig, Modus aus
    func disable(pin p: String) -> Bool {
        guard Kids.hash(p) == pin else { return false }
        on = false; pin = ""
        let d = UserDefaults.standard
        d.set(false, forKey: "ff24.kids.on"); d.removeObject(forKey: "ff24.kids.pin")
        KidsCfg.active = false; Kids.syncCookie(false)
        Store.shared.kidsChanged()
        return true
    }
}

/// KIDS-Zeichen neben dem Logo (bunt wie Website)
struct KidsTag: View {
    @ObservedObject private var kids = Kids.shared
    var size: CGFloat = 11
    var body: some View {
        if kids.on {
            Text("KIDS").font(.inter(size, .heavy)).foregroundColor(.white).kerning(0.8).lineLimit(1)
                .padding(.horizontal, 7 * FF.scale).padding(.vertical, 2 * FF.scale)
                .background(RoundedRectangle(cornerRadius: 6).fill(LinearGradient(colors: [Color(hex: 0xF43F5E), Color(hex: 0xF59E0B), Color(hex: 0x22C55E), Color(hex: 0x3B82F6)], startPoint: .leading, endPoint: .trailing)))
        }
    }
}

/// Kinder-Modus einrichten / beenden – Zahlenfeld geht mit Finger und Fernbedienung.
struct KidsView: View {
    @ObservedObject private var kids = Kids.shared
    @EnvironmentObject var router: Router
    @State private var max = 6
    @State private var pin = ""
    @State private var first = ""

    private func done() {
        guard pin.count == 4 else { router.toast = "Bitte 4 Ziffern eingeben"; return }
        if kids.on {
            if !kids.disable(pin: pin) { pin = ""; router.toast = "PIN falsch"; return }
            router.toast = "Kinder-Modus beendet"; router.switchTab("home"); return
        }
        if first.isEmpty { first = pin; pin = ""; return }
        guard pin == first else { first = ""; pin = ""; router.toast = "Die PINs stimmen nicht überein"; return }
        kids.enable(max: max, pin: pin); router.toast = "Kinder-Modus ist an"; router.switchTab("home")
    }
    private func press(_ k: String) {
        switch k {
        case "⌫": if !pin.isEmpty { pin.removeLast() }
        case "OK": done()
        default:
            if pin.count < 4 { pin += k; if pin.count == 4 && !kids.on && first.isEmpty { done() } }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                #if os(iOS)
                SubHead(title: "Kinder-Modus", back: false)
                #else
                Text("Kinder-Modus").font(.inter(28, .bold)).foregroundColor(.white).padding(.bottom, 20)
                #endif
                BoxCard(title: kids.on ? "Kinder-Modus ist an" : "Nur kindgerechte Titel") {
                    Text(kids.on ? "Auf diesem Gerät werden nur Filme und Serien bis FSK \(kids.max) angezeigt. Zum Beenden die PIN eingeben."
                         : "Im Kinder-Modus zeigt FilmFrei24 auf diesem Gerät nur Filme und Serien bis zur gewählten Altersfreigabe. Wünsche und Nachrichten sind ausgeblendet. Angemeldet hat das Kind ein eigenes Weiterschauen und eine eigene Merkliste. Beenden geht nur mit deiner PIN.")
                        .font(.inter(15)).foregroundColor(FF.text2).fixedSize(horizontal: false, vertical: true).padding(.bottom, 14)
                    if !kids.on && first.isEmpty {
                        Text("Altersfreigabe").font(.inter(13, .bold)).foregroundColor(FF.text2).padding(.bottom, 6)
                        HStack(spacing: 10) { ForEach([0, 6, 12], id: \.self) { v in ChipButton(label: "FSK \(v)", on: v == max) { max = v } } }.padding(.bottom, 16)
                    }
                    Text(kids.on ? "PIN eingeben" : first.isEmpty ? "PIN festlegen (4 Ziffern)" : "PIN wiederholen")
                        .font(.inter(16, .semibold)).foregroundColor(.white).padding(.bottom, 10)
                    HStack(spacing: 16 * FF.scale) {
                        ForEach(0..<4, id: \.self) { i in
                            Circle().fill(i < pin.count ? Color.white : Color.clear).overlay(Circle().stroke(FF.text2, lineWidth: 2))
                                .frame(width: 18 * FF.scale, height: 18 * FF.scale)
                        }
                    }.padding(.bottom, 16)
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach([["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["⌫", "0", "OK"]], id: \.self) { row in
                            HStack(spacing: 10) {
                                ForEach(row, id: \.self) { k in GreyButton(label: k, white: k == "OK") { press(k) }.frame(width: 84 * FF.scale) }
                            }
                        }
                    }
                    if kids.on {
                        Text("PIN vergessen? App löschen und neu installieren setzt den Kinder-Modus zurück.")
                            .font(.inter(13)).foregroundColor(FF.text3).padding(.top, 12)
                    }
                }
                .padding(.horizontal, FF.pad)
            }.padding(.bottom, 110)
        }
        .background(FF.bg.ignoresSafeArea())
    }
}
