#if os(tvOS) && !FF24NEU
import SwiftUI
import AVKit

// 2026-12-24 Owner: Apple TV „genau gleich aufgebaut“ wie die neue Android-TV-Oberfläche (ui/v4 in ~/ff24-app):
// linke Leiste (nur fokussierbar, wenn man wirklich nach links geht), Titelbild als Querformat-Banner rechtsbündig
// und NIE angeschnitten, Reihen mit 16:9-Karten (Logo + Abzeichen), Infos des gewählten Titels unter der aktiven
// Reihe (Platz bei jeder Reihe fest reserviert → nichts springt), Trailer nach 3 s, Detailseite mit Staffeln/Folgen.
// Maße: Android-TV rechnet in 1280 dp auf 1920 px → hier dp × 1.5 = Fernseh-Punkte (u4 = 1920er-Einheiten 1:1).
// Abschaltbar ohne Update: app-config.json "ui.v4": false → alte Apple-TV-Oberfläche.

enum V4 {
    static let bg = Color(hex: 0x090D14)
    static let surface = Color(hex: 0x141D29)
    static let sheet = Color(hex: 0x1D2939)
    static let text = Color(hex: 0xF7FAFF)
    static let text2 = Color(hex: 0xBCC9D9)
    static let primary = Color(hex: 0x83E7D1)
    static let onPrimary = Color(hex: 0x071914)
    static let soon = Color(hex: 0xFFD68A)
    static let red = Color(hex: 0xFF919B)
    static let violet = Color(hex: 0x8B5CF6)
    static let rail: CGFloat = 112          // Leiste zu
    static let railOpen: CGFloat = 320      // Leiste auf (liegt über dem Inhalt)
    static let side: CGFloat = 48           // Inhalt beginnt bei 112 + 48 = 160
    static let cardH: CGFloat = 226
    static let cardW: CGFloat = 402
    static let infoH: CGFloat = 104         // fest reservierte Info-Fläche unter jeder Reihe
}

/// Android-Schriftgröße (sp) → Fernseh-Punkte
func f4(_ sp: CGFloat, _ w: Font.Weight = .regular) -> Font { .tv(sp * 1.5, w) }

/// Rückkehr aus der Leiste: zählt hoch, die Seite holt sich dann ihren letzten Fokus zurück.
private struct V4ReturnKey: EnvironmentKey { static let defaultValue = 0 }
private struct V4RailOpenKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var v4Return: Int { get { self[V4ReturnKey.self] } set { self[V4ReturnKey.self] = newValue } }
    var v4RailOpen: Bool { get { self[V4RailOpenKey.self] } set { self[V4RailOpenKey.self] = newValue } }
}

// MARK: - Fokus-Stil: heller Außenring mit dunkler Trennlinie, keine Vergrößerung (MD 02)

struct Ring4: ButtonStyle {
    var radius: CGFloat = 16
    func makeBody(configuration: Configuration) -> some View { B(configuration: configuration, radius: radius) }
    struct B: View {
        let configuration: Configuration
        let radius: CGFloat
        @Environment(\.isFocused) private var focused
        var body: some View {
            configuration.label
                .clipShape(RoundedRectangle(cornerRadius: radius))
                .overlay(RoundedRectangle(cornerRadius: radius).stroke(V4.bg, lineWidth: focused ? 3 : 0))
                .padding(6)
                .overlay(RoundedRectangle(cornerRadius: radius + 6).stroke(V4.text, lineWidth: focused ? 6 : 0))
                .opacity(configuration.isPressed ? 0.85 : 1)
        }
    }
}

/// Knopf (Abspielen primär #83E7D1, sonst halbdurchsichtig; Fokus = weiß + Ring)
struct Btn4Style: ButtonStyle {
    var primary = false
    func makeBody(configuration: Configuration) -> some View { B(configuration: configuration, primary: primary) }
    struct B: View {
        let configuration: Configuration
        let primary: Bool
        @Environment(\.isFocused) private var focused
        var body: some View {
            let fg: Color = primary ? V4.onPrimary : (focused ? V4.onPrimary : .white)
            let bgc: Color = primary ? V4.primary : (focused ? Color.white : Color.white.opacity(0.18))
            configuration.label
                .font(f4(17, .bold)).foregroundColor(fg).lineLimit(1)
                .padding(.horizontal, 36).frame(height: 72)
                .background(Capsule().fill(bgc))
                .overlay(Capsule().stroke(V4.bg, lineWidth: focused ? 3 : 0))
                .padding(6)
                .overlay(Capsule().stroke(V4.text, lineWidth: focused ? 6 : 0))
                .opacity(configuration.isPressed ? 0.85 : 1)
        }
    }
}

// MARK: - Hülle: Leiste links + Seite

struct TV4Root: View {
    @EnvironmentObject var router: Router
    var body: some View { TV4Shell { page } }

    @ViewBuilder private var page: some View {
        switch router.tab {
        case "filme": Home4TV(kind: "filme")
        case "serien": Home4TV(kind: "serien")
        case "merkliste": Home4TV(kind: "merkliste")
        case "suche": SearchView().padding(.top, 40)
        case "kinder": KidsView().padding(.top, 40)
        case "konto": AccountView().padding(.top, 40)
        case "support": SupportView().padding(.top, 40)
        default: Home4TV(kind: "home")
        }
    }
}

