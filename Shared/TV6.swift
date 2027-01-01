#if os(tvOS) && !FF24NEU
import SwiftUI

// 2026-12-29 Owner: „Komplett neu alles machen, damit die App passt“ – Apple-TV-App neu im Aufbau der Fotos
// (~/ff24-web6/APPLETV-VORLAGE.md) und genau wie die TV-Ansicht der Website (web6 ?tv=1, html.tv in web6.css).
// Farben/Glas wie iPhone v5. Maße 1:1 aus web6.css (CSS-Pixel = Fernseh-Punkte bei 1920 × 1080).
// Seitenleiste als schwebende Glas-Karte, Titelbild-Karte mit Nachbar-Anschnitt, Poster-Reihen, Detail mit Reitern
// (Staffeln links, Folgen als Zeilen), Filme/Serien/Dokus als Raster mit Genre-Pillen, Apple-Suche (.searchable,
// System-Tastatur + Diktieren), Einstellungen mit Schnee-Schalter + Anmeldung per QR, Player (V6PlayerTV.swift).
// Keine Wünsche im Fernseher ([[feedback-tv-keine-wuensche]]). Notschalter: app-config.json "ui.tv6": false → TV5.

enum TV6 {
    static let bg = Color(hex: 0x090D14)
    static let card = Color(hex: 0x191E25)
    static let glass = Color(hex: 0x2C3340)
    static let accent = Color(hex: 0xA855F7)
    static let accent2 = Color(hex: 0x7C3AED)
    static let text2 = Color(hex: 0xAEB3B8)
    static let text3 = Color(hex: 0x8197A4)
    static let rowText = Color(hex: 0xE6E6E6)
    static let light = Color(hex: 0xE8EEF4)
    static let dark = Color(hex: 0x0B1220)
    static let W: CGFloat = 1920
    static let H: CGFloat = 1080
    /// Platz der zugeklappten Leiste links (--rw)
    static let rw: CGFloat = 112
    /// Seitenrand (--pad)
    static let pad: CGFloat = 56
    /// Poster-Breite (--cw = 12,6 vw) und Abstand (--gap = 1,3 vw)
    static let pw: CGFloat = 242
    static let gap: CGFloat = 25
    static var on: Bool {
        RemoteCfg.bool("ui.tv6", true) || ProcessInfo.processInfo.arguments.contains("-ff24screen")
    }
    /// Anker, mit dem scrollTo ein Element (Breite cw) genau `x` Punkte vom linken Rand eines Bereichs (Breite vw) hinlegt
    static func anchorX(_ x: CGFloat, item cw: CGFloat, view vw: CGFloat) -> UnitPoint { UnitPoint(x: max(0, min(1, x / max(1, vw - cw))), y: 0) }
}

// MARK: - Fokus-Stile

/// Karte: Fokus = größer (1.1), weißer 4-px-Rahmen, leichter Schein (html.tv .card:focus)
struct Card6: ButtonStyle {
    var radius: CGFloat = 12
    var scale: CGFloat = 1.1
    func makeBody(configuration: Configuration) -> some View { B(configuration: configuration, radius: radius, scale: scale) }
    struct B: View {
        let configuration: Configuration
        let radius: CGFloat
        let scale: CGFloat
        @Environment(\.isFocused) private var focused
        var body: some View {
            configuration.label
                .clipShape(RoundedRectangle(cornerRadius: radius))
                .overlay(RoundedRectangle(cornerRadius: radius).stroke(Color.white, lineWidth: focused ? 4 : 0))
                .shadow(color: .white.opacity(focused ? 0.28 : 0), radius: 15)
                .shadow(color: .black.opacity(focused ? 0.65 : 0.35), radius: focused ? 22 : 9, y: focused ? 20 : 6)
                .scaleEffect(focused ? scale : (configuration.isPressed ? 0.97 : 1))
                .animation(.easeOut(duration: 0.2), value: focused)
        }
    }
}

/// Titelbild-Karte: keine Vergrößerung, Fokus = weißer 5-px-Rahmen innen + Schein (html.tv .hslide:focus)
struct Hero6Style: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { B(configuration: configuration) }
    struct B: View {
        let configuration: Configuration
        @Environment(\.isFocused) private var focused
        var body: some View {
            configuration.label
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.white, lineWidth: focused ? 5 : 0))
                .shadow(color: .white.opacity(focused ? 0.22 : 0), radius: 17)
                .shadow(color: .black.opacity(focused ? 0.6 : 0.3), radius: 30, y: 24)
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
                .animation(.easeOut(duration: 0.2), value: focused)
        }
    }
}

/// Pille ABSPIELEN: Glas, Fokus weiß + 1.08 (html.tv .bw)
struct Pill6: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { B(configuration: configuration) }
    struct B: View {
        let configuration: Configuration
        @Environment(\.isFocused) private var focused
        var body: some View {
            configuration.label
                .font(.tv(18 * 1.0, .bold)).tracking(1.5).lineLimit(1).fixedSize()
                .foregroundColor(focused ? TV6.bg : .white)
                .padding(.leading, 34).padding(.trailing, 44).frame(height: 64)
                .background(Capsule().fill(focused ? AnyShapeStyle(Color.white) : AnyShapeStyle(Color.white.opacity(0.18))))
                .background(Capsule().fill(.ultraThinMaterial).opacity(focused ? 0 : 1))
                .shadow(color: .white.opacity(focused ? 0.3 : 0), radius: 15)
                .scaleEffect(focused ? 1.08 : (configuration.isPressed ? 0.97 : 1))
                .animation(.easeOut(duration: 0.18), value: focused)
        }
    }
}

/// Runder Glas-Knopf, Beschriftung unter dem fokussierten Knopf (html.tv .bc)
struct Round6: ButtonStyle {
    let label: String
    var on = false
    var labelAbove = false
    var size: CGFloat = 64
    func makeBody(configuration: Configuration) -> some View { B(configuration: configuration, label: label, on: on, above: labelAbove, size: size) }
    struct B: View {
        let configuration: Configuration
        let label: String
        let on: Bool
        let above: Bool
        let size: CGFloat
        @Environment(\.isFocused) private var focused
        var body: some View {
            let t = Text(label).font(.tv(16, .semibold)).foregroundColor(.white).lineLimit(1).fixedSize().opacity(focused ? 1 : 0)
            VStack(spacing: 14) {
                if above { t }
                configuration.label
                    .font(.system(size: size * 0.4, weight: .semibold))
                    .foregroundColor(focused ? TV6.bg : (on ? TV6.accent : .white))
                    .frame(width: size, height: size)
                    .background(Circle().fill(focused ? AnyShapeStyle(Color.white) : AnyShapeStyle(Color(hex: 0x1B2027).opacity(0.6))))
                    .background(Circle().fill(.ultraThinMaterial).opacity(focused ? 0 : 1))
                    .overlay(Circle().strokeBorder(Color.white.opacity(focused ? 0 : 0.14), lineWidth: 1))
                    .shadow(color: .white.opacity(focused ? 0.3 : 0), radius: 14)
                    .scaleEffect(focused ? 1.12 : (configuration.isPressed ? 0.95 : 1))
                if !above { t }
            }
            .frame(width: size)
            .animation(.easeOut(duration: 0.16), value: focused)
        }
    }
}

