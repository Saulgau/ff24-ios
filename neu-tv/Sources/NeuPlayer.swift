#if os(tvOS)
// FF24 Neu Apple TV (2026-12-21, Owner „falscher Player“): Oberfläche wie der /neu/-Player (ff24PlayerScreen.js):
// Logo oben links, runde dunkle Knöpfe oben rechts, großer runder Pause-Knopf in der Mitte,
// unten weiße Pillen (Intro überspringen / Nächste Folge) über der Zeile „0:00 ─── -1:23:45“.
// Logik/Fernbedienung/Fokus-Kette bleiben im gemeinsamen PlayerModel.
import SwiftUI

struct NeuPlayerOverlay: View {
    @ObservedObject var m: PlayerModel
    let onReport: () -> Void
    private var key: Bool { m.keyMode }
    private func on(_ f: PF) -> Bool { key && m.focus == f }

    var body: some View {
        ZStack {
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
            if m.sheet != .none { PlayerSheet(m: m, L: PLayout(w: 1920, h: 1080)).transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.2), value: m.sheet)
    }

    private var top: some View {
        VStack {
            HStack(alignment: .top) {
                if let i = m.info {
                    if !i.logo.isEmpty {
                        Img(url: i.logo, mode: .fit, align: .topLeading).frame(width: 420, height: 130)
                    } else {
                        Text(i.title).font(.tv(44, .bold)).foregroundColor(.white).lineLimit(1)
                    }
                }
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