/// Leiste links + beliebiger Inhalt (Startseiten und Detailseite – Owner: Leiste auch auf Detailseiten)
struct TV4Shell<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @ObservedObject private var kids = Kids.shared
    @FocusState private var rail: String?
    @State private var back = 0

    private var items: [(id: String, label: String, icon: String)] {
        [("suche", "Suche", "magnifyingglass"), ("home", "Start", "house"), ("filme", "Filme", "film"),
         ("serien", "Serien", "tv"), ("merkliste", "Meine Liste", "bookmark"), ("kinder", kids.on ? "Kinder-Modus an" : "Kinder", "face.smiling"),
         ("konto", "Profil", "person")]
    }
    private var open: Bool { rail != nil }

    var body: some View {
        ZStack(alignment: .leading) {
            content()
                .environment(\.v4Return, back)
                .environment(\.v4RailOpen, open)
                .padding(.leading, V4.rail)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            railView
        }
        .background(V4.bg.ignoresSafeArea())
    }

    private var railView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                BrandMark(size: 48)
                if open { Text("FilmFrei24").font(f4(19, .heavy)).foregroundColor(V4.text).lineLimit(1).fixedSize() }
            }.frame(height: 64).padding(.leading, 8)
            Spacer().frame(height: 24)
            ForEach(items, id: \.id) { x in
                if x.id == "konto" { Spacer(minLength: 0) }
                railItem(x.id, x.label, x.icon)
            }
        }
        .padding(.top, 40).padding(.bottom, 40).padding(.leading, 20).padding(.trailing, 20)
        .frame(width: open ? V4.railOpen : V4.rail, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background((open ? V4.sheet : V4.bg).ignoresSafeArea())
        .animation(.easeOut(duration: 0.18), value: open)
        .focusSection()
        // Zurück bei offener Leiste: nur die Leiste schließen, Fokus zurück in die Seite (nie gleich die Seite verlassen)
        .onExitCommand(perform: open ? { back += 1 } : nil)
    }

    private func railItem(_ id: String, _ label: String, _ icon: String) -> some View {
        let tabOn = router.tab == id || (id == "home" && !["suche", "filme", "serien", "merkliste", "kinder", "konto", "support"].contains(router.tab))
        let on = tabOn && router.path.isEmpty
        let f = rail == id
        let kidsOn = id == "kinder" && kids.on
        let c: Color = kidsOn ? V4.red : ((on || f) ? V4.text : V4.text2)
        // Owner 2026-12-24: ausgewählter Punkt als sauberes Quadrat (zu: 60 × 60, Ring außen), offen als Zeile
        let tint: Color = on && !f ? V4.primary.opacity(0.16) : .clear
        return Button {
            if !on { router.switchTab(id) }   // auf der Detailseite: zurück zur gewählten Seite
        } label: {
            HStack(spacing: 20) {
                Group {
                    if id == "konto" && store.user != nil { Avatar(user: store.user, size: 40) }
                    else { Image(systemName: icon).font(.system(size: 30, weight: .medium)).foregroundColor(on && !kidsOn ? V4.primary : c) }
                }.frame(width: 60, height: 60)
                if open {
                    Text(label).font(f4(18, on ? .bold : .semibold)).foregroundColor(c).lineLimit(1).fixedSize()
                    Spacer(minLength: 0)
                }
            }
            .frame(width: open ? V4.railOpen - 52 : 60, height: 60, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(tint))
        }
        .buttonStyle(Ring4(radius: 14))
        .focused($rail, equals: id)
        .onMoveCommand { d in if d == .right { back += 1 } }
    }
}

// MARK: - Meta-Zeile, Abzeichen

func metaParts4(_ it: Item) -> [String] {
    var p: [String] = [it.genres.prefix(2).joined(separator: " & "), it.year, it.isSeries ? seasonsText(it.seasons) : mfmt(it.min)]
    if !it.fsk.isEmpty { p.append("FSK " + it.fsk) }
    if !it.isSeries && !it.quality.isEmpty { p.append(it.quality.lowercased().contains("sd") ? "SD" : "HD") }
    return p.filter { !$0.isEmpty }
}

struct Meta4TV: View {
    let it: Item
    var size: CGFloat = 16
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(metaParts4(it).enumerated()), id: \.offset) { i, s in
                if i > 0 { Text("  •  ").font(f4(size)).foregroundColor(.white.opacity(0.5)) }
                Text(s).font(f4(size, .semibold)).foregroundColor(V4.text2)
            }
            if it.rating > 0 {
                Text("  •  ").font(f4(size)).foregroundColor(.white.opacity(0.5))
                Image(systemName: "star.fill").font(.system(size: size * 1.4)).foregroundColor(V4.soon).padding(.trailing, 6)
                Text(String(format: "%.1f", it.rating).replacingOccurrences(of: ".", with: ",")).font(f4(size, .semibold)).foregroundColor(.white)
            }
        }.lineLimit(1)
    }
}

