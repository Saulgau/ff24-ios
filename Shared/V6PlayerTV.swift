#if os(tvOS) && !FF24NEU
import SwiftUI

// 2026-12-29 Owner: Apple-TV-Player wie Foto/Video (Vorlage 13) und Website-TV-Player (web6/player-tv.css):
// Titel oben links, Zeitleiste unten mit heller Zeit-Pille am Knopf, Gesamtzeit rechts darunter, rechts über der
// Leiste zwei runde Knöpfe (⏮ „Am Anfang starten“, ⚙ „Einstellungen“) mit Beschriftung über dem fokussierten Knopf.
// ⚙ öffnet rechts das Glas-Fenster EINSTELLUNGEN (Foto IMG_1118 entzerrt: x 1230–1820, Unterkante y 893 über den Knöpfen, wächst nach oben);
// 29.12. 17:49 Owner: Titel, Leiste und Knöpfe bleiben dabei sichtbar. Pause/Play klein in der Mitte, FSK-Hinweis beim Start.
// Bedienung: PlayerModel.press + PlayerFocus (tv6-Kette: Pille · ⏮ ⚙ · Leiste).
struct PlayerOverlay6TV: View {
    @ObservedObject var m: PlayerModel
    private var key: Bool { m.keyMode }
    private func on(_ f: PF) -> Bool { key && m.focus == f }

