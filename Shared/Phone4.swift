#if os(iOS)
import SwiftUI
import AVKit

// 2026-12-24 Owner: iPhone/iPad „genau gleich aufgebaut“ wie die neue Android-Handy-Oberfläche (ui/v4/Phone4.kt):
// Kopf „Start“ + Symbole, Chips Serien/Filme/Kategorien/Kinder, große Titelkarte (Abspielen / + Meine Liste),
// Poster-Reihen, Tab-Leiste unten Start · Clips · Suche · Mein FF24. Clips = senkrechter Trailer-Feed.
// Lange tippen auf jedes Poster = Menü von unten (gleiche Punkte wie am Fernseher).
// Abschaltbar ohne Update: app-config.json "ui.v4": false → bisherige iPhone-Oberfläche.

enum P4 {
    static let bg = Color(hex: 0x090D14)
    static let surface = Color(hex: 0x141D29)
    static let sheet = Color(hex: 0x1D2939)
    static let text2 = Color(hex: 0xBCC9D9)
    static let primary = Color(hex: 0x83E7D1)
    static let dark = Color(hex: 0x071914)
    static let soon = Color(hex: 0xFFD68A)
    static let red = Color(hex: 0xFF919B)
    static let green = Color(hex: 0x46D369)
    static let violet = Color(hex: 0x7C3AED)
    static let rank = Color(hex: 0x2B3442)
}

func metaParts4p(_ it: Item) -> [String] {
    var p: [String] = [it.genres.prefix(2).joined(separator: " & "), it.year, it.isSeries ? seasonsText(it.seasons) : mfmt(it.min)]
    if !it.fsk.isEmpty { p.append("FSK " + it.fsk) }
    if !it.isSeries && !it.quality.isEmpty { p.append(it.quality.lowercased().contains("sd") ? "SD" : "HD") }
    return p.filter { !$0.isEmpty }
}

// MARK: - Hülle mit Tab-Leiste

struct PhoneRoot4: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch router.tab {
                case "clips": Clips4()
                case "suche": PhoneSearch4()
                case "mein": My4()
                case "filme": PhoneHome4(kind: "filme")
                case "serien": PhoneHome4(kind: "serien")
                case "wuensche": WishesView()
                case "kinder": KidsView()
                case "konto": AccountView()
                case "nachrichten": MessagesView()
                case "downloads": DownloadsView()
                default: PhoneHome4(kind: "home")
                }
            }
            if router.path.isEmpty && router.tab != "clips" { TabBar4() }
        }
        .background(P4.bg.ignoresSafeArea())
    }
}

struct TabBar4: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @ObservedObject private var kids = Kids.shared
    var body: some View {
        // Owner 2026-12-24: richtige Leiste (nicht durchsichtig über dem Inhalt), Start · Suche · Wünsche · Mein FF24, keine Clips
        let active = ["suche", "wuensche", "mein"].contains(router.tab) ? router.tab : (["konto", "nachrichten", "downloads", "kinder"].contains(router.tab) ? "mein" : "home")
        VStack(spacing: 0) {
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5)
            HStack(spacing: 0) {
                tab("home", "house.fill", "Start", active)
                tab("suche", "magnifyingglass", "Suche", active)
                if !kids.on { tab("wuensche", "star.fill", "Wünsche", active) }
                tab("mein", nil, "Mein FF24", active)
            }
            .padding(.top, 8).padding(.bottom, 2)
        }
        .background(P4.bg.opacity(0.94).background(.ultraThinMaterial).ignoresSafeArea(edges: .bottom))
    }
    private func tab(_ r: String, _ ic: String?, _ label: String, _ active: String) -> some View {
        let on = r == active
        return Button { router.switchTab(r) } label: {
            VStack(spacing: 4) {
                ZStack {
                    if let ic { Image(systemName: ic).font(.system(size: 21, weight: on ? .semibold : .regular)).foregroundColor(on ? P4.primary : P4.text2) }
                    else { Avatar(user: store.user, size: 26).overlay(Circle().stroke(on ? P4.primary : .clear, lineWidth: 2)) }
                }.frame(height: 28)
                Text(label).font(.inter(11, on ? .bold : .medium)).foregroundColor(on ? .white : P4.text2)
            }.frame(maxWidth: .infinity).contentShape(Rectangle())
        }.buttonStyle(PressStyle())
    }
}

// MARK: - Startseite / Filme / Serien

struct PhoneHome4: View {
    var kind = "home"
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @ObservedObject private var kids = Kids.shared
    @State private var hero: Item?
    @State private var menu: Menu4Req?
    @State private var genres = false

