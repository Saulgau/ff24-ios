#if os(tvOS)
// FF24 Neu für Apple TV (2026-12-21, Owner): neue Oberfläche wie filmfrei24.com/neu/ (Nuvio-Look) nativ nachgebaut,
// weil tvOS keine Webseiten anzeigen kann. Reihen kommen aus demselben Addon wie /neu/ (filmfrei24.com/addon),
// Daten/Player/Konto aus dem gemeinsamen Code (Store, PlayerView). Größen in Fernseh-Punkten (1920 × 1080).
import SwiftUI
import AVKit

private struct NeuFocusTickKey: EnvironmentKey { static let defaultValue = 0 }
extension EnvironmentValues {
    /// Zählt hoch, wenn in der Leiste eine Seite gewählt wurde → Seite holt sich den Fokus (Leiste geht nach links weg).
    var neuFocusTick: Int { get { self[NeuFocusTickKey.self] } set { self[NeuFocusTickKey.self] = newValue } }
}

enum NeuL {
    static let rail: CGFloat = 110        // Leiste links (zu)
    static let railOpen: CGFloat = 300    // Leiste links (auf)
    static let left: CGFloat = 170        // Inhalt beginnt hier (wie /neu/)
    static let posterW: CGFloat = 180
    static let posterH: CGFloat = 270
    static let wideW: CGFloat = 480       // aufgeklappte Karte 16:9
}

// MARK: - Seiten + Leiste

struct NeuTVRoot: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @FocusState private var railFocus: String?
    @State private var tick = 0

    static let pages: [(id: String, label: String, icon: String)] = [
        ("home", "Startseite", "house"), ("suche", "Suchen", "magnifyingglass"), ("filme", "Filme", "film"),
        ("serien", "Serien", "tv"), ("merkliste", "Merkliste", "tray.full"), // Wünsche gibt es auf dem TV nicht (Owner 21.12.)
       
        ("konto", "Konto", "person"), ("einstellungen", "Einstellungen", "gearshape.fill")
    ]

    var body: some View {
        ZStack(alignment: .leading) {
            page.padding(.leading, NeuL.rail).environment(\.neuFocusTick, tick)
            // Leiste offen (Owner 21.12.): kein Kasten mehr, nur Verlauf von links wie Netflix – Seite bleibt rechts sichtbar
            LinearGradient(stops: [.init(color: .black.opacity(0.94), location: 0), .init(color: .black.opacity(0.8), location: 0.22),
                                   .init(color: .black.opacity(0), location: 0.55)], startPoint: .leading, endPoint: .trailing)
                .ignoresSafeArea().allowsHitTesting(false)
                .opacity(open ? 1 : 0).animation(.easeOut(duration: 0.2), value: open)
            rail
        }
        .background(FF.bg.ignoresSafeArea())
    }

    @ViewBuilder private var page: some View {
        switch router.tab {
        case "filme": NeuHome(page: "filme")
        case "serien": NeuHome(page: "serien")
        case "merkliste": NeuHome(page: "merkliste")
        case "suche": NeuSearch()
        case "einstellungen": NeuSettings()
        case "konto": NeuAccount()
        default: NeuHome(page: "home")
        }
    }

    private var open: Bool { railFocus != nil }
    private var activeId: String { router.tab.isEmpty || !Self.pages.contains { $0.id == router.tab } ? "home" : router.tab }

    private var rail: some View {
        VStack(alignment: .leading, spacing: 8) {
            Spacer()
            ForEach(Self.pages, id: \.id) { p in
                Button { router.switchTab(p.id); tick += 1 } label: {
                    NeuRailItem(icon: p.icon, label: p.label, active: router.tab == p.id || (router.tab.isEmpty && p.id == "home"), open: open)
                }
                .buttonStyle(NeuPlainStyle())
                .focused($railFocus, equals: p.id)
            }
            Spacer()
        }
        .padding(.leading, 30)
        .frame(width: open ? NeuL.railOpen : NeuL.rail, alignment: .leading)
        .frame(maxHeight: .infinity)
        .background(
            LinearGradient(colors: [FF.bg.opacity(open ? 0 : 0.85), FF.bg.opacity(0)], startPoint: .leading, endPoint: .trailing)
                .ignoresSafeArea()
        )
        .focusSection()
        // Owner 21.12.: kommt man wieder in die Leiste, steht der Fokus auf der Seite, auf der man gerade ist
        .onChange(of: railFocus) { [old = railFocus] new in
            if old == nil, let n = new, n != activeId { railFocus = activeId }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: open)
    }
}