/// Reiter: nur Unterstrich, Fokus = weiß + Strich + 1.06 (Runde 4)
struct Tab6: ButtonStyle {
    var selected = false
    func makeBody(configuration: Configuration) -> some View { B(configuration: configuration, selected: selected) }
    struct B: View {
        let configuration: Configuration
        let selected: Bool
        @Environment(\.isFocused) private var focused
        var body: some View {
            configuration.label
                .font(.tv(18, .bold)).tracking(1.8).lineLimit(1).fixedSize()
                .foregroundColor(focused || selected ? .white : TV6.text2)
                .padding(.top, 12).padding(.bottom, 14)
                .overlay(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 2).fill(Color.white).frame(height: 3).opacity(focused || selected ? 1 : 0).offset(y: 1)
                }
                .scaleEffect(focused ? 1.06 : 1)
                .animation(.easeOut(duration: 0.15), value: focused)
        }
    }
}

/// Listen-Zeile (Einstellungen): ohne Fläche, Fokus = helle Zeile + 1.02 + Schatten
struct Row6: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { B(configuration: configuration) }
    struct B: View {
        let configuration: Configuration
        @Environment(\.isFocused) private var focused
        var body: some View {
            configuration.label
                .foregroundColor(focused ? TV6.dark : .white)
                .environment(\.row6Focused, focused)
                .background(RoundedRectangle(cornerRadius: 10).fill(focused ? TV6.light : Color.clear))
                .shadow(color: .black.opacity(focused ? 0.35 : 0), radius: 15, y: 8)
                .scaleEffect(focused ? 1.02 : 1)
                .animation(.easeOut(duration: 0.15), value: focused)
        }
    }
}

private struct Row6FocusedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var row6Focused: Bool { get { self[Row6FocusedKey.self] } set { self[Row6FocusedKey.self] = newValue } }
}

/// Genre-Pille: Glas, gewählt heller, Fokus weiß + 1.08
struct Chip6: ButtonStyle {
    var selected = false
    func makeBody(configuration: Configuration) -> some View { B(configuration: configuration, selected: selected) }
    struct B: View {
        let configuration: Configuration
        let selected: Bool
        @Environment(\.isFocused) private var focused
        var body: some View {
            configuration.label
                .font(.tv(17, .semibold)).lineLimit(1).fixedSize()
                .foregroundColor(focused ? TV6.bg : .white)
                .padding(.horizontal, 22).padding(.vertical, 10)
                .background(Capsule().fill(focused ? Color.white : Color.white.opacity(selected ? 0.28 : 0.1)))
                .scaleEffect(focused ? 1.08 : 1)
                .animation(.easeOut(duration: 0.15), value: focused)
        }
    }
}

// MARK: - Bausteine

struct Box6: View {
    let t: String
    var body: some View {
        Text(t).font(.tv(15, .bold)).foregroundColor(.white).padding(.horizontal, 8).padding(.vertical, 1)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.white.opacity(0.7), lineWidth: 1.5))
    }
}

/// FSK-Kästchen, Qualität, 5.1 und „Jahr • Dauer • Genres“
struct Meta6: View {
    let it: Item
    var size: CGFloat = 19
    var genres = 2
    var body: some View {
        HStack(spacing: 12) {
            if !it.fsk.isEmpty { Box6(t: it.fsk) }
            if !it.isSeries { Box6(t: qual5TV(it.quality)) }
            Box6(t: "5.1")
            if !it.lang.isEmpty { Box6(t: "Nur \(it.lang)") }
            Text([it.year, it.isSeries ? seasonsText(it.seasons) : mfmt(it.min), it.genres.prefix(genres).joined(separator: ", ")].filter { !$0.isEmpty }.joined(separator: " • "))
                .font(.tv(size, .medium)).foregroundColor(.white.opacity(0.85)).lineLimit(1)
        }
    }
}

/// Querbild mit Logo unten links (Filme/Serien-Raster, Suche, Empfehlungen)
struct Wide6: View {
    let it: Item
    let w: CGFloat
    var body: some View {
        let h = w * 9 / 16
        ZStack(alignment: .bottomLeading) {
            TV6.card
            Img(url: !it.bc.isEmpty ? it.bc : (it.hero.isEmpty ? it.card : it.hero), fallback: it.card)
            if !it.bc.isEmpty {
                LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: .black.opacity(0.75), location: 1)], startPoint: .top, endPoint: .bottom)
                LogoOrTitle(it: it, size: 18 / FF.scale, align: .bottomLeading).frame(width: w * 0.52, height: h * 0.34, alignment: .bottomLeading)
                    .padding(.leading, 14).padding(.bottom, 14)
            }
            if let t = tag5TV(it) { Tag5TV(t: t).padding(10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing) }
        }
        .frame(width: w, height: h)
    }
}

/// Weiterschauen: Querkarte, Fortschritt unter dem Bild, „Noch 12 Min.“ + Titel darunter
struct Cont6: View {
    let it: Item
    let p: WatchProgress
    static let w: CGFloat = 400
    var body: some View {
        let w = Cont6.w, h = w * 9 / 16
        ZStack(alignment: .bottomLeading) {
            TV6.card
            Img(url: it.bc.isEmpty ? (it.card.isEmpty ? it.hero : it.card) : it.bc, fallback: it.hero)
            LinearGradient(stops: [.init(color: .clear, location: 0.5), .init(color: .black.opacity(0.7), location: 1)], startPoint: .top, endPoint: .bottom)
            if !it.bc.isEmpty {
                LogoOrTitle(it: it, size: 18 / FF.scale, align: .bottomLeading).frame(width: w * 0.48, height: h * 0.3, alignment: .bottomLeading)
                    .padding(.leading, 16).padding(.bottom, 22)
            }
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.3))
                GeometryReader { g in Capsule().fill(Color.white).frame(width: g.size.width * CGFloat(min(100, max(3, p.pct))) / 100) }
            }
            .frame(height: 4).padding(.horizontal, 14).padding(.bottom, 10)
        }
        .frame(width: w, height: h)
    }
}

struct Cont6Text: View {
    let it: Item
    let p: WatchProgress
    var body: some View {
        let rest = max(0, Int((p.dur - p.pos) / 60))
        VStack(alignment: .leading, spacing: 4) {
            Text(p.pct >= 95 && it.isSeries ? "Nächste Folge abspielen" : "Noch \(max(1, rest)) Min.").font(.tv(16, .medium)).foregroundColor(TV6.text2)
            Text(it.title).font(.tv(19, .bold)).foregroundColor(.white).lineLimit(1)
            if it.isSeries, let s = p.season { Text("S\(s):F\(p.episode ?? 1)").font(.tv(15, .medium)).foregroundColor(TV6.text2) }
        }
        .frame(width: Cont6.w, alignment: .leading)
    }
}

// MARK: - Hülle mit Seitenleiste

struct TV6Root: View {
    @EnvironmentObject var router: Router
    var body: some View {
        TV6Shell { page }
            // Zurück auf Filme/Serien/Suche/… → zuerst zur Startseite, erst dort verlässt Zurück die App
            .onExitCommand(perform: router.tab != "home" && router.path.isEmpty ? { router.switchTab("home") } : nil)
    }

    @ViewBuilder private var page: some View {
        switch router.tab {
        case "filme": Grid6TV(kind: "filme")
        case "serien": Grid6TV(kind: "serien")
        case "doku": Grid6TV(kind: "doku")
        case "merkliste": Grid6TV(kind: "merkliste")
        case "suche": Search6TV()
        case "live": Live6TV()
        case "konto": Settings6TV()
        case "support": SupportView().padding(.top, 60).padding(.horizontal, TV6.pad)
        case "kinder": KidsView().padding(.top, 60)
        default: Home6TV()
        }
    }
}

