#if os(iOS) && !FF24NEU
import SwiftUI

// 2026-12-30 Owner: Live TV am iPhone wie die Website am Handy (filmfrei24.com/#/live): Vorschau oben, Sendungsinfo,
// darunter das Programm (1,5 Std. sichtbar, seitlich wischen = später). Sender antippen = sofort Vollbild (quer),
// spätere Sendung antippen = Info oben. Vollbild: nur Uhr oben rechts + ✕, hoch/runter wischen = umschalten,
// Tippen = Infoleiste 5 s, lange drücken = 10 s. Werte vom Server (LiveCfg).

struct Live5: View {
    @ObservedObject private var m = LiveModel.shared
    @EnvironmentObject var router: Router
    @State private var selCh: String?
    @State private var selS: Double?
    @State private var infoP: LiveProgInfo?
    @State private var full = false

    var body: some View {
        VStack(spacing: 0) {
            TopBar5(title: LiveCfg.title, back: { router.switchTab("home") })
            Group {
                switch m.state {
                case .ok: content
                case .login: msg(LiveCfg.s("msgLogin", "Melde dich an, um alle Sender live mit Programm zu schauen."), button: "Anmelden") { router.switchTab("mein") }
                case .off: msg(LiveCfg.s("msgOff", "Live TV ist gerade nicht verfügbar."), button: nil, action: nil)
                case .failed(let e): msg("Live TV ist gerade nicht erreichbar (\(e)).", button: "Nochmal versuchen") { Task { await m.load(force: true); startPlayback() } }
                default: Spinner5(size: 40).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(V5.bg.ignoresSafeArea())
        .task {
            m.start()
            await m.load(force: true)
            startPlayback()
        }
        .onDisappear { if !full { m.stop() } }
        .fullScreenCover(isPresented: $full) { LiveFull5 { full = false } }
        .sheet(item: $infoP) { i in LiveProgInfo5(i: i, now: m.now) }
    }

    private func startPlayback() {
        guard m.state == .ok, let c = m.cur.flatMap({ cur in m.ch.first { $0.id == cur.id } }) ?? m.ch.first else { return }
        if m.player.currentItem == nil || m.cur?.id != c.id { m.tune(c) } else { m.player.play() }
    }

    private func pick(_ c: LiveCh) {
        if m.cur?.id != c.id { m.tune(c) }
        selCh = nil; selS = nil
        m.showBar()
        full = true
    }

    private var content: some View {
        GeometryReader { g in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    preview.frame(width: g.size.width, height: g.size.width * 9 / 16)
                        .contentShape(Rectangle())
                        .onTapGesture { if let c = m.cur { pick(c) } }
                    info.padding(.horizontal, 16)
                    guide(width: g.size.width)
                }
                .padding(.bottom, 40)
            }
        }
    }

    private var preview: some View {
        ZStack(alignment: .topTrailing) {
            Color.black
            LiveVideo(player: m.player)
            if m.loading && m.error == nil { Spinner5(size: 40).frame(maxWidth: .infinity, maxHeight: .infinity) }
            if let e = m.error {
                Text(e).font(.inter(13, .medium)).foregroundColor(.white).padding(.horizontal, 14).padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 10).fill(V5.bg.opacity(0.85)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 14, weight: .bold)).foregroundColor(.white)
                .frame(width: 32, height: 32).glass5().padding(10)
        }
        .clipped()
    }

