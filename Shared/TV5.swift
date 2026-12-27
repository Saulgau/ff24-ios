#if os(tvOS) && !FF24NEU
import SwiftUI

// 2026-12-26 Owner: neue Apple-TV-App im Look der neuen Handy-App v5 (Aufbau der Vorlage, FilmFrei24-Farben):
// Leiste links (Symbole, klappt beim Hingehen auf), großes Hintergrundbild des gewählten Titels, Reihen mit
// HOCHFORMAT-Postern (textlos + Logo unten mittig, „Neu“ darunter), nur Weiterschauen im Querformat. Fokus =
// Karte hebt sich (größer, weißer Rand, Schatten). Detailseite: Bild bildschirmfüllend, Logo, Abzeichen, weiße
// Pille ABSPIELEN, runde Knöpfe, Reiter FOLGEN / EMPFEHLUNGEN / DETAILS.
// Noch NICHT veröffentlicht: an nur per app-config.json "ui.tv5": true bzw. bei Simulator-Fotos (-ff24screen).
// Größen in echten Fernseh-Punkten (1920 × 1080).

enum TV5 {
    static let bg = Color(hex: 0x090D14)
    static let card = Color(hex: 0x161E2B)
    static let sheet = Color(hex: 0x1A2230)
    static let accent = Color(hex: 0xA855F7)
    static let accent2 = Color(hex: 0x7C3AED)
    static let text2 = Color(hex: 0xA9B4C2)
    static let badge = Color.white.opacity(0.16)
    static let rail: CGFloat = 112
    static let railOpen: CGFloat = 330
    static let side: CGFloat = 64
    static let pw: CGFloat = 236
    static var ph: CGFloat { pw * 1.5 }
    static var on: Bool {
        RemoteCfg.bool("ui.tv5", false) || ProcessInfo.processInfo.arguments.contains("-ff24screen")
    }
}

/// „Neu“ / „Neue Folge“ / „Bald“ – gleiche Regel wie die Handy-App (tag5)
func tag5TV(_ it: Item) -> String? {
    let week = Date().timeIntervalSince1970 - 7 * 86400
    if it.soon == 1 { return "Bald" }
    if it.isSeries && it.ne.contains(where: { $0 > week }) { return "Neue Folge" }
    if it.isSeries && it.nf > week { return "Neu" }
    if !it.isSeries {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withFullDate]
        if let d = f.date(from: String(it.added.prefix(10))), d.timeIntervalSince1970 > week { return "Neu" }
    }
    return nil
}

func qual5TV(_ q: String) -> String {
    let l = q.lowercased()
    if l.contains("4k") || l.contains("uhd") { return "4K UHD" }
    if l.contains("full") { return "Full HD" }
    if l.contains("sd") { return "SD" }
    return q.isEmpty ? "HD" : q
}

// MARK: - Fokus-Stile

/// Karte: hebt sich beim Fokus (größer, weißer Rand, Schatten) – wie die Vorlage auf dem Fernseher
struct Lift5: ButtonStyle {
    var radius: CGFloat = 12
    func makeBody(configuration: Configuration) -> some View { B(configuration: configuration, radius: radius) }
    struct B: View {
        let configuration: Configuration
        let radius: CGFloat
        @Environment(\.isFocused) private var focused
        var body: some View {
            configuration.label
                .clipShape(RoundedRectangle(cornerRadius: radius))
                .overlay(RoundedRectangle(cornerRadius: radius).stroke(Color.white, lineWidth: focused ? 5 : 0))
                .scaleEffect(focused ? 1.1 : (configuration.isPressed ? 0.97 : 1))
                .shadow(color: .black.opacity(focused ? 0.7 : 0), radius: 26, y: 16)
                .animation(.easeOut(duration: 0.18), value: focused)
        }
    }
}

/// Weiße Pille (ABSPIELEN) bzw. Glas-Pille; Fokus = weiß + etwas größer
/// ohne System-Fokuseffekt (Aussehen kommt komplett aus dem Label)
struct Bare5TV: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.contentShape(Rectangle()) }
}

struct Pill5TV: ButtonStyle {
    var primary = false
    func makeBody(configuration: Configuration) -> some View { B(configuration: configuration, primary: primary) }
    struct B: View {
        let configuration: Configuration
        let primary: Bool
        @Environment(\.isFocused) private var focused
        var body: some View {
            configuration.label
                .font(.tv(26, .bold)).tracking(2).foregroundColor(focused || primary ? .black : .white).lineLimit(1)
                .padding(.horizontal, 54).frame(height: 84)
                .background(Capsule().fill(focused ? Color.white : (primary ? Color.white.opacity(0.88) : Color.white.opacity(0.16))))
                .scaleEffect(focused ? 1.06 : (configuration.isPressed ? 0.97 : 1))
                .shadow(color: .black.opacity(focused ? 0.5 : 0), radius: 18, y: 10)
                .animation(.easeOut(duration: 0.16), value: focused)
        }
    }
}

/// Runder Glas-Knopf (Meine Liste, Trailer, Neustart); Beschriftung erscheint beim Fokus darunter
struct Round5TV: ButtonStyle {
    let label: String
    func makeBody(configuration: Configuration) -> some View { B(configuration: configuration, label: label) }
    struct B: View {
        let configuration: Configuration
        let label: String
        @Environment(\.isFocused) private var focused
        var body: some View {
            VStack(spacing: 12) {
                configuration.label
                    .font(.system(size: 34, weight: .semibold)).foregroundColor(focused ? .black : .white)
                    .frame(width: 84, height: 84)
                    .background(Circle().fill(focused ? Color.white : Color.white.opacity(0.16)))
                    .scaleEffect(focused ? 1.08 : (configuration.isPressed ? 0.95 : 1))
                Text(label).font(.tv(19, .semibold)).foregroundColor(.white).opacity(focused ? 1 : 0).lineLimit(1).fixedSize()
            }
            .frame(width: 84)
            .animation(.easeOut(duration: 0.16), value: focused)
        }
    }
}

