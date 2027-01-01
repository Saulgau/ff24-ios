#if os(iOS)
import SwiftUI
import PhotosUI

// 2026-12-26 v5 Teil 2: Detail, Suche, Wünsche, Profil, Meine Liste, Einstellungen, Konto, Downloads, Anmeldung.

// MARK: - Detail (IMG_0683–0696, 0730)

struct Detail5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let key: String
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @ObservedObject private var dl = Downloads.shared
    @State private var seasons: [WebSeason] = []
    @State private var cur = 1
    @State private var tab = ""
    @State private var pick = false
    @State private var off: CGFloat = 0
    @State private var drag: CGFloat = 0

    var body: some View {
        if let it = store.web.by[key] { content(it) } else { Spinner5(size: 40).frame(maxWidth: .infinity, maxHeight: .infinity).background(V5.bg) }
    }

    private func content(_ it: Item) -> some View {
        let trailer = it.isSeries ? nil : store.web.trailers[it.id]
        let tabs = (it.isSeries ? ["FOLGEN"] : []) + ["EMPFEHLUNGEN"] + (trailer != nil ? ["EXTRAS"] : []) + ["DETAILS"]
        let lp = store.last(it)
        let started = it.soon == 0 && lp != nil && (it.isSeries || (lp!.pct > 0 && lp!.pct < 95)) && lp!.pos > 10
        let sel = tab.isEmpty ? tabs[0] : tab
        let sw = V5.sw
        return ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 0) {
                    ZStack(alignment: .bottom) {
                        if !it.pc.isEmpty { Img(url: it.pc, fallback: it.poster).frame(width: sw, height: sw * 4 / 3) }
                        else { Img(url: it.hero.isEmpty ? it.card : it.hero, fallback: it.poster).frame(width: sw, height: sw * 9 / 16) }
                        LinearGradient(stops: [.init(color: .clear, location: 0.5), .init(color: V5.bg, location: 1)], startPoint: .top, endPoint: .bottom)
                    }
                    VStack(spacing: 0) {
                        if let t = tag5(it), !t.hasPrefix("Nur ") { TagPill5(t: t == "Neu" ? "Neu hinzugefügt" : t, big: true).padding(.bottom, 10) }   // Sprache steht unten als Kästchen
                        LogoOrTitle(it: it, size: 28, align: .center).frame(maxWidth: 260).frame(height: 84)
                        HStack(spacing: 5) {
                            if !it.fsk.isEmpty { big(it.fsk) }
                            if !it.quality.isEmpty { big(qual5(it.quality)) }   // Owner: echte Qualität (Full HD/HD/SD/4K), nicht immer „HD“
                            big("5.1")
                            if !it.lang.isEmpty { big("Nur \(it.lang)") }
                        }.padding(.top, 12)
                        Text(metaLong5(it)).font(.inter(13)).foregroundColor(V5.text2).multilineTextAlignment(.center).padding(.top, 6)
                        if started, let lp {
                            HStack(spacing: 10) {
                                ZStack(alignment: .leading) { Capsule().fill(Color.white.opacity(0.25)); Capsule().fill(V5.accent).frame(width: (sw - 120) * CGFloat(max(2, min(100, lp.pct))) / 100) }.frame(height: 3)
                                Text(left5(it, lp).components(separatedBy: " · ").last ?? "").font(.inter(11)).foregroundColor(V5.text2)
                            }.padding(.top, 14)
                        }
                        WhiteBtn5(label: it.soon == 1 ? "BALD VERFÜGBAR" : started ? "WEITER" : "ABSPIELEN", enabled: it.soon == 0) { router.playItem(it) }.padding(.top, started ? 10 : 16)
                        HStack(spacing: 26) {
                            if started { act("backward.end.fill", "NEUSTART") { router.playFromStart(it) } }
                            else if let t = trailer { act("film.fill", "TRAILER") { router.trailer(it, t) } }
                            act(store.inList(it) ? "checkmark" : "plus", "MEINE LISTE", tint: store.inList(it) ? V5.accent : .white) {
                                if store.user == nil { router.go(.login(register: false)); return }
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                Task { _ = await store.toggleWatchlist(it) }
                            }
                            if !it.isSeries && it.soon == 0 && !KidsCfg.active { filmDl(it) }
                        }.padding(.top, 14)
                        if started, it.isSeries, let lp, let s = lp.season, let ep = seasons.first(where: { $0.n == s })?.episodes.first(where: { $0.n == (lp.episode ?? 1) }) {
                            Text("S\(s):F\(ep.n) \(ep.title)").font(.inter(16, .bold)).foregroundColor(.white).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 18)
                            if !ep.desc.isEmpty { descText(ep.desc, title: "S\(s):F\(ep.n) \(ep.title)").padding(.top, 6) }
                        } else if !it.desc.isEmpty {
                            descText(it.desc, title: it.title).padding(.top, 18)
                        }
                    }
                    .padding(.horizontal, 20)
                    .offset(y: it.pc.isEmpty ? -34 : -120)
                    .padding(.bottom, it.pc.isEmpty ? -34 : -120)
                    tabBar(tabs, sel)
                    VStack(spacing: 0) {   // VStack statt Group: sonst bekommt JEDE Folgenzeile die Mindesthöhe (riesige Lücken)
                        switch sel {
                        case "FOLGEN": episodes(it)
                        case "EMPFEHLUNGEN": similar(it, sw)
                        case "EXTRAS": extras(it, trailer)
                        default: details(it)
                        }
                    }
                    // Owner 2026-12-27: kurzer Reiter (Extras) darf die Seite nicht nach oben springen lassen – Fläche bleibt hoch
                    .frame(minHeight: UIScreen.main.bounds.height * rcN("detail.tabMinH", 0.9), alignment: .top)
                    Color.clear.frame(height: 110)
                }
                .background(ScrollOffset5 { off = $0 })
                .background(PullDismiss5(onDrag: { v in
                    if v == 0 { withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { drag = 0 } } else { drag = v }
                }, action: closeByPull))
            }
            .background(V5.bg)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .padding(.top, 18)
            // Kopf: Titel beim Scrollen, Teilen + ✕
            HStack(spacing: 18) {
                Spacer()   // Owner 2026-12-27: kein Titeltext oben in der Leiste
                ShareLink(item: URL(string: titleURL(it))!, subject: Text(it.title), message: Text("\(it.title) auf FilmFrei24")) {
                    // Owner 2026-12-27: sichtbar gleich, aber große unsichtbare Trefferfläche (wie die Handy-Tastatur)
                    Image(systemName: "square.and.arrow.up").font(.system(size: 20, weight: .medium)).foregroundColor(.white).frame(width: 52, height: 56).contentShape(Rectangle())
                }
                Button { if !router.path.isEmpty { router.path.removeLast() } } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundColor(.white).frame(width: 30, height: 30).glass5().frame(width: 60, height: 56).contentShape(Rectangle()) }.buttonStyle(Shrink5())
            }
            .padding(.leading, 20).padding(.trailing, 0).frame(height: 56)
            .background(Group { if off < -300 { ZStack { Rectangle().fill(.regularMaterial); V5.bg.opacity(0.45) } } })
            .clipShape(UnevenRoundedTop(r: 12))
            .padding(.top, 18)
        }
        // Runterziehen: ganze Karte folgt dem Finger und wird leicht kleiner (Vorlage)
        .scaleEffect(drag > 0 ? max(0.88, 1 - drag / 1600) : 1, anchor: .top)
        .offset(y: drag)
        .onChange(of: pick) { v in
            guard v else { return }
            pick = false
            router.picker = PickerSpec(options: seasons.map { "Staffel \($0.n)" }, sel: "Staffel \(cur)") { o in cur = Int(o.replacingOccurrences(of: "Staffel ", with: "")) ?? cur }
        }
        .task(id: it.key) {
            if it.isSeries {
                seasons = await store.seasons(it.id)
                if let p = store.last(it), let s = p.season, seasons.contains(where: { $0.n == s }) { cur = s } else { cur = seasons.first?.n ?? 1 }
            }
        }
    }

    private func closeByPull() {
        withAnimation(.easeIn(duration: 0.22)) { drag = UIScreen.main.bounds.height }
        mainAfter(0.22) {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { if !router.path.isEmpty { router.path.removeLast() } }
        }
    }

    private func big(_ t: String) -> some View { Text(tx(t)).font(.inter(13, .bold)).foregroundColor(.white).padding(.horizontal, 6).padding(.vertical, 2).background(RoundedRectangle(cornerRadius: 4).fill(V5.badge)) }

    /// Owner: Beschreibung kleiner, max. 3 Zeilen mit „…“; Tippen öffnet den ganzen Text (Vollbild wie Staffel-Auswahl, ✕ unten)
    private func descText(_ t: String, title: String) -> some View {
        Button { router.textSheet = TextSheet(title: title, text: t) } label: {
            Text(t).font(.inter(15)).foregroundColor(Color(hex: 0xD9DCE1)).lineSpacing(2).lineLimit(3).multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(PressStyle())
    }

    private func act(_ ic: String, _ label: String, tint: Color = .white, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            VStack(spacing: 6) {
                // Vorlage-Video: Symbolwechsel (+ → ✓) dreht/federt statt hart umzuspringen
                Image(systemName: ic).font(.system(size: 22, weight: .semibold)).foregroundColor(tint).frame(height: 26)
                    .id(ic).transition(.asymmetric(insertion: .scale(scale: 0.3).combined(with: .opacity).animation(.spring(response: 0.35, dampingFraction: 0.55)),
                                                   removal: .scale(scale: 1.4).combined(with: .opacity).animation(.easeOut(duration: 0.15))))
                Text(tx(label)).font(.inter(10, .medium)).foregroundColor(.white).multilineTextAlignment(.center)
            }.frame(minWidth: 76, minHeight: 60).contentShape(Rectangle())
            .animation(.spring(response: 0.35, dampingFraction: 0.6), value: ic)
        }.buttonStyle(Shrink5())
    }

    @ViewBuilder private func filmDl(_ it: Item) -> some View {
        let d = dl.item(it.id)
        act(d?.state == "done" ? "checkmark" : (d != nil && d?.state != "failed") ? "arrow.down.circle" : "arrow.down.to.line.compact", d?.state == "done" ? "HERUNTER-\nGELADEN" : "HERUNTER-\nLADEN", tint: d?.state == "done" ? V5.accent : .white) {
            if store.user == nil { router.go(.login(register: false)); return }
            if let d, d.state == "done" { router.playDownload(d); return }
            if d == nil || d?.state == "failed" { Task { if let e = await dl.start(type: "f", id: it.id) { router.toast = e } else { router.toast = "Download gestartet" } } }
            else { router.switchTab("downloads") }
        }
    }

    private func tabBar(_ tabs: [String], _ sel: String) -> some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 30) {
                    ForEach(tabs, id: \.self) { l in
                        Button { withAnimation(.easeOut(duration: 0.25)) { tab = l } } label: {
                            VStack(spacing: 0) {
                                Text(tx(l)).font(.inter(14, .medium)).tracking(1.6).foregroundColor(l == sel ? .white : V5.text2).padding(.vertical, 10)
                                Rectangle().fill(l == sel ? Color.white : .clear).frame(height: 3)
                            }.fixedSize()
                        }
                    }
                }.padding(.horizontal, 20)
            }
            Rectangle().fill(V5.line).frame(height: 1).padding(.horizontal, 20)
        }.padding(.top, 8)
    }

    @ViewBuilder private func episodes(_ it: Item) -> some View {
        episodesHeader(it)
        if seasons.isEmpty { Spinner5(size: 34).frame(height: 160) }
        ForEach(seasons.first { $0.n == cur }?.episodes ?? []) { e in episodeRow(it, e) }
    }

    private func episodesHeader(_ it: Item) -> some View {
        HStack {
            if !seasons.isEmpty {
                Button { pick = true } label: {
                    HStack(spacing: 6) { Text("Staffel \(cur)").font(.inter(15, .medium)); Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)) }
                        .foregroundColor(.white).padding(.leading, 14).padding(.trailing, 12).frame(height: 42).background(Capsule().fill(Color(hex: 0x232A33)))
                }.buttonStyle(Shrink5())
            }
            Spacer()
            if !KidsCfg.active && !seasons.isEmpty {
                Button {
                    if store.user == nil { router.go(.login(register: false)); return }
                    let eps = seasons.first { $0.n == cur }?.episodes.filter(\.ok).map(\.n) ?? []
                    Task { let n = await dl.startSeason(id: it.id, season: cur, episodes: eps); router.toast = n == 0 ? "Alle Folgen sind schon heruntergeladen." : "\(n) Folgen werden heruntergeladen" }
                } label: { HStack(spacing: 8) { Text(tx("Alle downloaden")).font(.inter(15)); Image(systemName: "arrow.down.to.line").font(.system(size: 15, weight: .semibold)) }.foregroundColor(.white) }
            }
        }.padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 8)
    }

    private func episodeRow(_ it: Item, _ e: WebEpisode) -> some View {
        let ep = store.progress.values.first { $0.seriesId == it.id && $0.season == cur && $0.episode == e.n }
        let title: String = e.title.isEmpty ? "Folge \(e.n)" : e.title
        let info: String = !e.ok ? "Bald verfügbar" : (e.min > 0 ? "\(e.min) Min." : "")
        return Button { if e.ok { router.playEpisode(it.id, cur, e.n, start: (ep != nil && ep!.pct < 95) ? ep!.pos : 0) } } label: {
            VStack(alignment: .leading, spacing: rcN("ep.gap", 9)) {
                HStack(spacing: 12) {
                    ZStack(alignment: .bottomLeading) {
                        V5.card
                        Img(url: e.thumb, fallback: it.card)
                        if e.ok { Image(systemName: "play.fill").font(.system(size: 12)).foregroundColor(.black).frame(width: 30, height: 30).background(Circle().fill(Color.white)).frame(maxWidth: .infinity, maxHeight: .infinity) }
                        if let ep { ZStack(alignment: .leading) { Rectangle().fill(Color.white.opacity(0.3)); Rectangle().fill(V5.accent).frame(width: rcN("ep.thumbW", 133) * CGFloat(max(3, min(100, ep.pct))) / 100) }.frame(height: 3) }
                    }.frame(width: rcN("ep.thumbW", 133), height: rcN("ep.thumbW", 133) * 75 / 133).clipShape(RoundedRectangle(cornerRadius: 4))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(e.n). \(title)").font(.inter(14, .bold)).foregroundColor(.white).lineLimit(2).multilineTextAlignment(.leading)
                        HStack(spacing: 6) {
                            Text(info).font(.inter(12)).foregroundColor(V5.text2)
                            if e.ok && !it.fsk.isEmpty { Badge5(t: it.fsk) }
                        }
                    }
                    Spacer()
                    if e.ok && !KidsCfg.active { EpisodeDownloadIcon(id: it.id, season: cur, ep: e.n) }
                }
                if !e.desc.isEmpty && RemoteCfg.on("ep.desc") { Text(e.desc).font(.inter(13)).foregroundColor(V5.text2).lineLimit(Int(rcN("ep.descLines", 3))).multilineTextAlignment(.leading) }
            }.padding(.horizontal, 20).padding(.vertical, rcN("ep.padV", 10))
        }.buttonStyle(PressStyle())
    }

    private func similar(_ it: Item, _ sw: CGFloat) -> some View {
        // Owner 2026-12-26: zuerst alle anderen Teile der Filmreihe (nach Jahr), dann ähnliche Titel
        let parts = it.col == 0 ? [] : store.web.all.filter { $0 != it && $0.col == it.col && $0.soon == 0 }.sorted { $0.year < $1.year }
        let partKeys = Set(parts.map(\.key))
        let rest = store.web.all.filter { $0 != it && !partKeys.contains($0.key) && $0.soon == 0 && $0.isSeries == it.isSeries && $0.genres.contains(where: it.genres.contains) }
            .sorted { Double($0.genres.filter(it.genres.contains).count * 10) + $0.rating > Double($1.genres.filter(it.genres.contains).count * 10) + $1.rating }
        let sim = parts + Array(rest.prefix(max(0, 24 - parts.count)))
        let w = (sw - 60) / 2
        return LazyVGrid(columns: [GridItem(.fixed(w), spacing: 20), GridItem(.fixed(w))], spacing: 20) { ForEach(sim) { Poster5(it: $0, w: w) } }.padding(.top, 16)
    }

    private func extras(_ it: Item, _ trailer: String?) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Button { if let t = trailer { router.trailer(it, t) } } label: {
                HStack(spacing: 12) {
                    ZStack { V5.card; Img(url: it.card.isEmpty ? it.hero : it.card); Image(systemName: "play.fill").font(.system(size: 12)).foregroundColor(.black).frame(width: 30, height: 30).background(Circle().fill(Color.white)) }
                        .frame(width: 133, height: 75).clipShape(RoundedRectangle(cornerRadius: 4))
                    VStack(alignment: .leading, spacing: 3) { Text("Trailer | \(it.title)").font(.inter(14, .bold)).foregroundColor(.white).lineLimit(2); Text(tx("2 Min.")).font(.inter(12)).foregroundColor(V5.text2) }
                    Spacer()
                }
            }
            Text(tx("Schau dir den Trailer zu diesem Titel an.")).font(.inter(13)).foregroundColor(V5.text2)
        }.padding(20)
    }

    private func details(_ it: Item) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(it.title).font(.inter(16, .bold)).foregroundColor(.white)
            if !it.desc.isEmpty { Text(it.desc).font(.inter(14)).foregroundColor(.white).padding(.top, 10) }
            if !it.isSeries { field("Laufzeit:", dur5(it.min)) }
            field("Erscheinungsdatum:", it.isSeries ? [it.year, it.endYear].filter { !$0.isEmpty }.joined(separator: "–") : it.year)
            field("Genre:", it.genres.joined(separator: ", "))
            field("Sprache:", it.lang.isEmpty ? "Deutsch" : "\(it.lang) (kein deutscher Ton)")
            if !it.fsk.isEmpty { Text(tx("Altersfreigabe:")).font(.inter(13)).foregroundColor(V5.text2).padding(.top, 18); Badge5(t: it.fsk, size: 12).padding(.top, 5) }
            Text(tx("Verfügbar in den folgenden Formaten:")).font(.inter(13)).foregroundColor(V5.text2).padding(.top, 18)
            HStack(spacing: 5) { Badge5(t: qual5(it.quality), size: 12); Badge5(t: "5.1", size: 12) }.padding(.top, 5)
            if !it.cast.isEmpty {
                Text(tx("Besetzung:")).font(.inter(13)).foregroundColor(V5.text2).padding(.top, 18)
                ForEach(it.cast.prefix(10), id: \.self) { Text($0).font(.inter(14)).foregroundColor(.white).padding(.top, 3) }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 18)
    }
    @ViewBuilder private func field(_ k: String, _ v: String) -> some View {
        if !v.isEmpty { Text(k).font(.inter(13)).foregroundColor(V5.text2).padding(.top, 18); Text(v).font(.inter(14)).foregroundColor(.white).padding(.top, 3) }
    }
}
private struct DOffKey: PreferenceKey { static var defaultValue: CGFloat = 0; static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() } }
struct UnevenRoundedTop: Shape {
    var r: CGFloat
    func path(in rect: CGRect) -> Path { Path(UIBezierPath(roundedRect: rect, byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: r, height: r)).cgPath) }
}