struct NeuRailItem: View {
    let icon, label: String
    let active, open: Bool
    @Environment(\.isFocused) private var focused
    var body: some View {
        HStack(spacing: 18) {
            Image(systemName: icon).font(.system(size: 24, weight: .medium)).frame(width: 34)
                .foregroundColor(focused ? .black : (active ? FF.blue : FF.text2))
            if open { Text(label).font(.tv(24, active ? .semibold : .medium)).foregroundColor(focused ? .black : (active ? .white : FF.text2))
                .lineLimit(1).fixedSize()
                .transition(.move(edge: .leading).combined(with: .opacity)) }
        }
        .animation(.easeInOut(duration: 0.25), value: open)
        .padding(.horizontal, open ? 22 : 10).frame(height: 60)
        .background(Capsule().fill(focused ? Color.white : .clear))
        .scaleEffect(focused ? 1.04 : 1, anchor: .leading).animation(.easeOut(duration: 0.12), value: focused)
    }
}

/// Knopf ohne System-Fokuseffekt (der Look kommt aus den Views selbst).
struct NeuPlainStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.85 : 1) }
}

// MARK: - Reihen aus dem Addon (gleiche Kataloge wie /neu/)

struct NeuRowData: Identifiable { let id: String; let title: String; let items: [Item]; var top10 = false }

enum NeuAddon {
    static let base = "https://filmfrei24.com/addon"
    static let home: [(String, String)] = [("movie", "ff24-top10"), ("movie", "ff24-filme-neu"), ("series", "ff24-serien-neu"), ("movie", "ff24-filme-top"),
        ("movie", "ff24-hg-action"), ("movie", "ff24-hg-abenteuer"), ("movie", "ff24-hg-komodie"), ("movie", "ff24-hg-thriller"), ("movie", "ff24-hg-drama"),
        ("movie", "ff24-hg-science-fiction"), ("movie", "ff24-hg-familie"), ("movie", "ff24-hg-horror"), ("series", "ff24-serien-beliebt")]
    static func catalogs(_ page: String, manifest: [J]) -> [(String, String, String)] {
        let pick: (J) -> Bool = { c in
            let id = c.s("id")
            switch page {
            case "filme": return id == "ff24-filme-neu2" || id == "ff24-filme-beliebt" || id.hasPrefix("ff24-fg-")
            case "serien": return id == "ff24-serien-neu2" || id == "ff24-serien-beliebt2" || id.hasPrefix("ff24-sg-")
            default: return home.contains { $0.1 == id }
            }
        }
        return manifest.filter(pick).map { ($0.s("type"), $0.s("id"), $0.s("name")) }
    }
    @MainActor static func heroes(_ page: String, store: Store) async -> [Item] {
        let type = page == "filme" ? "movie" : page == "serien" ? "series" : "mixed"
        let ids = await API.getObj(base + "/catalog/\(type)/ff24-hero.json").a("metas").map { $0.s("id") }
        let by = store.web.by
        return ids.compactMap { id -> Item? in
            if id.hasPrefix("ff24f:") { return by["f:" + id.dropFirst(6)] }
            if id.hasPrefix("ff24s:") { return by["s:" + id.dropFirst(6)] }
            return nil
        }.filter { $0.soon == 0 }
    }
    @MainActor static func load(_ page: String, store: Store) async -> [NeuRowData] {
        let man = await API.getObj(base + "/manifest.json").a("catalogs")
        let cats = catalogs(page, manifest: man)
        var idLists = [[String]](repeating: [], count: cats.count)
        await withTaskGroup(of: (Int, [String]).self) { g in
            for (i, c) in cats.enumerated() {
                g.addTask {
                    let o = await API.getObj(base + "/catalog/\(c.0)/\(c.1).json")
                    return (i, o.a("metas").map { $0.s("id") })
                }
            }
            for await (i, ids) in g { idLists[i] = ids }
        }
        let by = store.web.by
        return cats.indices.compactMap { i -> NeuRowData? in
            let items = idLists[i].compactMap { id -> Item? in
                if id.hasPrefix("ff24f:") { return by["f:" + id.dropFirst(6)] }
                if id.hasPrefix("ff24s:") { return by["s:" + id.dropFirst(6)] }
                return nil
            }
            return items.isEmpty ? nil : NeuRowData(id: cats[i].1, title: cats[i].2, items: items, top10: cats[i].1 == "ff24-top10")
        }
    }
}

