import SwiftUI
import AVKit
import MediaPlayer

// Eigener Player wie Prime Video (2026-10-23, User-Screenshots) = gleich wie Website (beta/index.php .plr).
// Bild über AVPlayerLayer (Hardware-Dekodierung durch AVFoundation), Steuerung selbst gezeichnet.
// Apple TV: eigenes Fokus-Modell (PF) – OK/Klick drückt immer den markierten Knopf; erscheint
// „Intro überspringen“ oder „Nächste Folge“, bekommt dieser Knopf den Fokus (wie Netflix/Prime).

enum PF { case close, cc, spd, set, rw, play, ff, seek, next, skip, nextGo, restart }

enum PSheet { case none, main, ccau, speed, subs, audio }

/// Eine Zeile im Menü-Blatt; id = Aktion (subs, audio, speed, report, cc:0/1, au:N, sp:X)
struct SItem: Identifiable { let id: String; var icon: String? = nil; let label: String; var value = ""; var chevron = false; var sel = false; var dis = false; var group = 0 }

struct PlayerView: View {
    let req: PlayRequest
    @StateObject private var m = PlayerModel()
    @Environment(\.dismiss) var dismiss
    @State private var report = false
    @State private var fading = false
    /// Owner 2026-12-27: Öffnen genau wie Schließen – aus dem Schwarz weich aufblenden
    @State private var appearing = true

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let p = m.player { VideoSurface(player: p, model: m).ignoresSafeArea() }
            else if let e = m.mpv { MPVSurface(engine: e).ignoresSafeArea() }   // 2026-12-24 libmpv (Variante A)
            #if os(tvOS)
            if m.error == nil && !report { RemoteCatcher(m: m).ignoresSafeArea() }
            #endif
            // 2026-10-22: Oberfläche bleibt im sicheren Bereich (Dynamic Island, Statusleiste, Ecken, TV-Overscan)
            GeometryReader { geo in
                let L = PLayout(w: geo.size.width, h: geo.size.height)
                ZStack {
                    if !m.cue.isEmpty {
                        VStack { Spacer()
                            // v5 Handy (Vorlage IMG_0706): weiße Schrift mit Schatten, kein schwarzer Kasten
                            let v5 = RemoteCfg.bool("ui.v5", true) && !L.tv
                            Text(m.cue).font(pf(L.cueFont, .medium)).foregroundColor(.white).multilineTextAlignment(.center)
                                .shadow(color: .black.opacity(v5 ? 0.95 : 0), radius: 2, y: 1).shadow(color: .black.opacity(v5 ? 0.7 : 0), radius: 6)
                                .padding(.horizontal, 10).padding(.vertical, 4).background(Color.black.opacity(v5 ? 0 : 0.6))
                                .padding(.bottom, (m.visible && !v5) ? max(L.cueUp, L.cueBottom) : L.cueBottom)   // v5: UT bleiben unten (Vorlage), auch wenn die Steuerung kommt
                        }.frame(maxWidth: .infinity).allowsHitTesting(false)
                    }
                    #if os(tvOS) && FF24NEU
                    NeuPlayerOverlay(m: m, onReport: { m.pauseNow(); report = true })
                    #elseif os(iOS)
                    // 2026-12-26 Owner: Handy-Player v5 (Vorlage); iPad/alt per app-config ui.v5 = false
                    if RemoteCfg.bool("ui.v5", true) && !L.tv { PlayerOverlay5(m: m) } else { PlayerOverlay(m: m, L: L, onReport: { m.pauseNow(); report = true }) }
                    #else
                    // 2026-12-27 Owner: Apple TV im neuen Look bekommt den neuen Player (wie iPhone, ohne Sperren)
                    if TV6.on { PlayerOverlay6TV(m: m).ignoresSafeArea() } else if TV5.on { PlayerOverlay5TV(m: m, L: L) } else { PlayerOverlay(m: m, L: L, onReport: { m.pauseNow(); report = true }) }
                    #endif
                    if let e = m.error {
                        VStack(spacing: 16) {
                            Text("Wiedergabe nicht möglich").font(pf(L.tv ? 36 : 22, .bold)).foregroundColor(.white)
                            Text(e).font(pf(L.tv ? 26 : 15)).foregroundColor(Color(hex: 0xCFD3D8)).multilineTextAlignment(.center).frame(maxWidth: min(L.tv ? 900 : 520, L.w - 32))
                            HStack(spacing: 10) {
                                GreyButton(label: "Problem melden") { report = true }
                                GreyButton(label: "Schließen", white: true) { close() }
                            }
                        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black.opacity(0.9).ignoresSafeArea())
                    }
                }
            }
        }
        #if os(iOS)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        #endif
        #if os(tvOS)
        // 2026-10-23 User: Zurück im Menü sprang zur Detailseite → Menü-Taste immer über das eigene Modell
        .onExitCommand { if !report { m.press(.back, repeatCount: 0) } }
        #endif
        .task { m.onClose = { close() }; m.onReportFromRemote = { report = true }; await m.start(req) }
        .onAppear {
            Orientation.landscape(true, animated: false); StatusBar.hidden(true)
            withAnimation(.easeOut(duration: 0.35).delay(0.2)) { appearing = false }
        }
        .onDisappear { m.stop(); Orientation.landscape(false, animated: false); StatusBar.hidden(false) }
        // Schließen: erst Bild sanft schwarz, dann (unsichtbar) zurück hochkant – siehe Router.closePlayer
        .overlay(Color.black.ignoresSafeArea().opacity(fading || appearing ? 1 : 0).allowsHitTesting(fading))
        .sheet(isPresented: $report) {
            ReportSheet(title: (m.info?.title ?? "") + ((m.info?.sub).map { " – \($0)" } ?? ""), url: reportURL, pos: m.currentSeconds)
        }
    }

    var reportURL: String {
        guard let i = m.info else { return BASE }
        return i.type == "s" ? "\(BASE)/player/?type=series&s=\(i.id)&season=\(i.season ?? 1)&ep=\(i.ep ?? 1)" : "\(BASE)/player/?s=\(i.id)"
    }

    func close() {
        guard !fading else { return }
        #if os(iOS)
        if UIDevice.current.userInterfaceIdiom == .phone {
            withAnimation(.easeIn(duration: 0.2)) { fading = true }
            m.pauseNow()
            mainAfter(0.2) { m.stop(); if let r = Router.current { r.closePlayer() } else { dismiss() } }
            return
        }
        #endif
        m.stop(); if let r = Router.current { r.closePlayer() } else { dismiss() }
    }
}

/// iPhone: Player quer wie Netflix/Prime, beim Schließen zurück hochkant.
enum Orientation {
    /// `animated: false` (2026-12-26 Owner „Scheiß Drehanimation beim Schließen“): Drehen ohne UIKit-Drehanimation,
    /// passiert ohnehin hinter der Schwarzblende.
    static func landscape(_ on: Bool, animated: Bool = true) {
        #if os(iOS)
        guard UIDevice.current.userInterfaceIdiom == .phone,
              let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene
                ?? UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        // 2026-10-22: requestGeometryUpdate allein drehte oft nicht (iPhone blieb hochkant) → Ausrichtung über AppDelegate sperren
        // 2026-12-26 Owner: außerhalb des Players immer hochkant (nicht .allButUpsideDown – App blieb sonst quer hängen)
        AppDelegate.orientationLock = on ? .landscape : .portrait
        if !animated {
            UIView.setAnimationsEnabled(false)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { UIView.setAnimationsEnabled(true) }
        }
        for w in scene.windows {
            var vc = w.rootViewController
            while let c = vc {
                c.setNeedsUpdateOfSupportedInterfaceOrientations()
                vc = c.presentedViewController
            }
        }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: on ? .landscape : .portrait)) { _ in }
        #endif
    }
}

/// UIViewControllerBasedStatusBarAppearance = false (project.yml) → .statusBarHidden() von SwiftUI greift nicht,
/// deshalb Statusleiste (Uhr/Akku) im Player direkt über UIApplication ausblenden.
enum StatusBar {
    static func hidden(_ on: Bool) {
        #if os(iOS)
        let app = UIApplication.shared
        if app.responds(to: Selector(("setStatusBarHidden:"))) { app.setValue(on, forKey: "statusBarHidden") }
        #endif
    }
}

/// Schrift im Player: Apple TV in echten Punkten der 1920er-Fläche (.tv rechnet FF.scale heraus), sonst wie App.
func pf(_ size: CGFloat, _ w: Font.Weight = .regular) -> Font {
    let k = PLayout.cfgK
    #if os(tvOS)
    return .tv(size * k, w)
    #else
    return .inter(size * k, w)
    #endif
}

/// Maße nach echter Bildschirmgröße; Handy = kleinere Maße, nichts außerhalb des sicheren Bereichs.
/// 2026-10-23 User „nur 100 %, nie 150 %“: Apple TV rechnet in echten Punkten (1920 breit) wie Website am PC
/// und die Samsung/LG-App – vorher alles × 1,9. Größenfaktor zusätzlich vom Server (app-config.json player.scale.*).
struct PLayout {
    let w: CGFloat, h: CGFloat
    #if os(tvOS)
    let tv = true
    static var cfgK: CGFloat { CGFloat(min(2, max(0.5, RemoteCfg.num("player.scale.tv", 1)))) }
    #else
    let tv = false
    static var cfgK: CGFloat { CGFloat(min(2, max(0.5, RemoteCfg.num(UIDevice.current.userInterfaceIdiom == .pad ? "player.scale.tablet" : "player.scale.phone", 1)))) }
    #endif
    /// Faktor für Maße (Schriften über pf)
    var k: CGFloat { PLayout.cfgK }
    var portrait: Bool { h > w }
    /// Handy (quer oder hochkant)
    var phone: Bool { !tv && min(w, h) < 500 }
    var edge: CGFloat { tv ? 0 : (phone ? 16 : max(28, w * 0.045)) }
    /// 2026-12-31 Owner: Untertitel am TV nie unten abschneiden (2. Zeile fehlte, Overscan) – Abstand zum Bildende,
    /// per Server änderbar (app-config player.cueBottomTV, Standard 90 pt). Server-Notlösung für Build ≤ 43: vtt-pos.php
    var cueBottom: CGFloat { tv ? CGFloat(RemoteCfg.num("player.cueBottomTV", 90)) : edge }
    var topBtn: CGFloat { (tv ? 64 : (phone ? 44 : 48)) * k }
    var topIcon: CGFloat { (tv ? 34 : (phone ? 24 : 26)) * k }
    var topGap: CGFloat { tv ? 20 * k : (phone ? min(14, w * 0.02) : 18 * k) }
    var spdFont: CGFloat { tv ? 28 : (phone ? 21 : 23) }
    var titleFont: CGFloat { phone ? 15 : 17 }
    var playSize: CGFloat { (tv ? 120 : (phone ? 64 : 84)) * k }
    var seekSize: CGFloat { (phone ? 40 : 46) * k }
    var midGap: CGFloat { phone ? min(56, w * 0.09) : 96 * k }
    var timeFont: CGFloat { tv ? 24 : (phone ? 13 : 15) }
    var btnFont: CGFloat { tv ? 26 : (phone ? 15 : 16) }
    var btnH: CGFloat { (tv ? 64 : (phone ? 42 : 48)) * k }
    var btnIcon: CGFloat { (tv ? 26 : 18) * k }
    var cueFont: CGFloat { tv ? 40 : (phone ? 17 : 22) }
    var cueUp: CGFloat { (tv ? 170 : (portrait ? 130 : (phone ? 104 : 130))) * k }
    /// Abstand der unteren Zeile (Pille / Intro-Knopf) vom Rand
    var bottomPad: CGFloat { tv ? 0 : (phone ? 6 : 16) }
    /// Fernseher: „Intro überspringen“/„Nächste Folge“ sitzen über Leiste + Zeiten (keine eigene Zeile → Leiste tiefer)
    var overBar: CGFloat { tv ? (30 + 36 + 28) * k : bottomPad }
    var fskFont: CGFloat { tv ? 30 : (phone ? 16 : 20) }
    var fskTFont: CGFloat { tv ? 24 : (phone ? 14 : 17) }
    // Leiste
    var barBox: CGFloat { (tv ? 30 : 24) * k }
    var bar: CGFloat { (tv ? 6 : 5) * k }
    var barBig: CGFloat { (tv ? 10 : 8) * k }
    var knob: CGFloat { (tv ? 18 : 14) * k }
    var knobBig: CGFloat { (tv ? 28 : 18) * k }
    // Menü-Blatt
    var sheetW: CGFloat { (tv ? 760 : 560) * k }
    var rowFont: CGFloat { tv ? 28 : (phone ? 17 : 19) }
    var rowH: CGFloat { (tv ? 72 : 50) * k }
    var headFont: CGFloat { tv ? 32 : (phone ? 20 : 24) }
    var tile: CGFloat { (tv ? 124 : 112) * k }
}