// MARK: - Suche (IMG_0716–0718)

struct Search5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    @EnvironmentObject var store: Store
    @State private var q = ""
    @FocusState private var focused: Bool
    var body: some View {
        let res = q.trimmingCharacters(in: .whitespaces).isEmpty ? [] : searchItems(store.web.all, q)
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundColor(V5.text2)
                    TextField("", text: $q, prompt: Text(tx("Titel, Schauspieler oder Genre suchen")).foregroundColor(V5.text2)).font(.inter(16)).foregroundColor(.white).focused($focused).submitLabel(.search)
                    if !q.isEmpty { Button { q = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(V5.text2) } }
                }.padding(.horizontal, 12).frame(height: 44).background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0x232A33)))
                if focused || !q.isEmpty { Button("Abbrechen") { q = ""; focused = false }.font(.inter(16)).foregroundColor(.white) }
            }.padding(.horizontal, 10).padding(.top, 60).padding(.bottom, 8)
            ScrollView {
                if q.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        Head5(t: "Beliebte Suchanfragen")
                        hrow { ForEach(Array((store.web.top + store.web.all.filter { $0.soon == 0 }.sorted(by: byScore)).reduce(into: [Item]()) { if !$0.contains($1) { $0.append($1) } }.prefix(20))) { Poster5(it: $0, w: 188) } }
                        Head5(t: "Neu hinzugefügt")
                        hrow { ForEach(Array(store.web.all.filter { $0.soon == 0 }.sorted(by: byAdded).prefix(20))) { Poster5(it: $0, w: 188) } }
                    }
                } else {
                    // Owner 2026-12-26: auch die Suche zeigt Hochformat-Poster (mit Logo), 3 nebeneinander wie die Raster
                    let w = floor((V5.sw - 20 - 16) / 3)
                    if res.isEmpty { Text("Keine Treffer für „\(q)“").font(.inter(16, .medium)).foregroundColor(V5.text2).padding(12) }
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(w), spacing: 8), count: 3), spacing: 10) {
                        ForEach(res) { it in Poster5(it: it, w: w) }
                    }.padding(.horizontal, 10).padding(.top, 8)
                }
                Color.clear.frame(height: 110)
            }
        }.background(V5.bg.ignoresSafeArea())
    }
}
struct SearchCell5: View {
    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let it: Item; let w: CGFloat
    @EnvironmentObject var router: Router
    var body: some View {
        Button { router.open(it) } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack { V5.card; Img(url: it.card.isEmpty ? it.hero : it.card, fallback: it.poster) }.frame(width: w, height: w * 9 / 16).clipShape(RoundedRectangle(cornerRadius: 5))
                Text(it.title).font(.inter(14, .bold)).foregroundColor(.white).lineLimit(1).padding(.top, 7)
                MetaLine5(it: it).padding(.top, 3)
            }
        }.buttonStyle(Shrink5())
    }
}