/// Reiter / Staffel-Chip: Fokus weiß, gewählt mit lila Strich darunter
struct Tab5TV: ButtonStyle {
    var selected = false
    func makeBody(configuration: Configuration) -> some View { B(configuration: configuration, selected: selected) }
    struct B: View {
        let configuration: Configuration
        let selected: Bool
        @Environment(\.isFocused) private var focused
        var body: some View {
            VStack(spacing: 10) {
                configuration.label
                    .font(.tv(24, .bold)).tracking(1.5)
                    .foregroundColor(focused ? .black : (selected ? .white : TV5.text2))
                    .padding(.horizontal, 26).frame(height: 62)
                    .background(Capsule().fill(focused ? Color.white : Color.clear))
                Capsule().fill(selected && !focused ? TV5.accent : Color.clear).frame(height: 4).padding(.horizontal, 26)
            }
            .fixedSize()
            .animation(.easeOut(duration: 0.15), value: focused)
        }
    }
}

// MARK: - Bausteine

struct Tag5TV: View {
    let t: String
    var body: some View {
        Text(t).font(.tv(17, .bold)).foregroundColor(.black).padding(.horizontal, 8).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color.white))
    }
}

struct Badge5TV: View {
    let t: String
    var body: some View {
        Text(t).font(.tv(20, .bold)).foregroundColor(.white).padding(.horizontal, 10).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 5).fill(TV5.badge))
    }
}

/// Hochformat-Poster: textloses Poster + Logo unten mittig (Owner-Richtlinie), sonst normales Poster
struct Poster5TV: View {
    let it: Item
    var w: CGFloat = TV5.pw
    var body: some View {
        ZStack(alignment: .bottom) {
            TV5.card
            if !it.pc.isEmpty {
                Img(url: it.pc, fallback: it.poster)
                LinearGradient(stops: [.init(color: .clear, location: 0.5), .init(color: .black.opacity(0.75), location: 1)], startPoint: .top, endPoint: .bottom)
                VStack(spacing: 6) {
                    LogoOrTitle(it: it, size: 22 / FF.scale, align: .bottom).frame(width: w * 0.8, height: w * 0.3, alignment: .bottom)
                    if let t = tag5TV(it) { Tag5TV(t: t) }
                }.padding(.bottom, 10)
            } else {
                Img(url: it.poster, fallback: it.card)
                if let t = tag5TV(it) {
                    LinearGradient(stops: [.init(color: .clear, location: 0.75), .init(color: .black.opacity(0.55), location: 1)], startPoint: .top, endPoint: .bottom)
                    Tag5TV(t: t).padding(.bottom, 10)
                }
            }
        }
        .frame(width: w, height: w * 1.5)
    }
}

/// Disney+ auf dem Fernseher: Hochformat-Poster; bleibt man 3 s darauf, wird die Karte breit (Querbild, Logo unten
/// links, Jahr/Genre). 2026-12-27 Owner: kein Trailer in der Karte – Trailer nur oben im Titelbild. Höhe bleibt gleich, die Reihe schiebt sich weich zur Seite.
struct Expand5TV: View {
    let it: Item
    let wide: Bool
    @EnvironmentObject var store: Store
    var body: some View {
        let h = TV5.ph
        ZStack(alignment: .bottomLeading) {
            if wide {
                TV5.card
                Img(url: it.bc.isEmpty ? (it.hero.isEmpty ? it.card : it.hero) : it.bc, fallback: it.card)
                LinearGradient(stops: [.init(color: .clear, location: 0.4), .init(color: .black.opacity(0.85), location: 1)], startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 8) {
                    LogoOrTitle(it: it, size: 30 / FF.scale, align: .bottomLeading).frame(width: h * 16 / 9 * 0.48, height: h * 0.26, alignment: .bottomLeading)
                    Text([it.year, it.genres.first ?? "", it.isSeries ? seasonsText(it.seasons) : mfmt(it.min)].filter { !$0.isEmpty }.joined(separator: "  •  "))
                        .font(.tv(19, .semibold)).foregroundColor(.white.opacity(0.85)).lineLimit(1)
                }.padding(.leading, 22).padding(.bottom, 20)
                .transition(.opacity)
            } else {
                Poster5TV(it: it, w: TV5.pw).transition(.opacity)
            }
        }
        .frame(width: wide ? h * 16 / 9 : TV5.pw, height: h)
    }
}

/// Weiterschauen: Querformat mit Logo unten links + Fortschritt
struct Cont5TV: View {
    let it: Item
    let pct: Int
    var body: some View {
        let w: CGFloat = 420, h: CGFloat = 236
        ZStack(alignment: .bottomLeading) {
            TV5.card
            Img(url: it.bc.isEmpty ? (it.card.isEmpty ? it.hero : it.card) : it.bc, fallback: it.hero)
            LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: .black.opacity(0.8), location: 1)], startPoint: .top, endPoint: .bottom)
            if !it.bc.isEmpty {
                LogoOrTitle(it: it, size: 20 / FF.scale, align: .bottomLeading).frame(width: w * 0.45, height: h * 0.3, alignment: .bottomLeading).padding(.leading, 18).padding(.bottom, 24)
            }
            ZStack(alignment: .leading) {
                Color.white.opacity(0.28)
                GeometryReader { g in TV5.accent.frame(width: g.size.width * CGFloat(min(100, max(2, pct))) / 100) }
            }.frame(height: 6)
        }
        .frame(width: w, height: h)
    }
}

/// Großes Hintergrundbild rechts oben, weich nach links/unten ausgeblendet
struct Backdrop5TV: View {
    let it: Item?
    var dim = false
    /// Disney+: Titelbild oben spielt den Trailer automatisch (nach 3 s, nur solange es fokussiert ist)
    var trailer: String? = nil
    var playing = false
    var body: some View {
        GeometryReader { g in
            let w = g.size.width * 0.82
            let h = w * 9 / 16
            ZStack(alignment: .topTrailing) {
                TV5.bg
                if let it {
                    Img(url: !it.bc.isEmpty ? it.bc : (it.hero.isEmpty ? it.card : it.hero), fallback: it.hero.isEmpty ? it.card : it.hero)
                        .frame(width: w, height: h).clipped()
                        .mask(
                            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.35)], startPoint: .leading, endPoint: .trailing)
                                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.6), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                        )
                        .id(it.key).transition(.opacity)
                    Trailer4(url: trailer, active: playing && !dim)
                        .frame(width: w, height: h).clipped()
                        .mask(
                            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.35)], startPoint: .leading, endPoint: .trailing)
                                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.6), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                        )
                }
                LinearGradient(stops: [.init(color: TV5.bg.opacity(0.9), location: 0), .init(color: TV5.bg.opacity(0.35), location: 0.45), .init(color: .clear, location: 0.7)],
                               startPoint: .leading, endPoint: .trailing)
                TV5.bg.opacity(dim ? 0.55 : 0)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topTrailing)
        }
        .animation(.easeInOut(duration: 0.35), value: it?.key)
        .animation(.easeInOut(duration: 0.3), value: dim)
        .allowsHitTesting(false)
    }
}