struct TV6Shell<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @FocusState private var rail: String?
    @Namespace private var ns
    @State private var back = 0
    @State private var born = Date()
    @State private var switched = Date.distantPast
    @State private var userRail = false
    @State private var railMoved = false

    static var known: [String] { ["suche", "home", "live", "merkliste", "filme", "serien", "doku", "konto"] }
    private var currentTab: String { Self.known.contains(router.tab) ? router.tab : (router.tab == "support" ? "konto" : "home") }
    private var items: [(id: String, label: String, icon: String)] {
        // 2026-12-30 Owner: Live TV wie Website-Leiste (unter Startseite), per Server abschaltbar (app-config live.on)
        var a: [(id: String, label: String, icon: String)] = [("suche", "Suchen", "magnifyingglass"), ("home", "Startseite", "house.fill")]
        if LiveCfg.on { a.append((id: "live", label: LiveCfg.title, icon: "play.tv")) }
        a += [("merkliste", "Meine Liste", "plus"),
              ("filme", "Filme", "film"), ("serien", "Serien", "tv"), ("doku", "Dokus", "globe.europe.africa.fill"),
              ("konto", "Einstellungen", "gearshape.fill")]
        return a
    }
    private var open: Bool { rail != nil }

    var body: some View {
        ZStack(alignment: .topLeading) {
            content()
                .environment(\.v4Return, back)
                .environment(\.v4RailOpen, open)
                .padding(.leading, TV6.rw)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                // Standard-Fokus immer in der Seite (z. B. Suchfeld), nie in der Leiste oben links
                .prefersDefaultFocus(true, in: ns)
            // hinter der offenen Leiste wird die Seite etwas dunkler (Foto: Glas-Karte schwebt über der Seite)
            Color.black.opacity(open ? 0.35 : 0).allowsHitTesting(false).animation(.easeOut(duration: 0.24), value: open)
            railView
        }
        .background(TV6.bg)
        .ignoresSafeArea()
        .focusScope(ns)
        .onAppear { born = Date() }
        .onChange(of: rail) { r in
            guard let r else { return }
            // tvOS gibt beim Start dem obersten linken Element (Leiste) den Fokus – in den ersten Sekunden zurück an die Seite
            if Date().timeIntervalSince(born) < 4 && !userRail { rail = nil; back += 1; return }
            // gleich nach einem Seitenwechsel (z. B. Suche) nimmt tvOS oft das oberste linke Element = Leiste
            if Date().timeIntervalSince(switched) < 3 && !railMoved { rail = nil; back += 1; return }
            userRail = true
            // Betritt man die Leiste, steht der Fokus auf dem aktuellen Punkt
            let cur = currentTab
            if r != cur && !railMoved && r != "profil" { railMoved = true; rail = cur }
            else { railMoved = true }
        }
        .onChange(of: open) { o in if !o { railMoved = false } }
        .onChange(of: router.tab) { _ in if rail == nil { switched = Date() } }
    }

    private var railView: some View {
        ZStack(alignment: .topLeading) {
            // offen: schwebende Glas-Karte über fast die ganze Höhe (Runde 4: 380 breit, 22 Rand, Radius 30)
            RoundedRectangle(cornerRadius: 30).fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 30).fill(TV6.glass.opacity(0.78)))
                .overlay(RoundedRectangle(cornerRadius: 30).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                .shadow(color: .black.opacity(0.65), radius: 45, y: 30)
                .opacity(open ? 1 : 0)
            VStack(alignment: .leading, spacing: 0) {
                profile
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(items, id: \.id) { x in railItem(x.id, x.label, x.icon) }
                }
                Spacer(minLength: 0)
                HStack(spacing: 12) {
                    BrandMark(size: 40)
                    if open { Text("FilmFrei24").font(.tv(22, .heavy)).foregroundColor(.white).lineLimit(1).fixedSize() }
                }
                .padding(.leading, 6).frame(height: 56).opacity(open ? 0.9 : 0)
            }
            .padding(.vertical, 30).padding(.horizontal, 10)
            .frame(width: open ? 380 : 70, alignment: .leading)
        }
        .frame(width: open ? 380 : 70, alignment: .leading)
        .frame(maxHeight: .infinity)
        .padding(22)
        .animation(.easeOut(duration: 0.24), value: open)
        .focusSection()
        .onExitCommand(perform: open ? { back += 1 } : nil)
    }

    private var profile: some View {
        let f = rail == "profil"
        return Button { router.switchTab("konto") } label: {
            HStack(spacing: 16) {
                Group {
                    if let u = store.user { Avatar(user: u, size: 40) }
                    else { Image(systemName: "person.crop.circle.fill").font(.system(size: 36)).foregroundColor(.white.opacity(0.75)) }
                }
                .frame(width: 44, height: 44)
                .overlay(Circle().strokeBorder(Color.white, lineWidth: f ? 3 : 0).frame(width: 46, height: 46))
                if open {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.user?.name ?? "Anmelden").font(.tv(19, .bold)).foregroundColor(.white).lineLimit(1)
                        Text(store.user == nil ? "MIT DEM HANDY" : "PROFIL").font(.tv(13, .bold)).tracking(1).foregroundColor(.white.opacity(0.8)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 6).frame(width: open ? 340 : 50, height: 64, alignment: .leading)
        }
        .buttonStyle(Bare5TV())
        .focused($rail, equals: "profil")
        .onMoveCommand { d in if d == .right { back += 1 } }
    }

    private func railItem(_ id: String, _ label: String, _ icon: String) -> some View {
        let on = currentTab == id && router.path.isEmpty
        let f = rail == id
        return Button { if !on { router.switchTab(id) } } label: {
            HStack(spacing: 18) {
                Image(systemName: icon).font(.system(size: 24, weight: .semibold)).frame(width: 26)
                if open {
                    Text(label).font(.tv(23, f || on ? .bold : .medium)).lineLimit(1).fixedSize()
                        .padding(.leading, f ? 16 : 0)
                        .overlay(alignment: .leading) { if f { RoundedRectangle(cornerRadius: 2).fill(Color.white).frame(width: 3).padding(.vertical, 4) } }
                    Spacer(minLength: 0)
                }
            }
            .foregroundColor(f || on ? .white : .white.opacity(0.62))
            .padding(.horizontal, 12).frame(width: open ? 340 : 50, height: 56, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(Bare5TV())
        .focused($rail, equals: id)
        .onMoveCommand { d in if d == .right { back += 1 } }
        .animation(.easeOut(duration: 0.15), value: f)
    }
}

// MARK: - Startseite

struct Row6TV: Identifiable { let id: String; let title: String; let items: [Item]; var kind = "poster" }

struct Home6TV: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.v4Return) private var ret
    @Environment(\.v4RailOpen) private var railOpen
    @FocusState private var focus: String?
    @State private var heroes: [Item] = []
    @State private var heroIdx = 0
    @State private var last: String?
    @State private var activeRow: String?
    @State private var rowLast: [String: String] = [:]
    @State private var outside = false
    @State private var started = false

    /// Titelbild-Karte: Breite = Seite − Leiste − 2 × Rand − 70 (Nachbar lugt hervor), Seitenverhältnis 16 : 6,2, höchstens 58 % Höhe
    static let heroW: CGFloat = TV6.W - TV6.rw - 2 * TV6.pad - 70
    static let heroH: CGFloat = min(heroW * 6.2 / 16, TV6.H * 0.58)

    var body: some View {
        let rows = rows6()
        ScrollViewReader { sp in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 36).id("top")
                    if !heroes.isEmpty { heroCarousel.id("hero") }
                    ForEach(rows) { r in row(r).id(r.id) }
                    Color.clear.frame(height: 360)
                }
            }
            .scrollClipDisabled()
            .onChange(of: focus) { f in
                // Fokus war draußen (Leiste/Detail): beim Zurückkommen nicht umlenken
                guard let f else { outside = true; return }
                let free = outside; outside = false
                last = f
                if f.hasPrefix("hero.") {
                    // nach oben ins Titelbild nur aus der ersten Reihe – sonst sprang die Seite aus Reihe 2 ganz nach oben
                    if !free, let prev = activeRow, let first = rows.first?.id, prev != first, let a = rows.firstIndex(where: { $0.id == prev }) {
                        let to = rows[a - 1].id
                        if let want = rowLast[to] ?? rows[a - 1].items.first.map({ to + "|" + $0.key }) { focus = want; return }
                    }
                    if let i = Int(f.dropFirst(5)) { heroIdx = i }
                    if activeRow != nil { activeRow = nil; withAnimation(.easeInOut(duration: 0.35)) { sp.scrollTo("top", anchor: .top) } }
                    return
                }
                let row = f.components(separatedBy: "|").first ?? ""
                // Owner 30.12.: Reihenwechsel nie quer springen – immer genau die Nachbarreihe, dort das zuletzt gewählte bzw. erste Element
                let ids = rows.map(\.id)
                if !free, let prev = activeRow, prev != row, let a = ids.firstIndex(of: prev), let b = ids.firstIndex(of: row) {
                    let to = ids[b > a ? a + 1 : a - 1]
                    let want = rowLast[to] ?? rows.first(where: { $0.id == to })?.items.first.map { to + "|" + $0.key }
                    if let want, want != f { focus = want; return }
                }
                rowLast[row] = f
                if activeRow != row {
                    activeRow = row
                    // Reihe rutscht nach oben, Titel ca. 60 Punkte unter dem Rand
                    withAnimation(.easeInOut(duration: 0.35)) { sp.scrollTo(row, anchor: UnitPoint(x: 0, y: 0.06)) }
                }
            }
        }
        .onExitCommand(perform: activeRow != nil ? { activeRow = nil; focus = "hero.\(heroIdx)" } : nil)
        .onAppear { pick(); start() }
        .onChange(of: store.web.all.count) { _ in pick(); start() }
        .onChange(of: ret) { _ in focus = last ?? "hero.\(heroIdx)" }
    }

    private func pick() {
        let list = store.web.all.filter { !$0.doku && $0.soon == 0 }
        if heroes.isEmpty && !list.isEmpty {
            heroes = heroPick(list.filter { !$0.logo.isEmpty && (!$0.bc.isEmpty || !$0.hero.isEmpty) }, 6)
            if heroes.isEmpty { heroes = heroPick(list, 6) }
        }
    }
    private func start() {
        guard !started, !heroes.isEmpty || !rows6().isEmpty else { return }
        Task {
            try? await Task.sleep(nanoseconds: 200_000_000)
            if focus == nil && !railOpen {
                focus = heroes.isEmpty ? rows6().first.flatMap { r in r.items.first.map { r.id + "|" + $0.key } } : "hero.0"
                started = true
            }
        }
    }

    private var heroCarousel: some View {
        let vw = TV6.W - TV6.rw
        return VStack(alignment: .leading, spacing: 18) {
            ScrollViewReader { hp in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 26) {
                        ForEach(Array(heroes.enumerated()), id: \.element.key) { i, h in
                            Button { router.open(h) } label: { heroCard(h) }
                                .buttonStyle(Hero6Style())
                                .focused($focus, equals: "hero.\(i)")
                                .contextMenu { Menu4Items(it: h) }
                                .id("h\(i)")
                        }
                    }
                    .padding(.horizontal, TV6.pad).padding(.vertical, 14)
                }
                .scrollClipDisabled()
                .onChange(of: heroIdx) { i in
                    withAnimation(.easeInOut(duration: 0.4)) { hp.scrollTo("h\(i)", anchor: TV6.anchorX(TV6.pad, item: Self.heroW, view: vw)) }
                }
            }
            .focusSection()
            .defaultFocus($focus, "hero.\(heroIdx)", priority: .userInitiated)
            HStack(spacing: 10) {
                ForEach(heroes.indices, id: \.self) { i in
                    Circle().fill(Color.white.opacity(i == heroIdx ? 1 : 0.35)).frame(width: 9, height: 9)
                }
            }
            .frame(maxWidth: Self.heroW + 2 * TV6.pad).padding(.leading, 0)
        }
        .padding(.bottom, 40)
    }

    private func heroCard(_ h: Item) -> some View {
        ZStack(alignment: .bottomLeading) {
            TV6.card
            Img(url: !h.bc.isEmpty ? h.bc : (h.hero.isEmpty ? h.card : h.hero), fallback: h.hero.isEmpty ? h.card : h.hero)
            LinearGradient(stops: [.init(color: .black.opacity(0.75), location: 0), .init(color: .black.opacity(0.35), location: 0.38), .init(color: .clear, location: 0.62)],
                           startPoint: .leading, endPoint: .trailing)
            LinearGradient(stops: [.init(color: .clear, location: 0.55), .init(color: .black.opacity(0.55), location: 1)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 0) {
                LogoOrTitle(it: h, size: 54 / FF.scale, align: .bottomLeading).frame(width: 560, height: 200, alignment: .bottomLeading)
                if let t = tag5TV(h) {
                    Text(t == "Neu" ? "Neu hinzugefügt" : t).font(.tv(20, .semibold)).foregroundColor(.white).padding(.top, 18)
                }
                Meta6(it: h, size: 17).padding(.top, 16)
            }
            .padding(.leading, 56).padding(.bottom, 52)
        }
        .frame(width: Self.heroW, height: Self.heroH)
    }

    private func row(_ r: Row6TV) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(r.title).font(.tv(24, .semibold)).foregroundColor(TV6.rowText).lineLimit(1).padding(.leading, TV6.pad)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: TV6.gap) {
                    ForEach(Array(r.items.enumerated()), id: \.element.key) { i, it in card(r, i, it) }
                }
                .padding(.horizontal, TV6.pad).padding(.top, 26).padding(.bottom, 30)
            }
            .scrollClipDisabled()
            .focusSection()
        }
        .padding(.bottom, 8)
    }

    @ViewBuilder private func card(_ r: Row6TV, _ i: Int, _ it: Item) -> some View {
        let fk = r.id + "|" + it.key
        switch r.kind {
        case "cont":
            if let p = store.last(it) {
                VStack(alignment: .leading, spacing: 16) {
                    Button { router.playItem(it) } label: { Cont6(it: it, p: p) }
                        .buttonStyle(Card6(radius: 12, scale: 1.08)).focused($focus, equals: fk)
                        .contextMenu { Menu4Items(it: it, cont: true) }
                    // Fokus 1.08 + 4-px-Rahmen ragt ~13 Punkte nach unten – Text rutscht mit, statt verdeckt zu werden
                    Cont6Text(it: it, p: p).offset(y: focus == fk ? 14 : 0).animation(.easeOut(duration: 0.2), value: focus == fk)
                }
            }
        case "top":
            VStack(alignment: .leading, spacing: 14) {
                Button { router.open(it) } label: {
                    ZStack(alignment: .topLeading) {
                        Poster5TV(it: it, w: TV6.pw)
                        LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .topLeading, endPoint: .center)
                        Text("\(i + 1)").font(.system(size: 92, weight: .black, design: .rounded)).foregroundColor(.white)
                            .shadow(color: .black.opacity(0.5), radius: 8).padding(.leading, 14).padding(.top, 2)
                    }
                    .frame(width: TV6.pw, height: TV6.pw * 1.5)
                }
                .buttonStyle(Card6()).focused($focus, equals: fk)
                .contextMenu { Menu4Items(it: it) }
                Text([it.fsk.isEmpty ? "" : "FSK \(it.fsk)", it.year, it.genres.first ?? ""].filter { !$0.isEmpty }.joined(separator: " • "))
                    .font(.tv(15, .medium)).foregroundColor(TV6.text2).lineLimit(1).frame(width: TV6.pw, alignment: .leading)
                    .offset(y: focus == fk ? 22 : 0).animation(.easeOut(duration: 0.2), value: focus == fk)
            }
        default:
            Button { router.open(it) } label: { Poster5TV(it: it, w: TV6.pw) }
                .buttonStyle(Card6()).focused($focus, equals: fk)
                .contextMenu { Menu4Items(it: it) }
        }
    }

    private func rows6() -> [Row6TV] {
        let byAdded: (Item, Item) -> Bool = { $0.added > $1.added }
        let score: (Item) -> Double = { $0.rating * log10(10 + Double($0.votes)) }
        let all = store.web.all.filter { !$0.doku }
        let avail = all.filter { $0.soon == 0 }
        var r: [Row6TV] = []
        let cont = store.contItems
        if !cont.isEmpty { r.append(Row6TV(id: "cont", title: "Weiterschauen", items: Array(cont.prefix(20).map { $0.0 }), kind: "cont")) }
        let top = store.web.top.filter { !$0.doku }
        if !top.isEmpty { r.append(Row6TV(id: "top", title: "Top 10 heute in Deutschland", items: Array(top.prefix(10)), kind: "top")) }
        r.append(Row6TV(id: "neu-f", title: "Neu hinzugefügt", items: Array(avail.filter { !$0.isSeries }.sorted(by: byAdded).prefix(30))))
        r.append(Row6TV(id: "neu-s", title: "Neue Folgen", items: Array(avail.filter { $0.isSeries }.sorted(by: byAdded).prefix(30))))
        r.append(Row6TV(id: "best", title: "Am besten bewertet", items: Array(avail.filter { !$0.isSeries && $0.votes > 800 }.sorted { $0.rating > $1.rating }.prefix(30))))
        let wl = store.wlItems
        if !wl.isEmpty { r.append(Row6TV(id: "wl", title: "Meine Liste", items: Array(wl.prefix(30)))) }
        let dok = store.web.all.filter { $0.doku && $0.soon == 0 }.sorted(by: byAdded)
        if !dok.isEmpty { r.append(Row6TV(id: "doku", title: "Dokus", items: Array(dok.prefix(30)))) }
        var count: [String: Int] = [:]
        for it in avail { for g in it.genres { count[g, default: 0] += 1 } }
        for (g, _) in count.filter({ $0.value >= 8 }).sorted(by: { $0.value > $1.value }).prefix(8) {
            r.append(Row6TV(id: "g-" + g, title: g, items: Array(avail.filter { $0.genres.contains(g) }.sorted { score($0) > score($1) }.prefix(30))))
        }
        let soonL = all.filter { $0.soon == 1 }.sorted(by: byAdded)
        if !soonL.isEmpty { r.append(Row6TV(id: "bald", title: "Demnächst", items: Array(soonL.prefix(30)))) }
        return r.filter { !$0.items.isEmpty }
    }
}

