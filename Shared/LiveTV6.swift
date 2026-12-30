#if os(tvOS) && !FF24NEU
import SwiftUI
import UIKit

// 2026-12-30 Owner: Live TV auf Apple TV genau wie die Website-TV-Ansicht (https://filmfrei24.com/?tv=1#/live):
// Vorschau oben links + Sendungsinfo, darunter das Programm. ▲▼ = nur Sender in der Liste (Vorschau folgt nach kurzer
// Pause), ▶ = ins Programm (spätere Sendungen, Info oben zeigt die gewählte Sendung), ◀ am Anfang/Zurück = Senderliste.
// OK = Vollbild. Vollbild: oben sauber (nur Uhr rechts), ▲▼ umschalten, Infoleiste (nur Logo) beim Umschalten 5 s,
// OK kurz = zurück zur Übersicht, OK lang = Infoleiste 10 s. Auswahl = lila Fläche, keine weißen Rahmen.
// Werte (Zeiten, Farben, Texte, Sender) vom Server: LiveCfg.

struct Live6TV: View {
    @ObservedObject private var m = LiveModel.shared
    @EnvironmentObject var router: Router
    @Environment(\.v4Return) private var ret
    @FocusState private var focus: LF?
    @State private var selCh: String?
    @State private var selS: Double?
    @State private var full = false
    @State private var pvTok = 0
    @State private var focusedId: String?
    /// nach dem Vollbild kurz keine Vorschau-Umschaltung (tvOS gibt den Fokus erst dem zuletzt gewählten Sender zurück)
    @State private var holdUntil = Date.distantPast
    /// Owner 30.12.: OK auf spätere Sendung = komplette Info statt Vollbild
    @State private var infoP: LiveProgInfo?
    /// bis wohin das Programm gebaut wird (wächst mit dem Fokus nach rechts – 7 Tage auf einmal wären zu viele Knöpfe)
    @State private var hzMax: Double = 0

    enum LF: Hashable { case ch(String), pr(String, Double) }

    // Maße wie web6 html.tv (CSS-Pixel = Punkte)
    private let chW: CGFloat = 240
    private let rowH: CGFloat = 76
    private let rowGap: CGFloat = 10
    private var guideW: CGFloat { TV6.W - TV6.rw - 30 - TV6.pad - chW - 16 - 52 }
    private var span: Double { max(1, LiveCfg.n("spanH", 3)) * 3600 }
    private var pps: CGFloat { guideW / CGFloat(span) }
    /// Owner 30.12.: weißer Jetzt-Strich steht fest am Anfang, Karten laufen durch, Gelaufenes verschwindet links (Server live.nowLeadMin, Standard 0)
    private var t0: Double { m.now - max(0, LiveCfg.n("nowLeadMin", 0)) * 60 }
    private var t1: Double {
        let end = m.ch.flatMap { $0.epg.map(\.e) }.max() ?? (m.now + span)
        return max(t0 + span, min(end, m.now + max(24, LiveCfg.n("hours", 24)) * 3600))
    }