struct Meta5TV: View {
    let it: Item
    var body: some View {
        HStack(spacing: 10) {
            if !it.fsk.isEmpty { Badge5TV(t: it.fsk) }
            if !it.isSeries { Badge5TV(t: qual5TV(it.quality)) }
            Badge5TV(t: "5.1")
            Text([it.year, it.isSeries ? seasonsText(it.seasons) : mfmt(it.min), it.genres.prefix(2).joined(separator: ", ")].filter { !$0.isEmpty }.joined(separator: "  •  "))
                .font(.tv(22, .medium)).foregroundColor(TV5.text2).lineLimit(1).padding(.leading, 6)
        }
    }
}

// MARK: - Hülle: Leiste links

struct TV5Root: View {
    @EnvironmentObject var router: Router
    // Zurück auf Filme/Serien/Suche/… → erst zur Startseite (wie Disney+), erst dort verlässt Zurück die App
    var body: some View { TV5Shell { page }.onExitCommand(perform: router.tab != "home" && router.path.isEmpty ? { router.switchTab("home") } : nil) }

    @ViewBuilder private var page: some View {
        switch router.tab {
        case "filme": Home5TV(kind: "filme")
        case "serien": Home5TV(kind: "serien")
        case "merkliste": Home5TV(kind: "merkliste")
        case "suche": Search5TV()
        case "kinder": KidsView().padding(.top, 40)
        case "konto": Profile5TV()
        case "support": SupportView().padding(.top, 40)
        default: Home5TV(kind: "home")
        }
    }
}

struct TV5Shell<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @ObservedObject private var kids = Kids.shared
    @FocusState private var rail: String?
    @State private var back = 0
    @State private var born = Date()
    @State private var userRail = false
    @State private var railMoved = false

    private var currentTab: String {
        let known = ["suche", "filme", "serien", "merkliste", "kinder", "konto"]
        return known.contains(router.tab) ? router.tab : "home"
    }

    private var items: [(id: String, label: String, icon: String)] {
        [("suche", "Suche", "magnifyingglass"), ("home", "Startseite", "house.fill"), ("filme", "Filme", "film"),
         ("serien", "Serien", "tv"), ("merkliste", "Meine Liste", "plus"),   // Owner 2026-12-27: Wünsche nie in der TV-App
         ("kinder", kids.on ? "Kinder-Modus an" : "Kinder", "face.smiling"), ("konto", "Profil", "person.crop.circle")]
    }
    private var open: Bool { rail != nil }

    var body: some View {
        ZStack(alignment: .leading) {
            content()
                .environment(\.v4Return, back)
                .environment(\.v4RailOpen, open)
                .padding(.leading, TV5.rail)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            railView
        }
        .background(TV5.bg.ignoresSafeArea())
        .onAppear { born = Date() }
        .onChange(of: rail) { r in
            guard let r else { return }
            // tvOS gibt beim Start dem obersten linken Element (Leiste) den Fokus – in den ersten Sekunden zurück an die Seite
            if Date().timeIntervalSince(born) < 4 && !userRail { rail = nil; back += 1; return }
            userRail = true
            // Betritt man die Leiste, steht der Fokus auf dem aktuellen Punkt (nicht auf dem, der zufällig auf gleicher Höhe liegt)
            let cur = currentTab
            if r != cur && !railMoved { railMoved = true; rail = cur }
        }
        .onChange(of: open) { o in if !o { railMoved = false } }
    }

    private var railView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                BrandMark(size: 46)
                if open { Text("FilmFrei24").font(.tv(30, .heavy)).foregroundColor(.white).lineLimit(1).fixedSize() }
            }.frame(height: 64).padding(.leading, 8)
            Spacer().frame(height: 30)
            ForEach(items, id: \.id) { x in
                if x.id == "konto" { Spacer(minLength: 0) }
                railItem(x.id, x.label, x.icon)
            }
        }
        .padding(.vertical, 44).padding(.horizontal, 20)
        .frame(width: open ? TV5.railOpen : TV5.rail, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        // offen: deckend hinter den Beschriftungen, rechts weich auslaufend (nichts scheint durch die Schrift)
        .background(
            LinearGradient(stops: [.init(color: TV5.bg, location: 0), .init(color: TV5.bg, location: 0.5), .init(color: TV5.bg.opacity(0), location: 1)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: 820).opacity(open ? 1 : 0).ignoresSafeArea(), alignment: .leading
        )
        .animation(.easeOut(duration: 0.2), value: open)
        .focusSection()
        .onExitCommand(perform: open ? { back += 1 } : nil)
    }

    private func railItem(_ id: String, _ label: String, _ icon: String) -> some View {
        let known = ["suche", "filme", "serien", "merkliste", "kinder", "konto", "support"]
        let on = (router.tab == id || (id == "home" && !known.contains(router.tab))) && router.path.isEmpty
        let f = rail == id
        return Button {
            if !on { router.switchTab(id) }
        } label: {
            HStack(spacing: 22) {
                Group {
                    if id == "konto" && store.user != nil { Avatar(user: store.user, size: 42) }
                    else { Image(systemName: icon).font(.system(size: 30, weight: .semibold)) }
                }
                .frame(width: 60, height: 60)
                .foregroundColor(f ? .black : (on ? .white : TV5.text2))
                if open {
                    Text(label).font(.tv(26, on ? .bold : .semibold)).foregroundColor(f ? .black : (on ? .white : TV5.text2)).lineLimit(1).fixedSize()
                    Spacer(minLength: 0)
                }
            }
            .frame(width: open ? TV5.railOpen - 40 : 60, height: 64, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(f ? Color.white : Color.clear))
            .overlay(alignment: .leading) {
                if on && !f { Capsule().fill(TV5.accent).frame(width: 4, height: 30).offset(x: -12) }
            }
        }
        .buttonStyle(Bare5TV())   // .plain lässt auf tvOS einen grauen Fokus-Rest stehen
        .focused($rail, equals: id)
        .onMoveCommand { d in if d == .right { back += 1 } }
    }
}