// MARK: - Filme / Serien / Dokus / Meine Liste: Titel mittig, Genre-Pillen, Raster

struct Grid6TV: View {
    let kind: String
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.v4Return) private var ret
    @FocusState private var focus: String?
    @State private var genre = ""
    @State private var last: String?

    private var title: String { ["filme": "Filme", "serien": "Serien", "doku": "Dokus", "merkliste": "Meine Liste"][kind] ?? "" }
    private var base: [Item] {
        switch kind {
        case "filme": return store.web.films.filter { !$0.doku }
        case "serien": return store.web.series.filter { !$0.doku }
        case "doku": return store.web.all.filter { $0.doku }
        default: return store.wlItems
        }
    }
    private var genres: [String] {
        guard kind != "merkliste" else { return [] }
        var c: [String: Int] = [:]
        for it in base { for g in it.genres { c[g, default: 0] += 1 } }
        return c.filter { $0.value >= 3 }.sorted { $0.value > $1.value }.prefix(14).map(\.key)
    }
    private var list: [Item] {
        let l = genre.isEmpty ? base : base.filter { $0.genres.contains(genre) }
        if kind == "merkliste" { return l }
        return l.sorted { ($0.soon, $1.added) < ($1.soon, $0.added) }
    }
    /// 5 Spalten Querformat bzw. 6 Spalten Poster (Meine Liste)
    private var poster: Bool { kind == "merkliste" }
    private var cols: Int { poster ? 6 : 5 }
    private var cw: CGFloat { (TV6.W - TV6.rw - 2 * TV6.pad - CGFloat(cols - 1) * 26) / CGFloat(cols) }

    var body: some View {
        let items = list
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                Text(title).font(.tv(40, .bold)).foregroundColor(.white).padding(.top, 58).padding(.bottom, 26)
                if !genres.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            chip("", "Alle")
                            ForEach(genres, id: \.self) { g in chip(g, g) }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 14)
                        .frame(minWidth: TV6.W - TV6.rw - 2 * TV6.pad)
                    }
                    .scrollClipDisabled()
                    .padding(.horizontal, TV6.pad).padding(.bottom, 18)
                    .focusSection()
                }
                if items.isEmpty {
                    Text(kind == "merkliste" ? "Deine Liste ist leer. Wähle bei einem Titel „+“, um ihn hier zu sammeln." : "Hier gibt es noch nichts.")
                        .font(.tv(24)).foregroundColor(TV6.text2).padding(.top, 140)
                        .focusable().focused($focus, equals: "leer")
                }
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(cw), spacing: 26), count: cols), spacing: 34) {
                    ForEach(items, id: \.key) { it in
                        Button { router.open(it) } label: {
                            if poster { Poster5TV(it: it, w: cw) } else { Wide6(it: it, w: cw) }
                        }
                        .buttonStyle(Card6())
                        .focused($focus, equals: "g|" + it.key)
                        .contextMenu { Menu4Items(it: it) }
                    }
                }
                .padding(.horizontal, TV6.pad).padding(.vertical, 20)
                .focusSection()
                Color.clear.frame(height: 120)
            }
            .frame(maxWidth: .infinity)
        }
        .scrollClipDisabled()
        .onChange(of: focus) { f in if let f { last = f } }
        .onChange(of: ret) { _ in focus = last ?? first }
        .onAppear { mainAfter(0.25) { if focus == nil { focus = first } } }
    }

    private var first: String? { list.first.map { "g|" + $0.key } ?? (list.isEmpty ? "leer" : nil) }

    private func chip(_ id: String, _ label: String) -> some View {
        Button { genre = id } label: { Text(label) }
            .buttonStyle(Chip6(selected: genre == id))
            .focused($focus, equals: "chip|" + id)
    }
}