// MARK: - Startseite / Filme / Serien / Merkliste

struct NeuHome: View {
    let page: String
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var rows: [NeuRowData] = []
    @State private var hero: Item?
    @State private var heroes: [Item] = []
    @State private var heroIdx = 0
    @FocusState private var focus: String?
    @Environment(\.neuFocusTick) private var tick

    var body: some View {
        ZStack(alignment: .topLeading) {
            TVBackdrop(item: hero, trailer: nil)
            ScrollViewReader { sv in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    NeuHeroInfo(item: hero, focus: $focus, play: { router.playItem($0) }, details: { router.open($0) }).frame(height: 590, alignment: .bottomLeading).padding(.leading, NeuL.left - NeuL.rail).id("neuTop")
                    LazyVStack(alignment: .leading, spacing: 46) {
                        ForEach(allRows) { r in
                            NeuRow(row: r, focus: $focus, onFocus: { _ in }, open: { it in
                                r.id == "cont" ? router.playItem(it) : router.open(it)
                            })
                        }
                    }
                    .padding(.top, 20).padding(.bottom, 120)
                }
            }
            // Owner 21.12.: zurück in der ersten Reihe (Weiterschauen) → ganz nach oben, Logo + Text wieder komplett sichtbar
            .onChange(of: focus.map { f in f.hasPrefix("hero|") || (allRows.first.map { f.hasPrefix($0.id + "|") } ?? false) } ?? false) { first in
                if first { withAnimation(.easeInOut(duration: 0.35)) { sv.scrollTo("neuTop", anchor: .top) } }
            }
            }
            if allRows.isEmpty && store.web.isEmpty { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .ignoresSafeArea()
        .defaultFocus($focus, allRows.first.flatMap { r in r.items.first.map { r.id + "|" + $0.key } })
        .task(id: heroes.count) {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 9_000_000_000)
                // steht der Fokus auf den Hero-Knöpfen, bleibt der Titel stehen
                guard !Task.isCancelled, heroes.count > 1, atTop, focus?.hasPrefix("hero|") != true else { continue }
                heroIdx = (heroIdx + 1) % heroes.count; hero = heroes[heroIdx]
            }
        }
        .onChange(of: tick) { _ in
            if let r = allRows.first, let it = r.items.first { focus = r.id + "|" + it.key }
        }
        .task(id: page + (store.web.isEmpty ? "0" : "1")) {
            guard !store.web.isEmpty else { return }
            if page == "merkliste" { rows = []; heroes = store.wlItems.shuffled(); hero = heroes.first; return }
            let r = await NeuAddon.load(page, store: store)
            rows = r
            // Owner 21.12.: oben zufällige Titel (wie /neu/, Katalog ff24-hero), nie der fokussierte Titel, kein Trailer
            heroes = await NeuAddon.heroes(page, store: store)
            if heroes.isEmpty { heroes = Array((r.first?.items ?? []).prefix(10)) }
            heroIdx = 0; hero = heroes.first
            // Start mit Fokus auf der ersten Karte (nicht in der Leiste), wie /neu/
            if focus == nil, let first = allRows.first, let it = first.items.first {
                try? await Task.sleep(nanoseconds: 300_000_000)
                focus = first.id + "|" + it.key
            }
        }
    }

    private var allRows: [NeuRowData] {
        var r: [NeuRowData] = []
        if page == "merkliste" {
            let wl = store.wlItems
            if !wl.isEmpty { r.append(NeuRowData(id: "wl", title: "Merkliste", items: wl)) }
            return r
        }
        if page == "home" {
            let cont = store.contItems.prefix(20).map { $0.0 }
            if !cont.isEmpty { r.append(NeuRowData(id: "cont", title: "Weiterschauen", items: Array(cont))) }
        }
        return r + rows
    }

    /// Oben ganz sichtbar (Fokus in der ersten Reihe) → nur dann wechselt das Hero-Bild, sonst bleibt es stehen
    private var atTop: Bool {
        guard let f = focus, let r = allRows.first else { return true }
        return f.hasPrefix(r.id + "|")
    }
}