let SPEEDS: [Float] = [0.75, 1, 1.25, 1.5, 2]
func spdTxt(_ r: Float) -> String { r == 1 ? "1x" : (r == r.rounded() ? String(format: "%.0fx", r) : String(format: "%gx", r).replacingOccurrences(of: ".", with: ",")) }

// MARK: - Oberfläche (wie Prime Video, User-Screenshots 2026-10-23; gleich wie Website beta/index.php .plr)

private extension View {
    /// Antippen nur auf iPhone/iPad – auf Apple TV gibt es nur die Fernbedienung (sonst stiehlt SwiftUI den Fokus).
    @ViewBuilder func tap(_ a: @escaping () -> Void) -> some View {
        #if os(tvOS)
        self
        #else
        self.contentShape(Rectangle()).onTapGesture(perform: a)
        #endif
    }
}

struct PlayerOverlay: View {
    @ObservedObject var m: PlayerModel
    let L: PLayout
    let onReport: () -> Void
    @State private var logoFailed = ""
    private var k: CGFloat { L.k }
    private var key: Bool { m.keyMode }

    var body: some View {
        ZStack {
            // Prime: Tippen blendet nur die Leiste ein/aus; Doppeltipp links/rechts = 10 s (iPhone/iPad)
            #if os(iOS)
            Color.clear.contentShape(Rectangle()).ignoresSafeArea()
                .gesture(SpatialTapGesture(count: 2).onEnded { v in m.touched(); m.seekBy(v.location.x < L.w / 2 ? -10 : 10) }
                    .exclusively(before: TapGesture().onEnded { m.tapScreen() }))
            #endif

            // Pause-Infos (nur wenn Steuerung weg ist, nie über den Knöpfen)
            if m.pausedLong && !m.visible, let i = m.info { pauseInfo(i).transition(.opacity) }

            controls.opacity(m.visible ? 1 : 0).allowsHitTesting(m.visible)

            if m.loading && m.error == nil {
                ProgressView().tint(.white).scaleEffect(1.6 * k).allowsHitTesting(false)
            }

            // Nächste Folge / Intro überspringen: in der Pillen-Zeile unten rechts, auch bei ausgeblendeter Steuerung
            VStack { Spacer(); HStack { Spacer()
                if m.showNext && m.info?.next != nil { nextButton }
                else if m.showSkip { skipButton }
                else if L.tv, m.visible, let n = m.info?.next { nextPill(n) }
            } }
            .padding(.trailing, L.edge).padding(.bottom, L.overBar)

            if m.rating, let i = m.info, !i.fskR.isEmpty { ratingView(i).transition(.opacity) }

            if m.sheet != .none { PlayerSheet(m: m, L: L).transition(.opacity) }
        }
        .animation(.easeInOut(duration: 0.25), value: m.visible)
        .animation(.easeInOut(duration: 0.4), value: m.pausedLong)
        .animation(.easeInOut(duration: 0.5), value: m.rating)
        .animation(.easeOut(duration: 0.2), value: m.sheet)
    }

    func pauseInfo(_ i: PlayInfo) -> some View {
        let maxW = min((L.tv ? 900 : 520) * k, L.w * (L.portrait ? 0.92 : 0.55))
        return ZStack(alignment: .bottomLeading) {
            // 2026-10-23 User: Pause-Text zu ausgegraut → leichterer Verlauf, Text weiß mit Schatten
            LinearGradient(stops: [.init(color: .black.opacity(0.7), location: 0), .init(color: .black.opacity(0.2), location: 0.55), .init(color: .clear, location: 1)],
                           startPoint: L.portrait ? .bottom : .leading, endPoint: L.portrait ? .top : .trailing).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                if !i.logo.isEmpty {
                    Img(url: i.logo, mode: .fit, align: .bottomLeading).frame(width: min((L.tv ? 520 : 360) * k, maxW), height: (L.tv ? 170 : (L.phone ? 90 : 140)) * k).padding(.bottom, (L.tv ? 22 : 14) * k)
                } else {
                    Text(i.title).font(pf(L.tv ? 54 : (L.phone ? 26 : 34), .heavy)).foregroundColor(.white).lineLimit(2).minimumScaleFactor(0.7).padding(.bottom, 10 * k)
                }
                if i.type == "s" { Text(i.sub).font(pf(L.tv ? 28 : (L.phone ? 15 : 18), .bold)).foregroundColor(.white).lineLimit(1).padding(.bottom, 8 * k) }
                if !i.desc.isEmpty {
                    Text(i.desc).font(pf(L.tv ? 26 : (L.phone ? 14 : 16))).foregroundColor(.white).lineLimit(L.phone ? 3 : 4).lineSpacing(L.tv ? 8 : 4)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }.frame(maxWidth: maxW, alignment: .leading).shadow(color: .black.opacity(0.7), radius: 6, y: 1)
                .padding(.leading, L.tv ? 0 : L.edge + 12).padding(.bottom, L.tv ? 40 * k : L.edge + 24)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).allowsHitTesting(false)
    }

