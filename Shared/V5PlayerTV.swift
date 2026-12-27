#if os(tvOS)
import SwiftUI

// 2026-12-27 Owner: Apple TV bekommt den neuen Player wie das iPhone (V5Player.swift), nur ohne „Bedienelemente sperren“.
// Aufbau wie am Handy: oben links Zurück (Glas), oben rechts Glas-Leiste UT · Tempo · Zahnrad, Mitte Play/Pause (beim Laden
// Lila-Kringel), unten links Folge + Titel, rechts weiße/graue Pillen, darunter die Lila-Zeitleiste.
// Bedienung bleibt die bewährte Fernbedienungs-Logik aus PlayerModel.press / PlayerFocus (Fokus = m.focus).
struct PlayerOverlay5TV: View {
    @ObservedObject var m: PlayerModel
    let L: PLayout
    private var key: Bool { m.keyMode }
    private func on(_ f: PF) -> Bool { key && m.focus == f }

    var body: some View {
        ZStack {
            Color.black.opacity(m.visible ? 0.42 : 0).ignoresSafeArea().allowsHitTesting(false)
            if m.loading && m.error == nil && !m.visible { Spinner5TV(size: 84) }
            if m.rating && !m.visible, let i = m.info, !i.fskR.isEmpty { rating(i).transition(.opacity) }
            if m.visible { controls.transition(.opacity) }
            // Intro überspringen / Nächste Folge (Abspann, mit Countdown) auch bei ausgeblendeter Steuerung
            if !m.visible {
                VStack { Spacer(); HStack { Spacer()
                    if m.showNext, let n = m.info?.next { nextPill(n, grey: false) }
                    else if m.showSkip { skipPill }
                } }
                .padding(.trailing, 20).padding(.bottom, 20)
            }
            if m.sheet != .none { PlayerSheet(m: m, L: L).transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.22), value: m.visible)
        .animation(.easeOut(duration: 0.4), value: m.rating)
        .animation(.easeOut(duration: 0.2), value: m.sheet)
        .animation(.easeOut(duration: 0.15), value: m.focus)
    }