struct NeuHeroInfo: View {
    let item: Item?
    var focus: FocusState<String?>.Binding
    let play: (Item) -> Void
    let details: (Item) -> Void
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            text
            // Owner 21.12.: oben auswählbar – Abspielen + Details wie im Web
            if let it = item {
                HStack(spacing: 16) {
                    Button { play(it) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "play.fill").font(.system(size: 22))
                            Text(store.playLabel(it)).font(.tv(24, .medium))
                        }
                        .foregroundColor(.black).padding(.horizontal, 32).frame(height: 62)
                        .background(Capsule().fill(Color.white))
                    }
                    .buttonStyle(NeuPillStyle()).focused(focus, equals: "hero|play")
                    Button { details(it) } label: { NeuHeroDetailsLabel() }
                        .buttonStyle(NeuPillStyle()).focused(focus, equals: "hero|info")
                }
                .padding(.vertical, 8)
                .focusSection()
            }
        }
    }

    // Owner 21.12.: Text geht genauso weich weg, wie er kommt (Überblendung statt hartem Wechsel)
    private var text: some View {
        ZStack(alignment: .bottomLeading) {
            if let it = item {
                VStack(alignment: .leading, spacing: 18) {
                    NeuLogo(item: it, maxW: 520, maxH: 150, size: 64)
                    Text(neuMeta(it)).font(.tv(26)).foregroundColor(FF.text2).lineLimit(1)
                    if !it.desc.isEmpty {
                        Text(it.desc).font(.tv(26)).foregroundColor(.white.opacity(0.92)).lineLimit(4).frame(maxWidth: 760, alignment: .leading)
                    }
                }
                .id(it.key)
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: item?.key)
    }
}

struct NeuHeroDetailsLabel: View {
    @Environment(\.isFocused) private var focused
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "info.circle").font(.system(size: 22))
            Text("Details").font(.tv(24, .medium))
        }
        .foregroundColor(focused ? .black : .white).padding(.horizontal, 32).frame(height: 62)
        .background(Capsule().fill(focused ? Color.white : FF.surface.opacity(0.85)))
    }
}

func neuMeta(_ it: Item) -> String {
    var p: [String] = [it.isSeries ? "Serie" : "Film"]
    if let g = it.genres.first { p[0] += " • " + g }
    if !it.isSeries && it.min > 0 { p.append(it.min >= 60 ? "\(it.min / 60)h \(it.min % 60)m" : "\(it.min)m") }
    if !it.year.isEmpty { p.append(it.isSeries && !it.endYear.isEmpty && it.endYear != it.year ? "\(it.year)–\(it.endYear)" : it.year) }
    if it.rating > 0 { p.append("★ " + String(format: "%.1f", it.rating)) }
    return p.joined(separator: "  •  ")
}

struct NeuRow: View {
    let row: NeuRowData
    var focus: FocusState<String?>.Binding
    let onFocus: (Item) -> Void
    let open: (Item) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(row.title).font(.tv(30, .medium)).foregroundColor(.white).padding(.leading, NeuL.left - NeuL.rail)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 22) {
                    ForEach(Array(row.items.enumerated()), id: \.element.key) { i, it in
                        Group {
                            if row.id == "cont" { NeuContCard(item: it) { open(it) } }
                            else { NeuCard(item: it, rank: row.top10 ? i + 1 : nil) { open(it) } }
                        }
                            .focused(focus, equals: row.id + "|" + it.key)
                            .onChange(of: focus.wrappedValue == row.id + "|" + it.key) { f in if f { onFocus(it) } }
                    }
                }
                .padding(.leading, NeuL.left - NeuL.rail).padding(.trailing, 80).padding(.vertical, 14)
            }
            .focusSection()
        }
    }
}