    /// Altersfreigabe beim Start (Prime: Kasten oben links + Hinweise), Steuerung so lange aus
    func ratingView(_ i: PlayInfo) -> some View {
        let box = Text("ALTERSFREIGABE " + i.fskR).font(pf(L.fskFont, .semibold)).lineLimit(1).fixedSize()
            .padding(.horizontal, (L.tv ? 20 : (L.phone ? 10 : 14)) * k).padding(.vertical, (L.tv ? 12 : (L.phone ? 6 : 9)) * k)
            .background(RoundedRectangle(cornerRadius: 12 * k).fill(Color.black.opacity(0.35)))
            .overlay(RoundedRectangle(cornerRadius: 12 * k).stroke(Color.white.opacity(0.55), lineWidth: (L.tv ? 3 : 2) * k))
        let note = Text(i.fskD).font(pf(L.fskTFont, .medium)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            .shadow(color: .black.opacity(0.8), radius: 3)
        return VStack(alignment: .leading, spacing: 0) {
            Group {
                if L.portrait {
                    VStack(alignment: .leading, spacing: 10 * k) { box; if !i.fskD.isEmpty { note } }
                } else {
                    HStack(spacing: (L.phone ? 14 : 24) * k) { box; if !i.fskD.isEmpty { note.frame(maxWidth: 720 * k, alignment: .leading) } }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Spacer()
        }.foregroundColor(.white).padding(.horizontal, L.edge).padding(.top, m.visible ? L.topBtn + (L.tv ? 30 : 18) : (L.tv ? 0 : 10)).allowsHitTesting(false)  // TV: nicht über Zurück/Titel
    }

    // ── Steuerung ──
    var controls: some View {
        ZStack {
            LinearGradient(stops: [.init(color: .black.opacity(0.7), location: 0), .init(color: .black.opacity(0.35), location: 0.22),
                                   .init(color: .black.opacity(0.3), location: 0.6), .init(color: .black.opacity(0.75), location: 1)],
                           startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false)

            // oben: ✕ links, rechts (AirPlay) · Untertitel · 1x · Zahnrad; darunter Logo bzw. Titel
            VStack(alignment: .leading, spacing: 0) {
                topBar
                Spacer()
            }.padding(.horizontal, L.edge).padding(.top, L.tv ? 0 : (L.phone ? 4 : 12))

            // Mitte: 10 zurück · Play im dunklen Kreis · 10 vor; Fernseher nur Play/Pause (Spulen per Fernbedienung)
            HStack(spacing: L.midGap) {
                if !L.tv { midBtn(.rw) { WebIcon.rw.frame(width: L.seekSize, height: L.seekSize) } action: { m.seekBy(-10) } }
                midBtn(.play, circle: L.playSize) {
                    Group { if m.loading { Color.clear } else if m.playing { WebIcon.pause } else { WebIcon.play } }
                        .frame(width: L.playSize * 0.44, height: L.playSize * 0.44)
                } action: { m.toggle() }
                if !L.tv { midBtn(.ff) { WebIcon.ff.frame(width: L.seekSize, height: L.seekSize) } action: { m.seekBy(10) } }
            }

            // unten: dünne Leiste, Zeiten darunter, Pille rechts
            VStack(spacing: 0) {
                Spacer()
                let shown = m.scrub ?? m.pos
                SeekBar(m: m, shown: shown, L: L)
                HStack {
                    Text(ptime(shown)).monospacedDigit().lineLimit(1).fixedSize()
                    Spacer()
                    Text("-" + ptime(max(0, m.dur - shown))).monospacedDigit().lineLimit(1).fixedSize()
                }.font(pf(L.timeFont, .medium)).padding(.top, (L.tv ? 6 : 2) * k)
                if !L.tv {
                    HStack { Spacer()
                        if let n = m.info?.next, !m.showNext, !m.showSkip { nextPill(n) }
                    }.frame(height: L.btnH).padding(.top, 6 * k)
                }
            }.foregroundColor(.white)
                .padding(.horizontal, L.edge).padding(.bottom, L.bottomPad)
        }
    }

    var topBar: some View {
        HStack(spacing: L.topGap) {
            // 2026-12-24 Owner: wie Android TV – oben links Zurück (Fernseher) bzw. ✕ (iPhone/iPad), daneben der Titel
            if L.tv {
                topBtn(.close, "Zurück") { Image(systemName: "chevron.left").font(.system(size: L.topIcon * 0.8, weight: .semibold)) } action: { m.onClose?() }
                    .padding(.leading, -10 * k)
                if let i = m.info {
                    Text(i.title + (i.type == "s" && !i.sub.isEmpty ? " · " + i.sub : "")).font(pf(30, .semibold)).foregroundColor(.white)
                        .lineLimit(1).truncationMode(.tail).padding(.leading, 6).allowsHitTesting(false)
                }
            } else {
                topBtn(.close, "Schließen") { WebIcon.x.frame(width: L.topIcon, height: L.topIcon) } action: { m.onClose?() }
                    .padding(.leading, -10 * k)
            }
            // 2026-10-23 User: Logo oben weg (Pause zeigt Logo + Text); iPhone/iPad nur kurze Titelzeile, Fernseher nichts
            if !L.tv, RemoteCfg.bool("player.titlePhone", true), let i = m.info {
                Text(i.title + (i.type == "s" && !i.sub.isEmpty ? " · " + i.sub : "")).font(pf(L.titleFont, .semibold)).foregroundColor(.white)
                    .lineLimit(1).truncationMode(.tail).padding(.leading, 6).allowsHitTesting(false)
            }
            Spacer(minLength: 0)
            #if os(iOS)
            AirPlayButton().frame(width: L.topBtn, height: L.topBtn)
            #endif
            if m.showCcBtn { topBtn(.cc, "Untertitel und Audio") {
                Image(systemName: m.ccOn && m.hasCc ? "text.bubble.fill" : "text.bubble").font(.system(size: L.topIcon * 0.92, weight: .regular))
            } action: { m.openSheet(.ccau) } }
            topBtn(.spd, "Geschwindigkeit", wide: true) { Text(spdTxt(m.speed)).font(pf(L.spdFont)).lineLimit(1).fixedSize() } action: { m.openSheet(.speed) }
            topBtn(.set, "Einstellungen") { Image(systemName: "gearshape.fill").font(.system(size: L.topIcon * 0.95)) } action: { m.openSheet(.main) }
                .padding(.trailing, -10 * k)
        }.frame(height: L.topBtn)
    }

    /// Dunkle Pille unten rechts (wie Prime „X-Ray“): hier „Nächste Folge“.
    func nextPill(_ n: (season: Int, ep: Int, title: String, thumb: String)) -> some View {
        let f = key && m.focus == .next
        return HStack(spacing: 8 * k) {
            Text(m.nextLabel).font(pf(L.btnFont, .semibold)).lineLimit(1).fixedSize()
            WebIcon.next.frame(width: L.btnIcon, height: L.btnIcon)
        }.foregroundColor(f ? FF.dark : .white)
            .padding(.horizontal, (L.tv ? 30 : (L.phone ? 18 : 24)) * k).frame(height: L.btnH)
            .background(Capsule().fill(f ? Color.white : Color(hex: 0x34363B, alpha: 0.92)))
            .scaleEffect(f ? 1.06 : 1).tap { m.playNext() }.accessibilityLabel("Nächste Folge S\(n.season) F\(n.ep)")
    }

    /// Knöpfe oben ohne Kreis; Fokus = weißer Kreis/Pille.
    func topBtn<I: View>(_ f: PF, _ label: String, wide: Bool = false, @ViewBuilder icon: () -> I, action: @escaping () -> Void) -> some View {
        let on = key && m.focus == f
        return icon()
            .foregroundColor(on ? FF.dark : .white)
            .padding(.horizontal, wide ? 8 * k : 0)
            .frame(minWidth: L.topBtn, minHeight: L.topBtn, maxHeight: L.topBtn)
            .background(Capsule().fill(on ? Color.white : Color.clear))
            .scaleEffect(on ? 1.08 : 1).animation(.easeOut(duration: 0.15), value: on)
            .tap(action).accessibilityLabel(label)
    }

    /// Mitte: Play im dunklen Kreis (Prime), 10-s-Knöpfe frei; Fokus = weißer Rand + größer.
    func midBtn<I: View>(_ f: PF, circle: CGFloat? = nil, @ViewBuilder icon: () -> I, action: @escaping () -> Void) -> some View {
        let on = key && m.focus == f
        return Group {
            if let c = circle {
                icon().frame(width: c, height: c).background(Circle().fill(Color(hex: on ? 0x3A3D43 : 0x26282D, alpha: on ? 0.95 : 0.82)))
            } else {
                icon().padding(8 * k).background(Circle().fill(Color.white.opacity(on ? 0.2 : 0)))
            }
        }.foregroundColor(.white)
            .overlay(Circle().stroke(Color.white, lineWidth: on ? 3 * k : 0))
            .scaleEffect(on ? 1.12 : 1).animation(.easeOut(duration: 0.15), value: on)
            .tap(action)
    }

    /// Weiße Pille unten rechts (Intro/Rückblick überspringen, Nächste Folge) – Text nie umbrechen.
    func whiteButton(_ label: String, icon: some View, focused: Bool, progress: Double?, action: @escaping () -> Void) -> some View {
        HStack(spacing: 10 * k) {
            Text(label).font(pf(L.btnFont, .bold)).lineLimit(1).fixedSize()
            icon.frame(width: L.btnIcon, height: L.btnIcon)
        }.foregroundColor(Color(hex: 0x0F1114)).padding(.horizontal, (L.tv ? 30 : 22) * k).frame(height: L.btnH)
            .background(
                ZStack(alignment: .leading) {
                    Color(hex: 0xF0F1F3).opacity(focused ? 1 : 0.95)
                    if let p = progress { GeometryReader { g in Color(hex: 0xCFD6DE).frame(width: g.size.width * p) }.animation(.linear(duration: 1), value: p) }
                }.clipShape(Capsule())
            )
            .overlay(Capsule().stroke(FF.blue, lineWidth: focused && key ? 3 * k : 0))
            .shadow(color: .black.opacity(0.45), radius: 12 * k, y: 6 * k)
            .scaleEffect(focused && key ? 1.07 : 1).animation(.easeOut(duration: 0.15), value: focused)
            .fixedSize()
            .tap(action)
    }

    var skipButton: some View {
        whiteButton(m.skipLabel, icon: WebIcon.skip, focused: m.focus == .skip && (key || !m.visible), progress: nil) { m.skipIntro() }
    }

    /// 2026-10-22 User: nur Knopf „Nächste Folge“, ohne Infos/Bild zur Folge; Countdown am Ende als Füllung.
    var nextButton: some View {
        let n = Double(m.autoNextSeconds)
        let label = m.countdown >= 0 ? "\(m.nextLabel) in \(m.countdown)" : m.nextLabel
        let prog: Double? = m.countdown >= 0 ? (n - Double(m.countdown)) / n : nil
        return whiteButton(label, icon: WebIcon.next, focused: m.focus == .nextGo && (key || !m.visible), progress: prog) { m.playNext() }
    }
}

/// Menü als Blatt von unten (Prime): Griff, Titel, graue Gruppen; Geschwindigkeit als 5 Kacheln.
/// Apple TV: Fokus über m.sheetFocus (Fernbedienung in PlayerModel.press), iPhone/iPad: Antippen.
struct PlayerSheet: View {
    @ObservedObject var m: PlayerModel
    let L: PLayout
    private var k: CGFloat { L.k }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.62).ignoresSafeArea().tap { m.closeSheet() }
            VStack(spacing: 0) {
                Capsule().fill(Color(hex: 0x55585E)).frame(width: 44 * k, height: 5 * k).padding(.top, 12 * k).padding(.bottom, 14 * k).tap { m.closeSheet() }
                #if os(tvOS)
                content
                #else
                ViewThatFits(in: .vertical) {
                    content
                    ScrollView(showsIndicators: false) { content }
                }
                #endif
            }
            .padding(.horizontal, 16 * k)
            .frame(maxWidth: min(L.sheetW, L.w))
            .background(RoundedRectangle(cornerRadius: 26 * k).fill(Color(hex: 0x1B1C20)).padding(.bottom, -60 * k).ignoresSafeArea(edges: .bottom))
            .frame(maxHeight: L.h - 24 * k, alignment: .bottom)
        }.foregroundColor(.white)
    }

    @ViewBuilder var content: some View {
        let items = m.sheetItems()
        VStack(spacing: 0) {
            if let t = m.sheetTitle {
                ZStack {
                    Text(t).font(pf(L.headFont, .heavy)).lineLimit(1).padding(.horizontal, 44 * k)
                    if m.sheetBack {
                        HStack {
                            Image(systemName: "chevron.left").font(.system(size: 20 * k, weight: .semibold)).frame(width: 40 * k, height: 40 * k)
                                .tap { m.openSheet(.main) }
                            Spacer()
                        }
                    }
                }.padding(.top, 2 * k).padding(.bottom, 18 * k)
            }
            if m.sheet == .speed {
                HStack(spacing: 16 * k) {
                    ForEach(Array(items.enumerated()), id: \.1.id) { n, it in tile(it, focused: m.keyMode && m.sheetFocus == n) }
                }.padding(.top, 6 * k).padding(.bottom, 22 * k)
            } else {
                let groups = Array(Set(items.map(\.group))).sorted()
                ForEach(groups, id: \.self) { g in
                    VStack(alignment: .leading, spacing: 0) {
                        if let lbl = m.sheetGroupLabels[g] {
                            Text(lbl.uppercased()).font(pf(L.tv ? 18 : 12, .semibold)).foregroundColor(Color(hex: 0x9A9EA5)).padding(.leading, 20 * k).padding(.top, 8 * k).padding(.bottom, 2 * k)
                        }
                        ForEach(Array(items.enumerated()).filter { $0.1.group == g }, id: \.1.id) { n, it in row(it, focused: m.keyMode && m.sheetFocus == n) }
                    }.padding(.vertical, 6 * k).frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 16 * k).fill(Color(hex: 0x33353B))).padding(.bottom, 14 * k)
                }
            }
        }.padding(.bottom, 8 * k)
    }

    func row(_ it: SItem, focused f: Bool) -> some View {
        let fs: CGFloat = L.rowFont
        return HStack(spacing: 16 * k) {
            if let ic = it.icon { Image(systemName: ic).font(.system(size: (L.tv ? 28 : 22) * k)).frame(width: (L.tv ? 38 : 30) * k) }
            Text(it.label).font(pf(fs)).lineLimit(1).opacity(it.dis ? 0.6 : 1)
            Spacer(minLength: 8 * k)
            if !it.value.isEmpty { Text(it.value).font(pf(fs * 0.95)).foregroundColor(f ? Color(hex: 0x4A4E55) : Color(hex: 0xA3A7AD)).lineLimit(1).fixedSize() }
            if it.chevron { Image(systemName: "chevron.right").font(.system(size: 17 * k, weight: .semibold)) }
            else if it.sel { Image(systemName: "checkmark").font(.system(size: 17 * k, weight: .semibold)) }
        }.foregroundColor(f ? FF.dark : .white)
            .padding(.horizontal, 14 * k).frame(minHeight: L.rowH)
            .background(RoundedRectangle(cornerRadius: 12 * k).fill(f ? Color.white : Color.clear))
            .padding(.horizontal, 6 * k)
            .tap { if !it.dis { m.sheetAct(it.id) } }
    }

    /// Kachelbreite: 5 Kacheln + 4 Abstände passen ins Blatt
    private var tileW: CGFloat { min(L.tile, (min(L.sheetW, L.w) - 32 * k - 4 * 16 * k) / 5) }

    /// 2026-10-23 User: Kacheln schöner, Umrandung zu klein → gewählt = dicker weißer Rand, Fokus = weiß + größer
    func tile(_ it: SItem, focused f: Bool) -> some View {
        let fs: CGFloat = L.rowFont
        return VStack(spacing: 4 * k) {
            Text(it.label).font(pf(fs * 1.1, .bold)).lineLimit(1).fixedSize()
            if it.label == "1x" { Text("Normal").font(pf(fs * 0.75)).opacity(0.85).lineLimit(1).fixedSize() }
        }.foregroundColor(f ? FF.dark : .white)
            .frame(width: tileW, height: tileW)
            .background(RoundedRectangle(cornerRadius: 16 * k).fill(f ? Color.white : Color(hex: it.sel ? 0x45484F : 0x2C2E33)))
            .overlay(RoundedRectangle(cornerRadius: 16 * k).stroke(f || it.sel ? Color.white.opacity(f ? 1 : 0.9) : Color.white.opacity(0.12), lineWidth: (L.tv ? 4 : 3) * k))
            .scaleEffect(f ? 1.1 : 1).animation(.easeOut(duration: 0.15), value: f)
            .tap { m.sheetAct(it.id) }
    }
}