// MARK: - Wünsche (live-now-Aufbau, IMG_0715)

struct Wishes5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var type = "movie"
    @State private var q = ""
    @State private var res: [J]? = nil
    @State private var mine: [J] = []
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Owner 2026-12-26: kein Lila-Kopf mehr – normale Milchglas-Leiste „Wünsche“ wie die anderen Seiten
                Color.clear.frame(height: 70)
                // Suche: Film · Serie · Doku
                HStack(spacing: 8) {
                    ForEach([("movie", "Film"), ("tv", "Serie"), ("doku", "Doku")], id: \.0) { k, l in
                        Button { type = k; Task { await search() } } label: {
                            Text(tx(l)).font(.inter(15, .medium)).foregroundColor(type == k ? .black : .white).padding(.horizontal, 18).frame(height: 38)
                                .background(Capsule().fill(type == k ? Color.white : V5.chip)).overlay(Capsule().stroke(type == k ? .clear : V5.chipLine))
                        }.buttonStyle(Shrink5())
                    }
                }.padding(.horizontal, 22)
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundColor(V5.text2)
                    TextField("", text: $q, prompt: Text(type == "tv" ? "Welche Serie wünschst du dir?" : type == "doku" ? "Welche Doku wünschst du dir?" : "Welchen Film wünschst du dir?").foregroundColor(V5.text2))
                        .font(.inter(16)).foregroundColor(.white).onChange(of: q) { _ in Task { try? await Task.sleep(nanoseconds: 350_000_000); await search() } }
                }.padding(.horizontal, 12).frame(height: 44).background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0x232A33))).padding(.horizontal, 22).padding(.top, 14)
                if let r = res {
                    let w = (V5.sw - 44 - 20) / 3
                    if r.isEmpty { Text(tx("Keine Treffer gefunden.")).font(.inter(15)).foregroundColor(V5.text2).padding(.horizontal, 22).padding(.top, 16) }
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(w), spacing: 10), count: 3), spacing: 14) {
                        ForEach(Array(r.prefix(18).enumerated()), id: \.offset) { _, o in
                            Button { if store.user == nil { router.go(.login(register: false)) } else { router.switchTab("wuensche-alt") } } label: {
                                VStack(alignment: .leading, spacing: 0) {
                                    ZStack { V5.card; Img(url: o.s("poster")) }.frame(width: w, height: w * 1.5).clipShape(RoundedRectangle(cornerRadius: 6))
                                    Text(o.s("title")).font(.inter(13, .semibold)).foregroundColor(.white).lineLimit(1).padding(.top, 6)
                                    Text(o.s("year")).font(.inter(12)).foregroundColor(V5.text2)
                                }
                            }.buttonStyle(Shrink5())
                        }
                    }.padding(.horizontal, 22).padding(.top, 16)
                }
                // Owner 2026-12-26: Wünsche zeigen NUR Eingabe + eigene Wünsche mit Status (keine Werbe-Reihe, keine Logo-Karten)
                if !mine.isEmpty {
                    Head5(t: "Meine Wünsche")
                    LazyVStack(spacing: 0) {
                        ForEach(Array(mine.prefix(60).enumerated()), id: \.offset) { _, o in wishRow(o) }
                    }
                }
                Color.clear.frame(height: 110)
            }
        }
        .overlay(alignment: .top) { TopBar5(title: "Wünsche", back: nil) }
        .background(V5.bg.ignoresSafeArea())
        .task(id: store.user?.id) {
            guard let uid = store.user?.id else { mine = []; return }
            mine = (await API.getObj("/api/wishlist.php?action=list")).a("items").filter { $0.s("user_id") == uid }
        }
    }
    private func search() async {
        let t = q.trimmingCharacters(in: .whitespaces)
        guard t.count >= 2 else { res = nil; return }
        func load(_ k: String) async -> [J] { (await API.getObj("/api/tmdb.php?q=" + API.enc(t) + "&type=" + k)).a("results") }
        switch type {
        case "doku": res = (await load("movie") + load("tv")).filter { ($0.i("doku") ?? 0) == 1 }
        case "movie": res = (await load("movie")).filter { ($0.i("doku") ?? 0) != 1 }
        default: res = (await load("tv")).filter { ($0.i("doku") ?? 0) != 1 }
        }
    }
    private func wishRow(_ o: J) -> some View {
        let st = o.s("status")
        let p = o.s("poster").hasPrefix("/") ? "https://image.tmdb.org/t/p/w342" + o.s("poster") : o.s("poster")
        let wt = o.s("title").lowercased()
        let hit = store.web.all.first { $0.title.lowercased() == wt } ?? (wt.count > 6 ? store.web.all.first { $0.title.lowercased().hasPrefix(wt) || wt.hasPrefix($0.title.lowercased()) && $0.title.count > 6 } : nil)
        let (label, color): (String, Color) = {
            switch st {
            case "fulfilled": return ("Erfüllt", Color(hex: 0x22C55E))
            case "in_progress": return ("In Bearbeitung", V5.accent)
            case "unavailable": return ("Nicht erfüllbar", V5.red)
            default: return ("Offen", Color(hex: 0x8E8E93))
            }
        }()
        let date = o.s("created").prefix(10).split(separator: "-").reversed().joined(separator: ".")
        return Button { if st == "fulfilled", let hit { router.open(hit) } } label: {
            HStack(spacing: 14) {
                ZStack {
                    // ohne Bild (z. B. Mediathek-Wunsch ohne TMDB) nie leer: Lila-Kachel mit Symbol
                    LinearGradient(colors: [Color(hex: 0x2A1B4A), V5.card], startPoint: .top, endPoint: .bottom)
                    Image(systemName: o.s("type") == "tv" ? "tv" : (o.b("doku") ? "globe.europe.africa" : "film")).font(.system(size: 20)).foregroundColor(V5.text2)
                    Img(url: hit?.poster ?? p, fallback: p)
                }.frame(width: 56, height: 84).clipShape(RoundedRectangle(cornerRadius: 4))
                VStack(alignment: .leading, spacing: 4) {
                    Text(o.s("title")).font(.inter(16, .bold)).foregroundColor(.white).lineLimit(2).multilineTextAlignment(.leading)
                    Text([o.s("year"), date.isEmpty ? "" : "gewünscht am \(date)"].filter { !$0.isEmpty }.joined(separator: " · ")).font(.inter(13)).foregroundColor(V5.text2).lineLimit(1)
                    Text(tx(label)).font(.inter(12, .semibold)).foregroundColor(.white).padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(color)).padding(.top, 2)
                }
                Spacer(minLength: 0)
                if st == "fulfilled" && hit != nil { Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(V5.text2) }
            }.padding(.horizontal, 22).padding(.vertical, 8).contentShape(Rectangle())
        }.buttonStyle(PressStyle())
    }

}