    private var info: some View {
        let c = m.ch.first { $0.id == (selCh ?? m.cur?.id) } ?? m.cur
        return Group {
            if let c {
                let p: LiveProg? = selS.flatMap { s in c.epg.first { $0.s == s } } ?? c.at(m.now)
                let live = p.map { $0.s <= m.now && m.now < $0.e } ?? false
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        LiveLogo(c: c, font: .inter(10, .bold)).frame(width: 46, height: 26)
                            .frame(width: 58, height: 34).background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x0F131A)))
                        Text("\(c.nr)").font(.inter(12, .bold)).foregroundColor(Color(hex: 0x6B7280))
                        Text(c.name).font(.inter(14, .bold)).foregroundColor(V5.text2).lineLimit(1)
                        Spacer(minLength: 0)
                        if LiveCfg.b("clock", true) { Text(LiveFmt.t(m.now)).font(.inter(15, .bold)).monospacedDigit().foregroundColor(.white) }
                    }
                    Text(p?.t ?? c.name).font(.inter(22, .bold)).foregroundColor(.white).lineLimit(2)
                    if let p {
                        Text(LiveFmt.line(p, now: m.now)).font(.inter(13)).foregroundColor(V5.text2)
                        if live { LiveBarLine(pct: LiveFmt.pct(p, m.now), h: 4) }
                        if LiveCfg.b("showDesc", true) && !p.d.isEmpty {
                            Text(p.d).font(.inter(14)).foregroundColor(Color(hex: 0xC9CCD1)).lineLimit(3).lineSpacing(2)
                        }
                    } else {
                        Text("Für diesen Sender gibt es gerade keine Programminfos.").font(.inter(14)).foregroundColor(V5.text2)
                    }
                }
            }
        }
    }

    private func guide(width: CGFloat) -> some View {
        let chW: CGFloat = 92, rowH: CGFloat = 60, gap: CGFloat = 6
        let span = max(0.5, LiveCfg.n("spanHPhone", 1.5)) * 3600
        let gw = width - 12 - chW - 8
        let pps = gw / CGFloat(span)
        // Owner 30.12.: Handy startet 30 Min. vor jetzt (laufende Sendung lesbar), nach links bis 2 Std. zurück wischbar
        let lead = max(0, LiveCfg.n("nowLeadMinPhone", 30)) * 60
        let back = max(lead, max(0, LiveCfg.n("backHPhone", 2)) * 3600)
        let t0 = m.now - back
        let end = m.ch.flatMap { $0.epg.map(\.e) }.max() ?? (m.now + span)
        let t1 = max(t0 + span, min(end, m.now + max(24, LiveCfg.n("hoursPhone", 48)) * 3600))
        let totalW = CGFloat(t1 - t0) * pps
        let gridH = 22 + CGFloat(m.ch.count) * (rowH + gap)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("Programm").font(.inter(19, .bold)).foregroundColor(.white)
                Text(LiveFmt.day.string(from: Date(timeIntervalSince1970: m.now))).font(.inter(13)).foregroundColor(V5.text2)
            }
            .padding(.horizontal, 12)
            HStack(alignment: .top, spacing: 8) {
                VStack(spacing: gap) {
                    Color.clear.frame(height: 22 - gap)
                    ForEach(m.ch) { c in
                        Button { pick(c) } label: {
                            VStack(spacing: 3) {
                                LiveLogo(c: c, font: .inter(10, .bold)).frame(width: 52, height: 26)
                                Text(c.name).font(.inter(10, .semibold)).foregroundColor(m.cur?.id == c.id ? .white : Color(hex: 0xCFD3D8)).lineLimit(1)
                            }
                            .frame(width: chW, height: rowH)
                            .background(RoundedRectangle(cornerRadius: 10).fill(m.cur?.id == c.id ? LiveCfg.accent.opacity(0.16) : Color.clear))
                        }
                        .buttonStyle(Shrink5())
                    }
                }
                .frame(width: chW)
                ScrollViewReader { sp in
                ScrollView(.horizontal, showsIndicators: false) {
                    ZStack(alignment: .topLeading) {
                        HStack(spacing: 0) {
                            Color.clear.frame(width: CGFloat(back - lead) * pps, height: 1)
                            Color.clear.frame(width: 1, height: 1).id("lvstart")
                        }
                        VStack(alignment: .leading, spacing: gap) {
                            ZStack(alignment: .topLeading) {
                                ForEach(stride(from: ceil((t0 + 300) / 1800) * 1800, to: t1, by: 1800).map { $0 }, id: \.self) { mk in
                                    HStack(spacing: 4) {
                                        Rectangle().fill(Color.white.opacity(0.18)).frame(width: 1, height: 14)
                                        Text(LiveFmt.t(mk)).font(.inter(11)).foregroundColor(V5.text2).monospacedDigit()
                                    }
                                    .padding(.leading, CGFloat(mk - t0) * pps)
                                }
                            }
                            .frame(width: totalW, height: 22 - gap, alignment: .topLeading)
                            ForEach(m.ch) { c in
                                row(c, t0: t0, t1: t1, pps: pps, rowH: rowH).frame(width: totalW, height: rowH, alignment: .topLeading)
                            }
                        }
                        if m.now >= t0 && m.now < t1 {
                            Rectangle().fill(Color.white).frame(width: 2, height: gridH)
                                .padding(.leading, CGFloat(m.now - t0) * pps).allowsHitTesting(false)
                        }
                    }
                    .frame(width: totalW, alignment: .topLeading)
                }
                .onAppear { DispatchQueue.main.async { sp.scrollTo("lvstart", anchor: .leading) } }
                .onChange(of: full) { on in if on { sp.scrollTo("lvstart", anchor: .leading) } }
                }
                .frame(width: gw)
            }
            .padding(.leading, 12)
        }
        .padding(.vertical, 14)
        .background(Color(hex: 0x0D1118))
        .overlay(VStack { Divider().background(Color.white.opacity(0.07)); Spacer(); Divider().background(Color.white.opacity(0.07)) })
    }

    private func row(_ c: LiveCh, t0: Double, t1: Double, pps: CGFloat, rowH: CGFloat) -> some View {
        let progs = c.epg.filter { $0.e > t0 && $0.s < t1 }
        let now = m.now
        return ZStack(alignment: .topLeading) {
            if progs.isEmpty {
                Text("Keine Programminfos").font(.inter(12, .medium)).foregroundColor(Color(hex: 0x6B7280))
                    .padding(.horizontal, 10).frame(width: CGFloat(t1 - t0) * pps - 4, height: rowH, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x161B23)))
            }
            ForEach(progs, id: \.self) { p in
                let l = CGFloat(max(p.s, t0) - t0) * pps
                let w = max(8, CGFloat(min(p.e, t1) - max(p.s, t0)) * pps - 4)
                let live = p.s <= now && now < p.e, past = p.e <= now
                let sel = selCh == c.id && selS == p.s
                Button {
                    if live || past { pick(c) } else if sel { infoP = LiveProgInfo(c: c, p: p) } else { selCh = c.id; selS = p.s }   // 2. Tippen = ganze Info
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.t).font(.inter(13, .semibold)).foregroundColor(.white).lineLimit(1)
                        Text(LiveFmt.t(p.s) + " – " + LiveFmt.t(p.e)).font(.inter(10)).foregroundColor(sel ? .white.opacity(0.85) : Color(hex: 0x8B9097)).lineLimit(1)
                    }
                    .padding(.horizontal, w > 30 ? 10 : 2)
                    .frame(width: w, height: rowH, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 10).fill(
                            sel ? AnyShapeStyle(LinearGradient(colors: [LiveCfg.accent2, LiveCfg.accent], startPoint: .topLeading, endPoint: .bottomTrailing))
                                : AnyShapeStyle(live ? Color(hex: 0x1F2530) : Color(hex: 0x161B23))
                        )
                    )
                    // kein Balken in den Sendungen – der weiße Jetzt-Strich zeigt den Fortschritt
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .opacity(past ? 0.45 : 1)
                }
                .buttonStyle(Shrink5())
                .padding(.leading, l)
            }
        }
    }

    private func msg(_ text: String, button: String?, action: (() -> Void)?) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "play.tv").font(.system(size: 52, weight: .medium)).foregroundColor(LiveCfg.accent)
            Text(LiveCfg.title).font(.inter(24, .bold)).foregroundColor(.white)
            Text(text).font(.inter(15)).foregroundColor(V5.text2).multilineTextAlignment(.center).frame(maxWidth: 320)
            if let button, let action {
                Button(action: action) {
                    Text(button).font(.inter(15, .semibold)).foregroundColor(.white).padding(.horizontal, 22).frame(height: 42)
                        .background(Capsule().fill(V5.chip)).overlay(Capsule().stroke(V5.chipLine, lineWidth: 1))
                }
                .buttonStyle(Shrink5()).padding(.top, 6)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Vollbild (quer)

struct LiveFull5: View {
    @ObservedObject private var m = LiveModel.shared
    let close: () -> Void
    @State private var drag: CGFloat = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            LiveVideo(player: m.player).ignoresSafeArea()
            if m.loading && m.error == nil { Spinner5(size: 46) }
            if let e = m.error {
                Text(e).font(.inter(14, .medium)).foregroundColor(.white).padding(.horizontal, 16).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(V5.bg.opacity(0.85)))
            }
            VStack(spacing: 0) {
                HStack(alignment: .center) {
                    Button(action: close) {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundColor(.white).frame(width: 36, height: 36).glass5()
                    }
                    .buttonStyle(Shrink5())
                    .opacity(m.barVisible ? 1 : 0)
                    Spacer()
                    if LiveCfg.fsClock(barVisible: m.barVisible) {
                        Text(LiveFmt.t(m.now)).font(.inter(20, .bold)).monospacedDigit().foregroundColor(.white).shadow(color: .black.opacity(0.7), radius: 6)
                    }
                }
                .padding(.horizontal, 24).padding(.top, 14)
                Spacer()
                if m.barVisible, let c = m.cur {
                    LiveInfoBar5(c: c, now: m.now).padding(.horizontal, 24).padding(.bottom, 14)
                        .transition(.opacity.combined(with: .offset(y: 12)))
                }
            }
            .animation(.easeOut(duration: 0.25), value: m.barVisible)
        }
        .contentShape(Rectangle())
        .onTapGesture { if m.barVisible { m.barUntil = .distantPast } else { m.showBar() } }
        .onLongPressGesture(minimumDuration: LiveCfg.n("longPressMs", 550) / 1000) { m.showBar(long: true) }
        .gesture(
            DragGesture(minimumDistance: 30).onEnded { v in
                let dy = v.translation.height, dx = v.translation.width
                if abs(dy) > abs(dx) && abs(dy) > 50 { m.zap(dy < 0 ? 1 : -1) }
            }
        )
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear { Orientation.landscape(true); m.showBar() }
        .onDisappear { Orientation.landscape(false, animated: false) }
    }
}