/// Weiterschauen (Owner 21.12.): immer 16:9 mit Bild, Logo, Fortschritt und Restzeit, nie Trailer.
struct NeuContCard: View {
    let item: Item
    let action: () -> Void
    @EnvironmentObject var store: Store
    var body: some View { Button(action: action) { NeuContFace(item: item, p: store.last(item)) }.buttonStyle(NeuPlainStyle()) }
}

struct NeuContFace: View {
    let item: Item
    let p: WatchProgress?
    @Environment(\.isFocused) private var focused
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Img(url: item.card.isEmpty ? item.hero : item.card, fallback: item.poster)
            LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 10) {
                NeuLogo(item: item, maxW: 200, maxH: 60, size: 24)
                if !info.isEmpty { Text(info).font(.tv(19, .medium)).foregroundColor(.white.opacity(0.9)).lineLimit(1) }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.3))
                        Capsule().fill(FF.blue).frame(width: g.size.width * min(1, max(0.03, Double(p?.pct ?? 0) / 100)))
                    }
                }.frame(height: 5)
            }
            .padding(16)
        }
        .frame(width: 400, height: 225)
        .background(FF.skel)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(FF.blue, lineWidth: focused ? 4 : 0).padding(-7))
    }
    private var info: String {
        var parts: [String] = []
        if item.isSeries, let s = p?.season { parts.append("S\(s) F\(p?.episode ?? 1)") }
        if let p, p.dur > 0 {
            let m = max(1, Int((p.dur - p.pos) / 60))
            parts.append("noch " + (m >= 60 ? "\(m / 60) Std. \(m % 60) Min." : "\(m) Min."))
        }
        return parts.joined(separator: " • ")
    }
}

/// Hochformat-Poster; mit Fokus klappt die Karte nach kurzer Zeit zum 16:9-Bild mit Logo auf (wie /neu/).
struct NeuCard: View {
    let item: Item
    var rank: Int? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) { NeuCardFace(item: item, rank: rank, pct: 0) }
            .buttonStyle(NeuPlainStyle())
    }
}

struct NeuCardFace: View {
    let item: Item
    let rank: Int?
    let pct: Double
    @Environment(\.isFocused) private var focused
    @EnvironmentObject var store: Store
    @State private var wide = false
    @State private var player: AVPlayer?
    @State private var showVideo = false
    @AppStorage("ff24.trailerAuto") private var auto = true
    @AppStorage("ff24.trailerSound") private var sound = true
    @EnvironmentObject var router: Router   // 2026-12-23: Trailer nie hinter dem Player weiterlaufen lassen

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if wide {
                Img(url: item.card.isEmpty ? item.hero : item.card, fallback: item.poster)
                if showVideo, let p = player { TVVideoLayer(player: p).transition(.opacity) }
                LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
                NeuLogo(item: item, maxW: 220, maxH: 70, size: 26).padding(16)
            } else {
                Img(url: item.poster, fallback: item.card)
            }
            if item.soon > 0 { Text("BALD").font(.tv(18, .bold)).padding(.horizontal, 10).padding(.vertical, 4).background(FF.soon).cornerRadius(6).padding(12).frame(maxHeight: .infinity, alignment: .top) }
            if pct > 0 { GeometryReader { g in Rectangle().fill(FF.blue).frame(width: g.size.width * min(1, pct / 100), height: 6) }.frame(height: 6) }
        }
        .frame(width: wide ? NeuL.wideW : NeuL.posterW, height: NeuL.posterH)
        .background(FF.skel)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(FF.blue, lineWidth: focused ? 4 : 0).padding(-7))
        .animation(.easeOut(duration: 0.25), value: wide)
        .animation(.easeOut(duration: 0.3), value: showVideo)
        .task(id: focused) {
            stopTrailer()
            guard focused else { wide = false; return }
            try? await Task.sleep(nanoseconds: 2_000_000_000)   // wie /neu/: nach 2 s aufklappen
            guard !Task.isCancelled, focused else { return }
            wide = true
            // Trailer läuft in der kleinen aufgeklappten Karte (nicht im großen Bild oben)
            guard auto, !item.isSeries, let t = store.web.trailers[item.id], let u = URL(string: t) else { return }
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled, focused, router.play == nil else { return }
            let p = AVPlayer(url: u); p.isMuted = !sound; player = p; p.play()
            for _ in 0..<30 {
                try? await Task.sleep(nanoseconds: 250_000_000)
                if Task.isCancelled { stopTrailer(); return }
                if p.currentTime().seconds > 0.3 { showVideo = true; break }
            }
        }
        .onDisappear { stopTrailer() }
        .onChange(of: router.play == nil) { free in if !free { stopTrailer() } }
    }

    private func stopTrailer() { player?.pause(); player = nil; showVideo = false }
}

