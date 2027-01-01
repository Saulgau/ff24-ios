#if os(iOS)
import SwiftUI

// 2026-12-26 Owner: neue Handy-Oberfläche „v5“ – genau wie Android ui/v5 (Aufbau der Vorlage ~/ff24-neue-app-vorlage,
// Disney+-Rundgang), aber FilmFrei24-Logo, -Name und -Farben. Maße in pt = Punkte der Vorlage (440 × 956).
// Abschaltbar ohne Update: app-config.json "ui.v5": false → v4-Oberfläche.

enum V5 {
    // Handy-Breite immer hochkant: nach dem Player (quer) lieferte UIScreen kurz die Querbreite → Detail-Poster riesig (Owner 2026-12-26)
    static var sw: CGFloat { min(UIScreen.main.bounds.width, UIScreen.main.bounds.height) }
    static var bg: Color { RemoteCfg.color("color.bg", Color(hex: 0x090D14)) }
    static var card: Color { RemoteCfg.color("color.card", Color(hex: 0x191E25)) }
    static var chip: Color { RemoteCfg.color("color.chip", Color(hex: 0x191E25)) }
    static var chipLine: Color { RemoteCfg.color("color.chipLine", Color(hex: 0x2E3540)) }
    static var sheet: Color { RemoteCfg.color("color.sheet", Color(hex: 0x1B2027)) }
    static var section: Color { RemoteCfg.color("color.section", Color(hex: 0x1B2230)) }
    static var line: Color { RemoteCfg.color("color.line", Color.white.opacity(0.14)) }
    static var text2: Color { RemoteCfg.color("color.text2", Color(hex: 0xAEB3B8)) }
    static var text3: Color { RemoteCfg.color("color.text3", Color(hex: 0x8197A4)) }
    static var accent: Color { RemoteCfg.color("color.accent", Color(hex: 0xA855F7)) }
    static var accent2: Color { RemoteCfg.color("color.accent2", Color(hex: 0x7C3AED)) }
    static var badge: Color { RemoteCfg.color("color.badge", Color(hex: 0x2E3540)) }
    static var link: Color { RemoteCfg.color("color.link", Color(hex: 0xB88CFF)) }
    static var red: Color { RemoteCfg.color("color.red", Color(hex: 0xE5174A)) }
}

/// Owner „Buttons alles Mica-Effekt“: Glas-Knopf (System-Weichzeichner + milchiger Verlauf + Lichtkante).
struct Glass5<S: Shape>: ViewModifier {
    var shape: S
    // Owner 2026-12-26: ALLE Knöpfe genau wie die Chips oben auf der Startseite (dunkel, feiner Rand)
    func body(content: Content) -> some View {
        content.background(shape.fill(V5.chip.opacity(0.92))).overlay(shape.stroke(V5.chipLine, lineWidth: 1)).clipShape(shape)
    }
}
extension View {
    func glass5<S: Shape>(_ s: S) -> some View { modifier(Glass5(shape: s)) }
    func glass5() -> some View { modifier(Glass5(shape: Circle())) }
}

/// Karten/Knöpfe geben beim Antippen leicht nach (Vorlage).
struct Shrink5: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.95 : 1).animation(.easeOut(duration: configuration.isPressed ? 0.09 : 0.16), value: configuration.isPressed)
    }
}

func meta5(_ it: Item) -> String { [it.year, it.genres.first ?? ""].filter { !$0.isEmpty }.joined(separator: " • ") }
func dur5(_ m: Int) -> String { m <= 0 ? "" : m >= 60 ? "\(m / 60) Std., \(m % 60) Min." : "\(m) Min." }
func metaLong5(_ it: Item) -> String {
    let y = it.isSeries ? [it.year, it.endYear].filter { !$0.isEmpty }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: "–") : it.year
    return [y, it.isSeries ? (it.seasons == 1 ? "1 Staffel" : "\(it.seasons) Staffeln") : dur5(it.min), it.genres.prefix(2).joined(separator: ", ")].filter { !$0.isEmpty }.joined(separator: " • ")
}

/// Kleine weiße Marke „Neu“ / „Neue Folge“ / „Bald“.
func tag5(_ it: Item) -> String? {
    let week = Date().timeIntervalSince1970 - 7 * 86400
    if it.soon == 1 { return "Bald" }
    if !it.lang.isEmpty { return "Nur \(it.lang)" }   // Owner 01.01.27: Titel ohne deutschen Ton kennzeichnen (api.php lang)
    if it.isSeries && it.ne.contains(where: { $0 > week }) { return "Neue Folge" }
    if it.isSeries && it.nf > week { return "Neu" }
    if !it.isSeries, let d = ISO8601DateFormatter.ymd.date(from: String(it.added.prefix(10))), d.timeIntervalSince1970 > week { return "Neu" }
    return nil
}
extension ISO8601DateFormatter {
    static let ymd: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withFullDate]; return f }()
}

struct Badge5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let t: String; var size: CGFloat = 11
    var body: some View { Text(t).font(.inter(size - 1, .bold)).foregroundColor(.white).padding(.horizontal, 5).padding(.vertical, 1).background(RoundedRectangle(cornerRadius: 3).fill(V5.badge)) }
}
struct MetaLine5: View {
    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let it: Item; var size: CGFloat = 12
    var body: some View {
        HStack(spacing: 7) {
            if !it.fsk.isEmpty { Badge5(t: it.fsk, size: size) }
            if !it.lang.isEmpty { Badge5(t: "Nur \(it.lang)", size: size) }   // Owner 01.01.27: auch im großen Titelbild
            Text(meta5(it)).font(.inter(size)).foregroundColor(V5.text2).lineLimit(1)
        }
    }
}
struct TagPill5: View {
    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let t: String; var big = false
    var body: some View { Text(tx(t)).font(.inter(big ? 11 : 9, .bold)).foregroundColor(.black).padding(.horizontal, 4).padding(.vertical, 1).background(RoundedRectangle(cornerRadius: 3).fill(Color.white)) }
}