    private var list: [Item] { kind == "filme" ? store.web.films : kind == "serien" ? store.web.series : store.web.all }
    private var title: String { kind == "filme" ? "Filme" : kind == "serien" ? "Serien" : "Start" }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 0) {
                head
                if store.web.isEmpty {
                    ProgressView().tint(.white).frame(maxWidth: .infinity).padding(80)
                } else {
                    if let h = hero { HeroCard4P(h: h) { menu = Menu4Req(it: h, cont: false) } }
                    if kind == "home" && !store.contItems.isEmpty { contRow }
                    if kind == "home" && !store.wlItems.isEmpty { PosterRow4P(title: "Meine Liste", items: Array(store.wlItems.prefix(30))) { menu = Menu4Req(it: $0, cont: false) } }
                    ForEach(rows(), id: \.id) { r in
                        PosterRow4P(title: r.title, items: r.items, top10: r.id == "top") { menu = Menu4Req(it: $0, cont: false) }
                    }
                }
                Color.clear.frame(height: 120)
            }
        }
        .background(LinearGradient(stops: [.init(color: P4.surface, location: 0), .init(color: P4.bg, location: 0.25)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .onAppear { if hero == nil { hero = heroPick(list, 1).first } }
        .onChange(of: store.web.all.count) { _ in if hero == nil { hero = heroPick(list, 1).first } }
        .sheet(item: $menu) { m in PhoneMenu4(it: m.it, cont: m.cont).presentationDetents([.medium, .large]) }
        .sheet(isPresented: $genres) { GenreSheet4(list: list, kind: kind).presentationDetents([.large]) }
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                BrandMark(size: 30)
                Text(title).font(.inter(26, .heavy)).foregroundColor(.white)
                if kids.on { KidsTag(size: 12) }
                Spacer()
                if !kids.on { headIcon("arrow.down.to.line") { router.switchTab("downloads") } }
                ZStack(alignment: .topTrailing) {
                    headIcon("bell") { router.switchTab("nachrichten") }
                    if store.unread > 0 { Circle().fill(P4.red).frame(width: 9, height: 9).padding(8) }
                }
            }.padding(.horizontal, 16).frame(height: 48)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if kind != "home" { Chip4P(label: "✕", on: true) { router.switchTab("home") } }
                    if kind != "filme" { Chip4P(label: "Serien", on: kind == "serien") { router.switchTab("serien") } }
                    if kind != "serien" { Chip4P(label: "Filme", on: kind == "filme") { router.switchTab("filme") } }
                    Chip4P(label: "Kategorien  ▾", on: false) { genres = true }
                    // 2026-12-26 Owner/Ticket: komplette Listen (A–Z, mit Sortierung) wieder direkt erreichbar
                    if kind != "serien" { Chip4P(label: "Alle Filme", on: false) { router.list("filme", s: "az") } }
                    if kind != "filme" { Chip4P(label: "Alle Serien", on: false) { router.list("serien", s: "az") } }
                    Chip4P(label: kids.on ? "Kinder-Modus beenden" : "Kinder-Modus", on: false, kidsChip: true) { router.switchTab("kinder") }
                }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 14)
            }
        }.padding(.top, 8)
    }

    private func headIcon(_ ic: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Image(systemName: ic).font(.system(size: 20, weight: .medium)).foregroundColor(.white).frame(width: 44, height: 44) }.buttonStyle(PressStyle())
    }

    private var contRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Weiterschauen").font(.inter(18, .bold)).foregroundColor(.white).padding(.leading, 16).padding(.top, 22).padding(.bottom, 10)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(Array(store.contItems.prefix(20)), id: \.0.key) { pair in ContCard4(it: pair.0, p: pair.1) { menu = Menu4Req(it: pair.0, cont: true) } }
                }.padding(.horizontal, 16)
            }
        }
    }

    private struct R4 { let id: String; let title: String; let items: [Item] }
    private func rows() -> [R4] {
        let byAdded: (Item, Item) -> Bool = { $0.added > $1.added }
        let score: (Item) -> Double = { $0.rating * log10(10 + Double($0.votes)) }
        var r: [R4] = []
        if kind == "home" && !store.web.top.isEmpty { r.append(R4(id: "top", title: "Die Top 10 in Deutschland", items: store.web.top)) }
        let soonL = list.filter { $0.soon == 1 }.sorted(by: byAdded)
        if !soonL.isEmpty { r.append(R4(id: "bald", title: "Bald verfügbar", items: Array(soonL.prefix(30)))) }
        if kind != "serien" { r.append(R4(id: "neu-f", title: "Neu bei FilmFrei24", items: Array(store.web.films.sorted(by: byAdded).prefix(30)))) }
        if kind != "filme" { r.append(R4(id: "neu-s", title: "Neue Folgen", items: Array(store.web.series.sorted(by: byAdded).prefix(30)))) }
        if kind != "serien" { r.append(R4(id: "best", title: "Am besten bewertet", items: Array(store.web.films.filter { $0.votes > 800 }.sorted { $0.rating > $1.rating }.prefix(30)))) }
        var count: [String: Int] = [:]
        for it in list { for g in it.genres { count[g, default: 0] += 1 } }
        for (g, _) in count.filter({ $0.value >= 8 }).sorted(by: { $0.value > $1.value }).prefix(kind == "home" ? 8 : 14) {
            r.append(R4(id: "g-" + g, title: g, items: Array(list.filter { $0.genres.contains(g) }.sorted { score($0) > score($1) }.prefix(30))))
        }
        if kind == "home" { r.append(R4(id: "serien", title: "Serien", items: Array(store.web.series.sorted { score($0) > score($1) }.prefix(40)))) }
        return r.filter { !$0.items.isEmpty }
    }
}