// MARK: - Detailseite (Nuvio-Aufbau: Bild voll, Logo + Knöpfe unten links, darunter Staffeln/Folgen + Besetzung)

struct NeuDetail: View {
    let key: String
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var seasons: [WebSeason] = []
    @State private var season = 0
    @FocusState private var focus: String?

    var body: some View {
        if let it = store.web.by[key] {
            ZStack(alignment: .topLeading) {
                ZStack {
                    Img(url: it.hero.isEmpty ? it.card : it.hero, fallback: it.poster)
                    LinearGradient(colors: [FF.bg.opacity(0.92), FF.bg.opacity(0.55), FF.bg.opacity(0.25)], startPoint: .leading, endPoint: .trailing)
                    LinearGradient(colors: [.clear, FF.bg.opacity(0.85)], startPoint: .center, endPoint: .bottom)
                }.ignoresSafeArea()
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        top(it).padding(.top, 60)
                        if it.isSeries { episodes(it).padding(.top, 40) }
                        if !it.cast.isEmpty { cast(it).padding(.top, 44) }
                        Spacer(minLength: 100)
                    }
                    .padding(.horizontal, 80)
                }
            }
            .background(FF.bg.ignoresSafeArea())
            .task(id: key) {
                if it.isSeries {
                    seasons = await store.seasons(it.id)
                    if let ps = store.last(it)?.season, let i = seasons.firstIndex(where: { $0.n == ps }) { season = i }
                }
                focus = "play"
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Aufbau wie /neu/ am PC (Owner-Bild 21.12.): Logo oben links, Knöpfe, Text, Daten – Besetzung direkt darunter.
    @ViewBuilder private func top(_ it: Item) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            NeuLogo(item: it, maxW: 400, maxH: 140, size: 54)
            HStack(spacing: 14) {
                Button { router.playItem(it) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: it.soon > 0 ? "clock" : "play.fill").font(.system(size: 24))
                        Text(store.playLabel(it)).font(.tv(26, .medium))
                    }
                    .foregroundColor(.black).padding(.horizontal, 36).frame(height: 70)
                    .background(Capsule().fill(Color.white))
                }
                .buttonStyle(NeuPillStyle()).focused($focus, equals: "play")
                Button { Task { _ = await store.toggleWatchlist(it) } } label: { NeuRoundIcon(icon: store.inList(it) ? "checkmark" : "plus") }
                    .buttonStyle(NeuPillStyle()).focused($focus, equals: "list")
                if !it.isSeries, let t = store.web.trailers[it.id] {
                    Button { router.trailer(it, t) } label: { NeuRoundIcon(icon: "play.rectangle.fill") }.buttonStyle(NeuPillStyle()).focused($focus, equals: "trailer")
                }
            }
            .focusSection()
            if !it.desc.isEmpty {
                Text(it.desc).font(.tv(24)).foregroundColor(.white.opacity(0.92)).lineSpacing(4).lineLimit(5).frame(maxWidth: 1100, alignment: .leading)
            }
            Text(detailMeta(it)).font(.tv(23)).foregroundColor(FF.text2)
        }
    }

    private func detailMeta(_ it: Item) -> String {
        var p: [String] = [it.genres.prefix(3).joined(separator: " • ")]
        p.append(it.isSeries && !it.endYear.isEmpty && it.endYear != it.year ? "\(it.year)–\(it.endYear)" : it.year)
        if !it.isSeries && it.min > 0 { p.append(it.min >= 60 ? "\(it.min / 60)h \(it.min % 60)m" : "\(it.min)m") }
        if it.rating > 0 { p.append("★ " + String(format: "%.1f", it.rating)) }
        if !it.fsk.isEmpty { p.append("FSK \(it.fsk)") }
        return p.filter { !$0.isEmpty }.joined(separator: "   •   ")
    }

    @ViewBuilder private func episodes(_ it: Item) -> some View {
        VStack(alignment: .leading, spacing: 30) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    ForEach(Array(seasons.enumerated()), id: \.element.n) { i, s in
                        Button { season = i } label: { NeuSeasonPill(label: "Staffel \(s.n)", on: i == season) }
                            .buttonStyle(NeuPillStyle()).focused($focus, equals: "s\(s.n)")
                            .onChange(of: focus == "s\(s.n)") { f in if f { season = i } }
                    }
                }.padding(.vertical, 12)
            }
            .focusSection()
            if season < seasons.count {
                let s = seasons[season]
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 24) {
                        ForEach(s.episodes) { e in
                            Button {
                                guard e.ok else { router.toast = "Diese Folge ist noch nicht verfügbar."; return }
                                let p = store.progress.values.first { $0.seriesId == it.id && $0.season == s.n && $0.episode == e.n }
                                router.playEpisode(it.id, s.n, e.n, start: (p != nil && p!.pct < 95) ? p!.pos : 0)
                            } label: { NeuEpisodeCard(ep: e) }
                            .buttonStyle(NeuPlainStyle())
                        }
                    }.padding(.vertical, 14)
                }
                .focusSection()
            }
        }
    }

    @ViewBuilder private func cast(_ it: Item) -> some View { NeuCastRow(item: it) }
}

