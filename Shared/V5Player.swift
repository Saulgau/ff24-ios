#if os(iOS)
import SwiftUI

// 2026-12-26 Owner: Handy-Player im Aufbau der Vorlage (IMG_0697–0714, 0729–0733), wie Android PlayerUi5.kt.
// ✕ oben links (Glas), oben rechts Zahnrad (Glas), Mitte −10 · Play/Pause (beim Laden Lila-Kringel) · +10,
// unten Folgen-Zeile, Titel, Nächste Folge, Zeitleiste; weiße Pille „INTRO ÜBERSPRINGEN“; Menü-Karte oben rechts.
struct PlayerOverlay5: View {
    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    @ObservedObject var m: PlayerModel
    @State private var panel = ""      // "", main, audio, subs, speed
    @State private var drag: Double? = nil
    @State private var locked = false     // „Bedienelemente sperren“ (Vorlage IMG_0700)
    @State private var lockHint = false
    @State private var lastTap = Date.distantPast
    @State private var tapToggled = false
    @State private var pendingShow: Task<Void, Never>?
    @State private var seekStreak = 0
    @State private var flash = 0          // −1/+1: kleines Spul-Symbol am Rand (Vorlage IMG_0714)
    @State private var flashN = 0

    var body: some View {
        if locked { lockLayer } else { main }
    }

    private var lockLayer: some View {
        ZStack {
            Color.clear.contentShape(Rectangle()).ignoresSafeArea().onTapGesture { withAnimation { lockHint = true }; hideLockHint() }
            if lockHint {
                Button { withAnimation { locked = false; lockHint = false }; m.touched() } label: {
                    VStack(spacing: 8) {
                        Image(systemName: "lock.fill").font(.system(size: 20)).foregroundColor(.white).frame(width: 52, height: 52).glass5(Circle())
                        Text(tx("Tippen zum Entsperren")).font(.inter(12, .medium)).foregroundColor(.white)
                    }
                }.buttonStyle(Shrink5()).transition(.opacity)
            }
        }
    }
    private func hideLockHint() { mainAfter(2.5) { withAnimation { lockHint = false } } }