// MARK: - Suche: Apple-Standard (.searchable mit System-Tastatur + Diktieren), Treffer 4 Spalten mit Titel + Meta

struct Search6TV: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var q = ""

    private static let cols = 4
    private static let cw: CGFloat = (TV6.W - TV6.rw - 2 * TV6.pad - 3 * 28) / 4

    var body: some View {
        let t = q.trimmingCharacters(in: .whitespaces)
        let pop = store.web.top + store.web.all.filter { $0.soon == 0 }.sorted { $0.rating * log10(10 + Double($0.votes)) > $1.rating * log10(10 + Double($1.votes)) }
        let res = t.isEmpty ? Array(pop.prefix(40)) : Array(searchItems(store.web.all, t).prefix(80))
        let uniq = res.reduce(into: [Item]()) { if !$0.contains($1) { $0.append($1) } }
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                Text(t.isEmpty ? "Derzeit beliebt" : (uniq.isEmpty ? "Keine Treffer für „\(t)“" : "Ergebnisse"))
                    .font(.tv(24, .semibold)).foregroundColor(TV6.rowText).padding(.leading, TV6.pad).padding(.top, 20)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(Self.cw), spacing: 28), count: Self.cols), alignment: .leading, spacing: 40) {
                    ForEach(uniq, id: \.key) { it in
                        VStack(alignment: .leading, spacing: 0) {
                            Button { router.open(it) } label: { Wide6(it: it, w: Self.cw) }
                                .buttonStyle(Card6(scale: 1.08))
                                .contextMenu { Menu4Items(it: it) }
                            Text(it.title).font(.tv(18, .bold)).foregroundColor(.white).lineLimit(1).padding(.top, 14)
                            Text([it.fsk.isEmpty ? "" : "FSK \(it.fsk)", it.year, it.genres.first ?? ""].filter { !$0.isEmpty }.joined(separator: " • "))
                                .font(.tv(15)).foregroundColor(TV6.text2).lineLimit(1).padding(.top, 4)
                        }
                        .frame(width: Self.cw, alignment: .leading)
                    }
                }
                .padding(.horizontal, TV6.pad).padding(.vertical, 26)
                Color.clear.frame(height: 160)
            }
        }
        .scrollClipDisabled()
        .searchable(text: $q, prompt: "Titel, Schauspieler oder Genre suchen")
        .padding(.top, 50)
    }
}