struct Badges4TV: View {
    let it: Item
    var size: CGFloat = 13
    @EnvironmentObject var store: Store
    var body: some View {
        let b = store.web.badge(it)
        HStack(spacing: 12) {
            if store.web.isTop(it) { pill(tag: "TOP 10", text: "Nr. \(store.web.rank(it) + 1) in Deutschland", color: V4.red) }
            if !b.isEmpty && b != "TOP 10" { pill(tag: nil, text: tvBadgeText(b), color: isSoonBadge(b) ? V4.soon : V4.violet) }
        }
    }
    private func pill(tag: String?, text: String, color: Color) -> some View {
        HStack(spacing: 9) {
            if let tag {
                Text(tag).font(f4(size - 3, .black)).foregroundColor(.white).padding(.horizontal, 6).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 4).fill(color))
            } else {
                RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 13, height: 13)
            }
            Text(text).font(f4(size, .semibold)).foregroundColor(.white).lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color.black.opacity(0.62)))
    }
}

// MARK: - Trailer (genau einer gleichzeitig, nie hinter dem Player)

@MainActor
final class Trailer4Bus {
    static weak var current: AVPlayer?
    static func stopAll() { current?.pause(); current?.replaceCurrentItem(with: nil); current = nil }
}

struct Trailer4: View {
    let url: String?
    let active: Bool
    var delay: Double = 3
    @AppStorage("ff24.trailerAuto") private var auto = true
    @AppStorage("ff24.trailerSound") private var sound = true
    @EnvironmentObject var router: Router
    @Environment(\.scenePhase) private var phase
    @State private var player: AVPlayer?
    @State private var shown = false

    var body: some View {
        ZStack {
            if shown, let p = player { TVVideoLayer(player: p).transition(.opacity) }
        }
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.4), value: shown)
        .task(id: key) {
            stop()
            guard active, auto, router.play == nil, phase == .active, let u = url, !u.isEmpty, let link = URL(string: u) else { return }
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            if Task.isCancelled || router.play != nil || phase != .active { return }
            Trailer4Bus.stopAll()
            let p = AVPlayer(url: link)
            p.isMuted = !sound
            player = p; Trailer4Bus.current = p
            p.play()
            for _ in 0..<40 {
                try? await Task.sleep(nanoseconds: 150_000_000)
                if Task.isCancelled { return }
                if p.currentTime().seconds > 0.15 { shown = true; break }
            }
        }
        .onDisappear { stop() }
        .onChange(of: router.play?.id) { _ in if router.play != nil { stop() } }
    }

    private var key: String { "\(url ?? "")|\(active)|\(auto)|\(router.play == nil)|\(phase == .active)" }
    private func stop() {
        shown = false
        if let p = player { p.pause(); p.replaceCurrentItem(with: nil); if Trailer4Bus.current === p { Trailer4Bus.current = nil } }
        player = nil
    }
}

// MARK: - Titelbild: Querformat-Banner rechtsbündig, nie angeschnitten (Owner 2026-12-24), Verlauf links

struct HeroImage4TV: View {
    let it: Item
    var trailer: String? = nil
    var active = false
    var body: some View {
        GeometryReader { g in
            let w = min(g.size.width, g.size.height * 16 / 9)
            ZStack(alignment: .topTrailing) {
                V4.bg
                ZStack {
                    let main = it.hero.isEmpty ? it.card : it.hero
                    Img(url: main, fallback: it.card != main ? it.card : "", mode: .fit, align: .topTrailing).id(it.key).transition(.opacity)
                    Trailer4(url: trailer, active: active)
                    LinearGradient(stops: [.init(color: V4.bg, location: 0), .init(color: V4.bg.opacity(0.55), location: 0.38), .init(color: .clear, location: 0.6)],
                                   startPoint: .leading, endPoint: .trailing)
                    LinearGradient(stops: [.init(color: .clear, location: 0.78), .init(color: V4.bg.opacity(0.85), location: 1)], startPoint: .top, endPoint: .bottom)
                }
                .frame(width: w, height: min(g.size.height, w * 9 / 16), alignment: .top)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topTrailing)
        }
        .animation(.easeInOut(duration: 0.22), value: it.key)
    }
}

/// Detailseite (Owner 2026-12-24): bildschirmfüllend ohne schwarze Balken – dahinter dasselbe Bild groß und weich
/// verschwommen, darüber das ganze Bild (nie angeschnitten) mit weich ausgeblendeten Rändern.
struct HeroFull4TV: View {
    let it: Item
    var trailer: String? = nil
    var active = false
    var body: some View {
        let main = it.hero.isEmpty ? it.card : it.hero
        GeometryReader { g in
            let w = min(g.size.width, g.size.height * 16 / 9)
            let h = w * 9 / 16
            ZStack(alignment: .topTrailing) {
                Img(url: main, fallback: it.card != main ? it.card : "").blur(radius: 60).opacity(0.55)
                    .frame(width: g.size.width, height: g.size.height).clipped()
                V4.bg.opacity(0.35)
                ZStack {
                    Img(url: main, fallback: it.card != main ? it.card : "", mode: .fit, align: .topTrailing)
                    Trailer4(url: trailer, active: active)
                }
                .frame(width: w, height: h)
                .mask(
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                           .init(color: .black, location: 1)], startPoint: .leading, endPoint: .trailing)
                        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.82),
                                                     .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                )
                LinearGradient(stops: [.init(color: V4.bg, location: 0), .init(color: V4.bg.opacity(0.6), location: 0.35), .init(color: .clear, location: 0.62)],
                               startPoint: .leading, endPoint: .trailing)
                LinearGradient(stops: [.init(color: .clear, location: 0.6), .init(color: V4.bg.opacity(0.9), location: 1)], startPoint: .top, endPoint: .bottom)
            }
            .id(it.key)
        }
        .animation(.easeInOut(duration: 0.22), value: it.key)
    }
}

