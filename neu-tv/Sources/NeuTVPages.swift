#if os(tvOS)
// FF24 Neu Apple TV (2026-12-21): Suche, Konto und Einstellungen im /neu/-Look (vorher alte Ansichten, Einstellungen ohne Login leer).
import SwiftUI

/// Seitenrahmen rechts neben der Leiste: Titel oben, Inhalt mit /neu/-Abstand.
struct NeuPage<C: View>: View {
    let title: String
    @ViewBuilder let content: () -> C
    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 28) {
                Text(title).font(.tv(42, .bold)).foregroundColor(.white)
                content()
            }
            .padding(.leading, NeuL.left - NeuL.rail).padding(.trailing, 90).padding(.top, 60).padding(.bottom, 120)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(FF.bg.ignoresSafeArea())
    }
}

// MARK: - Suche: Feld, Genres, Ergebnis-Raster (Poster wie Startseite)

struct NeuSearch: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var q = ""
    @State private var genre: String?
    @FocusState private var first: String?
    @Environment(\.neuFocusTick) private var tick

    private var genres: [String] {
        var c: [String: Int] = [:]
        for it in store.web.all { for g in it.genres { c[g, default: 0] += 1 } }
        return c.filter { $0.value >= 5 }.keys.sorted()
    }
    private var results: [Item] {
        if let g = genre { return store.web.all.filter { $0.genres.contains(g) }.sorted { score($0) > score($1) } }
        return searchItems(store.web.all, q)
    }

    var body: some View {
        NeuPage(title: genre ?? "Suchen") {
            TextField("Schauspieler, Titel oder Genre", text: $q)
                .font(.tv(26)).frame(maxWidth: 1200)
                .onChange(of: q) { _ in genre = nil }
            if q.isEmpty && genre == nil {
                Text("Genres").font(.tv(28, .medium)).foregroundColor(.white)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(260), spacing: 20), count: 5), alignment: .leading, spacing: 22) {
                    ForEach(genres, id: \.self) { g in
                        Button { genre = g } label: { NeuChip(label: g) }.buttonStyle(NeuPillStyle())
                            .focused($first, equals: g)
                    }
                }
            } else {
                if genre != nil {
                    Button { genre = nil } label: { NeuChip(label: "‹  Alle Genres") }.buttonStyle(NeuPillStyle())
                }
                if results.isEmpty {
                    Text("Keine Treffer.").font(.tv(30)).foregroundColor(FF.text2)
                } else {
                    NeuGrid(items: results) { router.open($0) }
                }
            }
        }
        .onChange(of: tick) { _ in first = genres.first }
        .task { try? await Task.sleep(nanoseconds: 250_000_000); if first == nil { first = genres.first } }
    }
}

struct NeuChip: View {
    let label: String
    var w: CGFloat = 260
    @Environment(\.isFocused) private var focused
    var body: some View {
        Text(label).font(.tv(23, .medium)).lineLimit(1).minimumScaleFactor(0.8).foregroundColor(focused ? .black : .white)
            .frame(width: w, height: 70)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(focused ? Color.white : FF.surface))
    }
}

/// Poster-Raster (Hochformat), Fokus = blauer Rahmen wie die Reihen.
struct NeuGrid: View {
    let items: [Item]
    let open: (Item) -> Void
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(NeuL.posterW), spacing: 26), count: 8), alignment: .leading, spacing: 34) {
            ForEach(items.prefix(240), id: \.key) { it in
                Button { open(it) } label: { NeuPoster(item: it) }.buttonStyle(NeuPlainStyle())
            }
        }
    }
}

struct NeuPoster: View {
    let item: Item
    @Environment(\.isFocused) private var focused
    var body: some View {
        Img(url: item.poster, fallback: item.card)
            .frame(width: NeuL.posterW, height: NeuL.posterH)
            .background(FF.skel)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(FF.blue, lineWidth: focused ? 4 : 0).padding(-7))
            .scaleEffect(focused ? 1.05 : 1).animation(.easeOut(duration: 0.15), value: focused)
    }
}

// MARK: - Konto: ohne Login QR-Code + E-Mail, mit Login Name/Status/Abmelden