/// Zeiten wie Prime: 00:07 / 01:50:37
func ptime(_ t: Double) -> String {
    let s = Int(max(0, t.isFinite ? t : 0))
    return s >= 3600 ? String(format: "%02d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60) : String(format: "%02d:%02d", s / 60, s % 60)
}

/// .seek: dünne Spur (5) + weißer Punkt; Fokus/Ziehen größer + Zeit-Blase.
struct SeekBar: View {
    @ObservedObject var m: PlayerModel
    let shown: Double
    let L: PLayout
    @State private var drag = false
    private var k: CGFloat { L.k }

    var body: some View {
        GeometryReader { g in
            let big = drag || (m.keyMode && m.focus == .seek)
            let d = max(m.dur, 1)
            let x = g.size.width * CGFloat(min(1, max(0, shown / d)))
            let th = big ? L.barBig : L.bar, kn = big ? L.knobBig : L.knob
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.28)).frame(height: th)
                Capsule().fill(Color.white.opacity(0.22)).frame(width: g.size.width * CGFloat(min(1, m.buffered / d)), height: th)
                Capsule().fill(Color.white).frame(width: x, height: th)
                Circle().fill(Color.white).frame(width: kn, height: kn).shadow(color: .black.opacity(0.5), radius: 2).offset(x: x - kn / 2)
                if big && m.scrub != nil {
                    Text(ptime(shown)).font(pf(L.tv ? 24 : 14, .semibold)).foregroundColor(.white).monospacedDigit()
                        .padding(.horizontal, 9 * k).padding(.vertical, 5 * k)
                        .background(RoundedRectangle(cornerRadius: 6 * k).fill(Color(hex: 0x19191F, alpha: 0.96)))
                        .fixedSize().position(x: min(max(x, (L.tv ? 70 : 40) * k), g.size.width - (L.tv ? 70 : 40) * k), y: (L.tv ? -36 : -20) * k)
                }
            }.frame(height: g.size.height)
            #if os(iOS)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in drag = true; m.touched(); m.scrub = Double(min(max(0, v.location.x / g.size.width), 1)) * d }
                .onEnded { _ in drag = false; if let s = m.scrub { m.seekTo(s) } })
            #endif
        }.frame(height: L.barBox)
    }
}

// MARK: - Website-Icons (gleiche SVG-Pfade, 24er bzw. 48er Raster)

enum WebIcon {
    static var play: some View { Glyph(grid: 24, fill: true) { p in
        p.move(to: .init(x: 7, y: 4.8)); p.addLine(to: .init(x: 19.5, y: 12)); p.addLine(to: .init(x: 7, y: 19.2)); p.closeSubpath()
    }.overlay(Glyph(grid: 24, fill: false, width: 1.6) { p in
        p.move(to: .init(x: 7.8, y: 5.6)); p.addLine(to: .init(x: 18.7, y: 12)); p.addLine(to: .init(x: 7.8, y: 18.4)); p.closeSubpath()
    }) }
    static var pause: some View { Glyph(grid: 24, fill: true) { p in
        p.addRoundedRect(in: CGRect(x: 6, y: 4.5, width: 4, height: 15), cornerSize: CGSize(width: 1, height: 1))
        p.addRoundedRect(in: CGRect(x: 14, y: 4.5, width: 4, height: 15), cornerSize: CGSize(width: 1, height: 1))
    } }
    static func seek(back: Bool) -> some View {
        ZStack {
            Glyph(grid: 48, fill: false, width: 2.4) { p in
                if back {
                    p.addArc(center: .init(x: 24, y: 24), radius: 13, startAngle: .degrees(180), endAngle: .degrees(225), clockwise: true)
                    p.move(to: .init(x: 11, y: 9)); p.addLine(to: .init(x: 11, y: 15.5)); p.addLine(to: .init(x: 17.5, y: 15.5))
                } else {
                    p.addArc(center: .init(x: 24, y: 24), radius: 13, startAngle: .degrees(0), endAngle: .degrees(315), clockwise: false)
                    p.move(to: .init(x: 37, y: 9)); p.addLine(to: .init(x: 37, y: 15.5)); p.addLine(to: .init(x: 30.5, y: 15.5))
                }
            }
            GeometryReader { g in
                Text("10").font(.system(size: g.size.width * 12.5 / 48, weight: .bold)).foregroundColor(.white)
                    .position(x: g.size.width * (back ? 24.5 : 23.5) / 48, y: g.size.height * 24.6 / 48)
            }
        }
    }
    static var rw: some View { seek(back: true) }
    static var ff: some View { seek(back: false) }
    static var x: some View { Glyph(grid: 24, fill: false, width: 2.2) { p in
        p.move(to: .init(x: 6, y: 6)); p.addLine(to: .init(x: 18, y: 18)); p.move(to: .init(x: 18, y: 6)); p.addLine(to: .init(x: 6, y: 18))
    } }
    static var flag: some View { Glyph(grid: 24, fill: false, width: 1.9) { p in
        p.move(to: .init(x: 5, y: 21)); p.addLine(to: .init(x: 5, y: 4))
        p.move(to: .init(x: 5, y: 4)); p.addLines([.init(x: 16, y: 4), .init(x: 14.5, y: 8), .init(x: 16, y: 12), .init(x: 5, y: 12)])
    } }
    static var cc: some View { Glyph(grid: 24, fill: false, width: 1.9) { p in
        p.addLines([.init(x: 4, y: 5), .init(x: 20, y: 5), .init(x: 21, y: 6), .init(x: 21, y: 16), .init(x: 20, y: 17), .init(x: 11, y: 17),
                    .init(x: 6.5, y: 20.5), .init(x: 6.5, y: 17), .init(x: 4, y: 17), .init(x: 3, y: 16), .init(x: 3, y: 6)]); p.closeSubpath()
        p.move(to: .init(x: 7, y: 10)); p.addLine(to: .init(x: 11, y: 10)); p.move(to: .init(x: 13, y: 10)); p.addLine(to: .init(x: 17, y: 10))
        p.move(to: .init(x: 7, y: 13.5)); p.addLine(to: .init(x: 14, y: 13.5))
    } }
    static var skip: some View { Glyph(grid: 24, fill: true) { p in
        p.addLines([.init(x: 5, y: 5.5), .init(x: 5, y: 18.5), .init(x: 13, y: 12)]); p.closeSubpath()
        p.addLines([.init(x: 13, y: 5.5), .init(x: 13, y: 18.5), .init(x: 21, y: 12)]); p.closeSubpath()
    } }
    static var next: some View { Glyph(grid: 24, fill: true) { p in
        p.addLines([.init(x: 6, y: 5.5), .init(x: 6, y: 18.5), .init(x: 15, y: 12)]); p.closeSubpath()
        p.addRect(CGRect(x: 16, y: 5.5, width: 2.5, height: 13))
    } }
}

/// Ein Pfad im SVG-Raster, auf die Rahmengröße skaliert; Farbe = foregroundColor.
struct Glyph: View {
    let grid: CGFloat
    let fill: Bool
    var width: CGFloat = 0
    let build: (inout Path) -> Void

    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height) / grid
            let path = { () -> Path in var p = Path(); build(&p); return p }().applying(CGAffineTransform(scaleX: s, y: s))
            if fill { path.fill() } else { path.stroke(style: StrokeStyle(lineWidth: width * s, lineCap: .round, lineJoin: .round)) }
        }
    }
}

// MARK: - Bild (AVPlayerLayer = Hardware-Overlay, Bild-in-Bild auf iPhone/iPad)

struct VideoSurface: UIViewRepresentable {
    let player: AVPlayer
    let model: PlayerModel

    final class LayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
        #if os(iOS)
        var pip: AVPictureInPictureController?
        #endif
    }

    func makeUIView(context: Context) -> LayerView {
        let v = LayerView()
        v.backgroundColor = .black
        v.playerLayer.player = player
        v.playerLayer.videoGravity = .resizeAspect
        #if os(iOS)
        if AVPictureInPictureController.isPictureInPictureSupported() {
            v.pip = AVPictureInPictureController(playerLayer: v.playerLayer)
            v.pip?.canStartPictureInPictureAutomaticallyFromInline = true
        }
        #endif
        return v
    }

    func updateUIView(_ v: LayerView, context: Context) {
        if v.playerLayer.player !== player { v.playerLayer.player = player }
    }
}

#if os(iOS)
/// AirPlay-Knopf (#p-air) – System-Auswahl der Geräte.
struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let v = AVRoutePickerView()
        v.tintColor = .white; v.activeTintColor = UIColor(red: 0.1, green: 0.6, blue: 1, alpha: 1)
        v.prioritizesVideoDevices = true
        return v
    }
    func updateUIView(_ v: AVRoutePickerView, context: Context) {}
}
#endif

#if os(tvOS)
// MARK: - Apple-TV-Fernbedienung: eine unsichtbare, fokussierte Fläche fängt alle Tasten/Wischgesten

struct RemoteCatcher: UIViewRepresentable {
    let m: PlayerModel

    final class RemoteView: UIView {
        weak var m: PlayerModel?
        private var holdTimer: Timer?
        private var holdCount = 0
        override var canBecomeFocused: Bool { true }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, gestureRecognizers?.isEmpty ?? true else { return }
            for d: UISwipeGestureRecognizer.Direction in [.left, .right, .up, .down] {
                let g = UISwipeGestureRecognizer(target: self, action: #selector(swiped(_:)))
                g.direction = d
                addGestureRecognizer(g)
            }
            DispatchQueue.main.async { [weak self] in
                self?.window?.rootViewController?.setNeedsFocusUpdate()
                self?.window?.rootViewController?.updateFocusIfNeeded()
            }
        }

        @objc func swiped(_ g: UISwipeGestureRecognizer) {
            switch g.direction {
            case .left: m?.press(.left, repeatCount: 0)
            case .right: m?.press(.right, repeatCount: 0)
            case .up: m?.press(.up, repeatCount: 0)
            default: m?.press(.down, repeatCount: 0)
            }
        }

        private func map(_ p: UIPress) -> PlayerModel.Key? {
            // 2026-12-29: Tastatur (Simulator/Bluetooth-Tastatur) schickt Esc nicht als .menu → sonst schließt UIKit den Player direkt
            if p.key?.keyCode == .keyboardEscape { return .back }
            switch p.type {
            case .select: return .ok
            case .playPause: return .playPause
            case .menu: return .back
            case .leftArrow: return .left
            case .rightArrow: return .right
            case .upArrow: return .up
            case .downArrow: return .down
            default: return nil
            }
        }

        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            var rest = Set<UIPress>()
            for p in presses {
                guard let k = map(p) else { rest.insert(p); continue }
                m?.press(k, repeatCount: 0)
                // gedrückt halten links/rechts = weiter spulen, immer schneller
                if k == .left || k == .right {
                    holdTimer?.invalidate(); holdCount = 0
                    holdTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                        guard let self else { return }
                        self.holdCount += 1
                        if self.holdCount > 2 { Task { @MainActor in self.m?.press(k, repeatCount: self.holdCount) } }
                    }
                }
            }
            if !rest.isEmpty { super.pressesBegan(rest, with: event) }
        }

        override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            holdTimer?.invalidate(); holdTimer = nil
            let rest = presses.filter { map($0) == nil }
            if !rest.isEmpty { super.pressesEnded(rest, with: event) }
        }

        override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            holdTimer?.invalidate(); holdTimer = nil
            let rest = presses.filter { map($0) == nil }
            if !rest.isEmpty { super.pressesCancelled(rest, with: event) }
        }
    }

    func makeUIView(context: Context) -> RemoteView { let v = RemoteView(); v.m = m; return v }
    func updateUIView(_ v: RemoteView, context: Context) { v.m = m }
}
#endif

// MARK: - Logik