    var body: some View {
        Group {
            switch m.state {
            case .ok: content
            case .login: msg(LiveCfg.s("msgLogin", "Melde dich an, um alle Sender live mit Programm zu schauen."), button: "Anmelden") { router.switchTab("konto") }
            case .off: msg(LiveCfg.s("msgOff", "Live TV ist gerade nicht verfügbar."), button: nil, action: nil)
            case .failed(let e): msg("Live TV ist gerade nicht erreichbar (\(e)).", button: "Nochmal versuchen") { Task { await m.load(force: true); startPlayback() } }
            default: Spinner5TV(size: 84).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            if LiveCfg.b("clock", true) {
                Text(LiveFmt.t(m.now)).font(.tv(32, .bold)).monospacedDigit().foregroundColor(.white)
                    .padding(.top, 34).padding(.trailing, TV6.pad).allowsHitTesting(false)
            }
        }
        .task {
            m.start()
            await m.load(force: true)
            startPlayback()
        }
        .onDisappear { if !full && infoP == nil { m.stop() } }
        .onChange(of: ret) { _ in focus = .ch(m.cur?.id ?? m.ch.first?.id ?? "") }
        .onChange(of: focus) { f in onFocus(f) }
        .fullScreenCover(isPresented: $full, onDismiss: {
            // Owner 30.12.: im Vollbild umgeschaltet (z. B. VOX → NITRO) → nach dem Schließen bleibt NITRO, kein Rücksprung
            holdUntil = Date().addingTimeInterval(1.5)
            if let id = m.cur?.id { focus = .ch(id); mainAfter(0.2) { focus = .ch(id) }; mainAfter(0.6) { focus = .ch(id) } }
        }) {
            LiveFull6TV { full = false }
        }
        .sheet(item: $infoP) { i in LiveProgInfo6TV(i: i, now: m.now) }
    }

    private func startPlayback() {
        guard m.state == .ok, let c = m.cur.flatMap({ cur in m.ch.first { $0.id == cur.id } }) ?? m.ch.first else { return }
        if m.player.currentItem == nil || m.cur?.id != c.id { m.tune(c) } else { m.player.play() }
        mainAfter(0.3) { focus = .ch(c.id) }
    }

    private func onFocus(_ f: LF?) {
        pvTok += 1
        switch f {
        case .ch(let id)?:
            selCh = id; selS = nil; focusedId = id
            if full || Date() < holdUntil { return }
            let tok = pvTok
            mainAfter(LiveCfg.n("previewDelayMs", 900) / 1000) {
                guard tok == pvTok, focusedId == id, !full, Date() >= holdUntil, let c = m.ch.first(where: { $0.id == id }), m.cur?.id != id else { return }
                m.tune(c)
            }
        case .pr(let id, let s)?:
            hzMax = max(hzMax, s + 2 * span)
            selCh = id; selS = s; focusedId = nil
        case nil:
            focusedId = nil
        }
    }

    private func pick(_ c: LiveCh) {
        pvTok += 1
        holdUntil = .distantFuture
        selS = nil; hzMax = 0   // Programm springt unsichtbar auf „jetzt“ zurück (Owner 30.12.)
        if m.cur?.id != c.id { m.tune(c) }
        m.showBar()
        full = true
    }

    // MARK: Übersicht
    private var content: some View {
        // Vorschau + Info bleiben oben stehen, nur das Programm scrollt (Simulatortest 30.12.: ganze Seite rutschte weg)
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .center, spacing: 36) {
                preview.frame(width: 576, height: 324)
                // feste Höhe: Info mit unterschiedlich langen Texten darf das Programm darunter nicht verschieben (Owner 30.12. „hüpft“)
                info.frame(maxWidth: .infinity, maxHeight: 324, alignment: .leading).clipped()
            }
            .frame(height: 324)
            .padding(.trailing, 150)
            guide
        }
        .padding(.leading, 30).padding(.trailing, TV6.pad).padding(.top, 46).padding(.bottom, 36)
    }

    private var preview: some View {
        ZStack {
            Color.black
            LiveVideo(player: m.player)
            if m.loading && m.error == nil { Spinner5TV(size: 60) }
            if let e = m.error {
                Text(e).font(.tv(17, .medium)).foregroundColor(.white).padding(.horizontal, 18).padding(.vertical, 11)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0x090D14).opacity(0.85)))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.5), radius: 30, y: 24)
    }

    private var info: some View {
        let c = m.ch.first { $0.id == (selCh ?? m.cur?.id) } ?? m.cur
        return Group {
            if let c {
                let p: LiveProg? = selS.flatMap { s in c.epg.first { $0.s == s } } ?? c.at(m.now)
                let live = p.map { $0.s <= m.now && m.now < $0.e } ?? false
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 14) {
                        LiveLogo(c: c, font: .tv(12, .bold)).frame(width: 62, height: 34)
                            .frame(width: 78, height: 46).background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x0F131A)))
                        Text("\(c.nr)").font(.tv(15, .bold)).foregroundColor(Color(hex: 0x6B7280))
                        Text(c.name).font(.tv(19, .bold)).foregroundColor(TV6.text2).lineLimit(1)
                    }
                    Text(p?.t ?? c.name).font(.tv(42, .heavy)).foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.7)
                    if let p {
                        Text(LiveFmt.line(p, now: m.now)).font(.tv(18)).foregroundColor(TV6.text2)
                        if live { LiveBarLine(pct: LiveFmt.pct(p, m.now), h: 5).frame(width: 520) }
                        if LiveCfg.b("showDesc", true) && !p.d.isEmpty {
                            Text(p.d).font(.tv(18)).foregroundColor(Color(hex: 0xC9CCD1)).lineLimit(3).lineSpacing(4).frame(maxWidth: 760, alignment: .leading)
                        }
                    } else {
                        Text("Für diesen Sender gibt es gerade keine Programminfos.").font(.tv(18)).foregroundColor(TV6.text2)
                    }
                    let nx = c.next(after: p?.s ?? m.now, Int(LiveCfg.n("nextCount", 2)))
                    if !nx.isEmpty {
                        HStack(spacing: 24) {
                            ForEach(nx, id: \.self) { n in
                                HStack(alignment: .firstTextBaseline, spacing: 9) {
                                    Text(LiveFmt.t(n.s)).font(.tv(15)).foregroundColor(TV6.text2).monospacedDigit()
                                    Text(n.t).font(.tv(18, .semibold)).foregroundColor(.white).lineLimit(1)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Programm
    private var guide: some View {
        let t0 = self.t0, t1 = self.t1, pps = self.pps
        let totalW = CGFloat(t1 - t0) * pps
        let gridH = 30 + CGFloat(m.ch.count) * (rowH + rowGap)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text("Programm").font(.tv(26, .bold)).foregroundColor(.white)
                Text(LiveFmt.day.string(from: Date(timeIntervalSince1970: m.now))).font(.tv(17)).foregroundColor(TV6.text2)
            }
            ScrollView(.vertical, showsIndicators: false) {
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: rowGap) {
                    Color.clear.frame(height: 30 - rowGap)
                    ForEach(m.ch) { c in chButton(c) }
                }
                .frame(width: chW)
                .focusSection()
                ScrollViewReader { sp in
                    ScrollView(.horizontal, showsIndicators: false) {
                        ZStack(alignment: .topLeading) {
                            Color.clear.frame(width: 1, height: 1).id("lvstart")
                            VStack(alignment: .leading, spacing: rowGap) {
                                marks(t0: t0, t1: t1, pps: pps).frame(width: totalW, height: 30 - rowGap, alignment: .topLeading)
                                ForEach(m.ch) { c in row(c, t0: t0, t1: t1, pps: pps).frame(width: totalW, height: rowH, alignment: .topLeading) }
                            }
                            if m.now >= t0 && m.now < t1 {
                                let x = CGFloat(m.now - t0) * pps
                                ZStack(alignment: .topLeading) {
                                    Rectangle().fill(Color.white).frame(width: 2, height: gridH).shadow(color: .white.opacity(0.5), radius: 6)
                                        .padding(.leading, x)
                                    Text(LiveFmt.t(m.now)).font(.tv(12, .heavy)).foregroundColor(.black).padding(.horizontal, 7).padding(.vertical, 2)
                                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.white)).fixedSize()
                                        .padding(.leading, max(0, x - 26))
                                }
                                .allowsHitTesting(false)
                            }
                        }
                        .frame(width: totalW, alignment: .topLeading)
                    }
                    .onChange(of: focus) { f in
                        if case .ch? = f { withAnimation(.easeOut(duration: 0.25)) { sp.scrollTo("lvstart", anchor: .leading) } }
                    }
                    .onChange(of: full) { on in if on { sp.scrollTo("lvstart", anchor: .leading) } }
                }
                .frame(width: guideW, alignment: .leading)
                .onExitCommand(perform: prFocused ? { if let id = selCh { focus = .ch(id) } } : nil)
            }
            .padding(.bottom, 8)
            }
        }
        .padding(.vertical, 18).padding(.horizontal, 26)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 22).fill(Color(hex: 0x0D1118)))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.white.opacity(0.07), lineWidth: 1))
    }

    private var prFocused: Bool { if case .pr? = focus { return true }; return false }

    private func marks(t0: Double, t1: Double, pps: CGFloat) -> some View {
        // volle/halbe Stunden ab dem Strich, nicht direkt unter der Uhrzeit-Marke
        let ms = stride(from: ceil((t0 + 600) / 1800) * 1800, to: t1, by: 1800).map { $0 }
        return ZStack(alignment: .topLeading) {
            ForEach(ms, id: \.self) { mk in
                HStack(spacing: 6) {
                    Rectangle().fill(Color.white.opacity(0.18)).frame(width: 1, height: 18)
                    Text(LiveFmt.t(mk)).font(.tv(14)).foregroundColor(TV6.text2).monospacedDigit()
                }
                .padding(.leading, CGFloat(mk - t0) * pps)
            }
        }
    }

    private func chButton(_ c: LiveCh) -> some View {
        let f = focus == .ch(c.id)
        let cur = m.cur?.id == c.id
        let rowSel = selCh == c.id && prFocused
        return Button { pick(c) } label: {
            HStack(spacing: 12) {
                LiveLogo(c: c, font: .tv(11, .bold)).frame(width: 52, height: 30)
                    .frame(width: 64, height: 40).background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x0F131A)))
                Text("\(c.nr)").font(.tv(13, .bold)).foregroundColor(f ? .white.opacity(0.75) : Color(hex: 0x6B7280))
                Text(c.name).font(.tv(16, .bold)).foregroundColor(f || cur ? .white : Color(hex: 0xCFD3D8)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(width: chW, height: rowH)
            .background(
                RoundedRectangle(cornerRadius: 12).fill(
                    f ? AnyShapeStyle(LinearGradient(colors: [LiveCfg.accent2, LiveCfg.accent], startPoint: .topLeading, endPoint: .bottomTrailing))
                      : AnyShapeStyle((cur || rowSel ? LiveCfg.accent.opacity(0.14) : Color.clear))
                )
            )
            .shadow(color: f ? LiveCfg.accent2.opacity(0.35) : .clear, radius: 12, y: 8)
            .animation(.easeOut(duration: 0.15), value: f)
        }
        .buttonStyle(Bare5TV())
        .focused($focus, equals: .ch(c.id))
    }

    private func row(_ c: LiveCh, t0: Double, t1: Double, pps: CGFloat) -> some View {
        let hz = min(t1, max(t0 + 2 * span, hzMax))
        let progs = c.epg.filter { $0.e > t0 && $0.s < hz }
        return ZStack(alignment: .topLeading) {
            if progs.isEmpty {
                Text("Keine Programminfos").font(.tv(16, .medium)).foregroundColor(Color(hex: 0x6B7280))
                    .padding(.horizontal, 14).frame(width: CGFloat(t1 - t0) * pps - 4, height: rowH, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0x161B23)))
            }
            ForEach(progs, id: \.self) { p in
                let l = CGFloat(max(p.s, t0) - t0) * pps
                let w = max(10, CGFloat(min(p.e, t1) - max(p.s, t0)) * pps - 4)
                progButton(c, p, w: w).padding(.leading, l)
            }
        }
    }

    private func progButton(_ c: LiveCh, _ p: LiveProg, w: CGFloat) -> some View {
        let now = m.now
        let live = p.s <= now && now < p.e, past = p.e <= now
        let f = focus == .pr(c.id, p.s)
        return Button { if p.s > now { infoP = LiveProgInfo(c: c, p: p) } else { pick(c) } } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(p.t).font(.tv(18, .semibold)).foregroundColor(.white).lineLimit(1)
                Text(LiveFmt.t(p.s) + " – " + LiveFmt.t(p.e)).font(.tv(13)).foregroundColor(f ? .white.opacity(0.85) : Color(hex: 0x8B9097)).lineLimit(1)
            }
            .padding(.horizontal, w > 40 ? 14 : 4)
            .frame(width: w, height: rowH, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12).fill(
                    f ? AnyShapeStyle(LinearGradient(colors: [LiveCfg.accent2, LiveCfg.accent], startPoint: .topLeading, endPoint: .bottomTrailing))
                      : AnyShapeStyle(live ? Color(hex: 0x1F2530) : Color(hex: 0x161B23))
                )
            )
            // Owner 30.12.: kein Balken in den Sendungen – der weiße Jetzt-Strich zeigt den Fortschritt
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .opacity(past ? 0.45 : 1)
            .shadow(color: f ? LiveCfg.accent2.opacity(0.35) : .clear, radius: 12, y: 8)
            .animation(.easeOut(duration: 0.15), value: f)
        }
        .buttonStyle(Bare5TV())
        .disabled(past)
        .focused($focus, equals: .pr(c.id, p.s))
    }

    private func msg(_ text: String, button: String?, action: (() -> Void)?) -> some View {
        VStack(spacing: 18) {
            Image(systemName: "play.tv").font(.system(size: 64, weight: .medium)).foregroundColor(LiveCfg.accent)
            Text(LiveCfg.title).font(.tv(34, .bold)).foregroundColor(.white)
            Text(text).font(.tv(19)).foregroundColor(TV6.text2).multilineTextAlignment(.center).frame(maxWidth: 620)
            if let button, let action {
                Button(action: action) { Text(button) }.buttonStyle(Pill6()).padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Vollbild

struct LiveFull6TV: View {
    @ObservedObject private var m = LiveModel.shared
    let close: () -> Void

    var body: some View {
        ZStack {
            Color.black
            LiveVideo(player: m.player)
            if m.loading && m.error == nil { Spinner5TV(size: 84) }
            if let e = m.error {
                Text(e).font(.tv(20, .medium)).foregroundColor(.white).padding(.horizontal, 22).padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: 0x090D14).opacity(0.85)))
            }
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    if LiveCfg.fsClock(barVisible: m.barVisible) {
                        Text(LiveFmt.t(m.now)).font(.tv(36, .bold)).monospacedDigit().foregroundColor(.white).shadow(color: .black.opacity(0.7), radius: 8)
                    }
                }
                .padding(.top, 42).padding(.horizontal, 60)
                Spacer()
                if m.barVisible, let c = m.cur {
                    LiveInfoBar6(c: c, now: m.now).padding(.bottom, 40).transition(.opacity.combined(with: .offset(y: 16)))
                }
            }
            .animation(.easeOut(duration: 0.3), value: m.barVisible)
            .allowsHitTesting(false)
            LivePress(
                onShort: close,
                onLong: { m.showBar(long: true) },
                onUp: { m.zap(-1) },
                onDown: { m.zap(1) },
                onSide: { m.showBar() },
                onMenu: close
            )
        }
        .ignoresSafeArea()
        .onAppear { m.showBar() }
        .onChange(of: m.cur?.id) { _ in m.showBar() }
    }
}