/// Owner: alle Poster gleich – textloses Poster (pc) + Logo unten, „Neu“ mittig unter dem Logo; ohne pc normales Poster.
struct Poster5: View {
    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let it: Item
    var w: CGFloat
    var h: CGFloat? = nil
    var big = false
    @EnvironmentObject var router: Router
    var body: some View {
        Button { router.open(it) } label: {
            ZStack(alignment: .bottom) {
                V5.card
                if !it.pc.isEmpty {
                    Img(url: it.pc, fallback: it.poster)
                    LinearGradient(stops: [.init(color: .clear, location: 0.5), .init(color: .black.opacity(0.72), location: 1)], startPoint: .top, endPoint: .bottom)
                    // Owner 2026-12-26: Logo + „Neu“ ganz nach unten (nicht mittig)
                    VStack(spacing: big ? 6 : 3) {
                        LogoOrTitle(it: it, size: big ? 20 : 12, align: .bottom).frame(width: w * 0.8, height: w * 0.3, alignment: .bottom)
                        if let t = tag5(it) { TagPill5(t: t, big: big) }
                    }.padding(.bottom, big ? 9 : 5)
                } else {
                    Img(url: it.poster, fallback: it.card)
                    // Owner: „Neu“ immer unten mittig – an derselben Stelle wie bei den Postern mit Logo
                    if let t = tag5(it) {
                        LinearGradient(stops: [.init(color: .clear, location: 0.75), .init(color: .black.opacity(0.55), location: 1)], startPoint: .top, endPoint: .bottom)
                        TagPill5(t: t, big: big).padding(.bottom, big ? 9 : 5)
                    }
                }
            }
            .frame(width: w, height: h ?? w * 1.5)
            .clipShape(RoundedRectangle(cornerRadius: rcN("poster.radius", 6)))
            .overlay(RoundedRectangle(cornerRadius: rcN("poster.radius", 6)).stroke(Color.white.opacity(0.12), lineWidth: 0.5))
        }.buttonStyle(Shrink5())
    }
}

/// Downloads-Symbol oben rechts wie Vorlage (IMG_0654): weißes abgerundetes Feld, schmaler Balken darüber, Pfeil ausgespart
struct DLIcon5: View {
    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    var size: CGFloat = 24
    var body: some View {
        VStack(spacing: size * 0.08) {
            RoundedRectangle(cornerRadius: size * 0.06).fill(Color.white).frame(width: size * 0.62, height: size * 0.11)
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.16).fill(Color.white)
                Image(systemName: "arrow.down").font(.system(size: size * 0.5, weight: .heavy)).foregroundColor(V5.bg)
            }.frame(width: size, height: size * 0.78)
        }.frame(width: size, height: size).contentShape(Rectangle())
    }
}

struct Head5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let t: String
    var body: some View { Text(tx(t)).font(.inter(rcN("head.size", 18), .semibold)).foregroundColor(RemoteCfg.color("color.head", Color(hex: 0xE6E6E6))).padding(.leading, rcN("side", 22)).padding(.top, rcN("head.top", 26)).padding(.bottom, rcN("head.bottom", 10)).frame(maxWidth: .infinity, alignment: .leading) }
}

/// Lade-Kringel: Lila-Bogen mit Verlauf, nur das helle Ende rund (Owner: kein Punkt vorne).
struct Spinner5: View {
    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    var size: CGFloat = 36
    @State private var a = 0.0
    var body: some View {
        ZStack {
            Circle().trim(from: 0, to: 0.83).stroke(AngularGradient(colors: [.clear, V5.accent.opacity(0.3), V5.accent], center: .center, startAngle: .degrees(0), endAngle: .degrees(300)), style: StrokeStyle(lineWidth: 3, lineCap: .butt))
            Circle().fill(V5.accent).frame(width: 3, height: 3).offset(x: size / 2 - 1.5).rotationEffect(.degrees(299))
        }
        .frame(width: size, height: size).rotationEffect(.degrees(a))
        .onAppear { withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { a = 360 } }
    }
}

struct BackCircle5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    var action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: "chevron.left").font(.system(size: 15, weight: .bold)).foregroundColor(.white).frame(width: 30, height: 30).glass5() }.buttonStyle(Shrink5())
    }
}

struct TopBar5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let title: String
    var back: (() -> Void)?
    var right: AnyView? = nil
    var body: some View {
        ZStack {
            Text(tx(title)).font(.inter(17, .semibold)).foregroundColor(.white).lineLimit(1).padding(.horizontal, 50)
            HStack { if let back { BackCircle5(action: back) }; Spacer(); if let right { right } }
        }
        .padding(.horizontal, 22).frame(height: 56)
        .background(ZStack { Rectangle().fill(.regularMaterial); V5.bg.opacity(0.45) }.ignoresSafeArea(edges: .top))
    }
}

/// Weißer Hauptknopf (ABSPIELEN): volle Breite, 44 hoch, Großbuchstaben mit Sperrung.
struct WhiteBtn5: View {
    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let label: String; var icon: String? = "play.fill"; var enabled = true; let action: () -> Void
    var body: some View {
        Button { if enabled { action() } } label: {
            HStack(spacing: 8) {
                if let icon, enabled { Image(systemName: icon).font(.system(size: 15, weight: .bold)) }
                Text(tx(label)).font(.inter(15, .bold)).tracking(1.6)
            }.foregroundColor(.black).frame(maxWidth: .infinity).frame(height: rcN("btn.height", 44)).background(Capsule().fill(Color.white.opacity(enabled ? 1 : 0.35)))
        }.buttonStyle(Shrink5())
    }
}

// MARK: - Hülle

struct PhoneRoot5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    @EnvironmentObject var router: Router
    /// 2026-12-26 Owner: Tab-/Seitenwechsel darf nicht neu laden – Hauptseiten bleiben am Leben (Scrollstand, Bilder),
    /// werden nur ein-/ausgeblendet. Neu geladen wird nur beim App-Start oder per Runterziehen auf der Startseite.
    @State private var seen: Set<String> = ["home"]
    private static let kept = ["home", "filme", "serien", "dokus", "suche", "wuensche", "mein"]
    var body: some View {
        let cur = Self.key(router.tab)
        ZStack {
            ForEach(Self.kept, id: \.self) { k in
                if seen.contains(k) {
                    page(k).opacity(cur == k ? 1 : 0).allowsHitTesting(cur == k).accessibilityHidden(cur != k)
                }
            }
            if !Self.kept.contains(cur) {
                Group {
                    switch router.tab {
                    case "kinder": KidsView()
                    case "nachrichten": MessagesView()
                    case "downloads": Downloads5()
                    case "wuensche-alt": WishesView()
                    case "live": Live5()
                    default: EmptyView()
                    }
                }.background(V5.bg.ignoresSafeArea())
            }
        }
        .background(V5.bg.ignoresSafeArea())
        .onAppear { seen.insert(cur) }
        .onChange(of: router.tab) { t in seen.insert(Self.key(t)) }
    }
    private static func key(_ t: String) -> String {
        switch t {
        case "suche", "wuensche", "filme", "serien", "dokus": return t
        case "mein", "konto": return "mein"
        case "kinder", "nachrichten", "downloads", "wuensche-alt", "live": return t
        default: return "home"
        }
    }
    @ViewBuilder private func page(_ k: String) -> some View {
        switch k {
        case "suche": Search5()
        case "mein": Profile5()
        case "wuensche": Wishes5()
        case "filme": Grid5(kind: "filme")
        case "serien": Grid5(kind: "serien")
        case "dokus": Grid5(kind: "dokus")
        default: Home5()
        }
    }
}