// MARK: - Profil (IMG_0719, 0736) + Meine Liste (IMG_0720)

struct Profile5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @ObservedObject private var kids = Kids.shared
    @State private var askLogout = false
    var body: some View {
        ZStack {
            ScrollView {
                VStack(spacing: 0) {
                    HStack(spacing: 20) {
                        Button { store.user == nil ? router.go(.login(register: false)) : router.go(.konto5) } label: {
                            VStack(spacing: 8) {
                                Avatar(user: store.user, size: 74).padding(5).overlay(Circle().stroke(Color.white, lineWidth: 3))
                                Text(store.user?.name.components(separatedBy: " ").first ?? "Anmelden").font(.inter(15, .semibold)).foregroundColor(.white)
                            }
                        }
                        Button { router.switchTab("kinder") } label: {
                            VStack(spacing: 8) {
                                Image(systemName: kids.on ? "xmark" : "plus").font(.system(size: 28, weight: .medium)).foregroundColor(.white).frame(width: 74, height: 74).glass5().padding(5)
                                Text(kids.on ? "Kinder-Modus\nbeenden" : "Kinder-\nModus").font(.inter(15, .semibold)).foregroundColor(.white).multilineTextAlignment(.center)
                            }
                        }
                    }.padding(.top, 36)
                    Button { store.user == nil ? router.go(.login(register: false)) : router.go(.konto5) } label: {
                        Text(store.user == nil ? "ANMELDEN" : "KONTO BEARBEITEN").font(.inter(15, .bold)).tracking(1.8).foregroundColor(.white).padding(.horizontal, 32).frame(height: 48).glass5(Capsule())
                    }.buttonStyle(Shrink5()).padding(.top, 18).padding(.bottom, 20)
                    row5("Meine Liste") { router.go(.mylist5) }
                    if !kids.on { row5("Downloads") { router.switchTab("downloads") } }
                    row5("Benachrichtigungen", badge: store.unread > 0 ? "\(store.unread)" : nil) { router.switchTab("nachrichten") }
                    row5("App-Einstellungen") { router.go(.appsettings5) }
                    row5("Hilfe-Center") { router.go(.support) }
                    RemotePages5()   // Owner 2026-12-27: zusätzliche Seiten vom Server
                    if store.user != nil { row5("Ausloggen", arrow: false) { askLogout = true } }
                    Text("Version: \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")+\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "")")
                        .font(.inter(15)).foregroundColor(V5.text2).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 20).padding(.top, 18)
                    Color.clear.frame(height: 110)
                }
            }
            if askLogout {
                Dialog5(title: "Möchtest du dich wirklich ausloggen?", text: "Wenn du dich ausloggst, bleiben deine heruntergeladenen Inhalte auf diesem Gerät.", cancel: "Abbrechen", ok: "Ausloggen",
                        onCancel: { askLogout = false }, onOk: { askLogout = false; Task { await store.logout() } })
            }
        }.background(V5.bg.ignoresSafeArea())
    }
}

func row5(_ l: String, badge: String? = nil, arrow: Bool = true, _ a: @escaping () -> Void) -> some View {
    Button(action: a) {
        VStack(spacing: 0) {
            HStack {
                Text(tx(l)).font(.inter(15, .semibold)).foregroundColor(.white)
                Spacer()
                if let badge { Text(badge).font(.inter(12, .bold)).foregroundColor(.white).padding(.horizontal, 7).padding(.vertical, 1).background(Capsule().fill(V5.accent)) }
                if arrow { Image(systemName: "chevron.right").font(.system(size: 15)).foregroundColor(V5.text2) }
            }.frame(height: 54)
            Rectangle().fill(V5.line).frame(height: 1)
        }.padding(.horizontal, 20).contentShape(Rectangle())
    }.buttonStyle(PressStyle())
}