struct NeuAccount: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @FocusState private var qr: Bool
    @Environment(\.neuFocusTick) private var tick
    var body: some View {
        NeuPage(title: "Konto") {
            if let u = store.user {
                HStack(spacing: 30) {
                    Text(String(u.name.prefix(1)).uppercased()).font(.tv(56, .bold)).foregroundColor(.white)
                        .frame(width: 130, height: 130).background(Circle().fill(FF.blue))
                    VStack(alignment: .leading, spacing: 8) {
                        Text(u.name).font(.tv(40, .bold)).foregroundColor(.white)
                        Text(u.email).font(.tv(26)).foregroundColor(FF.text2)
                        Text(u.label.isEmpty ? (u.tier == "user" ? "Kostenloses Konto" : u.tier) : u.label).font(.tv(24, .medium)).foregroundColor(FF.blue)
                    }
                }
                HStack(spacing: 22) {
                    Button { router.switchTab("merkliste") } label: { NeuChip(label: "Merkliste") }.buttonStyle(NeuPillStyle()).focused($qr)
                    Button { router.switchTab("wuensche") } label: { NeuChip(label: "Meine Wünsche") }.buttonStyle(NeuPillStyle())
                    Button { router.switchTab("einstellungen") } label: { NeuChip(label: "Einstellungen") }.buttonStyle(NeuPillStyle())
                    Button { Task { await store.logout() } } label: { NeuChip(label: "Abmelden") }.buttonStyle(NeuPillStyle())
                }
            } else {
                // Owner 21.12.: ohne Anmeldung nur der QR-Code
                // fokussierbar, damit die Leiste nach der Auswahl zugeht und den Code nicht verdeckt
                TVQRLogin().frame(maxWidth: .infinity).focusable().focused($qr)
            }
        }
        .onChange(of: tick) { _ in qr = true }
        .task { try? await Task.sleep(nanoseconds: 250_000_000); qr = true }
    }
}

// MARK: - Einstellungen (immer sichtbar, auch ohne Login)

struct NeuSettings: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @AppStorage("ff24.trailerAuto") private var trailerAuto = true
    @AppStorage("ff24.trailerSound") private var trailerSound = true
    @AppStorage("ff24.snow") private var snow = true
    @FocusState private var first: Bool
    @Environment(\.neuFocusTick) private var tick
    var body: some View {
        NeuPage(title: "Einstellungen") {
            NeuSection(title: "Wiedergabe") {
                NeuToggleRow(title: "Trailer automatisch abspielen", sub: "In der aufgeklappten Karte auf der Startseite", on: $trailerAuto)
                    .focused($first)
                NeuToggleRow(title: "Trailer mit Ton", sub: "Sonst laufen Trailer stumm", on: $trailerSound)
            }
            NeuSection(title: "Darstellung") {
                NeuToggleRow(title: "Schnee im Dezember", sub: "Weihnachtlicher Schneefall über der App", on: $snow)
            }
            NeuSection(title: "Konto") {
                if store.user != nil {
                    Button { Task { await store.logout() } } label: { NeuRow2(title: "Abmelden", sub: store.user?.email ?? "") }.buttonStyle(NeuPlainStyle())
                } else {
                    Button { router.switchTab("konto") } label: { NeuRow2(title: "Anmelden", sub: "Per QR-Code mit dem Handy oder mit E-Mail") }.buttonStyle(NeuPlainStyle())
                }
            }
            NeuSection(title: "Über") {
                NeuRow2(title: "FilmFrei24 Neu (Testversion)", sub: "Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") · basiert auf Nuvio (GPL-3.0)")
            }
        }
        .onChange(of: tick) { _ in first = true }
        .task { try? await Task.sleep(nanoseconds: 250_000_000); first = true }
    }
}

struct NeuSection<C: View>: View {
    let title: String
    @ViewBuilder let content: () -> C
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.tv(23, .medium)).foregroundColor(FF.text2)
            VStack(alignment: .leading, spacing: 12) { content() }
        }
        .frame(maxWidth: 1200, alignment: .leading)
    }
}

struct NeuToggleRow: View {
    let title, sub: String
    @Binding var on: Bool
    var body: some View {
        Button { on.toggle() } label: {
            NeuRow2(title: title, sub: sub, trailing: AnyView(
                Capsule().fill(on ? FF.blue : FF.btn2).frame(width: 70, height: 38)
                    .overlay(Circle().fill(Color.white).frame(width: 31, height: 31).offset(x: on ? 16 : -16))
                    .animation(.easeOut(duration: 0.15), value: on)))
        }
        .buttonStyle(NeuPlainStyle())
    }
}

struct NeuRow2: View {
    let title, sub: String
    var trailing: AnyView? = nil
    @Environment(\.isFocused) private var focused
    var body: some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.tv(25, .medium)).foregroundColor(focused ? .black : .white)
                if !sub.isEmpty { Text(sub).font(.tv(20)).foregroundColor(focused ? .black.opacity(0.7) : FF.text2) }
            }
            Spacer()
            if let t = trailing { t }
        }
        .padding(.horizontal, 30).padding(.vertical, 16)
        .frame(maxWidth: 1200, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(focused ? Color.white : FF.surface))
    }
}

/// Wünsche: bestehende Ansicht, aber mit /neu/-Abstand zur Leiste.
struct NeuWishes: View {
    var body: some View {
        WishesView().padding(.leading, NeuL.left - NeuL.rail).padding(.trailing, 60).padding(.top, 40)
            .background(FF.bg.ignoresSafeArea())
    }
}
#endif