/// Untere Leiste (IMG_0654): 4 gefüllte Symbole ohne Text, Milchglas, aktiv weiß.
/// Haus-Symbol wie Vorlage: weiches Dach, abgerundete Ecken, Tür als Aussparung (even-odd)
struct House5: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height, x = r.minX, y = r.minY
        let rr = w * 0.12
        // Außenform
        p.move(to: CGPoint(x: x + w * 0.5, y: y + h * 0.02))
        p.addQuadCurve(to: CGPoint(x: x + w * 0.42, y: y + h * 0.05), control: CGPoint(x: x + w * 0.46, y: y + h * 0.02))
        p.addLine(to: CGPoint(x: x + w * 0.06, y: y + h * 0.36))
        p.addQuadCurve(to: CGPoint(x: x, y: y + h * 0.47), control: CGPoint(x: x, y: y + h * 0.40))
        p.addLine(to: CGPoint(x: x, y: y + h - rr))
        p.addQuadCurve(to: CGPoint(x: x + rr, y: y + h), control: CGPoint(x: x, y: y + h))
        p.addLine(to: CGPoint(x: x + w - rr, y: y + h))
        p.addQuadCurve(to: CGPoint(x: x + w, y: y + h - rr), control: CGPoint(x: x + w, y: y + h))
        p.addLine(to: CGPoint(x: x + w, y: y + h * 0.47))
        p.addQuadCurve(to: CGPoint(x: x + w * 0.94, y: y + h * 0.36), control: CGPoint(x: x + w, y: y + h * 0.40))
        p.addLine(to: CGPoint(x: x + w * 0.58, y: y + h * 0.05))
        p.addQuadCurve(to: CGPoint(x: x + w * 0.5, y: y + h * 0.02), control: CGPoint(x: x + w * 0.54, y: y + h * 0.02))
        p.closeSubpath()
        // Tür
        p.addRoundedRect(in: CGRect(x: x + w * 0.38, y: y + h * 0.58, width: w * 0.24, height: h * 0.42), cornerSize: CGSize(width: w * 0.06, height: w * 0.06))
        return p
    }
}

struct TabBar5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @ObservedObject private var kids = Kids.shared
    var body: some View {
        let active = ["suche", "wuensche"].contains(router.tab) ? router.tab : (["home", "filme", "serien", "dokus", "live"].contains(router.tab) ? "home" : "mein")
        HStack(spacing: 0) {
            tab("home", "house.fill", active)
            if !kids.on && RemoteCfg.on("tab.wuensche") { tab("wuensche", "bolt.fill", active) }
            if RemoteCfg.on("tab.suche") { tab("suche", "magnifyingglass", active) }
            Button { router.switchTab("mein") } label: {
                Avatar(user: store.user, size: 28).overlay(Circle().stroke(active == "mein" ? Color.white : .clear, lineWidth: 1.5)).frame(maxWidth: .infinity, minHeight: 54)
            }.buttonStyle(PressStyle())
        }
        .background(ZStack { Rectangle().fill(.regularMaterial); V5.bg.opacity(0.4) }.ignoresSafeArea(edges: .bottom))
    }
    private func tab(_ r: String, _ ic: String, _ active: String) -> some View {
        let c = r == active ? Color.white : Color(hex: 0x8E8E93)
        return Button { router.switchTab(r) } label: {
            Group {
                // Vorlage IMG_0654: Haus abgerundet ohne Schornstein, Tür ausgespart
                if r == "home" { House5().fill(c, style: FillStyle(eoFill: true)).frame(width: 22, height: 21) }
                else { Image(systemName: ic).font(.system(size: 22, weight: r == "suche" ? .bold : .regular)).foregroundColor(c) }
            }
            .frame(maxWidth: .infinity, minHeight: 54).contentShape(Rectangle())
        }.buttonStyle(PressStyle())
    }
}

// MARK: - Für dich

private struct OffKey: PreferenceKey { static var defaultValue: CGFloat = 0; static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() } }