/// Besetzung mit Fotos (Owner 21.12.: Bilder fehlten). Fotos/Rollen von filmfrei24.com/api/cast_photos.php (TMDB, Server-Cache),
/// bis dahin bzw. ohne Treffer die Namen aus dem Katalog mit Anfangsbuchstaben.
struct NeuCastRow: View {
    let item: Item
    @State private var people: [(name: String, role: String, img: String)] = []

    var body: some View {
        let list = people.isEmpty ? item.cast.prefix(15).map { (name: $0, role: "", img: "") } : Array(people.prefix(15))
        VStack(alignment: .leading, spacing: 18) {
            Text("Schöpfer und Besetzung").font(.tv(30, .medium)).foregroundColor(.white)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 40) {
                    ForEach(Array(list.enumerated()), id: \.offset) { _, p in
                        // fokussierbar, damit man mit der Fernbedienung in die Reihe kommt und seitlich blättern kann
                        Button {} label: { NeuCastPerson(name: p.name, role: p.role, img: p.img) }.buttonStyle(NeuPlainStyle())
                    }
                }
                .padding(.vertical, 14).padding(.horizontal, 8)
            }
            .focusSection()
        }
        .task(id: item.key) {
            guard let u = URL(string: "https://filmfrei24.com/api/cast_photos.php?k=" + (item.key.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? item.key)),
                  let (d, _) = try? await URLSession.shared.data(from: u),
                  let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                  let a = o["cast"] as? [[String: Any]] else { return }
            people = a.compactMap { x in
                guard let n = x["name"] as? String, !n.isEmpty else { return nil }
                return (n, x["character"] as? String ?? "", x["img"] as? String ?? "")
            }
        }
    }
}