struct Menu4Req: Identifiable { let it: Item; let cont: Bool; var id: String { it.key + (cont ? "|c" : "") } }

struct Chip4P: View {
    let label: String
    let on: Bool
    var kidsChip = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(label).font(.inter(14, .semibold)).foregroundColor(on ? P4.dark : (kidsChip ? P4.soon : .white)).lineLimit(1)
                .padding(.horizontal, 15).padding(.vertical, 8)
                .background(Capsule().fill(on ? Color.white : Color.white.opacity(0.1)))
                .overlay(Capsule().stroke(Color.white.opacity(on ? 0 : 0.22), lineWidth: 1))
        }.buttonStyle(PressStyle())
    }
}

struct HeroCard4P: View {
    let h: Item
    let onLong: () -> Void
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    var body: some View {
        ZStack(alignment: .bottom) {
            P4.surface
            Img(url: h.hero.isEmpty ? h.card : h.hero, fallback: h.poster)
            LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: .black.opacity(0.92), location: 1)], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 0) {
                LogoOrTitle(it: h, size: 28, align: .bottom).frame(maxWidth: 260, maxHeight: 80)
                Text(h.genres.prefix(3).joined(separator: "  •  ")).font(.inter(13, .medium)).foregroundColor(P4.text2).lineLimit(1).padding(.top, 8)
                if store.web.isTop(h) { Text("Nr. \(store.web.rank(h) + 1) in Deutschland").font(.inter(13, .bold)).foregroundColor(P4.green).padding(.top, 4) }
                HStack(spacing: 10) {
                    PBtn4(label: store.playLabel(h), icon: "play.fill", white: true) { router.playItem(h) }
                    PBtn4(label: store.inList(h) ? "Gemerkt" : "Meine Liste", icon: store.inList(h) ? "checkmark" : "plus", white: false) {
                        Task { _ = await store.toggleWatchlist(h) }
                    }
                }.padding(.top, 14)
            }.padding(16)
        }
        .aspectRatio(0.78, contentMode: .fit)
        .frame(maxWidth: 520)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.14), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { router.open(h) }
        .onLongPressGesture { onLong() }
    }
}

struct PBtn4: View {
    let label: String
    let icon: String?
    let white: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).font(.system(size: 17, weight: .semibold)) }
                Text(label).font(.inter(15, .bold)).lineLimit(1)
            }
            .foregroundColor(white ? P4.dark : .white)
            .frame(maxWidth: .infinity).frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 6).fill(white ? Color.white : Color.white.opacity(0.22)))
        }.buttonStyle(PressStyle())
    }
}

struct ContCard4: View {
    let it: Item
    let p: WatchProgress
    let onMenu: () -> Void
    @EnvironmentObject var router: Router
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                P4.surface
                Img(url: it.card.isEmpty ? it.hero : it.card, fallback: it.poster)
                LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: .black.opacity(0.7), location: 1)], startPoint: .top, endPoint: .bottom)
                LogoOrTitle(it: it, size: 12).frame(width: 80, height: 26, alignment: .bottomLeading).padding(.leading, 7).padding(.bottom, 8)
                ZStack { Circle().fill(Color.black.opacity(0.55)); Circle().stroke(Color.white, lineWidth: 1.5); Image(systemName: "play.fill").font(.system(size: 15)).foregroundColor(.white) }
                    .frame(width: 38, height: 38).frame(maxWidth: .infinity, maxHeight: .infinity)
                ZStack(alignment: .leading) {
                    Color.white.opacity(0.3)
                    GeometryReader { g in P4.primary.frame(width: g.size.width * CGFloat(min(100, max(3, p.pct))) / 100) }
                }.frame(height: 3)
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            .contentShape(Rectangle())
            .onTapGesture { router.playItem(it) }
            HStack(spacing: 2) {
                Text(it.isSeries && p.season != nil ? "S\(p.season!):F\(p.episode ?? 1) · \(it.title)" : it.title).font(.inter(12, .semibold)).foregroundColor(P4.text2).lineLimit(1)
                Spacer(minLength: 0)
                Button(action: onMenu) { Image(systemName: "ellipsis").rotationEffect(.degrees(90)).foregroundColor(P4.text2).frame(width: 28, height: 28) }
            }.padding(.leading, 8).padding(.vertical, 4)
        }
        .frame(width: 168)
        .background(RoundedRectangle(cornerRadius: 8).fill(P4.surface))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .onLongPressGesture { onMenu() }
    }
}