struct Home5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @ObservedObject private var kids = Kids.shared
    @State private var off: CGFloat = 0
    @State private var heroes: [Item] = []

    var body: some View {
        let sw = V5.sw
        ZStack(alignment: .top) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 56)
                    if RemoteCfg.on("chips") { chips }
                    if store.web.isEmpty { Spinner5(size: 40).frame(maxWidth: .infinity).frame(height: 420) }
                    else {
                        if !heroes.isEmpty && RemoteCfg.on("hero") { HeroPager5(items: heroes, sw: sw) }
                        sections
                    }
                    Color.clear.frame(height: 110)
                }
                // Scroll-Position direkt vom UIScrollView (SwiftUI-Messung im Scroll-Inhalt kam auf dem iPhone nicht zuverlässig an → Kopf ohne Milchglas)
                .background(ScrollOffset5 { off = $0 })
            }
            .refreshable { await store.refresh() }   // Owner: Runterziehen auf der Startseite lädt neu
            HStack {
                Text(tx("Für dich")).font(.inter(rcN("home.titleSize", 24), .bold)).foregroundColor(.white)
                Spacer()
                if !kids.on && RemoteCfg.on("downloads") { Button { router.switchTab("downloads") } label: { DLIcon5() } }
            }
            .padding(.leading, 22).padding(.trailing, 26).frame(height: 56)
            .background(Group { if off < -20 { ZStack { Rectangle().fill(.regularMaterial); V5.bg.opacity(0.45) }.ignoresSafeArea(edges: .top) } })
        }
        .background(V5.bg.ignoresSafeArea())
        .onAppear { if heroes.isEmpty { heroes = heroPick(store.web.all.filter { !$0.doku && !$0.pc.isEmpty }, Int(rcN("hero.count", 6))) }; prefetch() }
        .onChange(of: store.web.all.count) { _ in heroes = heroPick(store.web.all.filter { !$0.doku && !$0.pc.isEmpty }, Int(rcN("hero.count", 6))); prefetch() }
    }

    /// Bilder der ersten Reihen + Weiterschauen schon laden, bevor man hinscrollt (Owner: „alles sofort da“)
    private func prefetch() {
        var items: [Item] = heroes
        items += store.contItems.map { $0.0 }
        items += Array(store.wlItems.prefix(20))
        items += Array(store.web.all.filter { $0.soon == 0 }.sorted(by: byAdded).prefix(40))
        var urls: [String] = []
        for it in items { urls.append(it.pc.isEmpty ? it.poster : it.pc); urls.append(it.logo); urls.append(it.bc) }
        ImgCache.shared.prefetch(urls)
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if LiveCfg.on { chip(LiveCfg.title, "play.tv") { router.switchTab("live") } }
                if RemoteCfg.on("chip.serien") { chip("Serien", "tv") { router.switchTab("serien") } }
                if RemoteCfg.on("chip.filme") { chip("Filme", "film.fill") { router.switchTab("filme") } }
                if RemoteCfg.on("chip.dokus") { chip("Dokus", "globe.europe.africa") { router.switchTab("dokus") } }
                if RemoteCfg.on("chip.neu") { chip("Neu", nil) { router.list("filme", s: "neu") } }
                if RemoteCfg.on("chip.kinder") { chip(kids.on ? "Kinder-Modus beenden" : "Kinder-Modus", nil) { router.switchTab("kinder") } }
            }.padding(.horizontal, 16)
        }.padding(.top, 4).padding(.bottom, 20)
    }
    private func chip(_ l: String, _ ic: String?, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            HStack(spacing: 7) {
                if let ic { Image(systemName: ic).font(.system(size: 14)) }
                Text(tx(l)).font(.inter(15, .medium))
            }.foregroundColor(.white).padding(.horizontal, 14).frame(height: 38)
            .background(Capsule().fill(V5.chip)).overlay(Capsule().stroke(V5.chipLine, lineWidth: 1))
        }.buttonStyle(Shrink5())
    }

    /// Owner 2026-12-27: Reihen der Startseite vom Server ("home.rows"): Reihenfolge, weglassen, eigene Reihen.
    /// Einträge: feste IDs (emp, cont, soon, list, newF, newS, topS, coll, topF, pop, doku, genres) oder eigene Reihe
    /// {"title": "Weihnachten", "genre": "Animation" | "keys": ["f:123", "s:Abc"] | "search": "Weihnacht", "big": true, "n": 30}
    static let defRows = ["emp", "cont", "soon", "list", "newF", "newS", "topS", "coll", "topF", "pop", "doku", "genres"]
    private var rowSpecs: [(id: String, spec: [String: Any]?)] {
        guard let l = RemoteCfg.list("home.rows") else { return Self.defRows.map { ($0, nil) } }
        return l.enumerated().compactMap { i, v in
            if let s = v as? String { return (s, nil) }
            if let d = v as? [String: Any] { return ("custom\(i)", d) }
            return nil
        }
    }

    @ViewBuilder private var sections: some View {
        let all = store.web.all
        let avail = all.filter { $0.soon == 0 && !$0.doku }
        let taste = Taste5(store)
        ForEach(rowSpecs, id: \.id) { r in
            if let d = r.spec { customRow(d, all: all, taste: taste) }
            else { row(r.id, all: all, avail: avail, taste: taste) }
        }
    }

    @ViewBuilder private func customRow(_ d: [String: Any], all: [Item], taste: Taste5) -> some View {
        let title = d["title"] as? String ?? ""
        let big = d["big"] as? Bool ?? false
        let n = (d["n"] as? Int) ?? 30
        let ok = all.filter { $0.soon == 0 }
        let l: [Item] = {
            if let keys = d["keys"] as? [String] { return keys.compactMap { k in ok.first { $0.key == k } } }
            if let g = d["genre"] as? String { return taste.mix(ok.filter { $0.genres.contains(g) && !$0.doku }, "c:" + g) }
            if let q = d["search"] as? String { return searchItems(ok, q) }
            return []
        }()
        if !l.isEmpty {
            Head5(t: title)
            hrow { ForEach(Array(l.prefix(n))) { Poster5(it: $0, w: big ? rcN("poster.bigW", 253) : rcN("poster.w", 122), h: big ? rcN("poster.bigW", 253) * 377 / 253 : nil, big: big) } }
        }
    }

    @ViewBuilder private func row(_ id: String, all: [Item], avail: [Item], taste: Taste5) -> some View {
        let pw = rcN("poster.w", 122), bw = rcN("poster.bigW", 253), bh = bw * 377 / 253
        switch id {
        case "emp":
            Head5(t: "Empfehlungen für dich")
            hrow { ForEach(taste.mix(avail, "emp", n: 20)) { Poster5(it: $0, w: bw, h: bh, big: true) } }
        case "cont":
            if !store.contItems.isEmpty { Head5(t: "Weiterschauen"); ContRow5() }
        case "soon":
            let soon = all.filter { $0.soon == 1 && !$0.doku }.sorted(by: byAdded)
            if !soon.isEmpty { Head5(t: "Bald verfügbar"); hrow { ForEach(Array(soon.prefix(20))) { Poster5(it: $0, w: bw, h: bh, big: true) } } }
        case "list":
            if !store.wlItems.isEmpty { Head5(t: "Meine Liste"); hrow { ForEach(Array(store.wlItems.prefix(30))) { Poster5(it: $0, w: pw) } } }
        case "newF":
            Head5(t: "Neu hinzugefügt")
            hrow { ForEach(Array(store.web.films.filter { $0.soon == 0 && !$0.doku }.sorted(by: byAdded).prefix(30))) { Poster5(it: $0, w: pw) } }
        case "newS":
            Head5(t: "Neue Folgen")
            hrow { ForEach(Array(store.web.series.filter { $0.soon == 0 && !$0.doku }.sorted(by: byAdded).prefix(20))) { Poster5(it: $0, w: pw) } }
        case "topS":
            // Owner: „Top 10“ heißt immer 10 – aus der Tagesliste, Rest mit unseren beliebtesten Titeln auffüllen
            let topS = top10(series: true, avail)
            if !topS.isEmpty { Head5(t: "Top 10 Serien heute in Deutschland"); TopRow5(items: topS) }
        case "coll":
            Collections5()
        case "topF":
            let topF = top10(series: false, avail)
            if !topF.isEmpty { Head5(t: "Top 10 Filme heute in Deutschland"); TopRow5(items: topF) }
        case "pop":
            Head5(t: "Derzeit beliebt")
            hrow { ForEach(taste.mix(avail.filter { $0.votes > 800 }, "pop")) { Poster5(it: $0, w: pw) } }
        case "doku":
            let dokus = all.filter { $0.soon == 0 && $0.doku }
            if !dokus.isEmpty { Head5(t: "Dokus"); hrow { ForEach(Array(dokus.sorted(by: byAdded).prefix(30))) { Poster5(it: $0, w: pw) } } }
        case "genres":
            // Genre-Reihen: Reihenfolge nach Geschmack (+ Tageszufall), Inhalt persönlich gemischt statt immer gleich sortiert
            let hide = Set((RemoteCfg.list("home.hideGenres") as? [String]) ?? [])
            let counts = Dictionary(grouping: avail.flatMap(\.genres), by: { $0 }).mapValues(\.count).filter { $0.value >= 8 && !$0.key.hasPrefix("Dokument") && !hide.contains($0.key) }
                .sorted { taste.genreWeight($0.key) * 2 + taste.jitter($0.key, "g") > taste.genreWeight($1.key) * 2 + taste.jitter($1.key, "g") }.prefix(Int(rcN("home.genreRows", 12)))
            ForEach(Array(counts.enumerated()), id: \.element.key) { i, g in
                Head5(t: g.key)
                let l = taste.mix(avail.filter { $0.genres.contains(g.key) }, "g:" + g.key)
                // Owner 2026-12-26: überall Hochformat-Poster, Querbild nur bei Weiterschauen
                hrow { ForEach(l) { Poster5(it: $0, w: pw) } }
            }
        default:
            EmptyView()
        }
    }
}