// MARK: - Karte 16:9 (Logo, Abzeichen, Fortschritt, Trailer nach 3 s)

struct Card4TV: View {
    let it: Item
    var pct: Int? = nil
    var focused = false
    var h: CGFloat = V4.cardH
    @EnvironmentObject var store: Store
    var body: some View {
        let w = h * 16 / 9
        ZStack(alignment: .bottomLeading) {
            V4.surface
            Img(url: it.card.isEmpty ? it.hero : it.card, fallback: it.card.isEmpty ? "" : it.hero)   // nie Poster in 16:9
            Trailer4(url: it.isSeries ? nil : store.web.trailers[it.id], active: focused)
            LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: .black.opacity(0.75), location: 1)], startPoint: .top, endPoint: .bottom)
            LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .clear, location: 0.5)], startPoint: .leading, endPoint: .trailing)
            LogoOrTitle(it: it, size: 17 * 1.5 / FF.scale).frame(width: w * 0.55, height: h * 0.36).padding(18)
            Badges4TV(it: it, size: 12).padding(15).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            if it.soon > 0 {
                Text(it.soon == 2 ? "UPDATE" : "BALD").font(f4(11, .black)).foregroundColor(V4.onPrimary)
                    .padding(.horizontal, 10).padding(.vertical, 4).background(V4.soon)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            if let p = pct {
                ZStack(alignment: .leading) {
                    Color.white.opacity(0.28)
                    GeometryReader { g in V4.primary.frame(width: g.size.width * CGFloat(min(100, max(2, p))) / 100) }
                }.frame(height: 7)
            }
        }
        .frame(width: w, height: h)
    }
}

// MARK: - Reihe: Titel, Karten, Infos des gewählten Titels darunter (Platz immer reserviert)

struct Row4Data: Identifiable { let id: String; let title: String; let items: [Item] }

struct Row4TV: View {
    let row: Row4Data
    let active: Bool
    let sel: String?
    var cont = false
    var focus: FocusState<String?>.Binding
    let open: (Item) -> Void
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router

    var body: some View {
        let cur = row.items.first { $0.key == sel } ?? row.items.first
        VStack(alignment: .leading, spacing: 0) {
            Text(row.title).font(f4(21, .bold)).foregroundColor(active ? .white : .white.opacity(0.85)).lineLimit(1)
                .padding(.leading, V4.side).padding(.bottom, 15)
            ScrollViewReader { sp in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 24) {
                        ForEach(row.items, id: \.key) { it in card(it) }
                    }
                    // rechts so viel Luft, dass auch die letzte Karte nach vorne rutschen kann
                    .padding(.leading, V4.side).padding(.trailing, 1920 - V4.rail - V4.side - V4.cardW).padding(.vertical, 12)
                }
                .onChange(of: sel) { s in
                    guard active, let s else { return }
                    withAnimation(.easeInOut(duration: 0.24)) { sp.scrollTo(s, anchor: .leading) }
                }
            }
            .focusSection()
            ZStack(alignment: .topLeading) {
                if active, let c = cur {
                    VStack(alignment: .leading, spacing: 9) {
                        Meta4TV(it: c, size: 15)
                        if !c.desc.isEmpty { Text(c.desc).font(f4(16)).foregroundColor(V4.text2).lineLimit(2).frame(maxWidth: 1140, alignment: .leading) }
                    }.padding(.leading, V4.side).padding(.top, 9)
                }
            }.frame(height: V4.infoH, alignment: .topLeading).clipped()
        }
    }

    private func card(_ it: Item) -> some View {
        let fkey = row.id + "|" + it.key
        let pct: Int? = cont ? store.last(it)?.pct : nil
        return Button { open(it) } label: {
            Card4TV(it: it, pct: pct, focused: focus.wrappedValue == fkey)
        }
        .buttonStyle(Ring4(radius: 16))
        .focused(focus, equals: fkey)
        .id(it.key)
        .contextMenu { Menu4Items(it: it, cont: cont) }
    }
}

/// Menü (OK gedrückt halten): wie TitleMenu4 auf Android
struct Menu4Items: View {
    let it: Item
    var cont = false
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    var body: some View {
        Button { router.playItem(it) } label: { Label(store.playLabel(it), systemImage: "play.fill") }
        if let p = store.last(it), p.pct > 0, p.pct < 95 {
            Button { router.playFromStart(it) } label: { Label(it.isSeries ? "Folge von vorne" : "Von vorne", systemImage: "arrow.counterclockwise") }
        }
        Button { router.open(it) } label: { Label("Details", systemImage: "info.circle") }
        if !it.isSeries, let t = store.web.trailers[it.id] {
            Button { router.trailer(it, t) } label: { Label("Trailer", systemImage: "film") }
        }
        Button { Task { _ = await store.toggleWatchlist(it) } } label: {
            Label(store.inList(it) ? "Aus Meine Liste entfernen" : "Zu Meine Liste", systemImage: store.inList(it) ? "checkmark" : "plus")
        }
        if cont {
            Button(role: .destructive) { store.removeCont(it) } label: { Label("Aus Weiterschauen entfernen", systemImage: "xmark") }
        }
    }
}

// MARK: - Startseite / Filme / Serien / Meine Liste