struct PosterRow4P: View {
    let title: String
    let items: [Item]
    var top10 = false
    let onLong: (Item) -> Void
    @EnvironmentObject var router: Router
    @Environment(\.screenWidth) private var sw
    var body: some View {
        // iPad: nicht 3 Riesen-Poster pro Breite, sondern feste Postergröße (mehr Titel sichtbar)
        let w = min((sw - 32 - 24) / 3.25, 170)
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.inter(18, .bold)).foregroundColor(.white).padding(.leading, 16).padding(.top, 22).padding(.bottom, 10)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .bottom, spacing: top10 ? 2 : 8) {
                    ForEach(Array(items.enumerated()), id: \.element.key) { i, it in
                        HStack(alignment: .bottom, spacing: 0) {
                            if top10 { Text("\(i + 1)").font(.inter(74, .black)).foregroundColor(P4.rank).offset(y: 10) }
                            Poster4P(it: it, onLong: { onLong(it) }).frame(width: w)
                        }
                    }
                }.padding(.horizontal, 16)
            }
        }
    }
}

struct Poster4P: View {
    let it: Item
    let onLong: () -> Void
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    var body: some View {
        let b = store.web.badge(it)
        ZStack {
            P4.surface
            Img(url: it.poster, fallback: it.card)
            if it.soon > 0 { tag(it.soon == 2 ? "UPDATE" : "BALD", P4.soon).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading) }
            else if store.web.isTop(it) { tag("TOP\n10", P4.red).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing) }
            else if !b.isEmpty && b != "TOP 10" { tag(tvBadgeText(b), P4.violet, wide: true).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom) }
        }
        .aspectRatio(2 / 3, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onTapGesture { router.open(it) }
        .onLongPressGesture { onLong() }
    }
    private func tag(_ t: String, _ c: Color, wide: Bool = false) -> some View {
        Text(t).font(.inter(t.contains("\n") ? 9 : 10, .black)).foregroundColor(.white).multilineTextAlignment(.center).lineLimit(2)
            .padding(.horizontal, 5).padding(.vertical, 3)
            .frame(maxWidth: wide ? .infinity : nil)
            .background(c)
    }
}

// MARK: - Menü von unten (lange tippen) – gleiche Punkte wie TitleMenu am Fernseher

struct PhoneMenu4: View {
    let it: Item
    let cont: Bool
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                Img(url: it.poster, fallback: it.card).frame(width: 92, height: 138).clipShape(RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 4) {
                    Text(it.title).font(.inter(20, .bold)).foregroundColor(.white).lineLimit(2)
                    Text(metaParts4p(it).joined(separator: "  •  ")).font(.inter(13)).foregroundColor(P4.text2)
                    if !it.desc.isEmpty { Text(it.desc).font(.inter(13)).foregroundColor(P4.text2).lineLimit(4).padding(.top, 2) }
                }
                Spacer(minLength: 0)
                Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundColor(.white).frame(width: 34, height: 34).background(Circle().fill(Color.white.opacity(0.12))) }
            }
            .padding(.bottom, 14)
            row("play.fill", store.playLabel(it)) { router.playItem(it) }
            if let p = store.last(it), p.pct > 0, p.pct < 95 { row("arrow.counterclockwise", it.isSeries ? "Folge von vorne" : "Von vorne") { router.playFromStart(it) } }
            row("info.circle", "Details") { router.open(it) }
            if !it.isSeries, let t = store.web.trailers[it.id] { row("film", "Trailer") { router.trailer(it, t) } }
            row(store.inList(it) ? "checkmark" : "plus", store.inList(it) ? "Aus Meine Liste entfernen" : "Zu Meine Liste") { Task { _ = await store.toggleWatchlist(it) } }
            if cont { row("xmark", "Aus Weiterschauen entfernen", danger: true) { store.removeCont(it) } }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(P4.sheet.ignoresSafeArea())
    }
    private func row(_ ic: String, _ label: String, danger: Bool = false, _ a: @escaping () -> Void) -> some View {
        Button { dismiss(); a() } label: {
            HStack(spacing: 16) {
                Image(systemName: ic).font(.system(size: 19)).frame(width: 24)
                Text(label).font(.inter(16, .semibold))
                Spacer()
            }.foregroundColor(danger ? P4.red : .white).padding(.vertical, 13).padding(.horizontal, 6).contentShape(Rectangle())
        }.buttonStyle(PressStyle())
    }
}

struct GenreSheet4: View {
    let list: [Item]
    let kind: String
    @EnvironmentObject var router: Router
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        var count: [String: Int] = [:]
        for it in list { for g in it.genres { count[g, default: 0] += 1 } }
        let genres = count.sorted { $0.value > $1.value }.map(\.key)
        return ScrollView {
            VStack(spacing: 0) {
                Text("Kategorien").font(.inter(22, .bold)).foregroundColor(.white).padding(.bottom, 12)
                ForEach(genres, id: \.self) { g in
                    Button { dismiss(); router.list(kind == "serien" ? "serien" : "filme", g: g) } label: {
                        Text(g).font(.inter(18, .medium)).foregroundColor(P4.text2).frame(maxWidth: .infinity).padding(.vertical, 12)
                    }.buttonStyle(PressStyle())
                }
            }.padding(.vertical, 20)
        }
        .background(P4.sheet.opacity(0.95).ignoresSafeArea())
    }
}

// MARK: - Clips: senkrechter Trailer-Feed