extension Home5 {
    func top10(series: Bool, _ avail: [Item]) -> [Item] {
        var out = store.web.top.filter { $0.isSeries == series && $0.soon == 0 }
        if out.count > 10 { out = Array(out.prefix(10)) }
        let have = Set(out.map(\.key))
        let fill = avail.filter { $0.isSeries == series && !have.contains($0.key) }.sorted { Double(min($0.votes, 5000)) / 500 + $0.rating > Double(min($1.votes, 5000)) / 500 + $1.rating }
        out += fill.prefix(max(0, 10 - out.count))
        return out
    }
}

/// 2026-12-26 Owner: „Für dich“ wirklich pro Person + Reihen nicht immer gleich (sah aus, als gäbe es nie Neues).
/// Geschmack aus Fortschritt (geschaut/zu Ende, stärker gewichtet), Merkliste; täglich + pro Nutzer andere Mischung,
/// neue Titel (≤ 30 Tage) werden in jede Reihe eingestreut. Ohne Anmeldung: Mischung nur nach Tag.
struct Taste5 {
    private var g: [String: Double] = [:]
    private(set) var seen = Set<String>()
    private let seed: UInt64
    private let fresh: String     // yyyy-MM-dd vor 30 Tagen (Stringvergleich mit Item.added)
    @MainActor init(_ store: Store) {
        let day = UInt64(Date().timeIntervalSince1970 / 86400)
        var h: UInt64 = 1469598103934665603
        for b in (store.user?.id ?? "gast").utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        seed = h ^ (day &* 0x9E3779B97F4A7C15)
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
        fresh = f.string(from: Date().addingTimeInterval(-30 * 86400))
        for p in store.progress.values {
            let it = p.seriesId != nil ? store.web.by["s:\(p.seriesId!)"] : store.web.by["f:\(p.slug)"]
            guard let it else { continue }
            let w = 1 + Double(min(100, max(0, p.pct))) / 100 * 1.5     // zu Ende geschaut zählt mehr
            for x in it.genres { g[x, default: 0] += w }
            if !it.isSeries && p.pct >= 90 { seen.insert(it.key) }
        }
        for it in store.wlItems { for x in it.genres { g[x, default: 0] += 0.8 } }
        let mx = g.values.max() ?? 0
        if mx > 0 { for k in g.keys { g[k]! /= mx } }
    }
    var personal: Bool { !g.isEmpty }
    func affinity(_ it: Item) -> Double {
        guard !it.genres.isEmpty, personal else { return 0 }
        return it.genres.reduce(0) { $0 + (g[$1] ?? 0) } / Double(it.genres.count)
    }
    func genreWeight(_ genre: String) -> Double { g[genre] ?? 0 }
    /// 0..1, für jeden Nutzer/Tag anders, aber stabil während des Tages
    func jitter(_ key: String, _ salt: String) -> Double {
        var h = seed
        for b in (salt + key).utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return Double(h % 10_000) / 10_000
    }
    func isFresh(_ it: Item) -> Bool { it.added >= fresh }
    /// persönliche, gemischte Reihe: Qualität + Geschmack + Neuheit + Tageszufall
    func mix(_ list: [Item], _ salt: String, n: Int = 30) -> [Item] {
        let pool = list.filter { !seen.contains($0.key) }
        func val(_ it: Item) -> Double {
            score(it) / 40 * 1.0 + affinity(it) * 1.2 + (isFresh(it) ? 0.6 : 0) + jitter(it.key, salt) * 0.9
        }
        return Array(pool.map { ($0, val($0)) }.sorted { $0.1 > $1.1 }.prefix(n).map { $0.0 })
    }
}

/// Liest die Scroll-Position des umgebenden UIScrollView (KVO) – meldet −contentOffset.y (0 oben, negativ beim Runterscrollen).
struct ScrollOffset5: UIViewRepresentable {
    let onChange: (CGFloat) -> Void
    final class V: UIView {
        var obs: NSKeyValueObservation?
        var cb: ((CGFloat) -> Void)?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard obs == nil else { return }
            var p = superview
            while let s = p, !(s is UIScrollView) { p = s.superview }
            guard let sv = p as? UIScrollView else { return }
            obs = sv.observe(\.contentOffset, options: [.initial, .new]) { [weak self] s, _ in
                let y = -(s.contentOffset.y + s.adjustedContentInset.top)
                DispatchQueue.main.async { self?.cb?(y) }
            }
        }
    }
    func makeUIView(context: Context) -> V { let v = V(); v.isUserInteractionEnabled = false; v.cb = onChange; return v }
    func updateUIView(_ v: V, context: Context) { v.cb = onChange }
}