struct LiveInfoBar5: View {
    let c: LiveCh
    let now: Double
    var body: some View {
        let p = c.at(now)
        let nx = c.next(after: now, Int(LiveCfg.n("nextCount", 2)))
        HStack(spacing: 14) {
            LiveLogo(c: c, font: .inter(16, .heavy)).frame(width: 84, height: 34)
            Rectangle().fill(Color.white.opacity(0.12)).frame(width: 1, height: 44)
            VStack(alignment: .leading, spacing: 4) {
                if let p {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(LiveFmt.t(p.s) + " – " + LiveFmt.t(p.e)).font(.inter(12)).foregroundColor(V5.text2).monospacedDigit()
                        Text(p.t).font(.inter(17, .bold)).foregroundColor(.white).lineLimit(1)
                    }
                    LiveBarLine(pct: LiveFmt.pct(p, now), h: 3).padding(.top, 4)
                } else {
                    Text(c.name).font(.inter(17, .bold)).foregroundColor(.white)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let n = nx.first {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Danach · " + LiveFmt.t(n.s)).font(.inter(11)).foregroundColor(V5.text2)
                    Text(n.t).font(.inter(13, .semibold)).foregroundColor(.white).lineLimit(1)
                }
                .frame(maxWidth: 200, alignment: .leading)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: 760)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 16).fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 16).fill(Color(hex: 0x0E1118).opacity(0.72))
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
    }
}