// MARK: - Einstellungen (Liste mittig, Fokus = helle Zeile), Anmeldung NUR per QR, App-Einstellungen mit Schnee

struct Settings6TV: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.v4Return) private var ret
    @FocusState private var focus: String?
    @State private var sub = ""
    @State private var qr = false
    @AppStorage("ff24.snow") private var snow = true

    private var version: String {
        let i = Bundle.main.infoDictionary
        return "Version " + (i?["CFBundleShortVersionString"] as? String ?? "?") + " (" + (i?["CFBundleVersion"] as? String ?? "?") + ")"
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                if sub == "app" { appSettings } else { main }
            }
            .frame(width: 900)
            .padding(.top, 56).padding(.bottom, 120)
            .frame(maxWidth: .infinity)
        }
        .scrollClipDisabled()
        .onExitCommand(perform: sub.isEmpty ? nil : { sub = ""; focus = "app" })
        .onChange(of: ret) { _ in focus = sub.isEmpty ? (store.user == nil ? "qr" : "app") : "snow.on" }
        .onAppear { mainAfter(0.3) { if focus == nil { focus = store.user == nil ? "qr" : "app" } } }
        .onChange(of: store.user?.id) { _ in qr = false }
        .fullScreenCover(isPresented: $qr) {
            ZStack {
                TV6.bg.ignoresSafeArea()
                TVQRLogin().padding(56)
                    .background(RoundedRectangle(cornerRadius: 34).fill(Color(hex: 0x1B2027).opacity(0.85)))
                    .overlay(RoundedRectangle(cornerRadius: 34).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
            }
            .environmentObject(store)
            .onExitCommand { qr = false }
        }
    }

    private var main: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Einstellungen").font(.tv(46, .bold)).foregroundColor(.white).frame(maxWidth: .infinity).padding(.bottom, store.user == nil ? 52 : 30)
            if let u = store.user {
                VStack(spacing: 12) {
                    Avatar(user: u, size: 84)
                    Text(u.name).font(.tv(22, .bold)).foregroundColor(.white)
                    if let ic = ["admin": "Admin", "team": "Team", "member": "Unterstützer"][u.tier] {
                        Text(ic + (u.tier == "member" && !u.until.isEmpty ? " · bis \(u.until)" : "")).font(.tv(16, .semibold)).foregroundColor(TV6.accent)
                    }
                }
                .frame(maxWidth: .infinity).padding(.bottom, 28)
            }
            VStack(spacing: 2) {
                if store.user == nil {
                    line("qr", "Mit dem Handy anmelden", icon: "qrcode") { qr = true }
                }
                line("app", "App-Einstellungen") { sub = "app"; mainAfter(0.15) { focus = snow ? "snow.on" : "snow.off" } }
                line("hilfe", "Hilfe-Center") { router.switchTab("support") }
                if store.user != nil {
                    line("logout", "Abmelden", chevron: false) { Task { await store.logout() } }
                }
            }
            .padding(.bottom, 16)
            .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.22)).frame(height: 2) }
            .focusSection()
            Text(version).font(.tv(14)).foregroundColor(TV6.text3).padding(.top, 20).padding(.leading, 22)
        }
    }

    private var appSettings: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("App-Einstellungen").font(.tv(46, .bold)).foregroundColor(.white).frame(maxWidth: .infinity).padding(.bottom, 52)
            Text("SCHNEE").font(.tv(15, .bold)).tracking(0.9).foregroundColor(TV6.rowText).padding(.leading, 22).padding(.bottom, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.22)).frame(height: 2) }
            VStack(spacing: 0) {
                option("snow.on", "An", "Im Dezember fällt leise Schnee über die App.", sel: snow) { snow = true }
                option("snow.off", "Aus", "Kein Schnee.", sel: !snow) { snow = false }
            }
            .padding(.top, 10)
            .focusSection()
            Text("Wirkt sofort und gilt für dieses Gerät.").font(.tv(14)).foregroundColor(TV6.text3).padding(.top, 18).padding(.leading, 22)
        }
    }

    private func line(_ id: String, _ label: String, icon: String? = nil, chevron: Bool = true, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 14) {
                if let icon { Image(systemName: icon).font(.system(size: 24, weight: .semibold)) }
                Text(label).font(.tv(22, .semibold)).lineLimit(1)
                Spacer()
                if chevron { Image(systemName: "chevron.right").font(.system(size: 22, weight: .semibold)) }
            }
            .padding(.horizontal, 22).frame(height: 62)
            .contentShape(Rectangle())
        }
        .buttonStyle(Row6())
        .focused($focus, equals: id)
    }

    private func option(_ id: String, _ label: String, _ hint: String, sel: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Opt6Label(label: label, hint: hint, sel: sel)
        }
        .buttonStyle(Row6())
        .focused($focus, equals: id)
        .padding(.vertical, 4)
    }
}

private struct Opt6Label: View {
    let label: String
    let hint: String
    let sel: Bool
    @Environment(\.row6Focused) private var f
    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(label).font(.tv(22, .semibold))
                Text(hint).font(.tv(16)).foregroundColor(f ? Color(hex: 0x3A4250) : TV6.text2)
            }
            Spacer()
            Image(systemName: "checkmark").font(.system(size: 26, weight: .semibold)).opacity(sel ? 1 : 0)
        }
        .padding(.horizontal, 22).padding(.vertical, 16)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(f ? 0 : 0.16)).frame(height: 1) }
        .contentShape(Rectangle())
    }
}

// MARK: - Detailseite (Vorlage 11): ohne Leiste, Vollbild-Hintergrund, Reiter; beim Runtergehen schiebt sich der Kopf zusammen

struct Detail6TV: View {
    let key: String
    @EnvironmentObject var store: Store
    var body: some View {
        if let it = store.web.by[key] { Detail6TVPage(it: it) }
        else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(TV6.bg.ignoresSafeArea()) }
    }
}

struct Detail6TVPage: View {
    let it: Item
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @FocusState private var focus: String?
    @State private var lastF: String?
    @State private var seasons: [WebSeason] = []
    @State private var cur = 1
    @State private var tab = ""
    @State private var lower = false
    @State private var shown = false

    private static let side: CGFloat = 96
    private var tabs: [String] {
        (it.isSeries ? ["FOLGEN"] : []) + ["EMPFEHLUNGEN"] + (!it.isSeries && store.web.trailers[it.id] != nil ? ["EXTRAS"] : []) + ["DETAILS"]
    }