struct Home4TV: View {
    var kind = "home"
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.v4Return) private var ret
    @Environment(\.v4RailOpen) private var railOpen
    @FocusState private var focus: String?
    @State private var heroes: [Item] = []
    @State private var heroIdx = 0
    @State private var activeRow: String?        // nil = Titelbild
    @State private var sel: [String: String] = [:]
    @State private var last: String?

    private var list: [Item] { kind == "filme" ? store.web.films : kind == "serien" ? store.web.series : store.web.all }

    var body: some View {
        let hero = heroes.isEmpty ? nil : heroes[min(heroIdx, heroes.count - 1)]
        let rows = rows4()
        ScrollViewReader { sp in
            ScrollView(.vertical, showsIndicators: false) {
                if kind != "merkliste" && hero == nil {
                    Skeleton4TV()
                } else {
                    LazyVStack(alignment: .leading, spacing: 39) {
                        if kind != "merkliste", let h = hero { heroView(h).id("hero") }
                        if kind == "merkliste" && rows.isEmpty {
                            Text("Deine Liste ist leer. Halte OK auf einem Titel gedrückt und wähle „Zu Meine Liste“.").font(f4(18)).foregroundColor(V4.text2)
                                .padding(.horizontal, V4.side).padding(.vertical, 60)
                        }
                        ForEach(rows) { r in
                            Row4TV(row: r, active: activeRow == r.id, sel: sel[r.id], cont: r.id == "cont", focus: $focus,
                                   open: r.id == "cont" ? router.playItem : router.open).id(r.id)
                        }
                        Color.clear.frame(height: 700)
                    }.padding(.top, 12)
                }
            }
            .onChange(of: focus) { f in
                guard let f else { return }
                last = f
                if f.hasPrefix("hero.") {
                    if activeRow != nil { activeRow = nil; withAnimation(.easeInOut(duration: 0.3)) { sp.scrollTo("hero", anchor: .top) } }
                    return
                }
                let parts = f.components(separatedBy: "|")
                guard parts.count == 2 else { return }
                sel[parts[0]] = parts[1]
                if activeRow != parts[0] {
                    activeRow = parts[0]
                    withAnimation(.easeInOut(duration: 0.3)) { sp.scrollTo(parts[0], anchor: .top) }
                }
            }
        }
        .background(V4.bg)
        // Zurück: aus den Reihen erst nach oben (Titelbild), oben dann normal (Apple-TV-Startbildschirm)
        .onExitCommand(perform: activeRow != nil ? { toTop() } : nil)
        .onAppear { pickHeroes(); if !railOpen { focusStart() } }
        .onChange(of: store.web.all.count) { _ in pickHeroes(); if focus == nil && !railOpen { focusStart() } }
        .onChange(of: ret) { _ in focus = last ?? startFocus }
    }

    private var startFocus: String? {
        if kind != "merkliste" && !heroes.isEmpty { return "hero.play" }
        if let r = rows4().first, let it = r.items.first { return r.id + "|" + it.key }
        return nil
    }
    private func focusStart() {
        Task { try? await Task.sleep(nanoseconds: 120_000_000); if focus == nil { focus = startFocus } }
    }
    private func toTop() { activeRow = nil; focus = heroes.isEmpty ? startFocus : "hero.play" }
    private func pickHeroes() { if heroes.isEmpty && !list.isEmpty { heroes = heroPick(list, 6) } }

    private func heroView(_ it: Item) -> some View {
        let trailer = it.isSeries ? nil : store.web.trailers[it.id]
        let heroFocused = focus?.hasPrefix("hero.") ?? false
        return ZStack(alignment: .bottomLeading) {
            HeroImage4TV(it: it, trailer: trailer, active: heroFocused)
            VStack(alignment: .leading, spacing: 15) {
                LogoOrTitle(it: it, size: 34 * 1.5 / FF.scale).frame(width: 570, height: 165, alignment: .bottomLeading)
                Meta4TV(it: it, size: 16)
                if !it.desc.isEmpty { Text(it.desc).font(f4(16)).foregroundColor(V4.text2).lineLimit(3).frame(maxWidth: 960, alignment: .leading) }
                HStack(spacing: 18) {
                    Button { router.playItem(it) } label: { Label(store.playLabel(it), systemImage: "play.fill") }
                        .buttonStyle(Btn4Style(primary: true)).focused($focus, equals: "hero.play")
                    Button { router.open(it) } label: { Label("Mehr Infos", systemImage: "info.circle") }
                        .buttonStyle(Btn4Style()).focused($focus, equals: "hero.info")
                        .onMoveCommand { d in if d == .right && heroes.count > 1 { heroIdx = (heroIdx + 1) % heroes.count } }
                    if heroes.count > 1 {
                        HStack(spacing: 9) {
                            ForEach(heroes.indices, id: \.self) { i in
                                Capsule().fill(i == heroIdx ? Color.white : Color.white.opacity(0.4)).frame(width: i == heroIdx ? 30 : 10, height: 10)
                            }
                        }.padding(.leading, 18)
                    }
                }
                .padding(.top, 12)
                .focusSection()
            }
            .padding(.leading, 54).padding(.bottom, 45).padding(.trailing, 54)
            Badges4TV(it: it, size: 14).padding(36).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            if store.inList(it) {
                Text("✓ In Meine Liste").font(f4(13, .semibold)).foregroundColor(.white).padding(.horizontal, 12).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Color.black.opacity(0.55))).padding(30)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
        .frame(height: 670)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .padding(.horizontal, V4.side)
        .contextMenu { Menu4Items(it: it) }
    }

    /// gleiche Reihen wie die bisherige Apple-TV-Startseite (Website-Reihenfolge)
    private func rows4() -> [Row4Data] {
        let byAdded: (Item, Item) -> Bool = { $0.added > $1.added }
        let score: (Item) -> Double = { $0.rating * log10(10 + Double($0.votes)) }
        if kind == "merkliste" {
            let wl = store.wlItems
            return wl.isEmpty ? [] : [Row4Data(id: "wl", title: "Meine Liste", items: wl)]
        }
        var r: [Row4Data] = []
        let cont = store.contItems
        if kind == "home" && !cont.isEmpty { r.append(Row4Data(id: "cont", title: "Weiterschauen", items: Array(cont.prefix(20).map { $0.0 }))) }
        if kind == "home" && !store.web.top.isEmpty { r.append(Row4Data(id: "top", title: "Die Top 10 in Deutschland", items: store.web.top)) }
        let soonL = list.filter { $0.soon == 1 }.sorted(by: byAdded)
        if !soonL.isEmpty { r.append(Row4Data(id: "bald", title: "Bald verfügbar", items: Array(soonL.prefix(30)))) }
        if kind != "serien" { r.append(Row4Data(id: "neu-f", title: "Neu bei FilmFrei24", items: Array(store.web.films.sorted(by: byAdded).prefix(30)))) }
        if kind != "filme" { r.append(Row4Data(id: "neu-s", title: "Neue Folgen", items: Array(store.web.series.sorted(by: byAdded).prefix(30)))) }
        if kind != "serien" { r.append(Row4Data(id: "best", title: "Am besten bewertet", items: Array(store.web.films.filter { $0.votes > 800 }.sorted { $0.rating > $1.rating }.prefix(30)))) }
        var count: [String: Int] = [:]
        for it in list { for g in it.genres { count[g, default: 0] += 1 } }
        for (g, _) in count.filter({ $0.value >= 8 }).sorted(by: { $0.value > $1.value }).prefix(kind == "home" ? 8 : 14) {
            r.append(Row4Data(id: "g-" + g, title: g, items: Array(list.filter { $0.genres.contains(g) }.sorted { score($0) > score($1) }.prefix(30))))
        }
        if kind == "home" { r.append(Row4Data(id: "serien", title: "Serien", items: Array(store.web.series.sorted { score($0) > score($1) }.prefix(40)))) }
        return r.filter { !$0.items.isEmpty }
    }
}