struct Dialog5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let title, text, cancel, ok: String
    let onCancel: () -> Void, onOk: () -> Void
    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea().onTapGesture(perform: onCancel)
            VStack(alignment: .leading, spacing: 0) {
                Text(tx(title)).font(.inter(19, .bold)).foregroundColor(.white)
                Text(text).font(.inter(15)).foregroundColor(V5.text2).padding(.top, 6)
                HStack(spacing: 10) {
                    Button(action: onCancel) { Text(cancel).font(.inter(17, .medium)).foregroundColor(.white).frame(maxWidth: .infinity).frame(height: 48).glass5(Capsule()) }.buttonStyle(Shrink5())
                    Button(action: onOk) { Text(ok).font(.inter(17, .medium)).foregroundColor(.white).frame(maxWidth: .infinity).frame(height: 48).glass5(Capsule()) }.buttonStyle(Shrink5())
                }.padding(.top, 18)
            }.padding(20).background(RoundedRectangle(cornerRadius: 28).fill(.ultraThinMaterial)).padding(.horizontal, 32)
        }
    }
}

struct MyList5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    var body: some View {
        let w = (V5.sw - 44 - 20) / 3
        ZStack(alignment: .top) {
            ScrollView {
                Color.clear.frame(height: 64)
                if store.wlItems.isEmpty { Text(tx("Deine Liste ist leer. Tippe bei einem Titel auf „Meine Liste“, um ihn hier zu speichern.")).font(.inter(15)).foregroundColor(V5.text2).multilineTextAlignment(.center).padding(.top, 120).padding(.horizontal, 20) }
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(w), spacing: 10), count: 3), spacing: 10) { ForEach(store.wlItems) { Poster5(it: $0, w: w, h: w * 187 / 125) } }.padding(.horizontal, 22)
                Color.clear.frame(height: 110)
            }
            TopBar5(title: "Meine Liste", back: { if !router.path.isEmpty { router.path.removeLast() } })
        }.background(V5.bg.ignoresSafeArea())
    }
}

// MARK: - App-Einstellungen (IMG_0721), Konto (IMG_0722), Downloads (IMG_0728)

func section5(_ t: String) -> some View {
    Text(t.uppercased()).font(.inter(11, .medium)).tracking(1.6).foregroundColor(V5.text2).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 13).background(V5.section)
}
struct ToggleRow5: View {
    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    let label: String; var sub: String? = nil; @Binding var on: Bool
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) { Text(tx(label)).font(.inter(15, .semibold)).foregroundColor(.white); if let sub { Text(sub).font(.inter(12)).foregroundColor(V5.text2) } }
                Spacer()
                Toggle("", isOn: $on).labelsHidden().tint(V5.accent)
            }.frame(minHeight: 55).padding(.vertical, 6)
            Rectangle().fill(V5.line).frame(height: 1)
        }.padding(.horizontal, 20)
    }
}

struct AppSettings5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @ObservedObject var dl = Downloads.shared
    @AppStorage("ff24.snow") private var snow = true
    @State private var askDel = false
    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 56)
                    section5("Video-Wiedergabe")
                    ToggleRow5(label: "Forced-Untertitel automatisch", on: $store.subtitlesDefault)
                    ToggleRow5(label: "Schnee im Dezember", on: $snow)
                    section5("Downloads")
                    ToggleRow5(label: "Nur über WLAN downloaden", on: $dl.wifiOnly)
                    row5("Alle Downloads löschen", arrow: false) { if !dl.items.isEmpty { askDel = true } }
                    VStack(alignment: .leading, spacing: 8) {
                        let free = dl.freeBytes, used = dl.items.reduce(Int64(0)) { $0 + $1.bytes }
                        let total = (try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeTotalCapacityKey]).volumeTotalCapacity).flatMap { $0.map(Int64.init) } ?? (free + used)
                        Text(tx("iPhone-Speicher")).font(.inter(15, .semibold)).foregroundColor(.white)
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Rectangle().fill(Color(hex: 0x3A4150))
                                Rectangle().fill(Color.white).frame(width: g.size.width * CGFloat(Double(max(total - free, 0)) / Double(max(total, 1))))
                                Rectangle().fill(V5.accent).frame(width: g.size.width * CGFloat(Double(used) / Double(max(total, 1))))
                            }
                        }.frame(height: 18).padding(.top, 4)
                        legend(.white, "Benutzt: " + Downloads.size(total - free)); legend(V5.accent, "FilmFrei24: " + Downloads.size(used)); legend(Color(hex: 0x3A4150), "Frei: " + Downloads.size(free))
                    }.padding(20)
                    Color.clear.frame(height: 110)
                }
            }
            TopBar5(title: "App-Einstellungen", back: { if !router.path.isEmpty { router.path.removeLast() } })
            if askDel { Dialog5(title: "Alle Downloads löschen?", text: "Alle heruntergeladenen Filme und Folgen werden von diesem Gerät entfernt.", cancel: "Abbrechen", ok: "Löschen", onCancel: { askDel = false }, onOk: { askDel = false; dl.removeAll() }) }
        }.background(V5.bg.ignoresSafeArea())
    }
    private func legend(_ c: Color, _ t: String) -> some View { HStack(spacing: 8) { Rectangle().fill(c).frame(width: 12, height: 12); Text(tx(t)).font(.inter(13)).foregroundColor(.white) } }
}

struct Konto5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var mail = false
    @State private var confirm: (String, String)? = nil
    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 56)
                    KontoEdit5()
                    section5("Anmeldung")
                    VStack(alignment: .leading, spacing: 6) {
                        if store.user?.hasPassword == true { Text(tx("Passwort: **********")).font(.inter(15, .semibold)).foregroundColor(.white) }
                        Button { router.go(.settings) } label: { Text(tx("Passwort ändern")).font(.inter(15, .semibold)).foregroundColor(V5.link) }.padding(.top, 4)
                    }.padding(.horizontal, 16).padding(.vertical, 14)
                    section5("Mitgliedschaft")
                    row5(store.user?.label.isEmpty == false ? store.user!.label : (store.user?.tier == "user" ? "FilmFrei24 Kostenlos" : "FilmFrei24 Unterstützer")) { router.browser("\(BASE)/#/konto") }
                    section5("Einstellungen")
                    ToggleRow5(label: "Neue Filme per E-Mail", sub: "Wir schreiben dir, wenn neue Filme da sind.", on: Binding(get: { mail }, set: { v in mail = v; Task { if !(await API.postObj("/api/email_prefs.php", ["new_films": v])).b("ok") { mail = !v } } }))
                    row5("Weiterschauen leeren") { confirm = ("clear", "Weiterschauen leeren") }
                    row5("Angeschaut-Liste leeren") { confirm = ("clear_watched", "Angeschaut-Liste leeren") }
                    row5("Konto löschen") { router.browser("\(BASE)/#/konto") }
                    Text(tx("Informationen zum Verwalten oder Löschen deines Kontos findest du auf filmfrei24.com unter Konto.")).font(.inter(12)).foregroundColor(V5.text2).padding(20)
                    Color.clear.frame(height: 110)
                }
            }
            TopBar5(title: "Konto bearbeiten", back: { if !router.path.isEmpty { router.path.removeLast() } })
            if let c = confirm {
                Dialog5(title: "\(c.1)?", text: "Das lässt sich nicht rückgängig machen.", cancel: "Abbrechen", ok: "Leeren", onCancel: { confirm = nil }, onOk: {
                    confirm = nil; Task { router.toast = await store.clearProgress(c.0) ? "\(c.1): erledigt" : "Konnte nicht geleert werden" }
                })
            }
        }
        .background(V5.bg.ignoresSafeArea())
        .task { mail = await API.getObj("/api/email_prefs.php").b("new_films") }
    }
}