struct Clips4: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var clips: [Item] = []
    @State private var page = 0
    @State private var player = AVPlayer()
    @State private var muted = false
    @State private var ready = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        GeometryReader { g in
            if clips.isEmpty {
                Text("Noch keine Clips …").font(.inter(16)).foregroundColor(P4.text2).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black)
            } else {
                TabView(selection: $page) {
                    ForEach(Array(clips.enumerated()), id: \.element.key) { i, it in
                        clip(it, cur: i == page)
                            .frame(width: g.size.width, height: g.size.height)
                            .rotationEffect(.degrees(-90))
                            .frame(width: g.size.height, height: g.size.width)
                            .tag(i)
                    }
                }
                .frame(width: g.size.height, height: g.size.width)
                .rotationEffect(.degrees(90), anchor: .topLeading)
                .offset(x: g.size.width)
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
        }
        .background(Color.black.ignoresSafeArea())
        .ignoresSafeArea()
        .onAppear {
            if clips.isEmpty {
                var rng = SeededRNG(seed: UInt64(Date().timeIntervalSince1970 / 86400))
                clips = Array(store.web.films.filter { $0.soon == 0 && store.web.trailers[$0.id] != nil }.shuffled(using: &rng).prefix(60))
            }
            load()
        }
        .onDisappear { player.pause() }
        .onChange(of: page) { _ in load() }
        .onChange(of: muted) { m in player.isMuted = m }
        .onChange(of: phase) { p in if p == .active { player.play() } else { player.pause() } }
        .onChange(of: router.play?.id) { _ in if router.play != nil { player.pause() } }
    }

    private func load() {
        guard clips.indices.contains(page), let u = store.web.trailers[clips[page].id], let url = URL(string: u) else { return }
        ready = false
        player.replaceCurrentItem(with: AVPlayerItem(url: url))
        player.isMuted = muted
        player.play()
        Task {
            for _ in 0..<40 {
                try? await Task.sleep(nanoseconds: 150_000_000)
                if player.currentTime().seconds > 0.15 { ready = true; break }
            }
        }
    }

    private func clip(_ it: Item, cur: Bool) -> some View {
        ZStack(alignment: .bottomLeading) {
            Color.black
            if cur { ClipVideo4(player: player) }
            if !(cur && ready) { Img(url: it.hero.isEmpty ? it.card : it.hero, fallback: it.poster).transition(.opacity) }
            LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .clear, location: 0.25), .init(color: .clear, location: 0.6), .init(color: .black.opacity(0.85), location: 1)],
                           startPoint: .top, endPoint: .bottom).allowsHitTesting(false)
            Text("Clips").font(.inter(22, .heavy)).foregroundColor(.white).padding(16).padding(.top, 44).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            VStack(spacing: 16) {
                clipBtn(muted ? "speaker.slash.fill" : "speaker.wave.2.fill", muted ? "Ton an" : "Ton aus") { muted.toggle() }
                clipBtn(store.inList(it) ? "checkmark" : "plus", "Meine Liste") { Task { _ = await store.toggleWatchlist(it) } }
                ShareLink(item: URL(string: titleURL(it))!, subject: Text(it.title)) {
                    VStack(spacing: 3) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 20)).foregroundColor(.white).frame(width: 48, height: 48).background(Circle().fill(Color.white.opacity(0.18)))
                        Text("Teilen").font(.inter(10, .semibold)).foregroundColor(.white)
                    }
                }
                Button { router.open(it) } label: { Img(url: it.poster, fallback: it.card).frame(width: 54, height: 54).clipShape(Circle()).overlay(Circle().stroke(Color.white, lineWidth: 2)) }
            }
            .padding(.trailing, 12).padding(.bottom, 130)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            VStack(alignment: .leading, spacing: 0) {
                LogoOrTitle(it: it, size: 24).frame(maxWidth: 220, maxHeight: 70, alignment: .bottomLeading)
                Text(metaParts4p(it).prefix(3).joined(separator: " • ")).font(.inter(13, .semibold)).foregroundColor(.white).padding(.top, 8)
                if !it.desc.isEmpty { Text(it.desc).font(.inter(13)).foregroundColor(P4.text2).lineLimit(2).padding(.top, 4) }
                HStack(spacing: 10) {
                    PBtn4(label: "Abspielen", icon: "play.fill", white: true) { router.playItem(it) }.frame(width: 140)
                    PBtn4(label: "Details", icon: "info.circle", white: false) { router.open(it) }.frame(width: 120)
                }.padding(.top, 12)
            }
            .padding(.leading, 16).padding(.trailing, 90).padding(.bottom, 110)
        }
        .contentShape(Rectangle())
        .onTapGesture { if player.timeControlStatus == .playing { player.pause() } else { player.play() } }
    }

    private func clipBtn(_ ic: String, _ label: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            VStack(spacing: 3) {
                Image(systemName: ic).font(.system(size: 20)).foregroundColor(.white).frame(width: 48, height: 48).background(Circle().fill(Color.white.opacity(0.18)))
                Text(label).font(.inter(10, .semibold)).foregroundColor(.white)
            }
        }.buttonStyle(PressStyle())
    }
}