    var body: some View {
        ZStack {
            if m.visible || m.sheet != .none {
                LinearGradient(stops: [.init(color: .black.opacity(0.6), location: 0), .init(color: .clear, location: 0.3),
                                       .init(color: .clear, location: 0.6), .init(color: .black.opacity(0.75), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .transition(.opacity).allowsHitTesting(false)
            }
            if m.loading && m.error == nil { Spinner5TV(size: 84) }
            if m.rating && !m.visible, let i = m.info, !i.fskR.isEmpty { rating(i).transition(.opacity) }
            if m.visible || m.sheet != .none { controls.transition(.opacity) }
            if !m.visible && m.sheet == .none {
                VStack { Spacer(); HStack { Spacer()
                    if m.showNext, let n = m.info?.next { nextPill(n, grey: false) }
                    else if m.showSkip { skipPill }
                } }
                .padding(.trailing, 96).padding(.bottom, 90)
            }
            if m.sheet != .none { Sheet6TV(m: m).transition(.opacity) }
        }
        .frame(width: TV6.W, height: TV6.H)
        .animation(.easeOut(duration: 0.22), value: m.visible)
        .animation(.easeOut(duration: 0.4), value: m.rating)
        .animation(.easeOut(duration: 0.2), value: m.sheet)
        .animation(.easeOut(duration: 0.15), value: m.focus)
    }

    private var controls: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 8) {
                if let i = m.info, let s = i.season {
                    Text("S\(s):F\(i.ep ?? 1) " + (i.sub.components(separatedBy: " · ").last ?? i.sub)).font(pf(22, .medium)).foregroundColor(.white.opacity(0.85)).lineLimit(1)
                }
                Text(m.info?.title ?? "").font(pf(34, .bold)).foregroundColor(.white).lineLimit(1)
            }
            .shadow(color: .black.opacity(0.5), radius: 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.leading, 96).padding(.top, 64)

            // Pause/Play klein in der Mitte (nur Anzeige, nicht fokussierbar)
            if !m.loading {
                Image(systemName: m.playing ? "pause.fill" : "play.fill").font(.system(size: 44)).foregroundColor(.white)
                    .frame(width: 96, height: 96).background(Circle().fill(Color.black.opacity(0.3)))
                    .opacity(m.playing ? 0 : 1)
                    .allowsHitTesting(false)
            }

            VStack(alignment: .trailing, spacing: 0) {
                HStack(alignment: .bottom, spacing: 26) {
                    Spacer()
                    if m.showNext, let n = m.info?.next { nextPill(n, grey: false) }
                    else if m.showSkip { skipPill }
                    else if let n = m.info?.next { nextPill(n, grey: true) }
                }
                .padding(.bottom, 26)
                HStack(alignment: .bottom, spacing: 22) {
                    Spacer()
                    roundBtn(.restart, "backward.end.fill", "Am Anfang starten")
                    roundBtn(.set, "gearshape.fill", "Einstellungen")
                }
                .padding(.bottom, 30)
                seekBar
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .padding(.horizontal, 96).padding(.bottom, 70)
        }
    }

    private func roundBtn(_ f: PF, _ icon: String, _ label: String) -> some View {
        let o = on(f)
        return VStack(spacing: 14) {
            Text(label).font(pf(18, .semibold)).foregroundColor(.white).lineLimit(1).fixedSize().opacity(o ? 1 : 0)
                .shadow(color: .black.opacity(0.6), radius: 4)
            Image(systemName: icon).font(.system(size: 26, weight: .semibold))
                .foregroundColor(o ? TV6.bg : .white)
                .frame(width: 66, height: 66)
                .background(Circle().fill(o ? AnyShapeStyle(Color.white) : AnyShapeStyle(Material.ultraThinMaterial)))
                .background(Circle().fill(Color.black.opacity(o ? 0 : 0.2)))
                .shadow(color: .white.opacity(o ? 0.3 : 0), radius: 14)
                .scaleEffect(o ? 1.12 : 1)
        }
        .frame(width: 66)
    }

    private var seekBar: some View {
        let dur = max(m.dur, 1)
        let shown = m.scrub ?? m.pos
        let f = on(.seek) || m.scrub != nil
        let frac = CGFloat(min(1, max(0, shown / dur)))
        let fwd = (m.scrub ?? m.pos) > m.pos + 0.5
        let bwd = (m.scrub ?? m.pos) < m.pos - 0.5
        return VStack(alignment: .trailing, spacing: 14) {
            GeometryReader { g in
                let w = g.size.width, h: CGFloat = f ? 8 : 6
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.3)).frame(height: h)
                    Capsule().fill(Color.white.opacity(0.45)).frame(width: w * CGFloat(min(1, m.buffered / dur)), height: h)
                    Capsule().fill(Color.white).frame(width: w * frac, height: h)
                    // Zeit-Pille sitzt auf dem Knopf der Leiste
                    let pill = HStack(spacing: 6) {
                        if bwd { Text("◂◂").font(pf(16, .bold)) }
                        Text(ptime(shown)).font(pf(20, .bold)).monospacedDigit()
                        if fwd { Text("▸▸").font(pf(16, .bold)) }
                    }
                    .foregroundColor(TV6.bg).padding(.horizontal, 14).frame(height: 38)
                    .background(Capsule().fill(Color.white))
                    .shadow(color: .black.opacity(0.4), radius: 6, y: 2)
                    .fixedSize()
                    pill.position(x: min(max(w * frac, 60), w - 60), y: 20)
                        .scaleEffect(f ? 1.06 : 1)
                }
                .frame(height: 40)
            }
            .frame(height: 40)
            Text(ptime(m.dur)).font(pf(20, .medium)).monospacedDigit().foregroundColor(.white.opacity(0.85))
        }
    }

    private func rating(_ i: PlayInfo) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 16) {
                Rectangle().fill(Color.white).frame(width: 4)
                VStack(alignment: .leading, spacing: 8) {
                    Text(i.fskR).font(pf(30, .bold))
                    if !i.fskD.isEmpty { Text(i.fskD).font(pf(22)).lineSpacing(4).fixedSize(horizontal: false, vertical: true) }
                }
            }.fixedSize(horizontal: false, vertical: true)
        }
        .foregroundColor(.white).shadow(color: .black.opacity(0.6), radius: 6)
        .frame(maxWidth: 900, alignment: .leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.leading, 96).padding(.top, 64)
        .allowsHitTesting(false)
    }

    /// grey = mitten in der Folge (Glas-Pille ohne Countdown); sonst weiß mit ablaufendem Balken
    private func nextPill(_ n: (season: Int, ep: Int, title: String, thumb: String), grey: Bool) -> some View {
        let f = grey ? on(.next) : (m.focus == .nextGo && (key || !m.visible))
        let total = Double(m.autoNextSeconds)
        let frac: Double = m.countdown >= 0 ? (total - Double(m.countdown)) / total : 0
        return HStack(spacing: 12) {
            Image(systemName: "play.fill").font(.system(size: 20, weight: .bold))
            Text((!grey && m.countdown >= 0 ? "\(m.nextLabel) in \(m.countdown)" : m.nextLabel).uppercased()).font(pf(20, .bold)).tracking(1.8).lineLimit(1).fixedSize()
        }
        .foregroundColor(grey && !f ? .white : TV6.bg).padding(.horizontal, 30).frame(height: 64)
        .background(
            ZStack(alignment: .leading) {
                if grey { Capsule().fill(f ? AnyShapeStyle(Color.white) : AnyShapeStyle(Material.ultraThinMaterial)) }
                else {
                    Capsule().fill(Color.white.opacity(0.75))
                    GeometryReader { g in Rectangle().fill(Color.white).frame(width: g.size.width * frac).animation(.linear(duration: 1), value: frac) }
                }
            }.clipShape(Capsule())
        )
        .shadow(color: .white.opacity(f ? 0.3 : 0), radius: 14)
        .shadow(color: .black.opacity(0.4), radius: 12, y: 6)
        .scaleEffect(f ? 1.08 : 1)
    }

    private var skipPill: some View {
        let f = m.focus == .skip && (key || !m.visible)
        return Text(m.skipLabel.uppercased()).font(pf(20, .bold)).tracking(2).foregroundColor(TV6.bg).lineLimit(1).fixedSize()
            .padding(.horizontal, 34).frame(height: 64)
            .background(Capsule().fill(Color.white.opacity(f ? 1 : 0.85)))
            .shadow(color: .white.opacity(f ? 0.3 : 0), radius: 14)
            .shadow(color: .black.opacity(0.4), radius: 12, y: 6)
            .scaleEffect(f ? 1.08 : 1)
    }
}