/// 2026-12-26 Owner: „Konto bearbeiten“ – Profilbild, Name und E-Mail (nur mit Code an die neue Adresse), alles auf dem Server
/// (app.php profile_update / email_change_request / email_change_confirm, Bild über avatar_upload.php) → gilt auf Website und allen Apps.
struct KontoEdit5: View {
    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var name = ""
    @State private var mail = ""
    @State private var code = ""
    @State private var codeFor = ""        // neue Adresse, an die ein Code ging
    @State private var busy = false
    @State private var photo: PhotosPickerItem?
    var body: some View {
        VStack(spacing: 0) {
            PhotosPicker(selection: $photo, matching: .images) {
                ZStack(alignment: .bottomTrailing) {
                    Avatar(user: store.user, size: 96)
                    Image(systemName: "camera.fill").font(.system(size: 13)).foregroundColor(.black).frame(width: 30, height: 30).background(Circle().fill(Color.white))
                }
            }.padding(.top, 20)
            Text(tx("Profilbild ändern")).font(.inter(13, .medium)).foregroundColor(V5.link).padding(.top, 8)

            field("Name") {
                TextField("", text: $name, prompt: Text(tx("Dein Name")).foregroundColor(V5.text2)).textContentType(.name).submitLabel(.done).onSubmit(saveName)
            } action: { if name.trimmingCharacters(in: .whitespaces) != (store.user?.name ?? "") { pill("Speichern", saveName) } }

            field("E-Mail") {
                TextField("", text: $mail, prompt: Text(tx("name@beispiel.de")).foregroundColor(V5.text2)).keyboardType(.emailAddress).textContentType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
            } action: { if !mail.isEmpty && mail.lowercased() != (store.user?.email ?? "").lowercased() && codeFor != mail.lowercased() { pill("Ändern", askMail) } }

            if !codeFor.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Wir haben einen 6-stelligen Code an \(codeFor) geschickt. Gib ihn hier ein, dann wird die neue Adresse übernommen.").font(.inter(13)).foregroundColor(V5.text2).fixedSize(horizontal: false, vertical: true)
                    CodeBoxes5(code: $code, done: confirmMail)
                    HStack {
                        Button("Neuen Code senden", action: askMail).font(.inter(13, .semibold)).foregroundColor(V5.link)
                        Spacer()
                        Button("Abbrechen") { codeFor = ""; code = ""; mail = store.user?.email ?? "" }.font(.inter(13)).foregroundColor(V5.text2)
                    }
                }.padding(.horizontal, 16).padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 16)
        .disabled(busy).opacity(busy ? 0.6 : 1)
        .onAppear { name = store.user?.name ?? ""; mail = store.user?.email ?? "" }
        .onChange(of: photo) { p in
            guard let p else { return }
            Task {
                busy = true; defer { busy = false; photo = nil }
                guard let data = try? await p.loadTransferable(type: Data.self), let img = UIImage(data: data) else { router.toast = "Bild konnte nicht geladen werden"; return }
                // quadratisch zuschneiden + verkleinern (max. 600 px), damit der Upload schnell ist
                let side = min(img.size.width, img.size.height)
                let crop = CGRect(x: (img.size.width - side) / 2, y: (img.size.height - side) / 2, width: side, height: side)
                let out = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 600)).image { _ in
                    img.draw(in: CGRect(x: -crop.minX * 600 / side, y: -crop.minY * 600 / side, width: img.size.width * 600 / side, height: img.size.height * 600 / side))
                }
                guard let jpg = out.jpegData(compressionQuality: 0.88) else { return }
                let d = (try? await API.upload("/api/avatar_upload.php", field: "file", filename: "avatar.jpg", mime: "image/jpeg", data: jpg)) ?? [:]
                if d.b("ok") { await store.refreshMe(); router.toast = "Profilbild gespeichert" } else { router.toast = d.s("error").isEmpty ? "Upload fehlgeschlagen" : d.s("error") }
            }
        }
    }

    private func field<F: View, A: View>(_ label: String, @ViewBuilder _ f: () -> F, @ViewBuilder action: () -> A) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tx(label)).font(.inter(12, .medium)).foregroundColor(V5.text2)
            HStack(spacing: 10) {
                f().font(.inter(16)).foregroundColor(.white)
                action()
            }.padding(.horizontal, 12).frame(height: 48).background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: 0x232A33)))
        }.padding(.horizontal, 16).padding(.top, 18)
    }
    private func pill(_ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Text(tx(t)).font(.inter(13, .bold)).foregroundColor(.black).padding(.horizontal, 14).frame(height: 32).background(Capsule().fill(Color.white)) }.buttonStyle(Shrink5())
    }
    private func saveName() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard n != store.user?.name else { return }
        Task {
            busy = true; defer { busy = false }
            let o = await API.postObj("/api/app.php?action=profile_update", ["name": n])
            if o["user"] is J { store.apply(me: o); router.toast = "Name gespeichert" } else { router.toast = o.s("error").isEmpty ? "Konnte nicht gespeichert werden" : o.s("error") }
        }
    }
    private func askMail() {
        let m = mail.trimmingCharacters(in: .whitespaces).lowercased()
        Task {
            busy = true; defer { busy = false }
            let o = await API.postObj("/api/app.php?action=email_change_request", ["email": m])
            if o.b("ok") { codeFor = m; code = ""; router.toast = "Code gesendet" } else { router.toast = o.s("error").isEmpty ? "Konnte nicht gesendet werden" : o.s("error") }
        }
    }
    private func confirmMail() {
        Task {
            busy = true; defer { busy = false }
            let o = await API.postObj("/api/app.php?action=email_change_confirm", ["code": code])
            if o["user"] is J { store.apply(me: o); codeFor = ""; code = ""; mail = store.user?.email ?? ""; router.toast = "E-Mail-Adresse geändert" }
            else { code = ""; router.toast = o.s("error").isEmpty ? "Code falsch" : o.s("error") }
        }
    }
}

struct Downloads5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    @EnvironmentObject var router: Router
    @ObservedObject var dl = Downloads.shared
    @State private var open: String? = nil
    @State private var edit = false
    @State private var sel: Set<String> = []
    var body: some View {
        let groups = Dictionary(grouping: dl.items.sorted { $0.added > $1.added }, by: { $0.isEpisode ? "s:" + $0.itemId : "f:" + $0.key })
        let order = dl.items.sorted { $0.added > $1.added }.map { $0.isEpisode ? "s:" + $0.itemId : "f:" + $0.key }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        let inOpen = dl.items.filter { "s:" + $0.itemId == open && $0.isEpisode }.sorted { ($0.season ?? 0, $0.ep ?? 0) < ($1.season ?? 0, $1.ep ?? 0) }
        ZStack(alignment: .top) {
            if dl.items.isEmpty {
                VStack(spacing: 0) {
                    Image(systemName: "arrow.down.to.line").font(.system(size: 34)).foregroundColor(V5.text2).frame(width: 84, height: 84).overlay(Circle().stroke(V5.text2, lineWidth: 2))
                    Text(tx("Du hast keine Downloads")).font(.inter(16, .bold)).foregroundColor(.white).padding(.top, 20)
                    Text(tx("Filme und Serien, die downgeloadet wurden, werden hier angezeigt.")).font(.inter(14)).foregroundColor(V5.text2).multilineTextAlignment(.center).padding(.top, 8)
                }.padding(.horizontal, 40).frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Color.clear.frame(height: 56)
                        Text(open != nil ? (inOpen.first?.title ?? "") : "Downloads").font(.inter(26, .bold)).foregroundColor(.white).padding(.leading, 20).padding(.bottom, 14)
                        if open != nil {
                            ForEach(inOpen) { d in dlRow(d, d.sub, series: false) { if edit { toggle(d.key) } else { router.playDownload(d) } } }
                        } else {
                            ForEach(order, id: \.self) { k in
                                let g = groups[k] ?? []
                                if let d = g.first {
                                    dlRow(d, d.isEpisode ? "\(g.count) \(g.count == 1 ? "Folge" : "Folgen") · \(Downloads.size(g.reduce(Int64(0)) { $0 + $1.bytes }))" : (d.state == "done" ? Downloads.size(d.bytes) : d.progressText), series: d.isEpisode, keys: g.map(\.key)) {
                                        if edit { let ks = g.map(\.key); if ks.allSatisfy(sel.contains) { ks.forEach { sel.remove($0) } } else { ks.forEach { sel.insert($0) } } }
                                        else if d.isEpisode { open = k } else if d.state == "done" { router.playDownload(d) }
                                    }
                                }
                            }
                        }
                        Color.clear.frame(height: 160)
                    }
                }
            }
            HStack {
                if edit { Button("Alles auswählen") { sel = Set((open != nil ? inOpen : dl.items).map(\.key)) }.font(.inter(14)).foregroundColor(.white) }
                else { BackCircle5 { if open != nil { open = nil } else if !router.path.isEmpty { router.path.removeLast() } else { router.switchTab("mein") } } }
                Spacer()
                if !dl.items.isEmpty { Button(edit ? "Abbrechen" : "Bearbeiten") { edit.toggle(); sel = [] }.font(.inter(14)).foregroundColor(.white) }
            }.padding(.horizontal, 20).frame(height: 56).background(V5.bg)
            if edit {
                VStack { Spacer()
                    HStack {
                        Text(sel.isEmpty ? "Inhalte zum Entfernen auswählen." : "\(sel.count) ausgewählt").font(.inter(14)).foregroundColor(V5.text2)
                        Spacer()
                        Button { sel.forEach { dl.remove($0) }; sel = []; edit = false } label: { Image(systemName: "trash").font(.system(size: 20)).foregroundColor(sel.isEmpty ? V5.text3 : .white) }
                    }.padding(.horizontal, 20).frame(height: 52).background(Color(hex: 0x2E3540)).padding(.bottom, 60)
                }
            }
        }.background(V5.bg.ignoresSafeArea())
    }
    private func toggle(_ k: String) { if sel.contains(k) { sel.remove(k) } else { sel.insert(k) } }
    private func dlRow(_ d: DLItem, _ sub: String, series: Bool, keys: [String]? = nil, _ a: @escaping () -> Void) -> some View {
        let checked = (keys ?? [d.key]).allSatisfy(sel.contains)
        return Button(action: a) {
            HStack(spacing: 12) {
                ZStack { V5.card; Img(url: d.poster) }.frame(width: 100, height: 56).clipShape(RoundedRectangle(cornerRadius: 4))
                VStack(alignment: .leading, spacing: 2) {
                    Text(d.isEpisode && !series ? (d.sub.isEmpty ? d.title : d.sub) : d.title).font(.inter(14, .bold)).foregroundColor(.white).lineLimit(1)
                    Text(sub).font(.inter(12)).foregroundColor(V5.text2).lineLimit(1)
                }
                Spacer()
                if edit { Image(systemName: checked ? "checkmark.square.fill" : "square").font(.system(size: 22)).foregroundColor(checked ? V5.accent : .white) }
                else if series { Image(systemName: "chevron.right").foregroundColor(V5.text2) }
            }.padding(.horizontal, 20).padding(.vertical, 8).contentShape(Rectangle())
        }.buttonStyle(PressStyle())
    }
}