/// Infoleiste unten (Website Vorlage 1): Logo | Zeit + Titel, Beschreibung, Fortschritt | danach
struct LiveInfoBar6: View {
    let c: LiveCh
    let now: Double
    var body: some View {
        let p = c.at(now)
        let nx = c.next(after: now, Int(LiveCfg.n("nextCount", 2)))
        HStack(spacing: 0) {
            VStack(spacing: 6) {
                LiveLogo(c: c, font: .tv(26, .heavy)).frame(width: 150, height: 54)
                if !LiveCfg.b("logoOnly", true) { Text("\(c.nr) · \(c.name)").font(.tv(13)).foregroundColor(TV6.text2).lineLimit(1) }
            }
            .padding(.trailing, 26)
            Rectangle().fill(Color.white.opacity(0.12)).frame(width: 1, height: 70)
            VStack(alignment: .leading, spacing: 6) {
                if let p {
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        Text(LiveFmt.t(p.s) + " – " + LiveFmt.t(p.e)).font(.tv(15)).foregroundColor(TV6.text2).monospacedDigit()
                        Text(p.t).font(.tv(28, .bold)).foregroundColor(.white).lineLimit(1)
                    }
                    if !p.d.isEmpty { Text(p.d).font(.tv(15)).foregroundColor(TV6.text2).lineLimit(1) }
                    LiveBarLine(pct: LiveFmt.pct(p, now)).padding(.top, 6)
                } else {
                    Text(c.name).font(.tv(28, .bold)).foregroundColor(.white)
                    Text("Für diesen Sender gibt es gerade keine Programminfos.").font(.tv(15)).foregroundColor(TV6.text2)
                }
            }
            .padding(.horizontal, 26)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !nx.isEmpty {
                Rectangle().fill(Color.white.opacity(0.12)).frame(width: 1, height: 70)
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(nx, id: \.self) { n in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(LiveFmt.t(n.s)).font(.tv(14)).foregroundColor(TV6.text2).monospacedDigit()
                            Text(n.t).font(.tv(17, .semibold)).foregroundColor(.white).lineLimit(1)
                        }
                    }
                }
                .padding(.leading, 26)
                .frame(maxWidth: 320, alignment: .leading)
            }
        }
        .padding(.vertical, 24).padding(.horizontal, 30)
        .frame(width: 1180)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 18).fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 18).fill(Color(hex: 0x0E1118).opacity(0.78))
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 25, y: 18)
    }
}