/// Lade-Platzhalter: Titelbild-Fläche + zwei Kartenreihen mit Schimmer (statt halb leerer Seite, die dann springt)
struct Skeleton4TV: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 27) {
            Shimmer4().frame(width: 630, height: 165).clipShape(RoundedRectangle(cornerRadius: 24))
            Shimmer4().frame(width: 840, height: 33).clipShape(RoundedRectangle(cornerRadius: 12))
            Shimmer4().frame(width: 720, height: 33).clipShape(RoundedRectangle(cornerRadius: 12))
            HStack(spacing: 24) { ForEach(0..<2, id: \.self) { _ in Shimmer4().frame(width: 300, height: 84).clipShape(Capsule()) } }
            Spacer().frame(height: 60)
            ForEach(0..<2, id: \.self) { _ in
                Shimmer4().frame(width: 360, height: 36).clipShape(RoundedRectangle(cornerRadius: 12))
                HStack(spacing: 24) { ForEach(0..<5, id: \.self) { _ in Shimmer4().frame(width: V4.cardW, height: V4.cardH).clipShape(RoundedRectangle(cornerRadius: 16)) } }
            }
        }
        .padding(.leading, V4.side).padding(.top, 90)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Shimmer4: View {
    @State private var x: CGFloat = -1
    var body: some View {
        GeometryReader { g in
            ZStack {
                V4.surface
                LinearGradient(colors: [.clear, Color.white.opacity(0.07), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: g.size.width * 0.6)
                    .offset(x: x * g.size.width)
            }
        }
        .onAppear { withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { x = 1.2 } }
    }
}

// MARK: - Detailseite (Netflix-Aufbau wie Detail4 auf Android)

struct Detail4TV: View {
    let it: Item
    var body: some View { TV4Shell { Detail4TVPage(it: it) } }
}

struct Detail4TVPage: View {
    let it: Item
    @Environment(\.v4Return) private var ret
    @State private var lastF: String?
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @FocusState private var focus: String?
    @State private var seasons: [WebSeason] = []
    @State private var cur = 1
    @State private var section = 0           // 0 Knöpfe, 1 Staffeln, 2 Folgen, 3 Ähnliche
    @State private var lastEp: [Int: Int] = [:]
    @State private var simSel: String?

    var body: some View {
        let trailer = it.isSeries ? nil : store.web.trailers[it.id]
        ZStack(alignment: .topLeading) {
            HeroFull4TV(it: it, trailer: trailer, active: section == 0).ignoresSafeArea()
            ScrollViewReader { sp in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        head(trailer).id("kopf")
                        if it.isSeries && !seasons.isEmpty { episodes.id("folgen") }
                        let sim = similar()
                        if !sim.isEmpty {
                            Row4TV(row: Row4Data(id: "sim", title: "Ähnliche Titel", items: sim), active: section == 3, sel: simSel, focus: $focus, open: router.open)
                                .padding(.top, 45).background(V4.bg).id("sim")
                        }
                        Color.clear.frame(height: 500)
                    }
                }
                .onChange(of: focus) { f in
                    guard let f else { return }
                    lastF = f
                    let s = f.hasPrefix("btn.") ? 0 : f.hasPrefix("season.") ? 1 : f.hasPrefix("ep.") ? 2 : 3
                    if f.hasPrefix("ep.") { let p = f.split(separator: "."); if p.count == 3, let sn = Int(p[1]), let en = Int(p[2]) { lastEp[sn] = en } }
                    if f.hasPrefix("sim|") { simSel = String(f.dropFirst(4)) }
                    if s != section {
                        section = s
                        let target = s == 0 ? "kopf" : (s == 3 ? "sim" : "folgen")
                        withAnimation(.easeInOut(duration: 0.3)) { sp.scrollTo(target, anchor: s == 0 ? .top : .top) }
                    }
                }
            }
        }
        .background(V4.bg.ignoresSafeArea())
        // Zurück: erst nach oben zu den Knöpfen, dann Seite schließen
        .onExitCommand(perform: section > 0 ? { focus = "btn.play" } : nil)
        .onChange(of: ret) { _ in focus = lastF ?? "btn.play" }
        .task(id: it.key) {
            if it.isSeries {
                seasons = await store.seasons(it.id)
                if let p = store.last(it), let s = p.season, seasons.contains(where: { $0.n == s }) { cur = s } else { cur = seasons.first?.n ?? 1 }
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
            focus = "btn.play"
        }
    }

    private func similar() -> [Item] {
        Array(store.web.all.filter { x in x != it && x.soon == 0 && x.genres.contains { it.genres.contains($0) } }
            .sorted { a, b in
                let ca = Double(a.genres.filter { it.genres.contains($0) }.count) * 10 + a.rating
                let cb = Double(b.genres.filter { it.genres.contains($0) }.count) * 10 + b.rating
                return ca > cb
            }.prefix(24))
    }

    private func head(_ trailer: String?) -> some View {
        let lp = store.last(it)
        let started = it.soon == 0 && lp != nil && (it.isSeries || (lp!.pct > 0 && lp!.pct < 95)) && lp!.pos > 10
        return VStack(alignment: .leading, spacing: 0) {
            LogoOrTitle(it: it, size: 40 * 1.5 / FF.scale).frame(width: 630, height: 195, alignment: .bottomLeading)
            Badges4TV(it: it, size: 14).padding(.top, 21)
            Meta4TV(it: it, size: 17).padding(.top, 15)
            if !it.desc.isEmpty { Text(it.desc).font(f4(17)).foregroundColor(V4.text2).lineLimit(3).frame(maxWidth: 1050, alignment: .leading).padding(.top, 15) }
            if !it.cast.isEmpty { Text("Mit " + it.cast.prefix(4).joined(separator: ", ")).font(f4(15)).foregroundColor(V4.text2).lineLimit(1).frame(maxWidth: 1050, alignment: .leading).padding(.top, 12) }
            if it.isSeries, let p = lp, let s = p.season { Text("Zuletzt: Staffel \(s), Folge \(p.episode ?? 1)").font(f4(15, .semibold)).foregroundColor(V4.primary).padding(.top, 12) }
            HStack(spacing: 18) {
                Button { router.playItem(it) } label: { Label(store.playLabel(it), systemImage: it.soon > 0 ? "clock" : "play.fill") }
                    .buttonStyle(Btn4Style(primary: true)).focused($focus, equals: "btn.play")
                if started {
                    Button { router.playFromStart(it) } label: { Label(it.isSeries ? "Folge von vorne" : "Von vorne", systemImage: "arrow.counterclockwise") }
                        .buttonStyle(Btn4Style()).focused($focus, equals: "btn.restart")
                }
                if let t = trailer {
                    Button { router.trailer(it, t) } label: { Label("Trailer", systemImage: "film") }.buttonStyle(Btn4Style()).focused($focus, equals: "btn.trailer")
                }
                Button { Task { _ = await store.toggleWatchlist(it) } } label: {
                    Label(store.inList(it) ? "In Meine Liste" : "Meine Liste", systemImage: store.inList(it) ? "checkmark" : "plus")
                }.buttonStyle(Btn4Style()).focused($focus, equals: "btn.list")
            }
            .padding(.top, 33)
            .frame(maxWidth: .infinity, alignment: .leading)
            .focusSection()
        }
        .padding(.leading, V4.side).padding(.trailing, V4.side).padding(.bottom, 42)
        .frame(height: 1080 * 0.86, alignment: .bottomLeading)
    }

    @ViewBuilder private var episodes: some View {
        let se = seasons.first { $0.n == cur } ?? seasons[0]
        VStack(alignment: .leading, spacing: 0) {
            Text("Folgen").font(f4(24, .bold)).foregroundColor(.white).padding(.leading, V4.side).padding(.bottom, 15)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(seasons) { s in seasonChip(s) }
                }.padding(.horizontal, V4.side).padding(.vertical, 10)
            }
            .focusSection()
            .defaultFocus($focus, "season.\(cur)", priority: .userInitiated)
            ScrollViewReader { sp in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 24) {
                        ForEach(se.episodes) { e in episodeCard(se.n, e).id("e\(e.n)") }
                    }
                    .padding(.leading, V4.side).padding(.trailing, 1920 - V4.rail - V4.side - 495).padding(.vertical, 14)
                }
                .onChange(of: focus) { f in
                    guard let f, f.hasPrefix("ep.\(se.n).") else { return }
                    withAnimation(.easeInOut(duration: 0.24)) { sp.scrollTo("e" + (f.split(separator: ".").last.map(String.init) ?? ""), anchor: .leading) }
                }
                .onAppear { sp.scrollTo("e\(targetEp(se))", anchor: .leading) }
            }
            .focusSection()
            .defaultFocus($focus, "ep.\(se.n).\(targetEp(se))", priority: .userInitiated)
        }
        .padding(.top, 27)
        .background(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: V4.bg, location: 0.12)], startPoint: .top, endPoint: .bottom))
    }

    private func seasonChip(_ s: WebSeason) -> some View {
        let on = s.n == cur
        return Button { cur = s.n } label: {
            Text("Staffel \(s.n)" + (on ? "  ·  \(s.episodes.filter(\.ok).count) Folgen" : "")).font(f4(16, .bold))
                .padding(.horizontal, 30).frame(height: 63)
        }
        .buttonStyle(Chip4Style(selected: on))
        .focused($focus, equals: "season.\(s.n)")
    }

    private func targetEp(_ se: WebSeason) -> Int {
        if let n = lastEp[se.n], se.episodes.contains(where: { $0.n == n }) { return n }
        if let p = store.last(it), p.season == se.n, let n = p.episode, se.episodes.contains(where: { $0.n == n }) { return n }
        return se.episodes.first?.n ?? 1
    }

    private func epProgress(_ s: Int, _ e: Int) -> WatchProgress? {
        store.progress.values.first { $0.seriesId == it.id && $0.season == s && $0.episode == e }
    }

    private func episodeCard(_ sn: Int, _ e: WebEpisode) -> some View {
        let fk = "ep.\(sn).\(e.n)"
        let f = focus == fk
        let ep = epProgress(sn, e.n)
        let title: String = "\(e.n). " + (e.title.isEmpty ? "Folge \(e.n)" : e.title)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                if e.ok { router.playEpisode(it.id, sn, e.n, start: (ep != nil && ep!.pct < 95) ? ep!.pos : 0) }
            } label: {
                ZStack(alignment: .bottomLeading) {
                    V4.surface
                    Img(url: e.thumb, fallback: it.card)
                    LinearGradient(stops: [.init(color: .clear, location: 0.55), .init(color: .black.opacity(0.7), location: 1)], startPoint: .top, endPoint: .bottom)
                    if !e.ok {
                        Text("Bald").font(f4(12, .black)).foregroundColor(V4.onPrimary).padding(.horizontal, 10).padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 7).fill(V4.soon)).padding(12)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    }
                    if f && e.ok {
                        ZStack { Circle().fill(Color.white.opacity(0.92)); Image(systemName: "play.fill").font(.system(size: 34)).foregroundColor(V4.onPrimary) }
                            .frame(width: 78, height: 78).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    if let p = ep {
                        ZStack(alignment: .leading) {
                            Color.white.opacity(0.3)
                            GeometryReader { g in V4.primary.frame(width: g.size.width * CGFloat(min(100, max(3, p.pct))) / 100) }
                        }.frame(height: 7)
                    }
                }.frame(width: 495, height: 278)
            }
            .buttonStyle(Ring4(radius: 15))
            .focused($focus, equals: fk)
            .contextMenu {
                if e.ok {
                    if let p = ep, p.pct > 0, p.pct < 95 {
                        Button { router.playEpisode(it.id, sn, e.n, start: p.pos) } label: { Label("Fortsetzen", systemImage: "play.fill") }
                        Button { router.playEpisode(it.id, sn, e.n, start: 0) } label: { Label("Von vorne starten", systemImage: "arrow.counterclockwise") }
                    } else {
                        Button { router.playEpisode(it.id, sn, e.n, start: 0) } label: { Label("Abspielen", systemImage: "play.fill") }
                    }
                }
            }
            HStack {
                Text(title).font(f4(16, .bold)).foregroundColor(f ? .white : V4.text2).lineLimit(1)
                Spacer(minLength: 8)
                if e.min > 0 { Text("\(e.min) Min.").font(f4(14)).foregroundColor(V4.text2) }
            }.padding(.top, 15).padding(.horizontal, 6)
            if !e.desc.isEmpty { Text(e.desc).font(f4(14)).foregroundColor(V4.text2).lineLimit(f ? 3 : 2).padding(.top, 6).padding(.horizontal, 6) }
        }.frame(width: 507)
    }
}

/// Staffel-Pille: Fokus weiß, gewählte Staffel hell hinterlegt
struct Chip4Style: ButtonStyle {
    var selected = false
    func makeBody(configuration: Configuration) -> some View { B(configuration: configuration, selected: selected) }
    struct B: View {
        let configuration: Configuration
        let selected: Bool
        @Environment(\.isFocused) private var focused
        var body: some View {
            configuration.label
                .foregroundColor(focused ? V4.onPrimary : .white)
                .background(Capsule().fill(focused ? Color.white : (selected ? Color.white.opacity(0.2) : Color.white.opacity(0.06))))
                .opacity(configuration.isPressed ? 0.85 : 1)
        }
    }
}
#endif