// MARK: - Anmeldung (IMG_0737–0743)

struct Login5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    var register0 = false
    var onSkip: (() -> Void)? = nil
    var onDone: (() -> Void)? = nil
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var step = 0       // 0 Start, 1 E-Mail, 2 Passwort, 3 Code
    @State private var register = false
    @State private var email = ""
    @State private var name = ""
    @State private var pass = ""
    @State private var code = ""
    @State private var err: String? = nil
    @State private var busy = false
    @State private var showPass = false
    @State private var moreInfo = false

    var body: some View {
        ZStack {
            if step == 0 { welcome.transition(.move(edge: .leading)) }
            else { sheet.transition(.move(edge: .trailing)) }
        }
        .animation(.easeInOut(duration: 0.3), value: step)
        // aus Konto/Route geöffnet (kein onSkip): wie Disney+ direkt E-Mail, Startseite nur beim ersten App-Start
        .onAppear { register = register0; if register0 || onSkip == nil { step = 1 } }
        .onChange(of: store.user?.id) { id in if id != nil { if let onDone { onDone() } else if !router.path.isEmpty { router.path.removeLast() } } }
    }

    private var welcome: some View {
        let posters = Array(store.web.all.filter { !$0.pc.isEmpty && !$0.logo.isEmpty && !$0.doku }.sorted(by: byScore).prefix(20))
        let w = (V5.sw - 12 - 24) / 5
        return ZStack(alignment: .bottom) {
            V5.bg.ignoresSafeArea()
            HStack(alignment: .top, spacing: 6) {
                ForEach(0..<5, id: \.self) { c in
                    VStack(spacing: 6) { ForEach(Array(posters.dropFirst(c * 4).prefix(4))) { Poster5(it: $0, w: w).allowsHitTesting(false) } }
                        .offset(y: c % 2 == 0 ? -w * 0.55 : 0)
                }
            }.padding(.horizontal, 6).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).clipped()
            LinearGradient(stops: [.init(color: V5.bg.opacity(0.15), location: 0), .init(color: V5.bg.opacity(0.5), location: 0.32), .init(color: V5.bg, location: 0.5)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 12) { BrandMark(size: 54); Text(tx("FilmFrei24")).font(.inter(40, .heavy)).foregroundColor(.white) }
                Text(tx("Streame Filme, Serien und Dokus – kostenlos und ohne Abo")).font(.inter(22, .semibold)).foregroundColor(.white).multilineTextAlignment(.center).padding(.top, 18)
                Text(tx("Erstelle und verwalte dein Konto unter")).font(.inter(14)).foregroundColor(.white).padding(.top, 34)
                Text(tx("filmfrei24.com")).font(.inter(20, .medium)).foregroundColor(V5.link).padding(.top, 4)
                WhiteBtn5(label: "EINLOGGEN", icon: nil) { register = false; step = 1 }.padding(.top, 16)
                if let onSkip {
                    Button(action: onSkip) { Text(tx("OHNE KONTO WEITER")).font(.inter(15, .bold)).tracking(1.6).foregroundColor(.white).frame(maxWidth: .infinity).frame(height: 44).glass5(Capsule()) }.buttonStyle(Shrink5()).padding(.top, 10)
                }
                Button { register = true; step = 1 } label: { Text(tx("Noch kein Konto? Kostenlos registrieren")).font(.inter(14, .medium)).foregroundColor(V5.text2) }.padding(.top, 14)
            }.padding(.horizontal, 22).padding(.bottom, 22)
        }
    }

    private var sheet: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                HStack(spacing: 10) { BrandMark(size: 34); Text(tx("FilmFrei24")).font(.inter(26, .heavy)).foregroundColor(.white) }.frame(maxWidth: .infinity, maxHeight: .infinity)
                BackCircle5 { err = nil; if step == 1 && onSkip == nil { if !router.path.isEmpty { router.path.removeLast() } } else { step = step == 3 ? 1 : step - 1 } }.padding(.leading, 16).padding(.top, 10)
            }.frame(height: 150)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) { BrandMark(size: 26); Text(tx("FilmFrei24-Konto")).font(.inter(15, .bold)).foregroundColor(.black) }
                    switch step {
                    case 1:
                        h(register ? "Erstelle dein Konto, um fortzufahren" : "Gib deine E-Mail-Adresse ein, um fortzufahren")
                        p(register ? "Kostenlos – in wenigen Sekunden." : "Logge dich mit deinem FilmFrei24-Konto ein.")
                        if register { field("Name", $name, secure: false) }
                        field("E-Mail-Adresse", $email, secure: false, kb: .emailAddress)
                        errView
                        black("Weiter") { err = (!email.contains("@") || !email.contains(".")) ? "Bitte gib eine gültige E-Mail-Adresse ein." : nil; if err == nil { step = 2 } }
                        if !register { outline("Mit Code per E-Mail anmelden") { Task { await requestCode() } } }
                        link(register ? "Du hast schon ein Konto? Einloggen" : "Noch kein Konto? Kostenlos registrieren") { register.toggle(); err = nil }.padding(.top, 18)
                        link("Mit Google fortfahren") { router.googleLogin() }.padding(.top, 12)
                        Rectangle().fill(Color(hex: 0xD6D6DB)).frame(height: 1).padding(.top, 26)
                        infoText.padding(.top, 22)
                    case 2:
                        h(register ? "Passwort festlegen" : "Passwort eingeben")
                        p(register ? "Lege ein Passwort für dein FilmFrei24-Konto fest:" : "Logge dich mit deinem FilmFrei24-Konto unter Verwendung deiner E-Mail-Adresse ein:")
                        Button { err = nil; step = 1 } label: {
                            (Text(email).font(.inter(14, .bold)).foregroundColor(Color(hex: 0x1B1B1F)) + Text(tx(" (bearbeiten)")).font(.inter(14, .medium)).foregroundColor(Color(hex: 0x6D28D9))).multilineTextAlignment(.leading)
                        }.padding(.top, 4)
                        field("Passwort", $pass, secure: true)
                        Text(tx("(Groß- und Kleinschreibung beachten)")).font(.inter(11)).foregroundColor(Color(hex: 0x6B6B73)).padding(.top, 6)
                        errView
                        black(busy ? "Bitte warten …" : register ? "Konto erstellen" : "Einloggen") { Task { await submit() } }
                        VStack(alignment: .leading, spacing: 0) {
                            Button { withAnimation(.easeInOut(duration: 0.25)) { moreInfo.toggle() } } label: {
                                HStack(spacing: 8) { Text(tx("Weitere Infos zum FilmFrei24-Konto")).font(.inter(14, .medium)); Image(systemName: moreInfo ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill").font(.system(size: 9)) }.foregroundColor(Color(hex: 0x6D28D9))
                            }
                            if moreInfo { infoText.padding(.top, 14).padding(.bottom, 8) }
                        }.padding(.vertical, moreInfo ? 16 : 0).padding(.horizontal, moreInfo ? 16 : 0)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0xF1F1F4)).opacity(moreInfo ? 1 : 0)).padding(.horizontal, moreInfo ? -16 : 0).padding(.top, 18)
                        if !register { link("Probleme beim Einloggen? Lass dir einen Einmalcode senden") { Task { await requestCode() } }.padding(.top, 18) }
                        if !register { link("Passwort vergessen?") { router.go(.forgot) }.padding(.top, 12) }
                    default:
                        h("Einmalcode eingeben")
                        p("Gib den 6-stelligen Code ein, den wir an \(email) gesendet haben, um deine E-Mail-Adresse zu bestätigen. Bitte schau auch im Spam-Ordner nach. Der Code läuft in 15 Minuten ab.")
                        CodeBoxes5(code: $code) { Task { await codeLogin() } }.padding(.top, 22)
                        errView
                        black(busy ? "Bitte warten …" : "Weiter") { Task { await codeLogin() } }
                        outline("Abbrechen") { err = nil; step = 1 }
                        Text(tx("Ungültiger Code oder hast du keine E-Mail erhalten?")).font(.inter(13)).foregroundColor(Color(hex: 0x3A3A40)).padding(.top, 18)
                        link("Erneut senden") { Task { await requestCode() } }
                    }
                }.padding(24)
            }
            .background(Color.white)
            .clipShape(UnevenRoundedTop(r: 22))
        }
        .background(LinearGradient(colors: [Color(hex: 0x14102A), Color(hex: 0x221447)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .overlay { errSheet }
        .animation(.easeOut(duration: 0.25), value: err)
    }

    private var infoText: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tx("Ein Konto für alle Geräte")).font(.inter(15, .semibold)).foregroundColor(Color(hex: 0x4A4A52))
            Text(tx("Mit deinem FilmFrei24-Konto meldest du dich auf iPhone, iPad, Apple TV, Android und im Browser an – Meine Liste und Weiterschauen sind überall gleich.")).font(.inter(13)).foregroundColor(Color(hex: 0x6B6B73)).lineSpacing(4)
        }
    }

    @ViewBuilder private var errSheet: some View {
        if let e = err {
            ZStack(alignment: .bottom) {
                Color.black.opacity(0.45).ignoresSafeArea().onTapGesture { err = nil }
                VStack(alignment: .leading, spacing: 0) {
                    Text(e.contains("E-Mail und Passwort") || e.contains("fehlgeschlagen") ? "Einloggen nicht möglich" : "Bitte prüfen").font(.inter(24, .semibold)).foregroundColor(Color(hex: 0x1B1B1F))
                    Text(e).font(.inter(15)).foregroundColor(Color(hex: 0x3A3A40)).padding(.top, 12)
                    black("Erneut versuchen") { err = nil }.padding(.top, 8).padding(.bottom, 10)
                }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
                .background(UnevenRoundedTop(r: 22).fill(Color.white).ignoresSafeArea(edges: .bottom))
            }.transition(.opacity)
        }
    }

    private func h(_ t: String) -> some View { Text(tx(t)).font(.inter(26, .semibold)).foregroundColor(Color(hex: 0x1B1B1F)).padding(.top, 26) }
    private func p(_ t: String) -> some View { Text(tx(t)).font(.inter(14)).foregroundColor(Color(hex: 0x3A3A40)).padding(.top, 12) }
    private func link(_ t: String, _ a: @escaping () -> Void) -> some View { Button(action: a) { Text(tx(t)).font(.inter(14, .medium)).foregroundColor(Color(hex: 0x6D28D9)) } }
    private var errView: some View { EmptyView() }
    private func black(_ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Text(tx(t)).font(.inter(15, .semibold)).foregroundColor(.white).frame(maxWidth: .infinity).frame(height: 48).background(Capsule().fill(Color(hex: 0x0B0B0F))) }.buttonStyle(Shrink5()).padding(.top, 20)
    }
    private func outline(_ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Text(tx(t)).font(.inter(15, .semibold)).foregroundColor(.black).frame(maxWidth: .infinity).frame(height: 48).overlay(Capsule().stroke(Color(hex: 0x0B0B0F), lineWidth: 1)) }.buttonStyle(Shrink5()).padding(.top, 12)
    }
    private func field(_ hint: String, _ b: Binding<String>, secure: Bool, kb: UIKeyboardType = .default) -> some View {
        let up = !b.wrappedValue.isEmpty || secure
        return HStack(spacing: 10) {
            ZStack(alignment: .leading) {
                Text(hint).font(.inter(up ? 12 : 15)).foregroundColor(Color(hex: 0x6B6B73)).offset(y: up ? -15 : 0).allowsHitTesting(false)
                Group {
                    if secure && !showPass { SecureField("", text: b) }
                    else { TextField("", text: b).keyboardType(kb).textInputAutocapitalization(.never).autocorrectionDisabled() }
                }.font(.inter(15)).foregroundColor(.black).offset(y: up ? 8 : 0)
            }
            if secure {
                Button { showPass.toggle() } label: { Image(systemName: showPass ? "eye" : "eye.slash").font(.system(size: 18)).foregroundColor(Color(hex: 0x6B6B73)) }
            }
        }
        .animation(.easeOut(duration: 0.15), value: up)
        .padding(.horizontal, 16).frame(height: 62).background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0xEDEDF0))).padding(.top, 22)
    }

    private func submit() async {
        err = register && name.trimmingCharacters(in: .whitespaces).count < 2 ? "Bitte gib deinen Namen ein." : pass.count < (register ? 6 : 1) ? (register ? "Passwort mindestens 6 Zeichen." : "Bitte gib dein Passwort ein.") : nil
        if err != nil { return }
        busy = true
        do {
            if register { try await store.register(name: name, email: email, password: pass) } else { try await store.login(email: email, password: pass) }
            if store.user == nil { err = "Anmeldung fehlgeschlagen. Bitte prüfe E-Mail und Passwort." }
        } catch { err = error.localizedDescription }
        busy = false
    }
    private func requestCode() async {
        err = (!email.contains("@") || !email.contains(".")) ? "Bitte gib eine gültige E-Mail-Adresse ein." : nil
        if err != nil { return }
        busy = true
        do { _ = try await API.post("/api/app.php?action=code_request", ["email": email]); code = ""; step = 3 } catch { err = error.localizedDescription }
        busy = false
    }
    private func codeLogin() async {
        guard code.count == 6 else { err = "Bitte gib den 6-stelligen Code ein."; return }
        busy = true
        do {
            let o = try await API.post("/api/app.php?action=code_login", ["email": email, "code": code]) as? J ?? [:]
            store.apply(me: o)
            if store.user == nil { err = "Anmeldung fehlgeschlagen." }
        } catch { err = error.localizedDescription }
        busy = false
    }
}

struct CodeBoxes5: View {

    @ObservedObject var rc = RemoteCfg.live   // Server-Einstellungen live
    @Binding var code: String
    let done: () -> Void
    @FocusState private var f: Bool
    var body: some View {
        ZStack {
            TextField("", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode).focused($f).opacity(0.01)
                .onChange(of: code) { v in let d = String(v.filter(\.isNumber).prefix(6)); if d != v { code = d }; if d.count == 6 { done() } }
            HStack(spacing: 14) {
                ForEach(0..<6, id: \.self) { i in
                    Text(i < code.count ? String(Array(code)[i]) : "").font(.inter(22, .semibold)).foregroundColor(.black).frame(maxWidth: .infinity).frame(height: 62).background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0xEDEDF0)))
                }
            }.contentShape(Rectangle()).onTapGesture { f = true }
        }.onAppear { f = true }
    }
}
#endif