/// Fernbedienung im Vollbild direkt abgreifen (OK kurz/lang, Pfeile, Wischen, Menü)
struct LivePress: UIViewRepresentable {
    var onShort: () -> Void
    var onLong: () -> Void
    var onUp: () -> Void
    var onDown: () -> Void
    var onSide: () -> Void
    var onMenu: () -> Void

    final class V: UIView {
        var h: LivePress?
        private var downAt: Date?
        private var longFired = false
        private var tok = 0
        override var canBecomeFocused: Bool { true }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            if gestureRecognizers?.isEmpty ?? true {
                for d in [UISwipeGestureRecognizer.Direction.up, .down, .left, .right] {
                    let g = UISwipeGestureRecognizer(target: self, action: #selector(swiped(_:)))
                    g.direction = d
                    addGestureRecognizer(g)
                }
            }
            mainAfter(0.05) { [weak self] in
                guard let self, let w = self.window else { return }
                w.setNeedsFocusUpdate(); w.updateFocusIfNeeded()
            }
        }

        @objc private func swiped(_ g: UISwipeGestureRecognizer) {
            switch g.direction {
            case .up: h?.onUp()
            case .down: h?.onDown()
            default: h?.onSide()
            }
        }

        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            var handled = false
            for p in presses {
                switch p.type {
                case .select:
                    handled = true
                    downAt = Date(); longFired = false
                    tok += 1
                    let t = tok
                    mainAfter(LiveCfg.n("longPressMs", 550) / 1000) { [weak self] in
                        guard let self, self.tok == t, self.downAt != nil else { return }
                        self.longFired = true
                        self.h?.onLong()
                    }
                case .upArrow: handled = true; h?.onUp()
                case .downArrow: handled = true; h?.onDown()
                case .leftArrow, .rightArrow: handled = true; h?.onSide()
                case .menu: handled = true
                default: break
                }
            }
            if !handled { super.pressesBegan(presses, with: event) }
        }