/// 2026-12-26/27 Owner: Detailansicht per Runterwischen schließen – die GANZE Karte folgt dem Finger, ab einem Viertel
/// des Bildschirms (oder schnellem Wisch) loslassen = schließen, sonst zurückfedern. Hängt sich an den Wisch-Erkenner der
/// umgebenden ScrollView; gemessen wird im Fenster (die Karte bewegt sich ja mit), oben wird das Federn der Liste unterdrückt.
struct PullDismiss5: UIViewRepresentable {
    let onDrag: (CGFloat) -> Void
    let action: () -> Void
    final class V: UIView {
        weak var sv: UIScrollView?
        var onDrag: ((CGFloat) -> Void)?
        var action: (() -> Void)?
        private var atTop = false
        private var y: CGFloat = 0
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard sv == nil else { return }
            var p = superview
            while let s = p, !(s is UIScrollView) { p = s.superview }
            guard let s = p as? UIScrollView else { return }
            sv = s
            s.panGestureRecognizer.addTarget(self, action: #selector(pan(_:)))
        }
        @objc func pan(_ g: UIPanGestureRecognizer) {
            guard let s = sv else { return }
            let top = -s.adjustedContentInset.top
            switch g.state {
            case .began:
                atTop = s.contentOffset.y <= top + 1; y = 0
            case .changed:
                guard atTop else { return }
                let t = g.translation(in: nil).y
                if t > 0 || y > 0 {
                    y = max(0, t)
                    s.contentOffset.y = top
                    onDrag?(y)
                }
            case .ended, .cancelled, .failed:
                defer { y = 0; atTop = false }
                guard atTop, y > 0 else { return }
                let v = g.velocity(in: nil).y
                let h = window?.bounds.height ?? 800
                if g.state == .ended && (y > h * 0.25 || (y > 50 && v > 1000)) {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    action?()
                } else { onDrag?(0) }
            default: break
            }
        }
    }
    func makeUIView(context: Context) -> V { let v = V(); v.isUserInteractionEnabled = false; v.onDrag = onDrag; v.action = action; return v }
    func updateUIView(_ v: V, context: Context) { v.onDrag = onDrag; v.action = action }
}

func qual5(_ q: String) -> String {
    let l = q.lowercased()
    if l.contains("4k") || l.contains("uhd") { return "4K UHD" }
    if l.contains("full") { return "Full HD" }
    if l.contains("sd") { return "SD" }
    return q.isEmpty ? "HD" : q
}

func hrow<C: View>(@ViewBuilder _ c: () -> C) -> some View {
    ScrollView(.horizontal, showsIndicators: false) { LazyHStack(alignment: .top, spacing: rcN("row.gap", 10)) { c() }.padding(.horizontal, rcN("side", 22)) }
}

/// Titelkarten-Karussell: Karte (Breite − 56) × 520/384, Nachbarn am Rand, blättert nur per Wischen.
struct HeroPager5: View {
    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let items: [Item]
    let sw: CGFloat
    @EnvironmentObject var router: Router
    @State private var idx = 0
    var body: some View {
        let cw = sw - rcN("hero.inset", 56), ch = cw * rcN("hero.ratio", 520 / 384)
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.offset) { i, it in
                        Button { router.open(it) } label: {
                            ZStack(alignment: .bottom) {
                                V5.card
                                Img(url: it.pc, fallback: it.poster)
                                LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: .black.opacity(0.82), location: 0.78), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom)
                                VStack(spacing: 8) {
                                    LogoOrTitle(it: it, size: 24, align: .bottom).frame(width: 230, height: 84, alignment: .bottom)
                                    if it.isSeries && !it.ne.isEmpty { Text(tx("Neue Folgen jetzt verfügbar")).font(.inter(13, .bold)).foregroundColor(.white) }
                                    MetaLine5(it: it)
                                }.padding(.bottom, 12).padding(.horizontal, 20)
                            }
                            .frame(width: cw, height: ch).clipShape(RoundedRectangle(cornerRadius: 8))
                        }.buttonStyle(Shrink5()).id(i)
                    }
                }.padding(.horizontal, 28)
            }
            // Owner 2026-12-26: kein automatisches Weiterblättern – bewegt sich nur, wenn der Nutzer wischt
        }
        .frame(height: ch)
    }
}

struct ContRow5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    var body: some View {
        hrow {
            ForEach(Array(store.contItems.prefix(20)), id: \.0.key) { pair in
                let (it, p) = pair
                VStack(alignment: .leading, spacing: 0) {
                    Button { router.playItem(it) } label: {
                        ZStack(alignment: .trailing) {
                            V5.card
                            ContArt5(it: it, p: p)   // Owner 2026-12-27: Logo unten links; Serien: Bild der aktuellen Folge
                            // Owner 2026-12-27: Play-Knopf unten rechts (auf Höhe des Logos)
                            Image(systemName: "play.fill").font(.system(size: 16)).foregroundColor(.black).frame(width: 38, height: 38).background(Circle().fill(Color.white))
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(.trailing, 12).padding(.bottom, 10)
                        }.frame(width: 253, height: 142).clipShape(RoundedRectangle(cornerRadius: 6))
                    }.buttonStyle(Shrink5())
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Color.white.opacity(0.25))
                        Rectangle().fill(V5.accent).frame(width: 253 * CGFloat(max(2, min(100, p.pct))) / 100)
                    }.frame(width: 253, height: 3)
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(left5(it, p)).font(.inter(12)).foregroundColor(V5.text2).lineLimit(1)
                            Text(it.title).font(.inter(15, .bold)).foregroundColor(.white).lineLimit(1)
                            MetaLine5(it: it).padding(.top, 2)
                        }
                        Spacer()
                        Button { router.menuFor = it } label: { Image(systemName: "ellipsis").rotationEffect(.degrees(90)).foregroundColor(.white).frame(width: 22, height: 22) }
                    }.padding(.top, 6).frame(width: 253)
                }
            }
        }
    }
}