@MainActor
final class PlayerModel: NSObject, ObservableObject {
    @Published var player: AVPlayer?
    /// 2026-12-24 Owner Variante A: libmpv-Wiedergabe (MPVEngine.swift); AVPlayer nur noch für AirPlay und als Rückfall
    @Published var mpv: MPVEngine?
    private var mpvTimer: Timer?
    private var forceAV = false
    @Published var info: PlayInfo?
    @Published var cue = ""
    @Published var loading = true
    @Published var error: String?
    // 2026-10-31: „Wiedergabe nicht möglich“ obwohl der Titel da ist -> nur der neueste Ladeversuch zählt,
    // Netzfehler werden wiederholt, das Video bekommt einen zweiten Anlauf
    private var loadToken = UUID()
    private var failRetries = 0
    @Published var showSkip = false
    @Published var skipLabel = "Intro überspringen"
    private var skipTo = 0.0
    @Published var showNext = false
    /// -1 = kein Countdown; 5…0 ab Abspann (User 2026-10-22: nach ~5 s automatisch nächste Folge)
    @Published var countdown = -1
    // eigene Steuerung
    @Published var visible = true
    @Published var focus: PF = .play
    @Published var keyMode = false
    @Published var pos = 0.0
    @Published var dur = 0.0
    @Published var buffered = 0.0
    @Published var playing = false
    @Published var scrub: Double?
    @Published var pausedLong = false
    @Published var ccOn = true
    @Published var hasCc = false
    /// 2026-10-23 User: Untertitel-Knopf nur, wenn es Untertitel oder mehrere Tonspuren gibt
    var showCcBtn: Bool { hasCc || audioOpts.count > 1 }
    // Prime-Menüs, Tempo, Tonspuren, Altersfreigabe (2026-10-23)
    @Published var sheet: PSheet = .none
    @Published var sheetFocus = 0
    @Published var speed: Float = 1
    @Published var audioOpts: [(name: String, on: Bool)] = []
    @Published var rating = false
    private var rated = false
    private var ratingUntil = Date.distantPast
    private var audioGroup: AVMediaSelectionGroup?
    var onClose: (() -> Void)?

    private var cues: [(Double, Double, String)] = []
    private var obs: Any?
    private var endObs: NSObjectProtocol?
    private var preloader: Preloader?
    private var statusObs: NSKeyValueObservation?
    private var rateObs: NSKeyValueObservation?
    private var lastSave = Date.distantPast
    private var lastInput = Date()
    private var nextTimer: Timer?
    private var nextDismissed = false
    private var going = false
    private var scrubTask: Task<Void, Never>?
    private var uiTimer: Timer?