struct NeuCastPerson: View {
    let name, role, img: String
    @Environment(\.isFocused) private var focused
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(FF.surface)
                Text(String(name.prefix(1))).font(.tv(50, .medium)).foregroundColor(.white)
                if !img.isEmpty { Img(url: img).clipShape(Circle()) }
            }
            .frame(width: 150, height: 150)
            .overlay(Circle().stroke(Color.white, lineWidth: focused ? 4 : 0).padding(-6))
            Text(name).font(.tv(22, .medium)).foregroundColor(.white).lineLimit(1).frame(width: 190)
            if !role.isEmpty { Text(role).font(.tv(19)).foregroundColor(FF.text2).lineLimit(1).frame(width: 190) }
        }
        .scaleEffect(focused ? 1.06 : 1).animation(.easeOut(duration: 0.15), value: focused)
    }
}

/// Logo des Titels (links unten ausgerichtet), sonst Titel als Text.
struct NeuLogo: View {
    let item: Item
    let maxW, maxH, size: CGFloat
    @State private var failed = false
    var body: some View {
        Group {
            if item.logo.isEmpty || failed {
                Text(item.title).font(.tv(size, .bold)).foregroundColor(.white).lineLimit(2).shadow(color: .black.opacity(0.8), radius: 6)
            } else {
                AsyncImage(url: URL(string: item.logo)) { ph in
                    switch ph {
                    case .success(let img): img.resizable().aspectRatio(contentMode: .fit)
                    case .failure: Color.clear.onAppear { failed = true }
                    default: Color.clear
                    }
                }
            }
        }
        .frame(maxWidth: maxW, maxHeight: maxH, alignment: .bottomLeading)
        .frame(height: maxH, alignment: .bottomLeading)
    }
}

struct NeuEpisodeCard: View {
    let ep: WebEpisode
    @Environment(\.isFocused) private var focused
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Img(url: ep.thumb)
            LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 8) {
                Text("FOLGE \(ep.n)").font(.tv(20, .medium)).tracking(1.5).foregroundColor(.white)
                    .padding(.horizontal, 12).padding(.vertical, 6).background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.55)))
                Text(ep.title.isEmpty ? "Folge \(ep.n)" : ep.title).font(.tv(30, .medium)).foregroundColor(.white).lineLimit(1)
                if !ep.desc.isEmpty { Text(ep.desc).font(.tv(23)).foregroundColor(.white.opacity(0.9)).lineLimit(3) }
                HStack {
                    if !ep.ok { Text("Noch nicht verfügbar").font(.tv(20)).foregroundColor(FF.soon) }
                    Spacer()
                    Text(ep.date).font(.tv(20)).foregroundColor(.white.opacity(0.75))
                }
            }.padding(24)
        }
        .frame(width: 512, height: 330)
        .background(FF.skel)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white, lineWidth: focused ? 4 : 0).padding(-7))
        .scaleEffect(focused ? 1.03 : 1).animation(.easeOut(duration: 0.15), value: focused)
        .opacity(ep.ok ? 1 : 0.55)
    }
}

struct NeuRoundIcon: View {
    let icon: String
    @Environment(\.isFocused) private var focused
    var body: some View {
        Image(systemName: icon).font(.system(size: 26, weight: .medium)).foregroundColor(focused ? .black : .white)
            .frame(width: 70, height: 70).background(Circle().fill(focused ? Color.white : FF.surface))
    }
}

struct NeuSeasonPill: View {
    let label: String
    let on: Bool
    @Environment(\.isFocused) private var focused
    var body: some View {
        Text(label).font(.tv(24, .medium)).foregroundColor(focused ? .black : (on ? .white : FF.text2))
            .padding(.horizontal, 28).frame(height: 60)
            .background(Capsule().fill(focused ? Color.white : (on ? FF.btn : FF.surface.opacity(0.8))))
    }
}

struct NeuPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { NeuPillBody(configuration: configuration) }
}
struct NeuPillBody: View {
    let configuration: ButtonStyle.Configuration
    @Environment(\.isFocused) private var focused
    var body: some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.96 : (focused ? 1.06 : 1)).animation(.easeOut(duration: 0.15), value: focused)
    }
}
#endif
