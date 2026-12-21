#if os(tvOS)
// FF24 Neu Apple TV (2026-12-21, Owner „falscher Player“): Oberfläche wie der /neu/-Player (ff24PlayerScreen.js):
// oben links kein Logo (Owner 21.12.: wie Netflix nur kurz die Altersfreigabe), runde dunkle Knöpfe oben rechts, großer runder Pause-Knopf in der Mitte,
// unten weiße Pillen (Intro überspringen / Nächste Folge) über der Zeile „0:00 ─── -1:23:45“.
// Pause wie Netflix: erst Steuerung, nach Ruhe abgedunkelt mit Logo + Beschreibung unten links, jede Taste holt die Steuerung zurück.
// Logik/Fernbedienung/Fokus-Kette bleiben im gemeinsamen PlayerModel.
import SwiftUI

struct NeuPlayerOverlay: View {
    @ObservedObject var m: PlayerModel
    let onReport: () -> Void
    private var key: Bool { m.keyMode }
    private func on(_ f: PF) -> Bool { key && m.focus == f }

    var body: some View {
        ZStack {
            if m.pausedLong && !m.visible, let i = m.info { pauseInfo(i).transition(.opacity) }
            Group {
                LinearGradient(stops: [.init(color: FF.bg.opacity(0.75), location: 0), .init(color: .clear, location: 0.22),
                                       .init(color: .clear, location: 0.62), .init(color: FF.bg.opacity(0.85), location: 1)],
                               startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                top
                if !m.loading { mid }
                timeRow
            }
            .opacity(m.visible ? 1 : 0)
            .animation(.easeInOut(duration: 0.25), value: m.visible)
            if m.loading && m.error == nil { ProgressView().tint(.white).scaleEffect(2) }
            pills
            if m.rating, let i = m.info, !i.fskR.isEmpty { rating(i).transition(.opacity) }
            if m.sheet != .none { PlayerSheet(m: m, L: PLayout(w: 1920, h: 1080)).transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.2), value: m.sheet)
        .animation(.easeInOut(duration: 0.5), value: m.pausedLong)
        .animation(.easeInOut(duration: 0.5), value: m.rating)
    }

    /// Netflix-Pause: Bild abgedunkelt, unten links „Du siehst gerade“, Logo, bei Serien Folge, Beschreibung
    private func pauseInfo(_ i: PlayInfo) -> some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(stops: [.init(color: .black.opacity(0.85), location: 0), .init(color: .black.opacity(0.45), location: 0.6), .init(color: .black.opacity(0.25), location: 1)],
                           startPoint: .leading, endPoint: .trailing).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                Text("Du siehst gerade").font(.tv(26, .medium)).foregroundColor(FF.text2).padding(.bottom, 18)
                if !i.logo.isEmpty {
                    Img(url: i.logo, mode: .fit, align: .bottomLeading).frame(width: 560, height: 180).padding(.bottom, 24)
                } else {
                    Text(i.title).font(.tv(60, .heavy)).foregroundColor(.white).lineLimit(2).minimumScaleFactor(0.7).padding(.bottom, 16)
                }
                if i.type == "s", !i.sub.isEmpty { Text(i.sub).font(.tv(30, .semibold)).foregroundColor(.white).lineLimit(1).padding(.bottom, 12) }
                if !i.desc.isEmpty {
                    Text(i.desc).font(.tv(28)).foregroundColor(.white).lineLimit(4).lineSpacing(8).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: 900, alignment: .leading)
            .padding(.leading, 110).padding(.bottom, 130)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).allowsHitTesting(false)
    }

    /// Altersfreigabe beim Start oben links wie Netflix: Strich + „FSK 16“ + Hinweise (Owner 21.12.: ganz oben in der Ecke)
    private func rating(_ i: PlayInfo) -> some View {
        VStack {
            HStack(alignment: .center, spacing: 22) {
                Rectangle().fill(FF.blue).frame(width: 5, height: i.fskD.isEmpty ? 56 : 90)
                VStack(alignment: .leading, spacing: 6) {
                    Text("FSK " + i.fskR).font(.tv(40, .semibold))
                    if !i.fskD.isEmpty { Text(i.fskD).font(.tv(24)).foregroundColor(Color.white.opacity(0.85)).lineLimit(2).frame(maxWidth: 820, alignment: .leading) }
                }
                Spacer()
            }
            Spacer()
        }
        .foregroundColor(.white).shadow(color: .black.opacity(0.8), radius: 6)
        .padding(.leading, 0).padding(.top, 0).allowsHitTesting(false)
    }

    private var top: some View {
        VStack {
            HStack(alignment: .top) {
                Spacer()
                HStack(spacing: 22) {
                    if m.showCcBtn { round(.cc) { Image(systemName: m.ccOn && m.hasCc ? "captions.bubble.fill" : "captions.bubble").font(.system(size: 30)) } }
                    round(.spd) { Text(spdTxt(m.speed)).font(.tv(26, .semibold)) }
                    round(.set) { Image(systemName: "flag").font(.system(size: 28)) }
                }
            }
            Spacer()
        }
        .padding(.horizontal, 58).padding(.top, 36)
    }

    private var mid: some View {
        let f = on(.play)
        return Group { if m.playing { Image(systemName: "pause.fill") } else { Image(systemName: "play.fill") } }
            .font(.system(size: 56)).foregroundColor(.white)
            .frame(width: 150, height: 150)
            .background(Circle().fill(Color(hex: 0x191E25, alpha: 0.55)))
            .overlay(Circle().stroke(Color.white, lineWidth: f ? 5 : 0).padding(-6))
            .scaleEffect(f ? 1.06 : 1).animation(.easeOut(duration: 0.12), value: f)
    }

    private var timeRow: some View {
        let shown = m.scrub ?? m.pos
        let f = on(.seek)
        let pct = m.dur > 0 ? min(1, max(0, shown / m.dur)) : 0
        let buf = m.dur > 0 ? min(1, max(0, m.buffered / m.dur)) : 0
        return VStack {
            Spacer()
            HStack(spacing: 26) {
                Text(ptime(shown)).monospacedDigit().frame(minWidth: 130)
                GeometryReader { g in
                    let h: CGFloat = f ? 12 : 7
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.25)).frame(height: h)
                        Capsule().fill(Color.white.opacity(0.35)).frame(width: g.size.width * buf, height: h)
                        Capsule().fill(FF.blue).frame(width: g.size.width * pct, height: h)
                        Circle().fill(Color.white).frame(width: f ? 30 : 20, height: f ? 30 : 20)
                            .overlay(Circle().stroke(FF.blue.opacity(0.9), lineWidth: f ? 4 : 0).padding(-4))
                            .offset(x: g.size.width * pct - (f ? 15 : 10))
                    }
                    .frame(height: 30).frame(maxHeight: .infinity)
                }
                .frame(height: 30)
                Text("-" + ptime(max(0, m.dur - shown))).monospacedDigit().frame(minWidth: 150)
            }
            .font(.tv(26, .medium)).foregroundColor(.white)
            .animation(.easeOut(duration: 0.12), value: f)
        }
        .padding(.horizontal, 58).padding(.bottom, 44)
    }

    /// Weiße Pillen rechts über der Zeitleiste, auch bei ausgeblendeter Steuerung (wie /neu/).
    private var pills: some View {
        VStack {
            Spacer()
            HStack(spacing: 18) {
                Spacer()
                if m.showNext && m.info?.next != nil {
                    pill(m.countdown >= 0 ? "Nächste Folge in \(m.countdown)" : "Nächste Folge", focused: m.focus == .nextGo && (key || !m.visible)) { m.playNext() }
                } else if m.showSkip {
                    pill(m.skipLabel, focused: m.focus == .skip && (key || !m.visible)) { m.skipIntro() }
                } else if m.visible, m.info?.next != nil {
                    pill("Nächste Folge", focused: on(.next)) { m.playNext() }
                }
            }
        }
        .padding(.horizontal, 58).padding(.bottom, 110)
    }

    private func pill(_ label: String, focused: Bool, action: @escaping () -> Void) -> some View {
        Text(label).font(.tv(26, .semibold)).foregroundColor(FF.bg).lineLimit(1).fixedSize()
            .padding(.horizontal, 34).frame(height: 66)
            .background(Capsule().fill(Color.white))
            .overlay(Capsule().stroke(Color.white, lineWidth: focused ? 4 : 0).padding(-7))
            .scaleEffect(focused ? 1.06 : 1).animation(.easeOut(duration: 0.12), value: focused)
            .onTapGesture(perform: action)
    }

    private func round<I: View>(_ f: PF, @ViewBuilder icon: () -> I) -> some View {
        let o = on(f)
        return icon().foregroundColor(.white)
            .frame(width: 76, height: 76)
            .background(Circle().fill(Color(hex: 0x191E25, alpha: 0.72)))
            .overlay(Circle().stroke(Color.white, lineWidth: o ? 4 : 0).padding(-6))
            .scaleEffect(o ? 1.06 : 1).animation(.easeOut(duration: 0.12), value: o)
    }
}
#endif