// MARK: - Startseite / Filme / Serien / Meine Liste

struct Row5TV: Identifiable { let id: String; let title: String; let items: [Item]; var kind = "poster" }

struct Home5TV: View {
    var kind = "home"
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.v4Return) private var ret
    @Environment(\.v4RailOpen) private var railOpen
    @FocusState private var focus: String?
    @State private var heroes: [Item] = []
    @State private var heroIdx = 0
    @State private var cardX: CGFloat = 0     // linke Kante der fokussierten Karte (global) – für „nie abgeschnitten“
    @State private var activeRow: String?
    @State private var last: String?
    @State private var initialFocus = false
    @State private var wide: String?          // Disney+: Karte nach 3 s Stehenbleiben breit (Querbild + Logo + Trailer)
    @State private var wideTask: Task<Void, Never>?
    @State private var goHero = 0             // Hoch aus der 1. Reihe → Titelbild (auch wenn es aus dem Bild gescrollt ist)

    private var list: [Item] {
        let base = kind == "filme" ? store.web.films : kind == "serien" ? store.web.series : store.web.all
        return base.filter { !$0.doku || kind != "home" }
    }

    var body: some View {
        let hero = heroes.isEmpty ? nil : heroes[min(heroIdx, heroes.count - 1)]
        let rows = rows5()
        ZStack(alignment: .topLeading) {
            // 2026-12-27 Owner: Hintergrund wechselt nicht mehr mit jeder Karte – nur das zufällige Titelbild oben
            Backdrop5TV(it: hero, dim: activeRow != nil,
                        trailer: hero.flatMap { $0.isSeries ? nil : store.web.trailers[$0.id] }, playing: focus?.hasPrefix("hero.") ?? false).ignoresSafeArea()
            ScrollViewReader { sp in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 34) {
                        if kind != "merkliste", let h = hero { heroInfo(h).opacity(activeRow == nil ? 1 : 0).animation(.easeInOut(duration: 0.25), value: activeRow == nil).id("hero") }
                        else { Color.clear.frame(height: 80) }
                        if kind == "merkliste" && rows.isEmpty {
                            Text("Deine Liste ist leer. Halte OK auf einem Titel gedrückt und wähle „Zu Meine Liste“.")
                                .font(.tv(28)).foregroundColor(TV5.text2).padding(.horizontal, TV5.side).padding(.top, 200)
                        }
                        ForEach(rows) { r in
                            row(r).id(r.id)
                                .onMoveCommand { d in if d == .up && r.id == rows.first?.id && kind != "merkliste" && !heroes.isEmpty { goHero += 1 } }
                        }
                        Color.clear.frame(height: 500)
                    }
                }
                .onChange(of: goHero) { _ in
                    wideTask?.cancel(); activeRow = nil
                    withAnimation(.easeInOut(duration: 0.35)) { sp.scrollTo("hero", anchor: .top) }
                    Task { try? await Task.sleep(nanoseconds: 250_000_000); focus = "hero.play" }
                }
                .onChange(of: focus) { f in
                    guard let f else { return }
                    last = f
                    if wide != nil && wide != f { withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { wide = nil } }
                    if f.hasPrefix("hero.") {
                        wideTask?.cancel()
                        if activeRow != nil { activeRow = nil; withAnimation(.easeInOut(duration: 0.35)) { sp.scrollTo("hero", anchor: .top) } }
                        return
                    }
                    let p = f.components(separatedBy: "|")
                    guard p.count == 2 else { return }
                    armWide(f, row: p[0])
                    if activeRow != p[0] {
                        if activeRow == nil { Trailer4Bus.stopAll() }   // Titelbild-Trailer endet, sobald man in die Reihen geht
                        activeRow = p[0]
                        withAnimation(.easeInOut(duration: 0.35)) { sp.scrollTo(p[0], anchor: UnitPoint(x: 0, y: 0.32)) }
                    }
                }
            }
        }
        .onExitCommand(perform: activeRow != nil ? { activeRow = nil; focus = heroes.isEmpty ? startFocus : "hero.play" } : nil)
        // erster Fokus immer auf ABSPIELEN im Titelbild (auch wenn tvOS beim Start die Leiste gewählt hat)
        .onAppear { pickHeroes(); if !railOpen || !initialFocus { focusStart() } }
        .onChange(of: store.web.all.count) { _ in pickHeroes(); if focus == nil && (!railOpen || !initialFocus) { focusStart() } }
        .onChange(of: ret) { _ in focus = last ?? startFocus }
    }

    private func armWide(_ f: String, row: String) {
        wideTask?.cancel()
        guard row != "cont" else { return }
        wideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled, focus == f else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.85)) { wide = f }
        }
    }

    private var startFocus: String? {
        if kind != "merkliste" && !heroes.isEmpty { return "hero.play" }
        if let r = rows5().first, let it = r.items.first { return r.id + "|" + it.key }
        return nil
    }
    private func focusStart() {
        Task {
            try? await Task.sleep(nanoseconds: 150_000_000)
            if focus == nil, let f = startFocus { focus = f; initialFocus = true }
        }
    }
    private func pickHeroes() {
        // Owner: Titelbild nur mit textlosem Poster/Logo – hier Hintergrund quer, vorne Logo
        if heroes.isEmpty && !list.isEmpty { heroes = heroPick(list.filter { !$0.logo.isEmpty }, 6) }
        if heroes.isEmpty && !list.isEmpty { heroes = heroPick(list, 6) }
    }

    private func heroInfo(_ it: Item) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let t = tag5TV(it) { Tag5TV(t: t == "Neu" ? "Neu hinzugefügt" : t).padding(.bottom, 16) }
            LogoOrTitle(it: it, size: 60 / FF.scale, align: .bottomLeading).frame(width: 640, height: 210, alignment: .bottomLeading)
            Meta5TV(it: it).padding(.top, 26)
            if !it.desc.isEmpty {
                Text(it.desc).font(.tv(25)).foregroundColor(Color(hex: 0xD9DCE1)).lineSpacing(4).lineLimit(3)
                    .frame(maxWidth: 900, alignment: .leading).padding(.top, 18)
            }
            HStack(alignment: .top, spacing: 26) {
                Button { router.playItem(it) } label: { Label(store.playLabel(it).uppercased(), systemImage: "play.fill") }
                    .buttonStyle(Pill5TV(primary: true)).focused($focus, equals: "hero.play")
                Button { Task { _ = await store.toggleWatchlist(it) } } label: { Image(systemName: store.inList(it) ? "checkmark" : "plus") }
                    .buttonStyle(Round5TV(label: "Meine Liste")).focused($focus, equals: "hero.list")
                Button { router.open(it) } label: { Image(systemName: "info") }
                    .buttonStyle(Round5TV(label: "Details")).focused($focus, equals: "hero.info")
                    .onMoveCommand { d in if d == .right && heroes.count > 1 { withAnimation { heroIdx = (heroIdx + 1) % heroes.count } } }
            }
            .padding(.top, 34)
            // ganze Breite: Hoch aus der 1. Reihe landet immer im Titelbild, auch von Karten weiter rechts
            .frame(maxWidth: .infinity, alignment: .leading)
            .focusSection()
            if heroes.count > 1 {
                HStack(spacing: 10) {
                    ForEach(heroes.indices, id: \.self) { i in
                        Capsule().fill(i == heroIdx ? Color.white : Color.white.opacity(0.35)).frame(width: i == heroIdx ? 34 : 10, height: 10)
                    }
                }.padding(.top, 8)
            }
        }
        .padding(.leading, TV5.side).padding(.trailing, TV5.side)
        .frame(height: 760, alignment: .bottomLeading)
        .animation(.easeInOut(duration: 0.3), value: it.key)
        .contextMenu { Menu4Items(it: it) }
    }

    private func row(_ r: Row5TV) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(r.title).font(.tv(32, .semibold)).foregroundColor(activeRow == r.id ? .white : Color(hex: 0xE6E6E6)).lineLimit(1)
                .padding(.leading, TV5.side)
            GeometryReader { g in
                let vw = g.size.width, vx = g.frame(in: .global).minX
                ScrollViewReader { rp in
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: 30) {
                            ForEach(Array(r.items.enumerated()), id: \.element.key) { i, it in card(r, i, it) }
                        }
                        .padding(.horizontal, TV5.side).padding(.vertical, 34)
                    }
                    // 2026-12-27 Owner: breite Karte darf nie abgeschnitten sein – ragt sie rechts raus, rutscht die Reihe mit
                    .onChange(of: wide) { w in
                        guard let w, w.hasPrefix(r.id + "|") else { return }
                        let ww = TV5.ph * 16 / 9
                        let room = vw - TV5.side - ww            // gewünschte linke Kante, damit die Karte ganz reinpasst
                        guard cardX - vx > room, vw > ww else { return }
                        let a = room / (vw - ww)
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.85)) { rp.scrollTo(String(w.dropFirst(r.id.count + 1)), anchor: UnitPoint(x: a, y: 0.5)) }
                    }
                }
            }
            .frame(height: (r.kind == "cont" ? 236 : TV5.ph) + 68)
            .focusSection()
        }
    }

    @ViewBuilder private func card(_ r: Row5TV, _ i: Int, _ it: Item) -> some View {
        let fk = r.id + "|" + it.key
        switch r.kind {
        case "cont":
            Button { router.playItem(it) } label: { Cont5TV(it: it, pct: store.last(it)?.pct ?? 0) }
                .buttonStyle(Lift5(radius: 10)).focused($focus, equals: fk)
                .contextMenu { Menu4Items(it: it, cont: true) }
        case "top":
            HStack(alignment: .bottom, spacing: -18) {
                Text("\(i + 1)").font(.system(size: 170, weight: .black, design: .rounded)).foregroundColor(TV5.bg)
                    .overlay(Text("\(i + 1)").font(.system(size: 170, weight: .black, design: .rounded)).foregroundStyle(
                        LinearGradient(colors: [TV5.accent, TV5.accent2.opacity(0.6)], startPoint: .top, endPoint: .bottom)).opacity(0.9))
                    .offset(y: 26).zIndex(0)
                Button { router.open(it) } label: { Expand5TV(it: it, wide: wide == fk) }
                    .buttonStyle(Lift5()).focused($focus, equals: fk).zIndex(1)
                    .contextMenu { Menu4Items(it: it) }
                    .background(focus == fk ? xProbe : nil)
            }
        default:
            Button { router.open(it) } label: { Expand5TV(it: it, wide: wide == fk) }
                .buttonStyle(Lift5()).focused($focus, equals: fk)
                .contextMenu { Menu4Items(it: it) }
                .background(focus == fk ? xProbe : nil)
        }
    }
    private var xProbe: some View {
        GeometryReader { g in
            Color.clear.onAppear { cardX = g.frame(in: .global).minX }
                .onChange(of: g.frame(in: .global).minX) { x in cardX = x }
        }
    }

    private func rows5() -> [Row5TV] {
        let byAdded: (Item, Item) -> Bool = { $0.added > $1.added }
        let score: (Item) -> Double = { $0.rating * log10(10 + Double($0.votes)) }
        if kind == "merkliste" {
            let wl = store.wlItems
            return wl.isEmpty ? [] : [Row5TV(id: "wl", title: "Meine Liste", items: wl)]
        }
        var r: [Row5TV] = []
        let cont = store.contItems
        if kind == "home" && !cont.isEmpty { r.append(Row5TV(id: "cont", title: "Weiterschauen", items: Array(cont.prefix(20).map { $0.0 }), kind: "cont")) }
        let top = store.web.top.filter { kind == "home" || (kind == "filme" ? !$0.isSeries : $0.isSeries) }
        if !top.isEmpty { r.append(Row5TV(id: "top", title: kind == "serien" ? "Top 10 Serien heute" : kind == "filme" ? "Top 10 Filme heute" : "Top 10 heute in Deutschland", items: Array(top.prefix(10)), kind: "top")) }
        let avail = list.filter { $0.soon == 0 }
        if kind != "serien" { r.append(Row5TV(id: "neu-f", title: "Neu hinzugefügt", items: Array(avail.filter { !$0.isSeries }.sorted(by: byAdded).prefix(30)))) }
        if kind != "filme" { r.append(Row5TV(id: "neu-s", title: "Neue Folgen", items: Array(avail.filter { $0.isSeries }.sorted(by: byAdded).prefix(30)))) }
        if kind != "serien" { r.append(Row5TV(id: "best", title: "Am besten bewertet", items: Array(avail.filter { !$0.isSeries && $0.votes > 800 }.sorted { $0.rating > $1.rating }.prefix(30)))) }
        if kind == "home" {
            let dok = store.web.all.filter { $0.doku && $0.soon == 0 }.sorted(by: byAdded)
            if !dok.isEmpty { r.append(Row5TV(id: "doku", title: "Dokus", items: Array(dok.prefix(30)))) }
        }
        var count: [String: Int] = [:]
        for it in avail { for g in it.genres { count[g, default: 0] += 1 } }
        for (g, _) in count.filter({ $0.value >= 8 }).sorted(by: { $0.value > $1.value }).prefix(kind == "home" ? 8 : 14) {
            r.append(Row5TV(id: "g-" + g, title: g, items: Array(avail.filter { $0.genres.contains(g) }.sorted { score($0) > score($1) }.prefix(30))))
        }
        let soonL = list.filter { $0.soon == 1 }.sorted(by: byAdded)
        if !soonL.isEmpty { r.append(Row5TV(id: "bald", title: "Demnächst", items: Array(soonL.prefix(30)))) }
        return r.filter { !$0.items.isEmpty }
    }
}