func left5(_ it: Item, _ p: WatchProgress) -> String {
    let m = p.dur > 0 ? Int((p.dur - p.pos) / 60) : 0
    let t = m >= 60 ? "Noch \(m / 60) Std. \(m % 60) Min." : m > 0 ? "Noch \(m) Min." : ""
    if it.isSeries, let s = p.season { return ["S\(s):F\(p.episode ?? 1)", t].filter { !$0.isEmpty }.joined(separator: " · ") }
    return t
}

/// Querkarte (Owner 2026-12-26): textloses Querbild (bc) + Logo immer unten links, „Neu“ direkt darunter.
/// Ohne bc das normale Querbild OHNE zusätzliches Logo (Titel ist dort schon im Bild) – nie doppelt.
/// Weiterschauen-Bild: Serien zeigen das Bild der Folge, bei der man gerade ist (Owner 2026-12-27), Logo unten links
struct ContArt5: View {
    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let it: Item
    let p: WatchProgress
    @EnvironmentObject var store: Store
    @State private var thumb = ""
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if !thumb.isEmpty {
                Img(url: thumb, fallback: it.bc.isEmpty ? it.card : it.bc)
                LinearGradient(stops: [.init(color: .black.opacity(0.6), location: 0), .init(color: .clear, location: 0.6)], startPoint: .bottomLeading, endPoint: .topTrailing)
                LogoOrTitle(it: it, size: 15, align: .bottomLeading).frame(width: 110, height: 40).padding(.leading, 12).padding(.bottom, 10)
            } else {
                LandArt5(it: it, tag: nil)
            }
        }
        .task(id: "\(it.key)|\(p.season ?? 0)|\(p.episode ?? 0)") {
            guard it.isSeries, let sn = p.season, let en = p.episode else { return }
            let ss = await store.seasons(it.id)
            thumb = ss.first(where: { $0.n == sn })?.episodes.first(where: { $0.n == en })?.thumb ?? ""
        }
    }
}

struct LandArt5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let it: Item
    /// Owner: nirgends Bild mit eingedrucktem Titel – textloses Querbild, sonst textloses Poster (Ausschnitt), immer mit Logo
    private var clean: String { !it.bc.isEmpty ? it.bc : it.pc }
    var tag: String?
    var badge: AnyView? = nil   // eigenes Abzeichen (Wünsche: NEU/ERFÜLLT …) an der Stelle von „Neu“
    var centered = false        // Weiterschauen (Vorlage IMG_0655): Logo links auf halber Höhe, gegenüber vom Play-Knopf
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if !clean.isEmpty && centered {
                Img(url: clean, fallback: it.card.isEmpty ? it.hero : it.card)
                LinearGradient(stops: [.init(color: .black.opacity(0.55), location: 0), .init(color: .clear, location: 0.55)], startPoint: .leading, endPoint: .trailing)
                LogoOrTitle(it: it, size: 15, align: .leading).frame(width: 110, height: 46)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).padding(.leading, 12).offset(y: 6)
            } else if !clean.isEmpty {
                Img(url: clean, fallback: it.card.isEmpty ? it.hero : it.card)
                LinearGradient(stops: [.init(color: .black.opacity(0.6), location: 0), .init(color: .clear, location: 0.6)], startPoint: .bottomLeading, endPoint: .topTrailing)
                VStack(alignment: .leading, spacing: 5) {
                    LogoOrTitle(it: it, size: 15, align: .bottomLeading).frame(width: 110, height: 40)
                    if let badge { badge } else if let tag { TagPill5(t: tag) }
                }.padding(.leading, 12).padding(.bottom, 10)
            } else {
                Img(url: it.card.isEmpty ? it.hero : it.card, fallback: it.poster)
                Group { if let badge { badge } else if let tag { TagPill5(t: tag) } }.padding(.leading, 12).padding(.bottom, 10)
            }
        }
    }
}

struct Land5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let it: Item
    @EnvironmentObject var router: Router
    var body: some View {
        Button { router.open(it) } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .bottomLeading) {
                    V5.card
                    LandArt5(it: it, tag: tag5(it))
                }.frame(width: 253, height: 142).clipShape(RoundedRectangle(cornerRadius: 6))
                Text(it.title).font(.inter(14, .bold)).foregroundColor(.white).lineLimit(1).padding(.top, 7)
                MetaLine5(it: it).padding(.top, 3)
            }.frame(width: 253)
        }.buttonStyle(Shrink5())
    }
}

/// Top 10: Karte 293×437, Zahl im Eck mit weichem Verlauf.
struct TopRow5: View {
    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let items: [Item]
    @EnvironmentObject var router: Router
    var body: some View {
        hrow {
            ForEach(Array(items.enumerated()), id: \.element.key) { i, it in
                Button { router.open(it) } label: {
                    ZStack(alignment: .topLeading) {
                        V5.card
                        if !it.pc.isEmpty {
                            Img(url: it.pc, fallback: it.poster)
                            LinearGradient(stops: [.init(color: .clear, location: 0.55), .init(color: .black.opacity(0.7), location: 1)], startPoint: .top, endPoint: .bottom)
                            LogoOrTitle(it: it, size: 20, align: .bottom).frame(width: 220, height: 70).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).padding(.bottom, 44)
                        } else { Img(url: it.poster, fallback: it.card) }
                        RadialGradient(colors: [Color(hex: 0x3B1A66, alpha: 0.9), Color(hex: 0x3B1A66, alpha: 0.5), .clear], center: .topLeading, startRadius: 0, endRadius: 170).frame(width: 190, height: 190)
                        Text("\(i + 1)").font(.inter(46, .black)).foregroundColor(Color(hex: 0xC79BFF)).padding(.leading, 12).padding(.top, 2)
                        MetaLine5(it: it).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).padding(.bottom, 16)
                    }.frame(width: 293, height: 437).clipShape(RoundedRectangle(cornerRadius: 6))
                }.buttonStyle(Shrink5())
            }
        }
    }
}