        override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            var handled = false
            for p in presses {
                switch p.type {
                case .select:
                    handled = true
                    tok += 1
                    if downAt != nil && !longFired { h?.onShort() }
                    downAt = nil; longFired = false
                case .menu: handled = true; h?.onMenu()
                case .upArrow, .downArrow, .leftArrow, .rightArrow: handled = true
                default: break
                }
            }
            if !handled { super.pressesEnded(presses, with: event) }
        }

        override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            tok += 1; downAt = nil; longFired = false
            super.pressesCancelled(presses, with: event)
        }
    }

    func makeUIView(context: Context) -> V { let v = V(); v.backgroundColor = .clear; v.h = self; return v }
    func updateUIView(_ v: V, context: Context) { v.h = self }
}

/// Sendungs-Info (spätere Sendung im Programm, OK) – Owner 30.12.
struct LiveProgInfo6TV: View {
    let i: LiveProgInfo
    let now: Double
    @Environment(\.dismiss) private var dismiss

    private var when: String {
        let d = Date(timeIntervalSince1970: i.p.s)
        let today = Calendar.current.isDate(d, inSameDayAs: Date(timeIntervalSince1970: now))
        let day: String = today ? "Heute" : LiveFmt.day.string(from: d)
        return day + ", " + LiveFmt.t(i.p.s) + " – " + LiveFmt.t(i.p.e) + " Uhr"
    }
    private var desc: String { i.p.d.isEmpty ? "Keine weitere Beschreibung." : i.p.d }
    private var descColor: Color { i.p.d.isEmpty ? Color(hex: 0x6B7280) : Color(hex: 0xDFE3E8) }
    private var accent: LinearGradient { LinearGradient(colors: [LiveCfg.accent2, LiveCfg.accent], startPoint: .topLeading, endPoint: .bottomTrailing) }