/// Sendungs-Info auf dem Handy (spätere Sendung zweimal antippen) – Owner 30.12.
struct LiveProgInfo5: View {
    let i: LiveProgInfo
    let now: Double
    @Environment(\.dismiss) private var dismiss

    private var when: String {
        let d = Date(timeIntervalSince1970: i.p.s)
        let today = Calendar.current.isDate(d, inSameDayAs: Date(timeIntervalSince1970: now))
        let day: String = today ? "Heute" : LiveFmt.day.string(from: d)
        return day + ", " + LiveFmt.t(i.p.s) + " – " + LiveFmt.t(i.p.e) + " Uhr"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    LiveLogo(c: i.c, font: .inter(10, .bold)).frame(width: 44, height: 26)
                    Text(i.c.name).font(.inter(15, .bold)).foregroundColor(V5.text2).lineLimit(1)
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundColor(.white).frame(width: 34, height: 34).background(Circle().fill(Color.white.opacity(0.12))) }
                }
                Text(i.p.t).font(.inter(26, .heavy)).foregroundColor(.white)
                Text(when).font(.inter(14)).foregroundColor(V5.text2)
                Text(i.p.d.isEmpty ? "Keine weitere Beschreibung." : i.p.d).font(.inter(15)).foregroundColor(Color(hex: 0xDFE3E8)).lineSpacing(4).padding(.top, 4)
            }
            .padding(20)
        }
        .background(Color(hex: 0x0D1118).ignoresSafeArea())
        .presentationDetents([.medium, .large])
    }
}
#endif