    func start(_ req: PlayRequest) async {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        setupRemoteCommands()
        uiTimer?.invalidate()
        uiTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in Task { @MainActor in self?.uiTick() } }
        if let t = req.trailer {
            info = nil
            play(url: t.url, title: t.title, poster: "", start: 0)
            return
        }
        await load(type: req.type, id: req.itemId, season: req.season, ep: req.ep, start: req.start)
        // nur Simulator-Fotos (DebugScreen)
        let args = ProcessInfo.processInfo.arguments
        guard args.contains(where: { $0.hasPrefix("player-") }) else { return }
        for _ in 0..<60 where dur <= 0 || loading { try? await Task.sleep(nanoseconds: 500_000_000) }
        if args.contains("player-film") { debugHold = true; visible = true }
        if args.contains("player-menue") { debugHold = true; openSheet(.main) }
        if args.contains("player-tempo") { debugHold = true; openSheet(.speed) }
        if args.contains("player-ut") { debugHold = true; openSheet(.ccau) }
        if args.contains("player-fsk") { debugHold = true; rating = true; ratingUntil = .distantFuture }
        if args.contains("player-pause") { pauseNow() }
        if args.contains("player-ende"), let i = info { seekTo((i.credits ?? (dur - 25)) + 0.5) }
    }

    func load(type: String, id: String, season: Int, ep: Int, start: Double) async {
        loading = true; error = nil; showNext = false; showSkip = false; nextDismissed = false; cues = []; cue = ""
        // 2026-12-30 Owner: bei „Nächste Folge“ keine aufploppende Steuerung – per Server einstellbar (app-config player.ui.*)
        stopCountdown(); scrub = nil; pausedLong = false; focus = .play; touchedKey(false)
        rule(going ? "next" : "start")
        sheet = .none; rated = false; rating = false; audioOpts = []; audioGroup = nil
        let token = UUID(); loadToken = token; failRetries = 0
        let path = "/beta/api.php?q=play&type=\(type)&id=" + API.enc(id) + (type == "s" ? "&season=\(season)&ep=\(ep)" : "")
        var o: J = [:]; var netFail = false
        for attempt in 0..<3 {
            do { o = ((try await API.get(path)) as? J) ?? [:]; netFail = false; break }
            catch {
                netFail = true
                if loadToken != token { return }
                if attempt < 2 { try? await Task.sleep(nanoseconds: 800_000_000) }
            }
        }
        if loadToken != token { return }   // inzwischen wurde etwas anderes gestartet
        #if os(iOS)
        // 2026-10-22: heruntergeladen -> lokale Datei; ohne Internet komplett aus den gespeicherten Daten
        let dk = Downloads.key(type: type, id: id, season: season, ep: ep)
        if var l = Downloads.shared.offlinePlay(dk) {
            // 2026-10-24 User: „Nächste Folge“ beim Download nur, wenn die nächste Folge auch heruntergeladen ist (auch online)
            var nx: [String: Any]? = nil
            if let n = Downloads.shared.nextDownloaded(after: dk) {
                nx = ["season": n.season ?? 1, "ep": n.ep ?? 1, "title": n.sub.components(separatedBy: " · ").dropFirst().joined(separator: " · "), "thumb": n.poster]
            }
            if PlayInfo(o) != nil { o["src"] = l["src"]; o["vtt"] = l["vtt"]; o["next"] = nx ?? NSNull() }
            else { l["next"] = nx ?? NSNull(); o = l }
        }
        #endif
        guard let i = PlayInfo(o) else {
            loading = false
            error = !o.s("error").isEmpty ? o.s("error")
                : (netFail ? "Keine Verbindung zum Server. Bitte prüfe dein Internet und versuche es noch einmal." : "Dieser Titel ist noch nicht verfügbar."); return
        }
        info = i
        hasCc = !i.vtt.isEmpty; ccOn = Store.shared.subtitlesDefault
        // gespeicherten Fortschritt nutzen, wenn nichts übergeben wurde
        var pos = start
        if pos < 0 { pos = Store.shared.progress[i.progressSlug].flatMap { $0.pct < 95 ? $0.pos : nil } ?? 0 }
        play(url: i.src, title: i.mediaTitle, poster: i.art.isEmpty ? i.poster : i.art, start: pos)
        if hasCc { Task { await loadVTT(i.vtt) } }
    }

    private func play(url: String, title: String, poster: String, start: Double) {
        guard let u = URL(string: url) else { error = "Ungültige Adresse."; return }
        teardownObservers()
        sendStats()
        statsTitle = title; statsKind = url.contains(".m3u8") ? "hls" : (u.isFileURL ? "download" : "mp4")
        preloader?.close(); preloader = nil
        mpvTimer?.invalidate(); mpvTimer = nil
        mpv?.close(); mpv = nil
        setNowPlaying(title: title, poster: poster)
        if useMPV(u), let e = MPVEngine(url: u, start: start > 5 ? start : 0, userAgent: Self.mpvAgent) {
            startMPV(e, url: url, title: title, poster: poster, start: start)
            return
        }
        #if os(tvOS)
        // 2026-12-23 Owner: Apple TV soll wirklich vorladen – MP4 über eigenen Vorlader (Shared/Preloader.swift),
        // abschaltbar per app-config.json player.preload.on. iOS nicht (AirPlay braucht die echte Adresse).
        let item: AVPlayerItem
        if Preloader.enabled, !u.isFileURL, u.scheme?.hasPrefix("http") == true, !url.contains(".m3u8") {
            let pl = Preloader(url: u); preloader = pl; statsKind = "mp4pre"
            item = AVPlayerItem(asset: pl.makeAsset())
            // Vorrat liegt im Vorlader; AVPlayer selbst nur kurz puffern, sonst liegt alles doppelt im RAM
            item.preferredForwardBufferDuration = RemoteCfg.num("player.preload.avForwardS", 30)
        } else {
            item = AVPlayerItem(url: u)
        }
        #else
        let item = AVPlayerItem(url: u)
        #endif
        // 2026-12-07 Owner: „puffern wie YouTube“ – 2 Min Vorrat statt 30 s, per app-config.json (player.buffer.iosForwardS) änderbar
        if preloader == nil { item.preferredForwardBufferDuration = RemoteCfg.num("player.buffer.iosForwardS", 120) }
        if let p = player { p.replaceCurrentItem(with: item) } else { player = AVPlayer(playerItem: item) }
        guard let p = player else { return }
        statusObs = item.observe(\.status) { [weak self] it, _ in
            Task { @MainActor in
                guard let self else { return }
                if it.status == .readyToPlay { self.loading = false; await self.loadAudio(it) }
                if it.status == .failed {
                    // einmal automatisch neu versuchen (kurzer Netzaussetzer), erst dann Fehler zeigen
                    if self.failRetries < 1 {
                        self.failRetries += 1
                        let at = self.pos
                        try? await Task.sleep(nanoseconds: 1_500_000_000)
                        if self.error == nil { self.play(url: url, title: title, poster: poster, start: at) }
                        return
                    }
                    self.loading = false
                    self.error = "Das Video konnte nicht geladen werden. " + (it.error?.localizedDescription ?? "")
                }
            }
        }
        rateObs = p.observe(\.timeControlStatus) { [weak self] pl, _ in
            Task { @MainActor in self?.statusChanged(pl.timeControlStatus) }
        }
        if start > 5 { p.seek(to: CMTime(seconds: start, preferredTimescale: 600)) }
        obs = p.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] t in
            Task { @MainActor in self?.tick(t.seconds) }
        }
        endObs = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.ended() }
        }
        p.play()
    }

    private var nowPlayingBase: [String: Any] = [:]
    private var nowPlayingToken = UUID()
    private var npDur: Double = 0
    /// Kontrollzentrum/Sperrbildschirm: nur Titel + Poster (mit Logo, beta/art.php), nie FilmFrei24.
    /// 2026-12-26 Owner: war mit mpv leer (nur der AVPlayer-Weg setzte es) → jetzt für beide Wege.
    private func setNowPlaying(title: String, poster: String) {
        let tok = UUID(); nowPlayingToken = tok
        var np: [String: Any] = [MPMediaItemPropertyTitle: title]
        if let i = info, i.season != nil { np[MPMediaItemPropertyArtist] = i.sub }
        nowPlayingBase = np; updateNowPlaying()
        guard !poster.isEmpty, let pu = URL(string: poster) else { return }
        let base = np
        Task { @MainActor in
            guard let r = try? await URLSession.shared.data(from: pu), let img = UIImage(data: r.0), self.nowPlayingToken == tok else { return }
            var d = base
            d[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
            self.nowPlayingBase = d; self.updateNowPlaying()
        }
    }
    private func updateNowPlaying() {
        var d = nowPlayingBase
        d[MPMediaItemPropertyPlaybackDuration] = dur
        d[MPNowPlayingInfoPropertyElapsedPlaybackTime] = pos
        d[MPNowPlayingInfoPropertyPlaybackRate] = playing ? 1.0 : 0.0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = d
    }

    private var remoteSet = false
    private func setupRemoteCommands() {
        guard !remoteSet else { return }
        remoteSet = true
        let c = MPRemoteCommandCenter.shared()
        // 2026-12-21 Owner „Play-Taste geht nicht immer“: auf dem Apple TV kommt die Taste der Fernbedienung zusätzlich als
        // Fernsteuer-Befehl an → doppelt umgeschaltet = nichts passiert. Kurz nach einem Tastendruck daher ignorieren.
        c.playCommand.addTarget { [weak self] _ in Task { @MainActor in if self?.keyEcho == false { if let e = self?.mpv { e.play() } else { self?.player?.play() } } }; return .success }
        c.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in if self?.keyEcho == false { self?.pauseNow() } }; return .success }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in Task { @MainActor in if self?.keyEcho == false { self?.toggle() } }; return .success }
        c.skipForwardCommand.preferredIntervals = [10]; c.skipBackwardCommand.preferredIntervals = [10]
        c.skipForwardCommand.addTarget { [weak self] _ in Task { @MainActor in self?.seekBy(10) }; return .success }
        c.skipBackwardCommand.addTarget { [weak self] _ in Task { @MainActor in self?.seekBy(-10) }; return .success }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            if let e = e as? MPChangePlaybackPositionCommandEvent { Task { @MainActor in self?.seekTo(e.positionTime) } }
            return .success
        }
    }

    private func statusChanged(_ s: AVPlayer.TimeControlStatus) {
        let was = playing
        playing = s == .playing
        if s == .waitingToPlayAtSpecifiedRate { loading = true } else if s == .playing { loading = false }
        if s == .waitingToPlayAtSpecifiedRate, preloader != nil { kick() } else { kickTask?.cancel() }
        playingChanged(was)
        if was != playing || abs(npDur - dur) > 1 { npDur = dur; updateNowPlaying() }
    }

    private func playingChanged(_ was: Bool) {
        if was != playing {
            if !playing { save(force: true) }
            pausedLong = false
            // 2026-12-27 Owner: Steuerung nur bei echter Pause zeigen – nicht, wenn nach dem Spulen kurz nachgeladen wird
            if !playing && isPausedNow { rule("paused") }
            lastInput = Date(); updateNowPlaying()
        }
    }

    // MARK: libmpv (2026-12-24, Variante A)

    static var mpvAgent: String {
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        #if os(tvOS)
        return "FilmFrei24-mpv/\(b) (tvOS)"
        #else
        return "FilmFrei24-mpv/\(b) (iOS)"
        #endif
    }

    /// mpv nutzen? Nicht bei AirPlay (braucht AVPlayer), nicht nach einem mpv-Startfehler, abschaltbar per app-config.json
    private func useMPV(_ u: URL) -> Bool {
        guard MPVEngine.available, !forceAV, RemoteCfg.bool("player.mpv.on", true) else { return false }
        #if os(iOS)
        if AVAudioSession.sharedInstance().currentRoute.outputs.contains(where: { $0.portType == .airPlay }) { return false }
        #endif
        return true
    }

    private func startMPV(_ e: MPVEngine, url: String, title: String, poster: String, start: Double) {
        player?.pause(); player?.replaceCurrentItem(with: nil); player = nil
        statsKind = "mpv"
        mpv = e
        e.onChange = { [weak self] in self?.mpvChanged() }
        e.onEnd = { [weak self] in self?.ended() }
        e.onError = { [weak self] msg in
            guard let self, let e = self.mpv else { return }
            if e.startMs < 0 {
                // nie losgespielt -> einmal mit AVPlayer (bisheriger Weg)
                self.forceAV = true
                self.play(url: url, title: title, poster: poster, start: start)
            } else {
                self.loading = false
                self.error = "Das Video konnte nicht geladen werden. " + msg
            }
        }
        if speed != 1 { e.setSpeed(speed) }
        e.play()
        mpvTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let e = self.mpv else { return }
                e.recoverIfNeeded()
                self.tick(e.time)
            }
        }
    }

    private func mpvChanged() {
        guard let e = mpv else { return }
        let was = playing
        playing = !e.paused && !e.buffering
        loading = e.buffering && !e.paused
        if e.duration > 0 { dur = e.duration }
        let a = e.audio.map { (name: $0.name, on: $0.on) }
        if a.map(\.name) != audioOpts.map(\.name) || a.map(\.on) != audioOpts.map(\.on) { audioOpts = a }
        playingChanged(was)
    }

    /// aktuelle Position, egal welche Wiedergabe
    var currentSeconds: Double { mpv?.time ?? player?.currentTime().seconds ?? pos }
    private var isPausedNow: Bool { if let e = mpv { return e.paused }; return player?.timeControlStatus == .paused || player?.rate == 0 }
    func pauseNow() { if let e = mpv { e.pause() } else { player?.pause() } }

    /// 2026-12-23 Owner „schneller Start, nach Spulen schnell weiter, ohne Stocken“: AVPlayer wartet bei MP4 oft
    /// Sekunden länger als nötig (vorsichtige Schätzung). Mit Vorlader losspielen, sobald AVPlayer selbst 3 s Bild hat
    /// UND der Vorlader lückenlos ≥ 15 s (bzw. bis Dateiende) bereithält – dann reicht der Nachschub sicher.
    private var kickTask: Task<Void, Never>?
    private func kick() {
        kickTask?.cancel()
        kickTask = Task { @MainActor [weak self] in
            for _ in 0..<100 {
                try? await Task.sleep(nanoseconds: 150_000_000)
                guard let self, !Task.isCancelled else { return }
                if self.kickCheck() { return }
            }
        }
    }

    /// true = fertig (losgespielt oder nichts mehr zu tun)
    private func kickCheck() -> Bool {
        guard let p = player, let it = p.currentItem, let pl = preloader else { return true }
        guard p.timeControlStatus == .waitingToPlayAtSpecifiedRate else { return true }
        let why = p.reasonForWaitingToPlay
        guard why == .toMinimizeStalls || why == .evaluatingBufferingRate else { return false }
        let now: Double = p.currentTime().seconds
        let d: Double = it.duration.seconds
        guard now.isFinite, d.isFinite, d > 0 else { return false }
        let have: Double = loadedAhead(it, now)
        let reserve: Double = pl.bufferedEnd(pos: now, dur: d) - now
        let needHave: Double = RemoteCfg.num("player.preload.kickS", 3)
        let needReserve: Double = RemoteCfg.num("player.preload.kickReserveS", 15)
        guard have >= needHave, reserve >= needReserve || now + reserve >= d - 1 else { return false }
        p.playImmediately(atRate: speed)
        return true
    }

    /// Sekunden, die AVPlayer ab `now` selbst geladen hat
    private func loadedAhead(_ it: AVPlayerItem, _ now: Double) -> Double {
        for v in it.loadedTimeRanges {
            let r: CMTimeRange = v.timeRangeValue
            let st: Double = r.start.seconds
            let en: Double = (r.start + r.duration).seconds
            if st <= now + 0.1 && en > now { return en - now }
        }
        return 0
    }

    private func tick(_ t: Double) {
        guard t.isFinite else { return }
        pos = t
        // Altersfreigabe einmal pro Titel beim ersten Abspielen (~6,5 s), Steuerung so lange aus
        if !rated, playing, sheet == .none, let i = info, !i.fskR.isEmpty {
            rated = true; rating = true; ratingUntil = Date().addingTimeInterval(6.5)  // 2026-10-23: Steuerung/Intro-Knopf bleiben
        }
        if let it = player?.currentItem {
            let d = it.duration.seconds
            if d.isFinite && d > 0 { dur = d }
            // Bereich um die aktuelle Stelle (nach Sprüngen gibt es mehrere)
            let ahead = loadedAhead(it, t)
            if ahead > 0 { buffered = t + ahead } else if let r = it.loadedTimeRanges.first?.timeRangeValue { buffered = (r.start + r.duration).seconds }
            if let pl = preloader, dur > 0 { pl.update(pos: t, dur: dur); buffered = max(buffered, pl.bufferedEnd(pos: t, dur: dur)) }
        } else if let e = mpv {
            if e.duration > 0 { dur = e.duration }
            buffered = max(t, e.cacheEnd)
        }
        // Forced-Untertitel
        let c = ccOn ? (cues.first { t >= $0.0 && t <= $0.1 }?.2 ?? "") : ""
        if c != cue { cue = c }
        guard let i = info else { return }
        // Rückblick vor Intro (wie Website): Knopf nur im erkannten Abschnitt, springt an sein Ende
        let wasSkip = showSkip
        if let r = i.recap, t >= r.0, t < r.1 - 1 { showSkip = true; skipLabel = "Rückblick überspringen"; skipTo = r.1 }
        else if let iv = i.intro, t >= iv.0, t < iv.1 - 1 { showSkip = true; skipLabel = "Intro überspringen"; skipTo = iv.1 }
        else { showSkip = false }
        // Knopf erscheint -> Fokus darauf, OK drückt ihn (nicht Pause)
        // Owner 2026-12-24: erscheint der Knopf, ist er immer ausgewählt (OK drückt ihn) – außer man spult gerade oder ein Menü ist offen
        if showSkip && !wasSkip && (!visible || (scrub == nil && sheet == .none)) { focus = .skip; rule("skipAppear") }
        if !showSkip && focus == .skip { focus = .play }
        if i.next != nil, dur > 120 {
            let creditsAt = i.credits ?? (dur - 25)
            let inCredits = t >= creditsAt
            if inCredits && !showNext && !nextDismissed {
                showNext = true; if !visible || (scrub == nil && sheet == .none) { focus = .nextGo }
                rule("credits")
                if playing && RemoteCfg.bool("player.ui.autoNext", true) { startCountdown() }
            }
            if !inCredits {
                nextDismissed = false
                if showNext { showNext = false; stopCountdown(); if focus == .nextGo { focus = .play } }
            }
        }
        if Date().timeIntervalSince(lastSave) > 10 { save(force: false); updateNowPlaying() }
    }

    /// Steuerung ein-/ausblenden + Pause-Infos (läuft auch bei Pause, der Zeit-Beobachter nicht).
    /// Läuft: nach 3 s (Fernbedienung 5 s) weg. Pause: nach 6 s ohne Eingabe Steuerung weg, Logo/Titel/Beschreibung da.
    private var debugHold = false
    private func uiTick() {
        if rating && Date() > ratingUntil { rating = false }
        if sheet != .none { lastInput = Date(); return }
        guard player != nil || mpv != nil, !debugHold, error == nil, scrub == nil, !loading else { return }
        let idle = Date().timeIntervalSince(lastInput)
        if playing {
            if visible && idle > (ruleHideMs ?? (keyMode ? RemoteCfg.num("player.hideMsRemote", 5000) : RemoteCfg.num("player.hideMsTouch", 3000))) / 1000 { hideControls() }
        } else if countdown < 0, info != nil, idle > RemoteCfg.num("player.pauseInfoMs", 6000) / 1000, !pausedLong {
            hideControls(); pausedLong = true
        }
    }

    private func hideControls() {
        visible = false; ruleHideMs = nil
        if focus != .skip && focus != .nextGo { focus = .play }
    }

    /// iPhone/iPad: Tipp aufs Bild
    func tapScreen() {
        touched()
        if pausedLong { pausedLong = false; visible = true } else { visible.toggle() }
    }

    func stopCountdown() { nextTimer?.invalidate(); nextTimer = nil; countdown = -1 }

    /// 2026-12-24 Owner: letzte Folge einer Staffel → „Nächste Staffel“, 10 s Countdown (sonst „Nächste Folge“, 5 s)
    var nextSeason: Bool { if let n = info?.next, let s = info?.season { return n.season != s }; return false }
    var nextLabel: String { nextSeason ? "Nächste Staffel" : "Nächste Folge" }
    var autoNextSeconds: Int {
        max(1, Int(nextSeason ? RemoteCfg.num("player.autoNextSeasonSeconds", 10) : RemoteCfg.num("player.autoNextSeconds", 5)))
    }

    private func startCountdown() {
        guard countdown < 0, info?.next != nil else { return }
        countdown = autoNextSeconds
        nextTimer?.invalidate()
        nextTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] tm in
            Task { @MainActor in
                guard let self else { tm.invalidate(); return }
                self.countdown -= 1
                if self.countdown <= 0 { tm.invalidate(); self.playNext() }
            }
        }
    }

    /// Ende: Knopf „Nächste Folge“ + Countdown (falls nicht schon im Abspann gestartet); ohne nächste Folge schließen.
    private func ended() {
        save(force: true)
        guard info?.next != nil else { onClose?(); return }
        showNext = true; showSkip = false; focus = .nextGo; nextDismissed = false
        rule("ended")
        if countdown < 0 && RemoteCfg.bool("player.ui.autoNext", true) { startCountdown() }
    }

    // ── Bedienung ──
    func touched() { keyMode = false; lastInput = Date() }
    private var lastKeyToggle = Date.distantPast
    var keyEcho: Bool { Date().timeIntervalSince(lastKeyToggle) < 0.6 }
    private func touchedKey(_ k: Bool) { keyMode = k; lastInput = Date(); pausedLong = false }
    private func show(_ f: PF? = nil) { visible = true; pausedLong = false; if let f { focus = f }; lastInput = Date() }

    // ── 2026-12-30 Owner: „wann kommt was“ vom Server (PlayerRules.swift: app-player.js / player.rules / Netflix-Vorgabe) ──
    private var ruleHideMs: Double?
    private var ruleDepth = 0
    private func lage() -> [String: Any] {
        #if os(tvOS)
        let plat = "tvos"
        #else
        let plat = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        #endif
        var o: [String: Any] = ["platform": plat, "visible": visible, "paused": isPausedNow, "keyMode": keyMode,
                                "hasNext": info?.next != nil, "skipShown": showSkip, "nextShown": showNext,
                                "pos": pos, "dur": dur, "menu": sheet != .none]
        if let i = info { o["type"] = i.type; o["id"] = i.id; o["season"] = i.season ?? 0; o["ep"] = i.ep ?? 0; o["skipLabel"] = skipLabel }
        return o
    }
    private func rulePF(_ s: String) -> PF? {
        switch s {
        case "play": return .play
        case "seek": return .seek
        case "skip": return showSkip ? .skip : nil
        case "next": return showNext ? .nextGo : (info?.next != nil ? .next : nil)
        case "rw": return .rw
        case "ff": return .ff
        case "restart": return .restart
        case "cc": return .cc
        case "set": return .set
        case "close": return .close
        default: return nil
        }
    }
    private func rule(_ e: String) {
        guard ruleDepth < 2 else { return }
        ruleDepth += 1; defer { ruleDepth -= 1 }
        let a = PlayerRules.decide(e, lage(), def: PlayerRules.netflix(e))
        if let s = a.show {
            if s { visible = true; pausedLong = false; lastInput = Date() } else { visible = false; pausedLong = false }
        }
        if let f = a.focus, let p = rulePF(f) { focus = p }
        ruleHideMs = a.hideMs
        switch a.action {
        case "skip": if e != "skip" { skipIntro() }
        case "next": if e != "next" { playNext() }
        case "toggle": toggle()
        case "close": onClose?()
        default: break
        }
    }

    func toggle() {
        if let e = mpv {
            if countdown >= 0 { stopCountdown(); e.pause(); lastInput = Date(); return }
            e.togglePause(); lastInput = Date(); return
        }
        guard let p = player else { return }
        // Pause während des Countdowns = nicht automatisch weiter
        if countdown >= 0 { stopCountdown(); if p.timeControlStatus != .paused { p.pause() }; lastInput = Date(); return }
        if p.timeControlStatus == .paused { p.play() } else { p.pause() }
        lastInput = Date()
    }

    func seekTo(_ s: Double) {
        if let e = mpv {
            let t = min(max(0, s), max(0, dur - 0.5))
            // mpv: Schlüsselbild VOR dem Ziel (schnell), per app-config.json auf exakt umstellbar
            e.seek(to: t, exact: RemoteCfg.bool("player.mpv.exactSeek", false))
            pos = t; scrub = nil; lastInput = Date(); updateNowPlaying()
            return
        }
        guard let p = player else { return }
        let t = min(max(0, s), max(0, dur - 0.5))
        // 2026-12-23 Owner „Spulen flüssig“: auf das Schlüsselbild bis 2 s VOR dem Ziel springen (wie Netflix/YouTube),
        // nicht auf die exakte Stelle – spart das Laden+Dekodieren ab dem vorigen Schlüsselbild. Nie hinter das Ziel
        // (Intro überspringen darf keine Handlung auslassen).
        let tol = CMTime(seconds: RemoteCfg.num("player.seekTolS", 2), preferredTimescale: 600)
        p.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: tol, toleranceAfter: .zero)
        pos = t; scrub = nil; lastInput = Date(); updateNowPlaying()
    }

    func seekBy(_ d: Double) { seekTo(currentSeconds + d) }

    /// 2026-12-27 Owner: Doppeltipp-Spulen sammeln (+10 je Tipp) und erst nach kurzer Ruhe EINMAL springen –
    /// jeder Sprung außerhalb des Vorrats öffnet eine neue Anfrage beim Server, viele schnelle Sprünge bremsen sich gegenseitig.
    func tapSeek(_ d: Double) {
        guard dur > 0 else { seekBy(d); return }
        scrub = min(max(0, (scrub ?? currentSeconds) + d), dur - 0.5)
        lastInput = Date()
        scrubTask?.cancel()
        scrubTask = Task { try? await Task.sleep(nanoseconds: 450_000_000); if !Task.isCancelled, let s = self.scrub { self.seekTo(s) } }
    }

    /// Fernbedienung: Ziel sammeln, nach kurzer Ruhe springen
    private func scrubBy(_ d: Double) {
        guard dur > 0 else { return }
        scrub = min(max(0, (scrub ?? pos) + d), dur - 0.5)
        lastInput = Date()
        scrubTask?.cancel()
        scrubTask = Task { try? await Task.sleep(nanoseconds: 650_000_000); if !Task.isCancelled, let s = self.scrub { self.seekTo(s) } }
    }

    func skipIntro() {
        guard skipTo > 0 else { return }
        seekTo(skipTo); showSkip = false
        if focus == .skip { focus = .play }
        // 2026-12-30 Owner: Intro/Rückblick überspringen → Steuerung bleibt zu (Regel „skip“ vom Server)
        rule("skip")
    }

    func toggleCc() { ccOn.toggle(); lastInput = Date() }

    // ── Menü-Blatt (Prime) ──
    func openSheet(_ s: PSheet) {
        sheet = s; visible = true; pausedLong = false; lastInput = Date()
        let items = sheetItems()
        sheetFocus = items.firstIndex(where: { $0.sel && !$0.dis }) ?? items.firstIndex(where: { !$0.dis }) ?? 0
        if s == .main || s == .ccau { sheetFocus = items.firstIndex(where: { !$0.dis }) ?? 0 }
    }
    func closeSheet() { sheet = .none; lastInput = Date() }
    var sheetTitle: String? {
        switch sheet {
        case .main, .none: return nil
        case .ccau: return "Untertitel und Audio"
        case .speed: return "Geschwindigkeit"
        case .subs: return "Untertitel"
        case .audio: return "Audiosprache"
        }
    }
    var sheetBack: Bool { sheet == .subs || sheet == .audio || (sheet == .speed && tv6UI) }
    var sheetGroupLabels: [Int: String] { sheet == .ccau ? [0: "Untertitel", 1: "Audio"] : [:] }
    /// 2026-10-23 User: Audio nicht immer „Deutsch“ – nur echte Tonspuren, Auswahl nur wenn es mehrere gibt
    private var audioList: [(name: String, on: Bool)] { audioOpts.count > 1 ? audioOpts : [] }

    func sheetItems() -> [SItem] {
        let cc = ccOn && hasCc
        let subs = [SItem(id: "cc:0", label: "Aus", sel: !cc)] + (hasCc ? [SItem(id: "cc:1", label: "Deutsch", sel: cc)] : [])
        let aud = audioList.enumerated().map { SItem(id: "au:\($0.offset)", label: $0.element.name, sel: $0.element.on, group: 1) }
        switch sheet {
        case .none: return []
        case .main:
            return (hasCc ? [SItem(id: "subs", icon: "text.bubble", label: "Untertitel", value: cc ? "Deutsch" : "Aus", chevron: true)] : [])
                + (audioList.isEmpty ? [] : [SItem(id: "audio", icon: "waveform", label: "Audiosprache", value: audioList.first { $0.on }?.name ?? "", chevron: true)])
                + [SItem(id: "speed", icon: "gauge.with.dots.needle.33percent", label: "Geschwindigkeit", value: speed == 1 ? "Normal" : spdTxt(speed), chevron: true, group: 1),
                    SItem(id: "report", icon: "flag", label: "Problem melden", chevron: true, group: 2)]
        case .subs: return subs + (hasCc ? [] : [SItem(id: "none", label: "Keine weiteren Untertitel", dis: true)])
        case .audio: return aud.map { SItem(id: $0.id, label: $0.label, sel: $0.sel) }
        case .ccau: return (hasCc ? subs : []) + aud
        case .speed: return SPEEDS.map { SItem(id: "sp:\($0)", label: spdTxt($0), sel: $0 == speed) }
        }
    }

    func sheetAct(_ id: String) {
        lastInput = Date()
        switch id {
        case "subs": openSheet(.subs)
        case "audio": openSheet(.audio)
        case "speed": openSheet(.speed)
        case "report": closeSheet(); pauseNow(); onReportFromRemote?()
        case "cc:0": ccOn = false
        case "cc:1": ccOn = true
        default:
            if id.hasPrefix("au:"), let n = Int(id.dropFirst(3)) { selectAudio(n) }
            if id.hasPrefix("sp:"), let r = Float(id.dropFirst(3)) { setSpeed(r); closeSheet() }
        }
    }

    func setSpeed(_ r: Float) {
        speed = r
        player?.defaultRate = r
        if playing { player?.rate = r }
        mpv?.setSpeed(r)
    }

    /// Tonspuren (Name auf Deutsch aus der Sprache, sonst Anzeigename)
    private func loadAudio(_ item: AVPlayerItem) async {
        guard let g = try? await item.asset.loadMediaSelectionGroup(for: .audible), !g.options.isEmpty else { audioOpts = []; audioGroup = nil; return }
        audioGroup = g
        let sel = item.currentMediaSelection.selectedMediaOption(in: g)
        let de = Locale(identifier: "de_DE")
        var list: [(name: String, on: Bool)] = g.options.map { o in
            let n = o.locale?.language.languageCode.flatMap { de.localizedString(forLanguageCode: $0.identifier) } ?? o.displayName
            return (n.prefix(1).uppercased() + n.dropFirst(), o == sel)
        }
        if Set(list.map(\.name)).count < list.count { list = list.enumerated().map { ("\($0.element.name) \($0.offset + 1)", $0.element.on) } }
        if !list.contains(where: { $0.on }), !list.isEmpty { list[0].on = true }
        audioOpts = list
    }

    private func selectAudio(_ n: Int) {
        if let e = mpv {
            guard e.audio.indices.contains(n) else { return }
            e.selectAudio(id: e.audio[n].id)
            audioOpts = audioOpts.enumerated().map { ($0.element.name, $0.offset == n) }
            return
        }
        guard let g = audioGroup, let it = player?.currentItem, g.options.indices.contains(n) else { return }
        it.select(g.options[n], in: g)
        audioOpts = audioOpts.enumerated().map { ($0.element.name, $0.offset == n) }
    }

    func playNext() {
        guard let i = info, let n = i.next, !going else { return }
        going = true
        save(force: true); stopCountdown()
        Task { await load(type: "s", id: i.id, season: n.season, ep: n.ep, start: 0); going = false }
    }

    enum Key { case ok, playPause, back, left, right, up, down }

    /// Fokus-Kette: siehe PlayerFocus.swift (2026-12-18).
    private func topRow() -> [PF] { PlayerFocus.topRow(fctx()) }
    private var nextAvail: Bool { info?.next != nil && !showNext && !showSkip }
    private func fctx() -> FocusCtx {
        #if os(tvOS)
        let tv = true
        #else
        let tv = false
        #endif
        return FocusCtx(tv: tv, showCc: showCcBtn, overlay: overlay(), nextAvail: nextAvail, tv6: tv6UI)
    }
    /// 2026-12-29: neue Apple-TV-Oberfläche (TV6.swift / V6PlayerTV.swift)
    var tv6UI: Bool {
        #if os(tvOS) && !FF24NEU
        return TV6.on
        #else
        return false
        #endif
    }
    private func overlay() -> PF? { showNext && info?.next != nil ? .nextGo : (showSkip ? .skip : nil) }

    private func activate(_ f: PF) {
        switch f {
        case .cc: openSheet(.ccau)
        case .spd: openSheet(.speed)
        case .set: openSheet(.main)
        case .close: onClose?()
        case .rw: seekBy(-10)
        case .play: toggle()
        case .ff: seekBy(10)
        case .restart: seekTo(0); show(.seek)
        case .seek: if let s = scrub { seekTo(s) } else { toggle() }
        case .next, .nextGo: playNext()
        case .skip: skipIntro()
        }
    }
    var onReportFromRemote: (() -> Void)?

    private func move(_ k: Key) {
        let d: PFDir
        switch k { case .up: d = .up; case .down: d = .down; case .left: d = .left; case .right: d = .right; default: return }
        focus = PlayerFocus.move(fctx(), from: focus, d)
    }

    /// Fernbedienung (Apple TV). OK drückt immer den markierten Knopf; ausgeblendet: OK = Skip/Nächste Folge, sonst Pause.
    /// 2026-12-29: Menü-Taste kommt auf tvOS doppelt an (RemoteCatcher + .onExitCommand) → zweite innerhalb 0,35 s verwerfen,
    /// sonst schließt ein Druck Menü UND Player bzw. verlässt die App
    private var lastBack = Date.distantPast
    func press(_ k: Key, repeatCount: Int) {
        if k == .back {
            if Date().timeIntervalSince(lastBack) < 0.35 { return }
            lastBack = Date()
        }
        touchedKey(true)
        // Menü offen: hoch/runter (Tempo: links/rechts) wählt, OK übernimmt, Zurück = Ebene zurück bzw. zu
        if sheet != .none {
            let items = sheetItems()
            let ok = items.indices.filter { !items[$0].dis }
            let horiz = sheet == .speed && !tv6UI   // neu: Tempo als Liste mit ✓ wie im Foto
            func step(_ d: Int) { if let i = ok.firstIndex(of: sheetFocus), ok.indices.contains(i + d) { sheetFocus = ok[i + d] } else if !ok.contains(sheetFocus), let f = ok.first { sheetFocus = f } }
            switch k {
            case .back: if sheetBack { openSheet(.main) } else { closeSheet() }
            case .ok: if items.indices.contains(sheetFocus), !items[sheetFocus].dis { sheetAct(items[sheetFocus].id) }
            case .playPause: toggle()
            case .up: if !horiz { step(-1) }
            case .down: if !horiz { step(1) }
            case .left: if horiz { step(-1) } else if sheetBack { openSheet(.main) }
            case .right: if horiz { step(1) } else if items.indices.contains(sheetFocus), items[sheetFocus].chevron { sheetAct(items[sheetFocus].id) }
            }
            return
        }
        let step: Double = repeatCount > 16 ? 60 : (repeatCount > 4 ? 30 : RemoteCfg.num("player.seekSeconds", 10))
        switch k {
        case .playPause:
            let wasPaused = isPausedNow
            lastKeyToggle = Date(); toggle()
            #if FF24NEU
            // wie Netflix: Pause zeigt die Steuerung, Weiterspielen blendet sie sofort aus
            if isPausedNow { show() } else { visible = false; pausedLong = false; lastInput = Date() }
            #else
            // 2026-12-30: Regel vom Server (Vorgabe wie Netflix: Pause zeigt Steuerung, Weiter blendet aus)
            show(); rule(wasPaused ? "resume" : "pause")
            #endif
        case .back:
            if scrub != nil { scrubTask?.cancel(); scrub = nil }
            else if visible { visible = false; if let o = overlay() { focus = o } }
            else if showNext { stopCountdown(); showNext = false; nextDismissed = true; focus = .play }
            else { onClose?() }
        case .ok:
            if !visible {
                if let o = overlay(), focus == o || focus == .play || (tv6UI && focus == .seek) { activate(o) }
                else { let wasPaused = isPausedNow; toggle(); show(tv6UI ? .seek : .play); rule(wasPaused ? "resume" : "pause") }
            } else { if repeatCount > 0 { return }; focus = PlayerFocus.valid(fctx(), focus); activate(focus) }
        case .left, .right:
            let d = k == .right ? step : -step
            // 2026-10-23 User: 10 s spulen auch ohne erst zur Leiste zu gehen – nur oben bewegt links/rechts den Fokus
            if visible && topRow().contains(focus) { if repeatCount == 0 { move(k) } }
            else { show(.seek); scrubBy(d) }
        case .up, .down:
            // gehaltene Taste: Fokus nur einmal pro Druck bewegen
            if !visible { show(PlayerFocus.onShow(fctx(), k == .up ? .up : .down)) } else if repeatCount == 0 { move(k) }
        }
    }

    func save(force: Bool) {
        guard let i = info else { return }
        var pos = 0.0, dur = 0.0
        if let e = mpv { pos = e.time; dur = e.duration }
        else if let p = player, let it = p.currentItem { pos = p.currentTime().seconds; dur = it.duration.seconds }
        else { return }
        guard pos.isFinite, dur.isFinite, dur > 0, pos >= 5 else { return }
        lastSave = Date()
        Store.shared.saveProgress(slug: i.progressSlug, pos: pos, dur: dur, seriesId: i.type == "s" ? i.id : nil, season: i.season, ep: i.ep)
    }

    func stop() {
        save(force: true)
        nextTimer?.invalidate(); scrubTask?.cancel(); kickTask?.cancel(); uiTimer?.invalidate(); uiTimer = nil
        teardownObservers()
        player?.pause()
        mpv?.pause()
        sendStats()
        player?.replaceCurrentItem(with: nil)
        mpvTimer?.invalidate(); mpvTimer = nil
        mpv?.close(); mpv = nil
        preloader?.close(); preloader = nil
        // Kontrollzentrum leeren: nach dem Schließen steht dort nichts mehr (weder Titel noch Seitenname)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        let c = MPRemoteCommandCenter.shared()
        for cmd in [c.playCommand, c.pauseCommand, c.togglePlayPauseCommand, c.skipForwardCommand, c.skipBackwardCommand, c.changePlaybackPositionCommand] as [MPRemoteCommand] {
            cmd.removeTarget(nil)
        }
        remoteSet = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // 2026-12-07 Owner: „du musst das wissen“ – nach dem Schauen kurz melden, wie es lief (Hänger, verlorene Bilder,
    // Gerät). Geht an filmfrei24.com/api/app-stats.php, keine Nutzerdaten.
    private var statsTitle = "", statsKind = ""
    private func sendStats() {
        if let e = mpv { sendMPVStats(e); return }
        guard !statsTitle.isEmpty, RemoteCfg.bool("player.stats", true),
              let ev = player?.currentItem?.accessLog()?.events, !ev.isEmpty else { return }
        let watched = ev.reduce(0.0) { $0 + max(0, $1.durationWatched) }
        let title = statsTitle; statsTitle = ""
        guard watched >= 20 else { return }
        var u = utsname(); uname(&u)
        let model = withUnsafePointer(to: &u.machine) { $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) } }
        let info = Bundle.main.infoDictionary
        let ver = (info?["CFBundleShortVersionString"] as? String ?? "?") + " (" + (info?["CFBundleVersion"] as? String ?? "?") + ")"
        #if os(tvOS)
        let app = "tvos"
        #else
        let app = "ios"
        #endif
        let j: [String: Any] = [
            "app": app, "ver": ver, "os": UIDevice.current.systemName, "osv": UIDevice.current.systemVersion, "model": model,
            "title": title, "kind": statsKind, "playMs": Int(watched * 1000),
            "dropped": ev.reduce(0) { $0 + max(0, $1.numberOfDroppedVideoFrames) },
            "stalls": ev.reduce(0) { $0 + max(0, $1.numberOfStalls) },
            "startMs": Int(max(0, ev.first?.startupTime ?? 0) * 1000),
            "bitrate": Int(max(0, ev.last?.indicatedBitrate ?? 0)),
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: j), let url = URL(string: "https://filmfrei24.com/api/app-stats.php") else { return }
        var r = URLRequest(url: url); r.httpMethod = "POST"; r.httpBody = body
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        URLSession.shared.dataTask(with: r).resume()
    }

    /// gleiche Felder wie bei AVPlayer, Werte aus mpv (kind "mpv")
    private func sendMPVStats(_ e: MPVEngine) {
        guard !statsTitle.isEmpty, RemoteCfg.bool("player.stats", true) else { return }
        let title = statsTitle; statsTitle = ""
        guard e.watched >= 20 else { return }
        var u = utsname(); uname(&u)
        let model = withUnsafePointer(to: &u.machine) { $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) } }
        let info = Bundle.main.infoDictionary
        let ver = (info?["CFBundleShortVersionString"] as? String ?? "?") + " (" + (info?["CFBundleVersion"] as? String ?? "?") + ")"
        #if os(tvOS)
        let app = "tvos"
        #else
        let app = "ios"
        #endif
        let j: [String: Any] = [
            "app": app, "ver": ver, "os": UIDevice.current.systemName, "osv": UIDevice.current.systemVersion, "model": model,
            "title": title, "kind": "mpv", "playMs": Int(e.watched * 1000), "dropped": e.dropped, "stalls": e.stalls,
            "startMs": max(0, e.startMs), "bitrate": 0,
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: j), let url = URL(string: "https://filmfrei24.com/api/app-stats.php") else { return }
        var r = URLRequest(url: url); r.httpMethod = "POST"; r.httpBody = body
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        URLSession.shared.dataTask(with: r).resume()
    }

    private func teardownObservers() {
        if let obs, let p = player { p.removeTimeObserver(obs) }
        obs = nil
        if let endObs { NotificationCenter.default.removeObserver(endObs) }
        endObs = nil
        statusObs = nil
        rateObs = nil
    }

    // MARK: VTT (einfacher Parser für die deutschen Forced-Untertitel)

    private func loadVTT(_ url: String) async {
        guard let u = URL(string: url), let r = try? await URLSession.shared.data(from: u), let s = String(data: r.0, encoding: .utf8) else { return }
        func sec(_ x: String) -> Double {
            let p = x.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".").split(separator: ":").compactMap { Double($0) }
            return p.reversed().enumerated().reduce(0) { $0 + $1.element * pow(60, Double($1.offset)) }
        }
        var out: [(Double, Double, String)] = []
        for block in s.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n\n") {
            let lines = block.split(separator: "\n").map(String.init)
            guard let ti = lines.firstIndex(where: { $0.contains("-->") }) else { continue }
            let parts = lines[ti].components(separatedBy: "-->")
            guard parts.count == 2 else { continue }
            let end = parts[1].split(separator: " ").first.map(String.init) ?? parts[1]
            let text = lines[(ti + 1)...].joined(separator: "\n").replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            if !text.isEmpty { out.append((sec(parts[0]), sec(end), text)) }
        }
        cues = out
    }
}