// MARK: - Suche (dunkles Feld wie die Handy-App, Treffer sofort als Poster-Raster)

struct Search5TV: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var q = ""
    @FocusState private var focus: String?
    var body: some View {
        let t = q.trimmingCharacters(in: .whitespaces)
        let res = t.isEmpty ? Array(store.web.top + store.web.all.filter { $0.soon == 0 }.sorted { $0.rating * log10(10 + Double($0.votes)) > $1.rating * log10(10 + Double($1.votes)) }.prefix(40))
                            : Array(searchItems(store.web.all, t).prefix(84))
        let uniq = res.reduce(into: [Item]()) { if !$0.contains($1) { $0.append($1) } }
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 18) {
                    Image(systemName: "magnifyingglass").font(.system(size: 30, weight: .semibold)).foregroundColor(TV5.text2)
                    TextField("Titel, Schauspieler oder Genre suchen", text: $q).font(.tv(30)).foregroundColor(.white)
                        .focused($focus, equals: "feld")
                }
                .padding(.horizontal, 26).frame(height: 90)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0x232A33)))
                .padding(.horizontal, TV5.side).padding(.top, 60)
                .focusSection()
                Text(t.isEmpty ? "Beliebte Suchanfragen" : (uniq.isEmpty ? "Keine Treffer für „\(t)“" : "Ergebnisse"))
                    .font(.tv(32, .semibold)).foregroundColor(.white).padding(.leading, TV5.side).padding(.top, 50)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(TV5.pw), spacing: 34), count: 6), spacing: 50) {
                    ForEach(uniq, id: \.key) { it in
                        Button { router.open(it) } label: { Poster5TV(it: it) }
                            .buttonStyle(Lift5()).focused($focus, equals: "r|" + it.key)
                            .contextMenu { Menu4Items(it: it) }
                    }
                }
                .padding(.horizontal, TV5.side).padding(.vertical, 34)
                .focusSection()
                Color.clear.frame(height: 200)
            }
        }
        .background(TV5.bg.ignoresSafeArea())
        .onAppear { mainAfter(0.5) { if focus == nil { focus = "feld" } } }
    }
}