/// Sammlungs-Block (statt Marken-Kacheln): Chips, großer Name, Unterzeile, MEHR ANZEIGEN, Poster 165×246.
struct Collections5: View {
    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var sel = 0
    private let all: [(g: String, t: String, line: String, c: UInt32)] = [
        ("Action", "Action", "Explosionen, Verfolgungsjagden, Helden", 0x3A1010), ("Komödie", "Komödie", "Für die guten Lacher zwischendurch", 0x3A2A08),
        ("Horror", "Horror", "Nichts für schwache Nerven", 0x1C0A2E), ("Animation", "Animation", "Gezeichnet, animiert, für die ganze Familie", 0x0A2A4A),
    ]
    var body: some View {
        let c = all[min(sel, all.count - 1)]
        let items = Array(store.web.all.filter { $0.genres.contains(c.g) && $0.soon == 0 }.sorted(by: byScore).prefix(20))
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(all.enumerated()), id: \.offset) { i, x in
                        Button { sel = i } label: {
                            Text(x.t.uppercased()).font(.inter(13, .bold)).tracking(1).foregroundColor(i == sel ? .white : V5.text2).padding(.horizontal, 16).frame(height: 38)
                                .background(Capsule().fill(Color.white.opacity(i == sel ? 0.28 : 0.1)))
                        }.buttonStyle(Shrink5())
                    }
                }.padding(.horizontal, 22)
            }
            Text(c.t).font(.inter(40, .heavy)).foregroundColor(.white).padding(.top, 30)
            Text(c.line).font(.inter(15, .semibold)).foregroundColor(.white).padding(.top, 12)
            Button { router.list("filme", g: c.g) } label: {
                Text(tx("MEHR ANZEIGEN")).font(.inter(14, .bold)).tracking(1.4).foregroundColor(.white).padding(.horizontal, 20).frame(height: 42).glass5(Capsule())
            }.buttonStyle(Shrink5()).padding(.top, 16).padding(.bottom, 28)
            hrow { ForEach(items) { Poster5(it: $0, w: 165, h: 246, big: true) } }
        }
        .padding(.top, 14).padding(.bottom, 28)
        .background(LinearGradient(colors: [Color(hex: c.c), V5.bg], startPoint: .top, endPoint: .bottom))
        .padding(.top, 26)
    }
}

// MARK: - Filme / Serien

struct Grid5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let kind: String
    var g = ""
    var s = ""
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var sel = ""
    @State private var picker = false
    var body: some View {
        // Owner 2026-12-26: eigener Bereich „Dokus“; Filme/Serien ohne Dokus
        let list = kind == "dokus" ? store.web.all.filter { $0.doku } : (kind == "serien" ? store.web.series : store.web.films).filter { !$0.doku }
        let genres = Dictionary(grouping: list.flatMap(\.genres), by: { $0 }).filter { $0.value.count >= 3 }.keys.sorted()
        let cur = sel.isEmpty ? (!g.isEmpty ? g : s == "neu" ? "Neu hinzugefügt" : s == "az" ? "A–Z" : "Empfehlungen") : sel
        let items: [Item] = {
            switch cur {
            case "Empfehlungen": return list.filter { $0.soon == 0 }.sorted(by: byScore)
            case "Neu hinzugefügt": return list.sorted(by: byAdded)
            case "A–Z": return list.sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
            default: return list.filter { $0.genres.contains(cur) }.sorted(by: byScore)
            }
        }()
        let w = (V5.sw - 44 - 20) / 3
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 56)
                    Button { picker = true } label: {
                        HStack(spacing: 6) { Text(cur).font(.inter(15, .medium)); Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)) }
                            .foregroundColor(.white).padding(.leading, 12).padding(.trailing, 10).frame(height: 36)
                            .background(Capsule().fill(V5.chip)).overlay(Capsule().stroke(V5.chipLine))
                    }.buttonStyle(Shrink5()).padding(.leading, 22).padding(.top, 6).padding(.bottom, 12)
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(w), spacing: 10), count: 3), spacing: 10) {
                        ForEach(items) { Poster5(it: $0, w: w, h: w * 187 / 125) }
                    }.padding(.horizontal, 22)
                    Color.clear.frame(height: 110)
                }
            }
            TopBar5(title: kind == "serien" ? "Serien" : kind == "dokus" ? "Dokus" : "Filme", back: { if router.path.isEmpty { router.switchTab("home") } else { router.path.removeLast() } },
                    right: AnyView(Button { router.switchTab("downloads") } label: { DLIcon5() }))
        }
        .background(V5.bg.ignoresSafeArea())
        .onChange(of: picker) { v in
            guard v else { return }
            picker = false
            router.picker = PickerSpec(options: ["Empfehlungen", "Neu hinzugefügt", "A–Z"] + genres, sel: cur) { o in sel = o }
        }
    }
}

/// Vollbild-Auswahl (IMG_0678): dunkel verschwommen, Einträge mittig, ✕ unten.
/// Ganzer Beschreibungstext im Vollbild (gleicher Look wie Picker5)
struct TextSheet5: View {
    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let sheet: TextSheet
    let close: () -> Void
    var body: some View {
        ZStack(alignment: .bottom) {
            Rectangle().fill(.ultraThinMaterial).background(Color.black.opacity(0.6)).ignoresSafeArea().onTapGesture(perform: close)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    Text(sheet.title).font(.inter(20, .bold)).foregroundColor(.white)
                    Text(sheet.text).font(.inter(16)).foregroundColor(Color(hex: 0xE6E8EB)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                }.padding(.horizontal, 28).padding(.top, 90).padding(.bottom, 140).frame(maxWidth: .infinity, alignment: .leading)
            }
            Button(action: close) { Image(systemName: "xmark").font(.system(size: 26, weight: .medium)).foregroundColor(.white).frame(width: 56, height: 56) }.padding(.bottom, 24)
        }
    }
}

struct Picker5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let options: [String]; let sel: String; let pick: (String) -> Void; let close: () -> Void
    var body: some View {
        ZStack(alignment: .bottom) {
            Rectangle().fill(.ultraThinMaterial).background(Color.black.opacity(0.6)).ignoresSafeArea().onTapGesture(perform: close)
            // Vorlage IMG_0691: ganze Fläche verschwommen (auch über der Tab-Leiste), Liste mittig, ✕ unten
            GeometryReader { g in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        ForEach(options, id: \.self) { o in
                            Button { pick(o) } label: {
                                Text(o).font(.inter(o == sel ? 17 : 16, o == sel ? .bold : .regular)).foregroundColor(o == sel ? .white : V5.text2).frame(maxWidth: .infinity).padding(.vertical, 14)
                            }
                        }
                    }
                    .padding(.vertical, 120)
                    .frame(minHeight: g.size.height)
                }
            }
            Button(action: close) { Image(systemName: "xmark").font(.system(size: 26, weight: .medium)).foregroundColor(.white).frame(width: 56, height: 56) }.padding(.bottom, 24)
        }
    }
}
#endif