struct ClipVideo4: UIViewRepresentable {
    let player: AVPlayer
    final class V: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var pl: AVPlayerLayer { layer as! AVPlayerLayer }
    }
    func makeUIView(context: Context) -> V { let v = V(); v.pl.player = player; v.pl.videoGravity = .resizeAspectFill; return v }
    func updateUIView(_ v: V, context: Context) { v.pl.player = player }
}

/// gleiche Clip-Reihenfolge an einem Tag (wie Android: Zufall mit Tages-Startwert)
struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

// MARK: - Suche

struct PhoneSearch4: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var q = ""
    @State private var shown = ""
    @State private var menu: Menu4Req?
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundColor(P4.text2)
                TextField("", text: $q, prompt: Text("Titel, Genre, Schauspieler suchen").foregroundColor(P4.text2))
                    .font(.inter(16)).foregroundColor(.white).focused($typing).submitLabel(.search)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                if !q.isEmpty { Button { q = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(P4.text2) } }
            }
            .padding(.horizontal, 14).frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.12)))
            .padding(16)
            if shown.isEmpty { recommended } else { results }
        }
        .background(P4.bg.ignoresSafeArea())
        .task(id: q) { try? await Task.sleep(nanoseconds: 160_000_000); if !Task.isCancelled { shown = q.trimmingCharacters(in: .whitespaces) } }
        .sheet(item: $menu) { m in PhoneMenu4(it: m.it, cont: false).presentationDetents([.medium, .large]) }
    }

    private var recommended: some View {
        let top = Array(NSOrderedSet(array: store.web.top + store.web.all.sorted { score($0) > score($1) }).array.compactMap { $0 as? Item }.prefix(25))
        return VStack(alignment: .leading, spacing: 8) {
            Text("Empfohlen für dich").font(.inter(19, .bold)).foregroundColor(.white).padding(.leading, 16)
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(top, id: \.key) { it in
                        HStack(spacing: 12) {
                            ZStack(alignment: .bottomLeading) {
                                P4.surface
                                Img(url: it.card.isEmpty ? it.hero : it.card, fallback: it.poster)
                                LinearGradient(stops: [.init(color: .clear, location: 0.4), .init(color: .black.opacity(0.7), location: 1)], startPoint: .top, endPoint: .bottom)
                                LogoOrTitle(it: it, size: 12).frame(width: 84, height: 28, alignment: .bottomLeading).padding(6)
                            }
                            .frame(width: 146, height: 82).clipShape(RoundedRectangle(cornerRadius: 6))
                            Text(it.title).font(.inter(15, .semibold)).foregroundColor(.white).lineLimit(2)
                            Spacer()
                            Button { router.playItem(it) } label: {
                                Image(systemName: "play.fill").font(.system(size: 15)).foregroundColor(.white).frame(width: 40, height: 40).overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                            }.padding(.trailing, 14)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { router.open(it) }
                        .onLongPressGesture { menu = Menu4Req(it: it, cont: false) }
                    }
                    Color.clear.frame(height: 120)
                }
            }
        }
    }

    private var results: some View {
        let res = searchItems(store.web.all, shown)
        return VStack(alignment: .leading, spacing: 10) {
            Text(res.isEmpty ? "Keine Treffer für „\(shown)“" : "Filme & Serien").font(.inter(19, .bold)).foregroundColor(.white).padding(.leading, 16)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(res, id: \.key) { it in Poster4P(it: it) { menu = Menu4Req(it: it, cont: false) } }
                }.padding(.horizontal, 16).padding(.bottom, 120)
            }
            .scrollDismissesKeyboard(.immediately)
        }
    }
}

// MARK: - Mein FF24