// MARK: - Profil (Disney+-Look: großer Avatar + Name, Knöpfe, darunter Weiterschauen / Meine Liste als Reihen)

struct Profile5TV: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @FocusState private var focus: String?

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                if let u = store.user { head(u) } else { guest }
                if store.user != nil {
                    let cont = store.contItems
                    rowTitle("Weiterschauen")
                    if cont.isEmpty { empty("Was du anfängst, findest du hier auf allen Geräten wieder.") }
                    else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 34) {
                                ForEach(Array(cont.prefix(30)), id: \.0.key) { it, p in
                                    Button { router.playItem(it) } label: { Cont5TV(it: it, pct: p.pct) }
                                        .buttonStyle(Lift5(radius: 10)).focused($focus, equals: "c|" + it.key)
                                        .contextMenu { Menu4Items(it: it, cont: true) }
                                }
                            }.padding(.horizontal, TV5.side).padding(.vertical, 34)
                        }.focusSection()
                    }
                    let wl = store.wlItems
                    rowTitle("Meine Liste")
                    if wl.isEmpty { empty("Halte OK auf einem Titel gedrückt und wähle „Zu Meine Liste“.") }
                    else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 30) {
                                ForEach(wl) { it in
                                    Button { router.open(it) } label: { Poster5TV(it: it) }
                                        .buttonStyle(Lift5()).focused($focus, equals: "l|" + it.key)
                                        .contextMenu { Menu4Items(it: it) }
                                }
                            }.padding(.horizontal, TV5.side).padding(.vertical, 34)
                        }.focusSection()
                    }
                }
                Color.clear.frame(height: 200)
            }
        }
        .background(TV5.bg.ignoresSafeArea())
        .onAppear { mainAfter(0.4) { if focus == nil { focus = store.user == nil ? "login" : "settings" } } }
    }

    private func head(_ u: User) -> some View {
        HStack(alignment: .center, spacing: 48) {
            Avatar(user: u, size: 190)
            VStack(alignment: .leading, spacing: 0) {
                Text(u.name).font(.tv(58, .heavy)).foregroundColor(.white).lineLimit(1)
                if let ic = ["admin": "Admin", "team": "Team", "member": "Unterstützer"][u.tier] {
                    Text(ic + (u.tier == "member" && !u.until.isEmpty ? " · bis \(u.until)" : "")).font(.tv(24, .semibold)).foregroundColor(TV5.accent).padding(.top, 10)
                }
                HStack(spacing: 26) {
                    Button { router.go(.settings) } label: { Label("EINSTELLUNGEN", systemImage: "gearshape.fill") }
                        .buttonStyle(Pill5TV(primary: true)).focused($focus, equals: "settings")
                    Button { Task { await store.logout() } } label: { Text("ABMELDEN") }
                        .buttonStyle(Pill5TV()).focused($focus, equals: "logout")
                }.padding(.top, 34).focusSection()
            }
        }
        .padding(.horizontal, TV5.side).padding(.top, 90).padding(.bottom, 30)
    }

    private var guest: some View {
        VStack(alignment: .leading, spacing: 0) {
            BrandMark(size: 90)
            Text("Willkommen bei FilmFrei24").font(.tv(58, .heavy)).foregroundColor(.white).padding(.top, 30)
            Text("Melde dich an, um auf allen Geräten weiterzuschauen und deine Liste zu sehen.")
                .font(.tv(28)).foregroundColor(TV5.text2).padding(.top, 14)
            HStack(spacing: 26) {
                Button { router.go(.login(register: false)) } label: { Text("ANMELDEN") }
                    .buttonStyle(Pill5TV(primary: true)).focused($focus, equals: "login")
                Button { router.go(.login(register: true)) } label: { Text("KONTO ERSTELLEN") }
                    .buttonStyle(Pill5TV()).focused($focus, equals: "register")
            }.padding(.top, 44).focusSection()
        }
        .padding(.horizontal, TV5.side).padding(.top, 140)
    }

    private func rowTitle(_ t: String) -> some View {
        Text(t).font(.tv(32, .semibold)).foregroundColor(.white).padding(.leading, TV5.side).padding(.top, 40)
    }
    private func empty(_ t: String) -> some View {
        Text(t).font(.tv(26)).foregroundColor(TV5.text2).padding(.leading, TV5.side).padding(.top, 16)
    }
}