    private var head: some View {
        HStack(spacing: 14) {
            LiveLogo(c: i.c, font: .tv(12, .bold)).frame(width: 62, height: 34)
                .frame(width: 78, height: 46).background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x0F131A)))
            Text("\(i.c.nr)").font(.tv(15, .bold)).foregroundColor(Color(hex: 0x6B7280))
            Text(i.c.name).font(.tv(19, .bold)).foregroundColor(TV6.text2).lineLimit(1)
        }
    }

    // ganzer Text; sehr lange Beschreibungen werden kleiner statt abgeschnitten (kein Fokus zum Scrollen nötig)
    private var text: some View {
        Text(desc).font(.tv(22)).foregroundColor(descColor).lineSpacing(5)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, maxHeight: 560, alignment: .topLeading)
    }

    private var close: some View {
        Button { dismiss() } label: {
            Text("Schließen").font(.tv(20, .bold)).foregroundColor(.white).padding(.horizontal, 34).padding(.vertical, 14)
                .background(Capsule().fill(accent))
        }
        .buttonStyle(Bare5TV())
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 18) {
            head
            Text(i.p.t).font(.tv(44, .heavy)).foregroundColor(.white).lineLimit(2).minimumScaleFactor(0.7)
            Text(when).font(.tv(20)).foregroundColor(TV6.text2)
            text
            close
        }
        .padding(.vertical, 44).padding(.horizontal, 56)
        .frame(width: 1000, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 28).fill(Color(hex: 0x0D1118)))
        .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }

    var body: some View {
        ZStack {
            Color(hex: 0x05070C).opacity(0.75).ignoresSafeArea()
            card
        }
    }
}
#endif