/// Glas-Fenster EINSTELLUNGEN rechts (Foto IMG_1118): Kopf in Großbuchstaben, Zeilen mit Wert + ›, Unterlisten mit ✓
struct Sheet6TV: View {
    @ObservedObject var m: PlayerModel
    var body: some View {
        let items = m.sheetItems()
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                if m.sheetBack { Image(systemName: "chevron.left").font(.system(size: 20, weight: .bold)) }
                Text((m.sheetTitle ?? "Einstellungen").uppercased()).font(pf(23, .bold)).tracking(1.4)
            }
            .foregroundColor(.white).padding(.horizontal, 30).padding(.top, 26).padding(.bottom, 14)
            VStack(spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.1.id) { n, it in row(it, focused: m.sheetFocus == n) }
            }
            .padding(.horizontal, 12).padding(.bottom, 14)
        }
        .frame(width: 590, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 28).fill(.ultraThinMaterial))
        .background(RoundedRectangle(cornerRadius: 28).fill(Color(hex: 0x1B2027).opacity(0.7)))
        .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 40, y: 20)
        // rechts, Unterkante bei 893 von 1080 (knapp über den runden Knöpfen, Owner 29.12.) – längere Listen wachsen nach oben
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .padding(.trailing, TV6.W - 1820).padding(.bottom, TV6.H - 893)
        .foregroundColor(.white)
    }

    private func row(_ it: SItem, focused f: Bool) -> some View {
        HStack(spacing: 16) {
            Text(it.label).font(pf(24, .semibold)).lineLimit(1).opacity(it.dis ? 0.5 : 1)
            Spacer(minLength: 10)
            if !it.value.isEmpty { Text(it.value).font(pf(22)).foregroundColor(f ? Color(hex: 0x3A4250) : TV6.text2).lineLimit(1).fixedSize() }
            if it.chevron { Image(systemName: "chevron.right").font(.system(size: 20, weight: .semibold)) }
            else if it.sel { Image(systemName: "checkmark").font(.system(size: 22, weight: .bold)) }
        }
        .foregroundColor(f ? TV6.dark : .white)
        .padding(.horizontal, 18).frame(height: 70)
        .background(RoundedRectangle(cornerRadius: 12).fill(f ? TV6.light : Color.clear))
        .scaleEffect(f ? 1.02 : 1)
        .animation(.easeOut(duration: 0.12), value: f)
    }
}
#endif