    var body: some View {
        let sel = tab.isEmpty ? tabs[0] : tab
        ZStack(alignment: .topLeading) {
            backdrop
            ScrollViewReader { sp in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        Color.clear.frame(height: 0).id("kopf")
                        head
                        tabBar(sel).id("tabs")
                        Group {
                            switch sel {
                            case "FOLGEN": episodes
                            case "EXTRAS": extras
                            case "DETAILS": details
                            default: recs
                            }
                        }
                        .padding(.horizontal, Self.side)
                        Color.clear.frame(height: 260)
                    }
                }
                .scrollClipDisabled()
                .onChange(of: focus) { f in
                    guard let f else { return }
                    lastF = f
                    if f.hasPrefix("tab.") { tab = String(f.dropFirst(4)) }
                    if f.hasPrefix("season."), let n = Int(f.dropFirst(7)) { cur = n }
                    let low = !f.hasPrefix("btn.")
                    if low != lower {
                        withAnimation(.easeInOut(duration: 0.35)) { lower = low }
                        if !low { withAnimation(.easeInOut(duration: 0.35)) { sp.scrollTo("kopf", anchor: .top) } }
                    }
                }
            }
        }
        .background(TV6.bg)
        .ignoresSafeArea()
        .opacity(shown ? 1 : 0)
        .onExitCommand(perform: lower ? { up() } : nil)
        .task(id: it.key) {
            withAnimation(.easeOut(duration: 0.3)) { shown = true }
            if it.isSeries {
                seasons = await store.seasons(it.id)
                if let p = store.last(it), let s = p.season, seasons.contains(where: { $0.n == s }) { cur = s } else { cur = seasons.first?.n ?? 1 }
            }
            try? await Task.sleep(nanoseconds: 150_000_000)
            focus = "btn.play"
        }
    }

    /// Hoch aus den Reitern: Kopf mit Knöpfen kommt zurück
    private func up() {
        withAnimation(.easeInOut(duration: 0.35)) { lower = false }
        mainAfter(0.05) { focus = "btn.play" }
    }

    private var backdrop: some View {
        ZStack {
            TV6.bg
            Img(url: !it.bc.isEmpty ? it.bc : (it.hero.isEmpty ? it.card : it.hero), fallback: it.hero.isEmpty ? it.card : it.hero)
                .frame(width: TV6.W, height: TV6.H).clipped()
                .blur(radius: lower ? 40 : 0)
                .saturation(lower ? 1.3 : 1)
                .scaleEffect(lower ? 1.15 : 1)
                .opacity(lower ? 0.55 : 1)
            LinearGradient(stops: [.init(color: TV6.bg.opacity(0.96), location: 0), .init(color: TV6.bg.opacity(0.72), location: 0.34), .init(color: TV6.bg.opacity(0.05), location: 0.68)],
                           startPoint: .leading, endPoint: .trailing)
            LinearGradient(stops: [.init(color: TV6.bg, location: 0.03), .init(color: TV6.bg.opacity(0.55), location: 0.42), .init(color: TV6.bg.opacity(0), location: 0.7)],
                           startPoint: .bottom, endPoint: .top)
        }
        .frame(width: TV6.W, height: TV6.H)
        .animation(.easeInOut(duration: 0.4), value: lower)
        .allowsHitTesting(false)
    }

    private var head: some View {
        let lp = store.last(it)
        let started = it.soon == 0 && lp != nil && (it.isSeries || (lp!.pct > 0 && lp!.pct < 95)) && lp!.pos > 10
        let trailer = it.isSeries ? nil : store.web.trailers[it.id]
        return VStack(alignment: .leading, spacing: 0) {
            LogoOrTitle(it: it, size: (lower ? 34 : 60) / FF.scale, align: .bottomLeading)
                .frame(width: lower ? 300 : 560, height: lower ? 90 : 210, alignment: .bottomLeading)
                .padding(.bottom, lower ? 10 : 0)
            if let t = tag5TV(it), !lower { Text(t == "Neu" ? "Neu hinzugefügt" : t).font(.tv(19, .semibold)).foregroundColor(.white).padding(.top, 16) }
            Meta6(it: it, size: 19, genres: 3).padding(.top, 18)
            if !lower {
                if started, let lp {
                    HStack(spacing: 14) {
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.25))
                            GeometryReader { g in Capsule().fill(Color.white).frame(width: g.size.width * CGFloat(max(2, min(100, lp.pct))) / 100) }
                        }.frame(width: 300, height: 4)
                        Text(it.isSeries && lp.season != nil ? "S\(lp.season!):F\(lp.episode ?? 1)" : "Noch \(max(1, Int((lp.dur - lp.pos) / 60))) Min.")
                            .font(.tv(17, .semibold)).foregroundColor(TV6.text2)
                    }.padding(.top, 20)
                }
                if !it.desc.isEmpty {
                    Text(it.desc).font(.tv(20)).foregroundColor(Color(hex: 0xD9DCE1)).lineSpacing(4).lineLimit(2)
                        .frame(maxWidth: 820, alignment: .leading).padding(.top, 18)
                }
                HStack(alignment: .top, spacing: 22) {
                    Button { router.playItem(it) } label: {
                        Label(it.soon == 1 ? "BALD VERFÜGBAR" : started ? (it.isSeries ? "WEITERSCHAUEN" : "WEITER") : "ABSPIELEN", systemImage: it.soon == 1 ? "clock" : "play.fill")
                    }
                    .buttonStyle(Pill6()).focused($focus, equals: "btn.play").disabled(it.soon == 1)
                    if started {
                        Button { router.playFromStart(it) } label: { Image(systemName: "backward.end.fill") }
                            .buttonStyle(Round6(label: "Von vorne")).focused($focus, equals: "btn.restart")
                    }
                    if let t = trailer {
                        Button { router.trailer(it, t) } label: { Image(systemName: "film") }
                            .buttonStyle(Round6(label: "Trailer")).focused($focus, equals: "btn.trailer")
                    }
                    let inL = store.inList(it)
                    Button { Task { _ = await store.toggleWatchlist(it) } } label: { Image(systemName: inL ? "checkmark" : "plus") }
                        .buttonStyle(Round6(label: inL ? "In Meine Liste" : "Meine Liste", on: inL)).focused($focus, equals: "btn.list")
                }
                .padding(.top, 34).padding(.bottom, 30)
                .focusSection()
            }
        }
        .padding(.horizontal, Self.side)
        .padding(.top, lower ? TV6.H * 0.05 : TV6.H * 0.16)
        .frame(maxWidth: min(980, TV6.W * 0.52) + 2 * Self.side, alignment: .leading)
    }

    private func tabBar(_ sel: String) -> some View {
        HStack(spacing: 44) {
            ForEach(tabs, id: \.self) { t in
                Button { tab = t } label: { Text(t) }
                    .buttonStyle(Tab6(selected: sel == t)).focused($focus, equals: "tab." + t)
            }
            Spacer(minLength: 0)
        }
        .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.18)).frame(height: 1) }
        .padding(.horizontal, Self.side).padding(.top, 40).padding(.bottom, 26)
        .focusSection()
        .defaultFocus($focus, "tab." + sel, priority: .userInitiated)
        .onMoveCommand { d in if d == .up && lower && (focus?.hasPrefix("tab.") ?? false) { up() } }
    }

    // Staffeln links untereinander (Fokus = fett + Strich, „9 Folgen“ darunter), Folgen als Zeilen rechts
    @ViewBuilder private var episodes: some View {
        if let se = seasons.first(where: { $0.n == cur }) ?? seasons.first {
            HStack(alignment: .top, spacing: 56) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(seasons) { s in seasonBtn(s) }
                }
                .frame(width: 260, alignment: .leading)
                .padding(6)
                .focusSection()
                VStack(alignment: .leading, spacing: 26) {
                    ForEach(se.episodes) { e in episodeRow(se.n, e) }
                }
                .padding(8).padding(.bottom, 40)
                .focusSection()
            }
        } else if it.isSeries {
            ProgressView().padding(40)
        }
    }

    private func seasonBtn(_ s: WebSeason) -> some View {
        let f = focus == "season.\(s.n)"
        let on = s.n == cur
        return Button { cur = s.n } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Staffel \(s.n)").font(.tv(20, f ? .heavy : .semibold))
                if on || f { Text("\(s.episodes.count) Folge" + (s.episodes.count == 1 ? "" : "n")).font(.tv(14)).opacity(0.75) }
            }
            .foregroundColor(on || f ? .white : TV6.text3)
            .padding(.vertical, 9).padding(.leading, 18)
            .frame(width: 250, alignment: .leading)
            .overlay(alignment: .leading) {
                if on || f { RoundedRectangle(cornerRadius: 2).fill(Color.white).frame(width: 3).padding(.vertical, 12).padding(.leading, 4) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(Bare5TV())
        .focused($focus, equals: "season.\(s.n)")
        .animation(.easeOut(duration: 0.15), value: f)
    }

    private func episodeRow(_ sn: Int, _ e: WebEpisode) -> some View {
        let fk = "ep.\(sn).\(e.n)"
        let f = focus == fk
        let ep = store.progress.values.first { $0.seriesId == it.id && $0.season == sn && $0.episode == e.n }
        return Button {
            if e.ok { router.playEpisode(it.id, sn, e.n, start: (ep != nil && ep!.pct < 95) ? ep!.pos : 0) }
        } label: {
            HStack(alignment: .center, spacing: 30) {
                ZStack(alignment: .bottom) {
                    TV6.card
                    Img(url: e.thumb, fallback: it.card)
                    Image(systemName: "play.fill").font(.system(size: 24)).foregroundColor(.white)
                        .frame(width: 52, height: 52).background(Circle().fill(Color.black.opacity(0.45)))
                        .frame(maxWidth: .infinity, maxHeight: .infinity).opacity(f && e.ok ? 1 : 0)
                    if let p = ep {
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.3))
                            GeometryReader { g in Capsule().fill(Color.white).frame(width: g.size.width * CGFloat(min(100, max(3, p.pct))) / 100) }
                        }.frame(height: 4).padding(.horizontal, 12).padding(.bottom, 10)
                    }
                    if !e.ok { Tag5TV(t: "Bald").padding(10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing) }
                }
                .frame(width: 330, height: 330 * 9 / 16)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white, lineWidth: f ? 4 : 0))
                .shadow(color: .white.opacity(f ? 0.25 : 0), radius: 15)
                .scaleEffect(f ? 1.06 : 1)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 20) {
                        Text("\(e.n). " + (e.title.isEmpty ? "Folge \(e.n)" : e.title)).font(.tv(21, .bold)).foregroundColor(.white).lineLimit(1)
                        Spacer(minLength: 0)
                        if e.min > 0 { Text("\(e.min) Min.").font(.tv(15)).foregroundColor(TV6.text2).fixedSize() }
                    }
                    if !e.desc.isEmpty {
                        Text(e.desc).font(.tv(16)).foregroundColor(f ? .white : TV6.text2).lineSpacing(3).lineLimit(2).frame(maxWidth: 900, alignment: .leading)
                    }
                }
            }
            .opacity(e.ok ? 1 : 0.45)
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.2), value: f)
        }
        .buttonStyle(Bare5TV())
        .focused($focus, equals: fk)
    }

    private var recCw: CGFloat { (TV6.W - 2 * Self.side - 4 * 28) / 5 }

    private var recs: some View {
        let same = it.col != 0 ? store.web.all.filter { $0.col == it.col && $0 != it } : []
        let sim = store.web.all.filter { x in x != it && x.soon == 0 && !same.contains(x) && x.genres.contains { it.genres.contains($0) } }
            .sorted { a, b in
                let ca = Double(a.genres.filter { it.genres.contains($0) }.count) * 10 + a.rating
                let cb = Double(b.genres.filter { it.genres.contains($0) }.count) * 10 + b.rating
                return ca > cb
            }
        let all = Array((same + sim).prefix(20))
        return LazyVGrid(columns: Array(repeating: GridItem(.fixed(recCw), spacing: 28), count: 5), alignment: .leading, spacing: 40) {
            ForEach(all, id: \.key) { x in
                Button { router.open(x) } label: { Wide6(it: x, w: recCw) }
                    .buttonStyle(Card6()).focused($focus, equals: "rec|" + x.key)
                    .contextMenu { Menu4Items(it: x) }
            }
        }
        .padding(.vertical, 10)
        .focusSection()
    }

    private var extras: some View {
        HStack {
            if let t = store.web.trailers[it.id] {
                VStack(alignment: .leading, spacing: 0) {
                    Button { router.trailer(it, t) } label: {
                        ZStack {
                            TV6.card
                            Img(url: it.hero.isEmpty ? it.card : it.hero, fallback: it.card)
                            Image(systemName: "play.fill").font(.system(size: 40)).foregroundColor(.white).shadow(radius: 8)
                        }.frame(width: recCw, height: recCw * 9 / 16)
                    }
                    .buttonStyle(Card6()).focused($focus, equals: "extra.trailer")
                    Text("Trailer").font(.tv(18, .bold)).foregroundColor(.white).padding(.top, 14)
                }
            }
            Spacer()
        }
        .padding(.vertical, 10)
        .focusSection()
    }

    // DETAILS: Text links, Laufzeit/Datum/Genre/FSK Mitte, Formate/Besetzung rechts
    private var details: some View {
        HStack(alignment: .top, spacing: 56) {
            VStack(alignment: .leading, spacing: 16) {
                Text(it.title).font(.tv(26, .bold)).foregroundColor(.white)
                Text(it.desc).font(.tv(18)).foregroundColor(Color(hex: 0xD9DCE1)).lineSpacing(5)
            }
            .frame(width: 720, alignment: .leading)
            VStack(alignment: .leading, spacing: 18) {
                info(it.isSeries ? "Staffeln" : "Laufzeit", it.isSeries ? seasonsText(it.seasons) : mfmt(it.min))
                info("Erscheinungsjahr", it.endYear.isEmpty || it.endYear == it.year ? it.year : "\(it.year)–\(it.endYear)")
                info("Genre", it.genres.joined(separator: ", "))
                info("Sprache", it.lang.isEmpty ? "Deutsch" : "\(it.lang) (kein deutscher Ton)")
                if !it.fsk.isEmpty { info("Altersfreigabe", "FSK \(it.fsk)") }
            }
            .frame(width: 330, alignment: .leading)
            VStack(alignment: .leading, spacing: 18) {
                info("Formate", [it.isSeries ? "" : qual5TV(it.quality), "5.1"].filter { !$0.isEmpty }.joined(separator: ", "))
                if !it.cast.isEmpty { info("Besetzung", it.cast.prefix(8).joined(separator: "\n")) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.tv(18))
        .padding(.vertical, 10)
        .focusable()
        .focused($focus, equals: "details")
    }

    private func info(_ k: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(k).font(.tv(15, .semibold)).foregroundColor(TV6.text3)
            Text(v.isEmpty ? "–" : v).font(.tv(18)).foregroundColor(.white).lineSpacing(4)
        }
    }
}
#endif