    private var controls: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                glassCircle(.close) { Image(systemName: "chevron.left").font(.system(size: 30, weight: .bold)) }
                Spacer()
                HStack(spacing: 10) {
                    if m.showCcBtn { barBtn(.cc) { Image(systemName: m.ccOn && m.hasCc ? "captions.bubble.fill" : "captions.bubble").font(.system(size: 30)) } }
                    barBtn(.spd, wide: true) { Text(spdTxt(m.speed)).font(pf(28, .semibold)).lineLimit(1).fixedSize() }
                    barBtn(.set) { Image(systemName: "gearshape.fill").font(.system(size: 30)) }
                }
                .padding(.horizontal, 10).frame(height: 84).background(Capsule().fill(.ultraThinMaterial)).background(Capsule().fill(Color.black.opacity(0.25)))
            }
            Spacer()
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    if let i = m.info, let s = i.season { Text("S\(s):F\(i.ep ?? 1) \(i.sub.components(separatedBy: " · ").last ?? i.sub)").font(pf(24)).foregroundColor(.white.opacity(0.9)).lineLimit(1) }
                    Text(m.info?.title ?? "").font(pf(38, .semibold)).foregroundColor(.white).lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 16) {
                    if m.showNext, let n = m.info?.next { nextPill(n, grey: false) }
                    else if m.showSkip { skipPill }
                    // wie iPhone: mitten in der Folge graue Pille ohne Countdown, OK = sofort weiter
                    else if let n = m.info?.next { nextPill(n, grey: true) }
                }
            }
            seekBar.padding(.top, 26)
        }
        .overlay(playBtn)
    }

    private var playBtn: some View {
        let f = on(.play)
        return ZStack {
            Circle().fill(Color.white.opacity(f ? 0.22 : 0)).frame(width: 150, height: 150)
            if m.loading { Spinner5TV(size: 92) }
            else { Image(systemName: m.playing ? "pause.fill" : "play.fill").font(.system(size: 72)).foregroundColor(.white) }
        }
        .overlay(Circle().stroke(Color.white, lineWidth: f ? 4 : 0).frame(width: 150, height: 150))
        .scaleEffect(f ? 1.1 : 1)
        .allowsHitTesting(false)
    }

    /// Zurück oben links: Glas-Kreis, Fokus = weiß mit dunklem Symbol
    private func glassCircle<I: View>(_ f: PF, @ViewBuilder icon: () -> I) -> some View {
        let o = on(f)
        return icon().foregroundColor(o ? .black : .white).frame(width: 84, height: 84)
            .background(Circle().fill(o ? AnyShapeStyle(Color.white) : AnyShapeStyle(Material.ultraThinMaterial)))
            .background(Circle().fill(Color.black.opacity(o ? 0 : 0.25)))
            .scaleEffect(o ? 1.1 : 1)
    }

    private func barBtn<I: View>(_ f: PF, wide: Bool = false, @ViewBuilder icon: () -> I) -> some View {
        let o = on(f)
        return icon().foregroundColor(o ? .black : .white)
            .padding(.horizontal, wide ? 16 : 0).frame(minWidth: 66, minHeight: 66, maxHeight: 66)
            .background(Capsule().fill(o ? Color.white : Color.clear))
            .scaleEffect(o ? 1.08 : 1)
    }

    private func rating(_ i: PlayInfo) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            bar(Text(i.fskR).font(pf(34, .semibold)))
            if !i.fskD.isEmpty { bar(Text(i.fskD).font(pf(28)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)) }
        }
        .foregroundColor(.white).shadow(color: .black.opacity(0.6), radius: 6)
        .frame(maxWidth: 1000, alignment: .leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }
    private func bar<T: View>(_ t: T) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Rectangle().fill(TV5.accent).frame(width: 5)
            t
        }.fixedSize(horizontal: false, vertical: true)
    }

    /// grey = mitten in der Folge (graue Glas-Pille, weiße Schrift, ohne Countdown); sonst weiß mit ablaufendem Balken
    private func nextPill(_ n: (season: Int, ep: Int, title: String, thumb: String), grey: Bool) -> some View {
        let f = grey ? on(.next) : (m.focus == .nextGo && (key || !m.visible))
        let total = Double(m.autoNextSeconds)
        let frac: Double = m.countdown >= 0 ? (total - Double(m.countdown)) / total : 0
        return HStack(spacing: 14) {
            Image(systemName: "play.fill").font(.system(size: 24, weight: .bold))
            Text((!grey && m.countdown >= 0 ? "\(m.nextLabel) in \(m.countdown)" : m.nextLabel).uppercased()).font(pf(24, .bold)).tracking(2).lineLimit(1).fixedSize()
        }
        .foregroundColor(grey && !f ? .white : .black).padding(.horizontal, 34).frame(height: 76)
        .background(
            ZStack(alignment: .leading) {
                if grey { Capsule().fill(f ? Color.white : Color.white.opacity(0.22)) }
                else {
                    Capsule().fill(Color.white.opacity(0.75))
                    GeometryReader { g in Rectangle().fill(Color.white).frame(width: g.size.width * frac).animation(.linear(duration: 1), value: frac) }
                }
            }.clipShape(Capsule())
        )
        .overlay(Capsule().stroke(TV5.accent, lineWidth: f && !grey ? 4 : 0))
        .shadow(color: .black.opacity(0.4), radius: 12, y: 6)
        .scaleEffect(f ? 1.08 : 1)
    }

    private var skipPill: some View {
        let f = m.focus == .skip && (key || !m.visible)
        return Text(m.skipLabel.uppercased()).font(pf(24, .bold)).tracking(2.4).foregroundColor(.black).lineLimit(1).fixedSize()
            .padding(.horizontal, 34).frame(height: 76).background(Capsule().fill(Color.white))
            .overlay(Capsule().stroke(TV5.accent, lineWidth: f ? 4 : 0))
            .shadow(color: .black.opacity(0.4), radius: 12, y: 6)
            .scaleEffect(f ? 1.08 : 1)
    }

    private var seekBar: some View {
        let dur = max(m.dur, 1)
        let shown = m.scrub ?? m.pos
        let f = on(.seek) || m.scrub != nil
        return HStack(spacing: 22) {
            Text(fmt(shown)).font(pf(26, .medium)).monospacedDigit().foregroundColor(.white).frame(minWidth: 110, alignment: .leading)
            GeometryReader { g in
                let w = g.size.width, h: CGFloat = f ? 12 : 8
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.3)).frame(height: h)
                    Capsule().fill(Color.white.opacity(0.45)).frame(width: w * CGFloat(min(1, m.buffered / dur)), height: h)
                    Capsule().fill(TV5.accent).frame(width: w * CGFloat(min(1, shown / dur)), height: h)
                    Circle().fill(Color.white).frame(width: f ? 34 : 22, height: f ? 34 : 22).offset(x: w * CGFloat(min(1, shown / dur)) - (f ? 17 : 11))
                        .shadow(color: .black.opacity(0.4), radius: 4)
                }.frame(maxHeight: .infinity)
            }.frame(height: 40)
            Text("-" + fmt(max(0, m.dur - shown))).font(pf(26, .medium)).monospacedDigit().foregroundColor(TV5.text2).frame(minWidth: 110, alignment: .trailing)
        }
    }

    private func fmt(_ s: Double) -> String {
        let t = Int(max(0, s)); let h = t / 3600, mi = (t % 3600) / 60, se = t % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, mi, se) : String(format: "%d:%02d", mi, se)
    }
}

/// Lila-Kringel wie am Handy (Spinner5), Fernseh-Größe
struct Spinner5TV: View {
    var size: CGFloat = 84
    @State private var a = 0.0
    var body: some View {
        Circle().trim(from: 0, to: 0.83)
            .stroke(AngularGradient(colors: [.clear, TV5.accent.opacity(0.3), TV5.accent], center: .center, startAngle: .degrees(0), endAngle: .degrees(300)),
                    style: StrokeStyle(lineWidth: size / 14, lineCap: .round))
            .frame(width: size, height: size).rotationEffect(.degrees(a))
            .onAppear { withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { a = 360 } }
            .allowsHitTesting(false)
    }
}
#endif