    private var main: some View {
        ZStack {
            Color.clear.contentShape(Rectangle()).ignoresSafeArea()
                // Owner: Ein Tipp muss SOFORT reagieren (vorher wartete iOS erst ab, ob ein Doppeltipp kommt → „30-mal drücken“-Gefühl).
                // Jetzt: Tipp schaltet sofort; kommt innerhalb 0,3 s ein zweiter Tipp, wird gespult und das Umschalten zurückgenommen.
                // 2026-12-27 Owner: Doppeltipp bei ausgeblendeter Steuerung = NUR spulen (kleines Symbol), keine Bedienelemente.
                // Daher: Steuerung einblenden erst nach 0,28 s (kommt ein 2. Tipp, wird nur gespult); ausblenden sofort.
                // Mehrere Tipps hintereinander sammeln sich (+10/+20/+30) und springen EINMAL – schont das Nachladen.
                .gesture(SpatialTapGesture().onEnded { v in
                    let now = Date()
                    let d = v.location.x < UIScreen.main.bounds.width / 2 ? -10 : 10
                    let gap = now.timeIntervalSince(lastTap)
                    if gap < 0.3 || (seekStreak > 0 && gap < 0.7) {
                        lastTap = now
                        pendingShow?.cancel(); pendingShow = nil
                        if tapToggled { m.tapScreen(); tapToggled = false }   // ersten Tipp rückgängig
                        m.tapSeek(Double(d)); showFlash(d)
                        seekStreak += 1
                    } else {
                        lastTap = now; seekStreak = 0
                        if !panel.isEmpty { panel = ""; tapToggled = false; return }
                        if m.visible { m.tapScreen(); tapToggled = true }
                        else {
                            tapToggled = false
                            pendingShow?.cancel()
                            pendingShow = Task { @MainActor in
                                try? await Task.sleep(nanoseconds: 280_000_000)
                                if !Task.isCancelled { m.tapScreen() }
                            }
                        }
                    }
                })
            Color.black.opacity(m.visible ? 0.42 : 0).ignoresSafeArea().allowsHitTesting(false).animation(.easeOut(duration: 0.22), value: m.visible)
            if m.loading && !m.visible { Spinner5(size: 46) }
            if flash != 0 {
                Image(systemName: flash < 0 ? "gobackward.10" : "goforward.10").font(.system(size: 22)).foregroundColor(.white.opacity(0.9))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: flash < 0 ? .leading : .trailing)
                    .padding(.horizontal, 44).allowsHitTesting(false).transition(.opacity)
            }
            // Owner 2026-12-26 (Vorlage IMG_0713): beim Start oben links Altersfreigabe + Hinweise, je mit farbigem Strich
            if m.rating && !m.visible, let i = m.info, !i.fskR.isEmpty { rating(i).transition(.opacity) }
            if m.visible { controls.transition(.opacity) }
            if !m.visible && m.showSkip { skipPill.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(.trailing, 40).padding(.bottom, 30) }
            // 2026-12-27 Owner: „Nächste Folge“ im Abspann fehlte im neuen Player (Countdown lief unsichtbar) – weiße Pille mit
            // ablaufendem Balken (5 s, nächste Staffel 10 s), immer sichtbar, auch wenn die Steuerung eingeblendet ist
            if m.showNext, let n = m.info?.next {
                nextPill(n, grey: false).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, 40).padding(.bottom, m.visible ? 96 : 30).transition(.opacity)
            }
            // Owner: Menü offen + irgendwo ins Bild tippen → nur Menü schließen (nicht Pause/Spulen auslösen)
            if !panel.isEmpty { Color.clear.contentShape(Rectangle()).ignoresSafeArea().onTapGesture { panel = "" } }
            if !panel.isEmpty { menu.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(.top, 22).padding(.trailing, 40).transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.2), value: m.visible)
        .animation(.easeOut(duration: 0.15), value: panel)
        .animation(.easeOut(duration: 0.4), value: m.rating)
        .onChange(of: panel) { p in if !p.isEmpty { m.touched() } }
    }

    private var controls: some View {
        ZStack {
            VStack {
                HStack {
                    // Owner 2026-12-26: ✕ traf oft daneben → Steuerung ging nur weg. Trefferfläche jetzt 60×60 (sichtbar weiter 36).
                    Button { m.onClose?() } label: { Image(systemName: "xmark").font(.system(size: 17, weight: .semibold)).foregroundColor(.white).frame(width: 36, height: 36).glass5().frame(width: 84, height: 80).contentShape(Rectangle()) }.buttonStyle(Shrink5())
                        .padding(.leading, -24).padding(.top, -22)
                    Spacer()
                    HStack(spacing: 16) {
                        AirPlayButton().frame(width: 24, height: 24)
                        Button { m.touched(); panel = panel.isEmpty ? "main" : "" } label: { Image(systemName: "gearshape.fill").font(.system(size: 19)).foregroundColor(.white).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    }.padding(.horizontal, 12).frame(height: 36).glass5(Capsule())
                }
                Spacer()
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        if let i = m.info, let s = i.season { Text("S\(s):F\(i.ep ?? 1) \(i.sub.components(separatedBy: " · ").last ?? i.sub)").font(.inter(11)).foregroundColor(.white).lineLimit(1) }
                        Text(m.info?.title ?? "").font(.inter(17, .semibold)).foregroundColor(.white).lineLimit(1)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 10) {
                        if m.showSkip { skipPill }
                        // Owner 2026-12-27: kein kleines Symbol mehr – dieselbe Pille wie im Abspann, nur grau (ohne Countdown)
                        if let n = m.info?.next, !m.showNext { nextPill(n, grey: true) }
                    }
                }
                seekBar.padding(.top, 12)
            }
            .padding(.horizontal, 40).padding(.vertical, 22)
            HStack(spacing: 46) {
                Button { m.touched(); m.seekBy(-10) } label: { Image(systemName: "gobackward.10").font(.system(size: 30)).foregroundColor(.white).frame(width: 70, height: 70).contentShape(Rectangle()) }
                Button { m.touched(); m.toggle() } label: {
                    ZStack {
                        if m.loading { Spinner5(size: 44) }
                        else { Image(systemName: m.playing ? "pause.fill" : "play.fill").font(.system(size: 44)).foregroundColor(.white) }
                    }.frame(width: 80, height: 80).contentShape(Rectangle())
                }
                Button { m.touched(); m.seekBy(10) } label: { Image(systemName: "goforward.10").font(.system(size: 30)).foregroundColor(.white).frame(width: 70, height: 70).contentShape(Rectangle()) }
            }
        }
    }

    private func showFlash(_ d: Int) {
        flashN += 1; let n = flashN
        withAnimation(.easeOut(duration: 0.12)) { flash = d < 0 ? -1 : 1 }
        mainAfter(0.7) { if n == flashN { withAnimation(.easeOut(duration: 0.25)) { flash = 0 } } }
    }

    private func rating(_ i: PlayInfo) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            bar(Text(i.fskR).font(.inter(17, .semibold)))
            if !i.fskD.isEmpty { bar(Text(i.fskD).font(.inter(15)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)) }
        }
        .foregroundColor(.white).shadow(color: .black.opacity(0.6), radius: 4)
        .frame(maxWidth: 620, alignment: .leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.leading, 60).padding(.top, 20)
        .allowsHitTesting(false)
    }
    private func bar<T: View>(_ t: T) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Rectangle().fill(V5.accent).frame(width: 3)
            t
        }.fixedSize(horizontal: false, vertical: true)
    }

    /// grey = mitten in der Folge bei eingeblendeter Steuerung: graue Glas-Pille, weiße Schrift, ohne Countdown, Tipp = sofort weiter
    private func nextPill(_ n: (season: Int, ep: Int, title: String, thumb: String), grey: Bool) -> some View {
        let total = Double(m.autoNextSeconds)
        let frac: Double = m.countdown >= 0 ? (total - Double(m.countdown)) / total : 0
        return Button { m.playNext() } label: {
            HStack(spacing: 10) {
                Image(systemName: "play.fill").font(.system(size: 14, weight: .bold))
                Text((!grey && m.countdown >= 0 ? "\(m.nextLabel) in \(m.countdown)" : m.nextLabel).uppercased()).font(.inter(12, .bold)).tracking(1.4)
            }
            .foregroundColor(grey ? .white : .black).padding(.horizontal, 20).frame(height: 44)
            .background(
                ZStack(alignment: .leading) {
                    if grey { Capsule().fill(Color.white.opacity(0.22)) }
                    else {
                        Capsule().fill(Color.white.opacity(0.75))
                        GeometryReader { g in Rectangle().fill(Color.white).frame(width: g.size.width * frac).animation(.linear(duration: 1), value: frac) }
                    }
                }.clipShape(Capsule())
            )
            .padding(.vertical, 8).contentShape(Rectangle())
        }.buttonStyle(Shrink5())
    }

    private var skipPill: some View {
        Button { m.skipIntro() } label: {
            Text(m.skipLabel.uppercased()).font(.inter(12, .bold)).tracking(1.6).foregroundColor(.black).padding(.horizontal, 20).frame(height: 42).background(Capsule().fill(Color.white))
        }.buttonStyle(Shrink5())
    }

    private var seekBar: some View {
        let dur = max(m.dur, 1)
        let shown = drag ?? (m.scrub ?? m.pos)
        return HStack(spacing: 10) {
            Text(fmt(shown)).font(.inter(11)).foregroundColor(V5.text2).frame(width: 44, alignment: .leading)
            GeometryReader { g in
                let w = g.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.3)).frame(height: 4)
                    Capsule().fill(Color.white.opacity(0.45)).frame(width: w * CGFloat(min(1, m.buffered / dur)), height: 4)
                    Capsule().fill(V5.accent).frame(width: w * CGFloat(min(1, shown / dur)), height: 4)
                    Circle().fill(Color.white).frame(width: 14, height: 14).offset(x: w * CGFloat(min(1, shown / dur)) - 7)
                }
                .frame(maxHeight: .infinity).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in m.touched(); drag = max(0, min(dur, Double(v.location.x / w) * dur)) }
                    .onEnded { _ in if let d = drag { m.seekTo(d) }; drag = nil })
            }.frame(height: 28)
            Text(fmt(m.dur)).font(.inter(11)).foregroundColor(V5.text2)
        }
    }

    private func fmt(_ s: Double) -> String {
        let t = Int(max(0, s)); let h = t / 3600, mi = (t % 3600) / 60, se = t % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, mi, se) : String(format: "%d:%02d", mi, se)
    }

    private var menu: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch panel {
            case "audio":
                head("Audio-Sprachen")
                let opts = m.audioOpts.isEmpty ? [(name: "Deutsch", on: true)] : m.audioOpts
                ForEach(Array(opts.enumerated()), id: \.offset) { i, o in item(o.name, check: o.on) { m.sheetAct("au:\(i)"); panel = "" } }
            case "subs":
                head("Untertitel")
                item("Aus", check: !(m.ccOn && m.hasCc)) { m.sheetAct("cc:0"); panel = "" }
                if m.hasCc { item("Deutsch [Forced]", check: m.ccOn) { m.sheetAct("cc:1"); panel = "" } }
            case "speed":
                head("Geschwindigkeit")
                ForEach([Float(0.75), 1, 1.25, 1.5, 2], id: \.self) { r in item(spdTxt(r), check: m.speed == r) { m.setSpeed(r); panel = "" } }
            default:
                item("Audio-Sprachen", arrow: true) { panel = "audio" }
                item("Untertitel", arrow: true) { panel = "subs" }
                item("Geschwindigkeit", value: spdTxt(m.speed), arrow: true) { panel = "speed" }
                Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1).padding(.vertical, 4)
                Button { panel = ""; withAnimation { locked = true; lockHint = true }; m.tapScreen(); hideLockHint() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.fill").font(.system(size: 12))
                        Text(tx("Bedienelemente sperren")).font(.inter(13))
                    }.foregroundColor(V5.text2).frame(maxWidth: .infinity).padding(.vertical, 8)
                }
            }
        }
        .padding(.vertical, 8).frame(width: 240)
        .background(RoundedRectangle(cornerRadius: 16).fill(.ultraThinMaterial)).background(RoundedRectangle(cornerRadius: 16).fill(Color(hex: 0x222428, alpha: 0.8)))
    }
    private func head(_ t: String) -> some View {
        Button { panel = "main" } label: {
            VStack(alignment: .leading, spacing: 10) {
                Text(t).font(.inter(15, .semibold)).foregroundColor(.white).padding(.top, 6)
                Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1)
            }.padding(.horizontal, 16)
        }
    }
    private func item(_ l: String, value: String? = nil, check: Bool = false, arrow: Bool = false, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            HStack(spacing: 0) {
                Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)).foregroundColor(V5.accent).opacity(check ? 1 : 0).frame(width: 28, alignment: .leading)
                Text(l).font(.inter(15)).foregroundColor(.white).lineLimit(1)
                Spacer()
                if let value { Text(value).font(.inter(13)).foregroundColor(V5.text2).padding(.trailing, 6) }
                if arrow { Image(systemName: "chevron.right").font(.system(size: 12)).foregroundColor(V5.text2) }
            }.padding(.horizontal, 16).padding(.vertical, 10).contentShape(Rectangle())
        }
    }
}
#endif