struct My4: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @ObservedObject private var kids = Kids.shared
    @State private var menu: Menu4Req?
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Text("Mein FF24").font(.inter(22, .heavy)).foregroundColor(.white).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 16).padding(.bottom, 16)
                Avatar(user: store.user, size: 84).clipShape(RoundedRectangle(cornerRadius: 12))
                Text(store.user?.name ?? "Gast").font(.inter(22, .bold)).foregroundColor(.white).padding(.top, 10)
                if store.user == nil { PBtn4(label: "Anmelden oder Registrieren", icon: nil, white: true) { router.go(.login(register: false)) }.frame(width: 260).padding(.top, 12) }
                if kids.on { Text("Kinder-Modus ist an").font(.inter(14, .bold)).foregroundColor(P4.red).padding(.top, 6) }
                VStack(spacing: 0) {
                    myRow("bell", "Benachrichtigungen", store.unread > 0 ? "\(store.unread) neu" : nil) { router.switchTab("nachrichten") }
                    if !kids.on { myRow("arrow.down.to.line", "Downloads", nil) { router.switchTab("downloads") } }
                    if !kids.on { myRow("star", "Wünsche", nil) { router.switchTab("wuensche") } }
                    myRow("face.smiling", kids.on ? "Kinder-Modus beenden" : "Kinder-Modus", nil) { router.switchTab("kinder") }
                    myRow("gearshape", "Einstellungen", nil) { router.go(.settings) }
                    myRow("person", "Konto & Mitgliedschaft", nil) { router.switchTab("konto") }
                    myRow("questionmark.circle", "Hilfe & Support", nil) { router.go(.support) }
                }
                .background(RoundedRectangle(cornerRadius: 12).fill(P4.surface))
                .padding(16)
                if !store.contItems.isEmpty { PosterRow4P(title: "Weiterschauen", items: store.contItems.map { $0.0 }) { menu = Menu4Req(it: $0, cont: true) } }
                if store.wlItems.isEmpty {
                    Text("Meine Liste ist leer – tippe bei einem Titel auf „+ Meine Liste“.").font(.inter(14)).foregroundColor(P4.text2).padding(16)
                } else {
                    PosterRow4P(title: "Meine Liste", items: store.wlItems) { menu = Menu4Req(it: $0, cont: false) }
                }
                Color.clear.frame(height: 120)
            }.padding(.top, 18)
        }
        .background(P4.bg.ignoresSafeArea())
        .sheet(item: $menu) { m in PhoneMenu4(it: m.it, cont: m.cont).presentationDetents([.medium, .large]) }
    }
    private func myRow(_ ic: String, _ label: String, _ sub: String?, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            HStack(spacing: 16) {
                Image(systemName: ic).font(.system(size: 19)).foregroundColor(.white).frame(width: 24)
                Text(label).font(.inter(16, .semibold)).foregroundColor(.white)
                Spacer()
                if let sub { Text(sub).font(.inter(13, .bold)).foregroundColor(P4.primary) }
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(P4.text2)
            }.padding(.horizontal, 16).padding(.vertical, 15).contentShape(Rectangle())
        }.buttonStyle(PressStyle())
    }
}

// MARK: - Detailseite Handy