// MARK: - Detailseite

struct Detail5TV: View {
    let key: String
    @EnvironmentObject var store: Store
    var body: some View {
        if let it = store.web.by[key] { TV5Shell { Detail5TVPage(it: it) } }
        else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(TV5.bg.ignoresSafeArea()) }
    }
}

struct Detail5TVPage: View {
    let it: Item
    @Environment(\.v4Return) private var ret
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @FocusState private var focus: String?
    @State private var lastF: String?
    @State private var seasons: [WebSeason] = []
    @State private var cur = 1
    @State private var tab = ""
    @State private var lower = false

    private var tabs: [String] {
        (it.isSeries ? ["FOLGEN"] : []) + ["EMPFEHLUNGEN"] + (!it.isSeries && store.web.trailers[it.id] != nil ? ["EXTRAS"] : []) + ["DETAILS"]
    }

    var body: some View {
        let sel = tab.isEmpty ? tabs[0] : tab
        ZStack(alignment: .topLeading) {
            Backdrop5TV(it: it, dim: lower).ignoresSafeArea()
            ScrollViewReader { sp in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        head.id("kopf")
                        tabBar(sel).id("tabs")
                        Group {
                            switch sel {
                            case "FOLGEN": episodes
                            case "EXTRAS": extras
                            case "DETAILS": details
                            default: recs
                            }
                        }
                        Color.clear.frame(height: 400)
                    }
                }
                .onChange(of: focus) { f in
                    guard let f else { return }
                    lastF = f
                    if f.hasPrefix("tab.") { tab = String(f.dropFirst(4)) }
                    let low = !f.hasPrefix("btn.")
                    if low != lower {
                        lower = low
                        withAnimation(.easeInOut(duration: 0.35)) { sp.scrollTo(low ? "tabs" : "kopf", anchor: .top) }
                    }
                }
            }
        }
        .background(TV5.bg.ignoresSafeArea())
        .onExitCommand(perform: lower ? { focus = "btn.play" } : nil)
        .onChange(of: ret) { _ in focus = lastF ?? "btn.play" }
        .task(id: it.key) {
            if it.isSeries {
                seasons = await store.seasons(it.id)
                if let p = store.last(it), let s = p.season, seasons.contains(where: { $0.n == s }) { cur = s } else { cur = seasons.first?.n ?? 1 }
            }
            try? await Task.sleep(nanoseconds: 120_000_000)
            focus = "btn.play"
        }
    }

    private var head: some View {
        let lp = store.last(it)
        let started = it.soon == 0 && lp != nil && (it.isSeries || (lp!.pct > 0 && lp!.pct < 95)) && lp!.pos > 10
        let trailer = it.isSeries ? nil : store.web.trailers[it.id]
        return VStack(alignment: .leading, spacing: 0) {
            if let t = tag5TV(it) { Tag5TV(t: t == "Neu" ? "Neu hinzugefügt" : t).padding(.bottom, 16) }
            LogoOrTitle(it: it, size: 64 / FF.scale, align: .bottomLeading).frame(width: 680, height: 230, alignment: .bottomLeading)
            Meta5TV(it: it).padding(.top, 28)
            if started, let lp {
                HStack(spacing: 16) {
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.25))
                        GeometryReader { g in Capsule().fill(TV5.accent).frame(width: g.size.width * CGFloat(max(2, min(100, lp.pct))) / 100) }
                    }.frame(width: 360, height: 6)
                    if it.isSeries, let s = lp.season { Text("S\(s):F\(lp.episode ?? 1)").font(.tv(21, .semibold)).foregroundColor(TV5.text2) }
                }.padding(.top, 22)
            }
            if !it.desc.isEmpty {
                Text(it.desc).font(.tv(25)).foregroundColor(Color(hex: 0xD9DCE1)).lineSpacing(4).lineLimit(3)
                    .frame(maxWidth: 980, alignment: .leading).padding(.top, 20)
            }
            HStack(alignment: .top, spacing: 26) {
                Button { router.playItem(it) } label: {
                    Label(it.soon == 1 ? "BALD VERFÜGBAR" : started ? "WEITER" : "ABSPIELEN", systemImage: it.soon == 1 ? "clock" : "play.fill")
                }
                .buttonStyle(Pill5TV(primary: true)).focused($focus, equals: "btn.play").disabled(it.soon == 1)
                if started {
                    Button { router.playFromStart(it) } label: { Image(systemName: "backward.end.fill") }
                        .buttonStyle(Round5TV(label: "Neustart")).focused($focus, equals: "btn.restart")
                }
                if let t = trailer {
                    Button { router.trailer(it, t) } label: { Image(systemName: "film.fill") }
                        .buttonStyle(Round5TV(label: "Trailer")).focused($focus, equals: "btn.trailer")
                }
                Button { Task { _ = await store.toggleWatchlist(it) } } label: { Image(systemName: store.inList(it) ? "checkmark" : "plus") }
                    .buttonStyle(Round5TV(label: "Meine Liste")).focused($focus, equals: "btn.list")
            }
            .padding(.top, 36)
            .focusSection()
        }
        .padding(.horizontal, TV5.side).padding(.bottom, 40)
        .frame(height: 960, alignment: .bottomLeading)
    }

    private func tabBar(_ sel: String) -> some View {
        HStack(spacing: 18) {
            ForEach(tabs, id: \.self) { t in
                Button { tab = t } label: { Text(t) }
                    .buttonStyle(Tab5TV(selected: sel == t)).focused($focus, equals: "tab." + t)
            }
        }
        .padding(.horizontal, TV5.side - 26).padding(.top, 20)
        .focusSection()
        .defaultFocus($focus, "tab." + sel, priority: .userInitiated)
    }

    @ViewBuilder private var episodes: some View {
        if let se = seasons.first(where: { $0.n == cur }) ?? seasons.first {
            VStack(alignment: .leading, spacing: 0) {
                if seasons.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(seasons) { s in
                                Button { cur = s.n } label: { Text("Staffel \(s.n)") }
                                    .buttonStyle(Tab5TV(selected: s.n == cur)).focused($focus, equals: "season.\(s.n)")
                            }
                        }.padding(.horizontal, TV5.side - 26).padding(.vertical, 10)
                    }
                    .focusSection()
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 30) {
                        ForEach(se.episodes) { e in episodeCard(se.n, e) }
                    }.padding(.horizontal, TV5.side).padding(.vertical, 30)
                }
                .focusSection()
            }
            .padding(.top, 10)
        } else {
            ProgressView().padding(TV5.side)
        }
    }

    private func episodeCard(_ sn: Int, _ e: WebEpisode) -> some View {
        let fk = "ep.\(sn).\(e.n)"
        let f = focus == fk
        let ep = store.progress.values.first { $0.seriesId == it.id && $0.season == sn && $0.episode == e.n }
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                if e.ok { router.playEpisode(it.id, sn, e.n, start: (ep != nil && ep!.pct < 95) ? ep!.pos : 0) }
            } label: {
                ZStack(alignment: .bottomLeading) {
                    TV5.card
                    Img(url: e.thumb, fallback: it.card)
                    if !e.ok {
                        Text("Bald").font(.tv(18, .bold)).foregroundColor(.black).padding(.horizontal, 10).padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 5).fill(Color.white)).padding(12)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    }
                    if let p = ep {
                        ZStack(alignment: .leading) {
                            Color.white.opacity(0.3)
                            GeometryReader { g in TV5.accent.frame(width: g.size.width * CGFloat(min(100, max(3, p.pct))) / 100) }
                        }.frame(height: 6)
                    }
                }.frame(width: 440, height: 248)
            }
            .buttonStyle(Lift5(radius: 10))
            .focused($focus, equals: fk)
            Text("\(e.n). " + (e.title.isEmpty ? "Folge \(e.n)" : e.title)).font(.tv(23, .semibold)).foregroundColor(f ? .white : Color(hex: 0xE6E6E6)).lineLimit(1)
                .padding(.top, 22)
            HStack(spacing: 8) {
                if e.min > 0 { Text("\(e.min) Min.").font(.tv(19)).foregroundColor(TV5.text2) }
            }.padding(.top, 4)
            if !e.desc.isEmpty { Text(e.desc).font(.tv(19)).foregroundColor(TV5.text2).lineLimit(3).padding(.top, 6) }
        }
        .frame(width: 440)
    }

    private var recs: some View {
        let same = it.col != 0 ? store.web.all.filter { $0.col == it.col && $0 != it } : []
        let sim = store.web.all.filter { x in x != it && x.soon == 0 && !same.contains(x) && x.genres.contains { it.genres.contains($0) } }
            .sorted { a, b in
                let ca = Double(a.genres.filter { it.genres.contains($0) }.count) * 10 + a.rating
                let cb = Double(b.genres.filter { it.genres.contains($0) }.count) * 10 + b.rating
                return ca > cb
            }
        let all = Array((same + sim).prefix(30))
        return ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 30) {
                ForEach(all, id: \.key) { x in
                    Button { router.open(x) } label: { Poster5TV(it: x) }
                        .buttonStyle(Lift5()).focused($focus, equals: "rec|" + x.key)
                        .contextMenu { Menu4Items(it: x) }
                }
            }.padding(.horizontal, TV5.side).padding(.vertical, 34)
        }
        .focusSection()
    }

    private var extras: some View {
        HStack {
            if let t = store.web.trailers[it.id] {
                VStack(alignment: .leading, spacing: 16) {
                    Button { router.trailer(it, t) } label: {
                        ZStack {
                            TV5.card
                            Img(url: it.hero.isEmpty ? it.card : it.hero, fallback: it.card)
                            Image(systemName: "play.fill").font(.system(size: 44)).foregroundColor(.white).shadow(radius: 8)
                        }.frame(width: 440, height: 248)
                    }
                    .buttonStyle(Lift5(radius: 10)).focused($focus, equals: "extra.trailer")
                    Text("Trailer").font(.tv(23, .semibold)).foregroundColor(.white).padding(.top, 10)
                }
            }
            Spacer()
        }
        .padding(.horizontal, TV5.side).padding(.vertical, 34)
        .focusSection()
    }

    private var details: some View {
        HStack(alignment: .top, spacing: 80) {
            VStack(alignment: .leading, spacing: 18) {
                Text(it.title).font(.tv(32, .bold)).foregroundColor(.white)
                Text(it.desc).font(.tv(23)).foregroundColor(Color(hex: 0xD9DCE1)).lineSpacing(5).frame(maxWidth: 900, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 18) {
                info("Erscheinungsjahr", it.endYear.isEmpty || it.endYear == it.year ? it.year : "\(it.year)–\(it.endYear)")
                info(it.isSeries ? "Staffeln" : "Dauer", it.isSeries ? seasonsText(it.seasons) : mfmt(it.min))
                info("Genre", it.genres.joined(separator: ", "))
                if !it.fsk.isEmpty { info("Altersfreigabe", "FSK \(it.fsk)") }
                if !it.cast.isEmpty { info("Darsteller", it.cast.prefix(6).joined(separator: ", ")) }
            }
        }
        .padding(.horizontal, TV5.side).padding(.vertical, 40)
        // Fokus-Anker, damit man mit der Fernbedienung in den Reiter kommt und wieder heraus
        .focusable()
        .focused($focus, equals: "details")
    }

    private func info(_ k: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(k).font(.tv(19, .semibold)).foregroundColor(TV5.text2)
            Text(v.isEmpty ? "–" : v).font(.tv(23)).foregroundColor(.white).frame(maxWidth: 620, alignment: .leading)
        }
    }
}
#endif