struct PhoneDetail4: View {
    let it: Item
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.screenWidth) private var sw
    @State private var seasons: [WebSeason] = []
    @State private var cur = 1
    @State private var tab = 0
    @State private var report = false
    @State private var pickSeason = false
    @State private var menu: Menu4Req?

    var body: some View {
        let trailer = it.isSeries ? nil : store.web.trailers[it.id]
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topLeading) {
                    Color.black
                    Img(url: it.hero.isEmpty ? it.card : it.hero, fallback: it.poster)
                    LinearGradient(stops: [.init(color: .black.opacity(0.45), location: 0), .init(color: .clear, location: 0.3),
                                           .init(color: .clear, location: 0.55), .init(color: P4.bg, location: 1)], startPoint: .top, endPoint: .bottom)
                    // Owner 2026-12-24: Logo statt reinem Titeltext
                    LogoOrTitle(it: it, size: 26).frame(width: 230, height: 84, alignment: .bottomLeading)
                        .padding(.leading, 16).padding(.bottom, 10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    BackButton().padding(8).padding(.top, 44)
                }
                .aspectRatio(16 / 9, contentMode: .fit)
                .frame(maxHeight: 560)
                .frame(maxWidth: .infinity)
                info(trailer).frame(maxWidth: 760, alignment: .leading)
                tabs
                if it.isSeries && tab == 0 { episodes } else { similar }
                Color.clear.frame(height: 120)
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(P4.bg.ignoresSafeArea())
        .task(id: it.key) {
            if it.isSeries {
                seasons = await store.seasons(it.id)
                if let p = store.last(it), let s = p.season, seasons.contains(where: { $0.n == s }) { cur = s } else { cur = seasons.first?.n ?? 1 }
            }
        }
        .sheet(isPresented: $report) { ReportSheet(title: it.title, url: titleURL(it), pos: 0) }
        .sheet(item: $menu) { m in PhoneMenu4(it: m.it, cont: false).presentationDetents([.medium, .large]) }
        .confirmationDialog("Staffel wählen", isPresented: $pickSeason, titleVisibility: .visible) {
            ForEach(seasons) { s in Button("Staffel \(s.n)") { cur = s.n } }
        }
    }

    private func info(_ trailer: String?) -> some View {
        let lp = store.last(it)
        let started = it.soon == 0 && lp != nil && (it.isSeries || (lp!.pct > 0 && lp!.pct < 95)) && lp!.pos > 10
        return VStack(alignment: .leading, spacing: 0) {
            Text(metaParts4p(it).joined(separator: "  •  ")).font(.inter(13, .medium)).foregroundColor(P4.text2).padding(.top, 8)
            if store.web.isTop(it) { Text("Nr. \(store.web.rank(it) + 1) in Deutschland heute").font(.inter(14, .bold)).foregroundColor(.white).padding(.top, 8) }
            PBtn4(label: store.playLabel(it), icon: "play.fill", white: true) { router.playItem(it) }.padding(.top, 12)
            if started { PBtn4(label: it.isSeries ? "Folge von vorne" : "Von vorne starten", icon: "arrow.counterclockwise", white: false) { router.playFromStart(it) }.padding(.top, 8) }
            if !it.isSeries && it.soon == 0 && !KidsCfg.active { DownloadButton(it: it).padding(.top, 8) }
            if !it.desc.isEmpty { Text(it.desc).font(.inter(14)).foregroundColor(P4.text2).padding(.top, 12) }
            if !it.cast.isEmpty { Text("Mit: " + it.cast.prefix(5).joined(separator: ", ")).font(.inter(12)).foregroundColor(P4.text2).lineLimit(2).padding(.top, 8) }
            HStack {
                iconAct(store.inList(it) ? "checkmark" : "plus", "Meine Liste") {
                    if store.user == nil { router.go(.login(register: false)); return }
                    Task { _ = await store.toggleWatchlist(it) }
                }
                if let t = trailer { iconAct("film", "Trailer") { router.trailer(it, t) } }
                ShareLink(item: URL(string: titleURL(it))!, subject: Text(it.title), message: Text("\(it.title) auf FilmFrei24")) {
                    actLabel("square.and.arrow.up", "Teilen")
                }.frame(maxWidth: .infinity)
                iconAct("flag", "Melden") { report = true }
            }.padding(.top, 16)
        }.padding(.horizontal, 16)
    }

    private func iconAct(_ ic: String, _ label: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { actLabel(ic, label) }.buttonStyle(PressStyle()).frame(maxWidth: .infinity)
    }
    private func actLabel(_ ic: String, _ label: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: ic).font(.system(size: 22)).foregroundColor(.white)
            Text(label).font(.inter(12, .medium)).foregroundColor(P4.text2)
        }.padding(.horizontal, 10).padding(.vertical, 6)
    }

    private var tabs: some View {
        let labels = it.isSeries ? ["Folgen", "Ähnliche Titel"] : ["Ähnliche Titel"]
        return HStack(spacing: 22) {
            ForEach(Array(labels.enumerated()), id: \.offset) { i, l in
                let on = tab == i || !it.isSeries
                Button { tab = i } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        Rectangle().fill(P4.primary).frame(width: on ? 60 : 0, height: 4)
                        Text(l).font(.inter(16, .bold)).foregroundColor(on ? .white : P4.text2)
                    }
                }.buttonStyle(PressStyle())
            }
        }.padding(.leading, 16).padding(.top, 18)
    }

    @ViewBuilder private var episodes: some View {
        if !seasons.isEmpty {
            Button { pickSeason = true } label: {
                HStack(spacing: 8) { Text("Staffel \(cur)").font(.inter(15, .bold)); Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold)) }
                    .foregroundColor(.white).padding(.horizontal, 14).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.12)))
            }.buttonStyle(PressStyle()).padding(16)
            let eps = seasons.first { $0.n == cur }?.episodes ?? []
            ForEach(eps) { e in episodeRow(e) }
        }
    }

    private func episodeRow(_ e: WebEpisode) -> some View {
        let ep = store.progress.values.first { $0.seriesId == it.id && $0.season == cur && $0.episode == e.n }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                ZStack(alignment: .bottomLeading) {
                    P4.surface
                    Img(url: e.thumb, fallback: it.card)
                    if e.ok {
                        ZStack { Circle().fill(Color.black.opacity(0.5)); Circle().stroke(Color.white, lineWidth: 1); Image(systemName: "play.fill").font(.system(size: 13)).foregroundColor(.white) }
                            .frame(width: 32, height: 32).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    if let p = ep {
                        ZStack(alignment: .leading) {
                            Color.white.opacity(0.3)
                            GeometryReader { g in P4.primary.frame(width: g.size.width * CGFloat(min(100, max(3, p.pct))) / 100) }
                        }.frame(height: 3)
                    }
                }
                .frame(width: 130, height: 73).clipShape(RoundedRectangle(cornerRadius: 4))
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(e.n). " + (e.title.isEmpty ? "Folge \(e.n)" : e.title)).font(.inter(15, .semibold)).foregroundColor(.white).lineLimit(2)
                    Text(!e.ok ? "Bald verfügbar" : (e.min > 0 ? "\(e.min) Min." : "")).font(.inter(12)).foregroundColor(!e.ok ? P4.soon : P4.text2)
                }
                Spacer(minLength: 0)
                if e.ok && !KidsCfg.active { EpisodeDownloadIcon(id: it.id, season: cur, ep: e.n) }
            }
            if !e.desc.isEmpty { Text(e.desc).font(.inter(13)).foregroundColor(P4.text2).lineLimit(3) }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture { if e.ok { router.playEpisode(it.id, cur, e.n, start: (ep != nil && ep!.pct < 95) ? ep!.pos : 0) } }
    }

    private var similar: some View {
        let sim = Array(store.web.all.filter { x in x != it && x.soon == 0 && x.genres.contains { it.genres.contains($0) } }
            .sorted { a, b in
                let ca = Double(a.genres.filter { it.genres.contains($0) }.count) * 10 + a.rating
                let cb = Double(b.genres.filter { it.genres.contains($0) }.count) * 10 + b.rating
                return ca > cb
            }.prefix(24))
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(sim, id: \.key) { x in Poster4P(it: x) { menu = Menu4Req(it: x, cont: false) } }
        }.padding(16)
    }
}
#endif
