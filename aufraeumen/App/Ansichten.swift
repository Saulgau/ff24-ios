import Photos
import SwiftUI

// MARK: - Startseite

struct StartView: View {
    @EnvironmentObject var store: Store
    @State private var einstellungen = false

    var muell: [String] {
        var gesehen = Set<String>()
        return [Kategorie.screenshots, .unscharf, .dunkel, .dokumente].flatMap { store.ergebnis.vorschlag($0) }
            .filter { gesehen.insert($0).inserted }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    KopfKarte()
                    if store.zugriff == .begrenzt { BegrenztHinweis() }
                    if !muell.isEmpty && !store.scannt {
                        NavigationLink(value: Route.schnell(muell, "Schnell aufräumen")) {
                            SchnellKarte(anzahl: muell.count)
                        }
                        .buttonStyle(.plain)
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                        ForEach(Kategorie.allCases) { k in
                            NavigationLink(value: Route.kategorie(k)) { KategorieKarte(kat: k) }
                                .buttonStyle(.plain)
                        }
                    }
                    Label("Die KI läuft komplett auf deinem iPhone. Keine Fotos verlassen das Gerät.", systemImage: "lock.shield")
                        .font(.footnote).foregroundStyle(.secondary).padding(.top, 6)
                }
                .padding(16)
            }
            .background(Theme.hintergrund.ignoresSafeArea())
            .navigationTitle("Aufräumen")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { einstellungen = true } label: { Image(systemName: "slider.horizontal.3") }
                }
            }
            .navigationDestination(for: Route.self) { r in
                switch r {
                case .kategorie(let k): KategorieView(kat: k)
                case .schnell(let ids, let titel): SchnellView(ids: ids, titel: titel)
                }
            }
            .sheet(isPresented: $einstellungen) { EinstellungenView() }
        }
    }
}

struct KopfKarte: View {
    @EnvironmentObject var store: Store

    var body: some View {
        let e = store.ergebnis
        let moeglich = store.bytes(Array(Set(Kategorie.allCases.flatMap { e.vorschlag($0) })))
        let anteil = e.gesamtBytes > 0 ? min(1, Double(moeglich) / Double(e.gesamtBytes)) : 0
        VStack(spacing: 16) {
            HStack(spacing: 20) {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.08), lineWidth: 14)
                    Circle().trim(from: 0, to: store.scannt ? store.fortschritt : anteil)
                        .stroke(AngularGradient(colors: [Theme.akzent, Theme.tuerkis, Theme.akzent], center: .center),
                                style: StrokeStyle(lineWidth: 14, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeInOut(duration: 0.4), value: store.fortschritt)
                    VStack(spacing: 0) {
                        Text(store.scannt ? "\(Int(store.fortschritt * 100))%" : "\(Int(anteil * 100))%")
                            .font(.title2.bold().monospacedDigit())
                        Text(store.scannt ? "geprüft" : "Ballast").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 104, height: 104)

                VStack(alignment: .leading, spacing: 6) {
                    if store.scannt {
                        Text("KI analysiert …").font(.title3.bold())
                        Text(store.fortschrittText).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    } else {
                        Text(Format.bytes(moeglich)).font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.verlauf)
                        Text("können frei werden").font(.subheadline).foregroundStyle(.secondary)
                        Text("\(e.fotos) Fotos · \(e.videos) Videos · \(Format.bytes(e.gesamtBytes))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            if !store.scannt {
                HStack {
                    if store.freigegeben > 0 {
                        Label("Schon frei: \(Format.bytes(store.freigegeben))", systemImage: "checkmark.seal.fill")
                            .font(.caption.bold()).foregroundStyle(Theme.tuerkis)
                    }
                    Spacer()
                    Button { store.scannen() } label: {
                        Label("Neu scannen", systemImage: "arrow.clockwise")
                            .font(.subheadline.bold())
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(Theme.verlauf, in: Capsule())
                            .foregroundStyle(.white)
                    }
                }
            }
        }
        .padding(18)
        .background(Theme.karte, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.white.opacity(0.08)))
    }
}

struct BegrenztHinweis: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Nur ausgewählte Fotos freigegeben").font(.subheadline.bold())
                Text("Für alle Fotos in den Einstellungen „Vollzugriff“ wählen.").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Ändern") {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            }
            .font(.caption.bold())
        }
        .padding(14)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct SchnellKarte: View {
    let anzahl: Int
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "hand.draw.fill").font(.title2).foregroundStyle(.white)
                .frame(width: 48, height: 48).background(Theme.verlauf, in: RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 2) {
                Text("Schnell aufräumen").font(.headline)
                Text("\(anzahl) Vorschläge wischen: links löschen, rechts behalten")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.secondary)
        }
        .padding(14)
        .background(Theme.karte, in: RoundedRectangle(cornerRadius: 20))
    }
}

struct KategorieKarte: View {
    @EnvironmentObject var store: Store
    let kat: Kategorie

    var body: some View {
        let ids = store.ergebnis.vorschlag(kat)
        let farbe = Color(kat.farbe)
        let gruppen = store.ergebnis.gruppen(kat).count
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: kat.symbol).font(.headline).foregroundStyle(farbe)
                    .frame(width: 38, height: 38).background(farbe.opacity(0.18), in: Circle())
                Spacer()
                if let erste = vorschauID {
                    Thumb(id: erste, seite: 44).frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            Text(kat.titel).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.8)
            Text(store.scannt && ids.isEmpty ? "…" : kat.istGruppe ? "\(gruppen) Gruppen · \(ids.count)" : "\(ids.count) Stück")
                .font(.caption).foregroundStyle(.secondary)
            Text(Format.bytes(store.bytes(ids))).font(.callout.bold()).foregroundStyle(farbe)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.karte, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(farbe.opacity(0.15)))
    }

    var vorschauID: String? {
        kat.istGruppe ? store.ergebnis.gruppen(kat).first?.best : store.ergebnis.vorschlag(kat).first
    }
}

// MARK: - Vorschaubild

struct Thumb: View {
    let id: String
    var seite: CGFloat = 200
    var fit = false
    @State private var bild: UIImage?

    var body: some View {
        ZStack {
            if !fit { Color.white.opacity(0.06) }
            if let bild {
                Image(uiImage: bild).resizable().aspectRatio(contentMode: fit ? .fit : .fill)
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .task(id: id) {
            bild = await Fotos.bild(id, seite: seite * UIScreen.main.scale, fit: fit)
        }
    }
}

struct Kachel: View {
    let id: String
    let info: AssetInfo?
    let gewaehlt: Bool

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay(Thumb(id: id, seite: 130))
            .clipped()
            .overlay(alignment: .bottomLeading) {
                if let info {
                    HStack(spacing: 3) {
                        if info.isVideo {
                            Image(systemName: "play.fill")
                            Text(Format.dauer(info.duration))
                        } else if let l = info.labels.first {
                            Image(systemName: "sparkle")
                            Text(LabelText.name(l.id)).lineLimit(1)
                        }
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(.black.opacity(0.55), in: Capsule())
                    .padding(5)
                }
            }
            .overlay(alignment: .topTrailing) {
                Image(systemName: gewaehlt ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(gewaehlt ? Color.white : Color.white.opacity(0.85), gewaehlt ? Color.red : Color.clear)
                    .shadow(radius: 2)
                    .padding(6)
            }
            .overlay(gewaehlt ? Color.red.opacity(0.18) : Color.clear)
            .contentShape(Rectangle())
    }
}

// MARK: - Kategorie

struct KategorieView: View {
    let kat: Kategorie
    var body: some View {
        Group {
            if kat.istGruppe { GruppenView(kat: kat) } else { RasterView(kat: kat) }
        }
        .background(Theme.hintergrund.ignoresSafeArea())
        .navigationTitle(kat.titel)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct LoeschLeiste: View {
    let anzahl: Int
    let bytes: Int64
    let aktion: () -> Void
    var body: some View {
        Button(action: aktion) {
            HStack {
                Image(systemName: "trash.fill")
                Text("\(anzahl) löschen").bold()
                Spacer()
                Text(Format.bytes(bytes)).monospacedDigit()
            }
            .padding(.horizontal, 20).padding(.vertical, 16)
            .background(LinearGradient(colors: [.red, .pink], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 18))
            .foregroundStyle(.white)
        }
        .padding(.horizontal, 16).padding(.bottom, 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

struct RasterView: View {
    @EnvironmentObject var store: Store
    let kat: Kategorie
    @State private var auswahl: Set<String> = []
    @State private var detail: IDBox?

    var ids: [String] { store.ergebnis.vorschlag(kat) }

    var body: some View {
        let spalten = Array(repeating: GridItem(.flexible(), spacing: 3), count: 3)
        ScrollView {
            Text(kat.erklaerung).font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 10)
            if ids.isEmpty {
                LeerHinweis()
            }
            LazyVGrid(columns: spalten, spacing: 3) {
                ForEach(ids, id: \.self) { id in
                    Kachel(id: id, info: store.infos[id], gewaehlt: auswahl.contains(id))
                        .onTapGesture { umschalten(id) }
                        .onLongPressGesture { detail = IDBox(id: id) }
                }
            }
            Text("Antippen = auswählen · Gedrückt halten = groß ansehen")
                .font(.caption2).foregroundStyle(.secondary).padding(.vertical, 14)
            Color.clear.frame(height: 80)
        }
        .overlay(alignment: .bottom) {
            if !auswahl.isEmpty {
                LoeschLeiste(anzahl: auswahl.count, bytes: store.bytes(Array(auswahl))) {
                    let weg = Array(auswahl)
                    Task { if await store.loeschen(weg) { auswahl = [] } }
                }
            }
        }
        .animation(.spring(duration: 0.3), value: auswahl.isEmpty)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { auswahl = Set(ids) } label: { Label("Alle auswählen", systemImage: "checkmark.circle") }
                    Button { auswahl = [] } label: { Label("Auswahl aufheben", systemImage: "circle") }
                    if !ids.isEmpty {
                        NavigationLink(value: Route.schnell(ids, kat.titel)) {
                            Label("Einzeln durchwischen", systemImage: "hand.draw")
                        }
                    }
                    if !auswahl.isEmpty {
                        Button { store.behalte(Array(auswahl)); auswahl = [] } label: {
                            Label("Auswahl behalten (nicht mehr zeigen)", systemImage: "heart")
                        }
                    }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .sheet(item: $detail) { b in DetailView(id: b.id) }
        .onReceive(store.$ergebnis) { e in auswahl.formIntersection(e.vorschlag(kat)) }
    }

    func umschalten(_ id: String) {
        if auswahl.contains(id) { auswahl.remove(id) } else { auswahl.insert(id) }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

struct LeerHinweis: View {
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: store.scannt ? "hourglass" : "checkmark.seal.fill")
                .font(.system(size: 44)).foregroundStyle(Theme.verlauf)
            Text(store.scannt ? "Die KI prüft noch …" : "Alles sauber!").font(.headline)
        }
        .padding(.vertical, 60)
    }
}

struct GruppenView: View {
    @EnvironmentObject var store: Store
    let kat: Kategorie
    @State private var auswahl: Set<String> = []
    @State private var vorbelegt = false
    @State private var detail: IDBox?

    var gruppen: [FotoGruppe] { store.ergebnis.gruppen(kat) }

    var body: some View {
        ScrollView {
            Text(kat.erklaerung).font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 10)
            if gruppen.isEmpty { LeerHinweis() }
            LazyVStack(spacing: 14) {
                ForEach(gruppen) { g in
                    GruppeZeile(gruppe: g, auswahl: $auswahl) { detail = IDBox(id: $0) }
                }
            }
            .padding(16)
            Color.clear.frame(height: 80)
        }
        .overlay(alignment: .bottom) {
            if !auswahl.isEmpty {
                LoeschLeiste(anzahl: auswahl.count, bytes: store.bytes(Array(auswahl))) {
                    let weg = Array(auswahl)
                    Task { if await store.loeschen(weg) { auswahl = [] } }
                }
            }
        }
        .animation(.spring(duration: 0.3), value: auswahl.isEmpty)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { auswahl = Set(store.ergebnis.vorschlag(kat)) } label: {
                        Label("Überall nur das Beste behalten", systemImage: "star")
                    }
                    Button { auswahl = [] } label: { Label("Auswahl aufheben", systemImage: "circle") }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .sheet(item: $detail) { b in DetailView(id: b.id) }
        .onAppear {
            if !vorbelegt { auswahl = Set(store.ergebnis.vorschlag(kat)); vorbelegt = true }
        }
        .onReceive(store.$ergebnis) { e in
            auswahl.formIntersection(e.gruppen(kat).flatMap(\.ids))
        }
    }
}

struct GruppeZeile: View {
    @EnvironmentObject var store: Store
    let gruppe: FotoGruppe
    @Binding var auswahl: Set<String>
    let ansehen: (String) -> Void

    var body: some View {
        let andere = gruppe.ids.filter { $0 != gruppe.best }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(gruppe.ids.count) Fotos").font(.subheadline.bold())
                Text(Format.datum(store.infos[gruppe.best]?.date ?? 0)).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Beste behalten") { auswahl.formUnion(andere); auswahl.remove(gruppe.best) }
                    .font(.caption.bold())
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(gruppe.ids, id: \.self) { id in
                        let gewaehlt = auswahl.contains(id)
                        Thumb(id: id, seite: 140)
                            .frame(width: 112, height: 150)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .overlay(RoundedRectangle(cornerRadius: 14)
                                .stroke(gewaehlt ? Color.red : (id == gruppe.best ? Theme.tuerkis : .clear), lineWidth: 3))
                            .overlay(alignment: .topTrailing) {
                                Image(systemName: gewaehlt ? "trash.circle.fill" : "checkmark.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(.white, gewaehlt ? Color.red : Theme.tuerkis)
                                    .padding(6)
                            }
                            .overlay(alignment: .bottomLeading) {
                                if id == gruppe.best {
                                    Label("Bestes", systemImage: "star.fill")
                                        .font(.system(size: 10, weight: .bold))
                                        .padding(.horizontal, 6).padding(.vertical, 3)
                                        .background(Theme.tuerkis, in: Capsule())
                                        .foregroundStyle(.black)
                                        .padding(6)
                                }
                            }
                            .onTapGesture {
                                if gewaehlt { auswahl.remove(id) } else { auswahl.insert(id) }
                                UISelectionFeedbackGenerator().selectionChanged()
                            }
                            .onLongPressGesture { ansehen(id) }
                    }
                }
            }
        }
        .padding(14)
        .background(Theme.karte, in: RoundedRectangle(cornerRadius: 20))
    }
}

// MARK: - Schnell aufräumen (wischen)

struct SchnellView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let ids: [String]
    let titel: String
    @State private var index = 0
    @State private var loeschen: [String] = []
    @State private var behalten: [String] = []
    @State private var versatz: CGSize = .zero
    @State private var verlauf: [Bool] = []   // true = gelöscht markiert

    var body: some View {
        VStack(spacing: 16) {
            if index < ids.count {
                Text("\(index + 1) / \(ids.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                karte(ids[index])
                    .id(ids[index])
                    .offset(versatz)
                    .rotationEffect(.degrees(Double(versatz.width / 18)))
                    .gesture(DragGesture()
                        .onChanged { versatz = $0.translation }
                        .onEnded { g in
                            if g.translation.width < -110 { weiter(loeschen: true) }
                            else if g.translation.width > 110 { weiter(loeschen: false) }
                            else { withAnimation(.spring()) { versatz = .zero } }
                        })
                HStack(spacing: 34) {
                    rund("arrow.uturn.backward", .gray, gross: false) { zurueck() }.disabled(verlauf.isEmpty)
                    rund("xmark", .red, gross: true) { weiter(loeschen: true) }
                    rund("heart.fill", Theme.tuerkis, gross: true) { weiter(loeschen: false) }
                    rund("magnifyingglass", .gray, gross: false) { detail = IDBox(id: ids[index]) }
                }
            } else {
                Spacer()
                Image(systemName: "checkmark.seal.fill").font(.system(size: 70)).foregroundStyle(Theme.verlauf)
                Text("Alle durchgesehen!").font(.title2.bold())
                Text(loeschen.isEmpty ? "Nichts zum Löschen markiert." : "\(loeschen.count) Fotos zum Löschen markiert.")
                    .foregroundStyle(.secondary)
                Spacer()
            }
            if !loeschen.isEmpty {
                LoeschLeiste(anzahl: loeschen.count, bytes: store.bytes(loeschen)) {
                    let weg = loeschen
                    Task {
                        if await store.loeschen(weg) {
                            store.behalte(behalten)
                            behalten = []
                            loeschen = []
                            if index >= ids.count { dismiss() }
                        }
                    }
                }
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.hintergrund.ignoresSafeArea())
        .navigationTitle(titel)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $detail) { b in DetailView(id: b.id) }
        .onDisappear { store.behalte(behalten) }
    }

    @State private var detail: IDBox?

    func karte(_ id: String) -> some View {
        let info = store.infos[id]
        return ZStack(alignment: .bottom) {
            Thumb(id: id, seite: 700, fit: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(alignment: .leading, spacing: 8) {
                if let info {
                    Text("\(Format.datum(info.date)) · \(Format.bytes(info.bytes))").font(.caption.bold())
                    KILabelLeiste(labels: info.labels)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom))
        }
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .overlay(alignment: .topLeading) {
            Stempel(text: "BEHALTEN", farbe: Theme.tuerkis).opacity(Double(max(0, versatz.width) / 110)).padding(20)
        }
        .overlay(alignment: .topTrailing) {
            Stempel(text: "LÖSCHEN", farbe: .red).opacity(Double(max(0, -versatz.width) / 110)).padding(20)
        }
        .padding(.horizontal, 16)
    }

    func rund(_ symbol: String, _ farbe: Color, gross: Bool, aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            Image(systemName: symbol)
                .font(gross ? .title.bold() : .title3)
                .frame(width: gross ? 70 : 50, height: gross ? 70 : 50)
                .background(farbe.opacity(0.18), in: Circle())
                .foregroundStyle(farbe)
        }
    }

    func weiter(loeschen markieren: Bool) {
        guard index < ids.count else { return }
        let id = ids[index]
        if markieren { loeschen.append(id) } else { behalten.append(id) }
        verlauf.append(markieren)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.easeIn(duration: 0.2)) { versatz = CGSize(width: markieren ? -600 : 600, height: 0) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            index += 1
            versatz = .zero
        }
    }

    func zurueck() {
        guard let letzt = verlauf.popLast(), index > 0 else { return }
        index -= 1
        let id = ids[index]
        if letzt { loeschen.removeAll { $0 == id } } else { behalten.removeAll { $0 == id } }
    }
}

struct Stempel: View {
    let text: String
    let farbe: Color
    var body: some View {
        Text(text).font(.title2.weight(.heavy))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(farbe, lineWidth: 4))
            .foregroundStyle(farbe)
            .rotationEffect(.degrees(text == "LÖSCHEN" ? 12 : -12))
    }
}

struct KILabelLeiste: View {
    let labels: [KILabel]
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles").font(.caption).foregroundStyle(Theme.tuerkis)
                if labels.isEmpty {
                    Text("KI: nichts Eindeutiges erkannt").font(.caption)
                }
                ForEach(labels, id: \.self) { l in
                    Text("\(LabelText.name(l.id)) \(Int(l.conf * 100))%")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Color.white.opacity(0.15), in: Capsule())
                }
            }
        }
    }
}

// MARK: - Detail

struct DetailView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let id: String

    var body: some View {
        let info = store.infos[id]
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Thumb(id: id, seite: 1200, fit: true)
                        .frame(maxWidth: .infinity, minHeight: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                    if let info {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Was die KI sieht").font(.headline)
                            if info.labels.isEmpty {
                                Text(info.isVideo ? "Videos werden nur nach Größe bewertet." : "Nichts Eindeutiges erkannt.")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            ForEach(info.labels, id: \.self) { l in
                                HStack {
                                    Text(LabelText.name(l.id))
                                    Spacer()
                                    ProgressView(value: Double(l.conf)).frame(width: 110).tint(Theme.tuerkis)
                                    Text("\(Int(l.conf * 100))%").font(.caption.monospacedDigit()).frame(width: 40, alignment: .trailing)
                                }
                                .font(.subheadline)
                            }
                        }
                        .padding(16)
                        .background(Theme.karte, in: RoundedRectangle(cornerRadius: 18))

                        VStack(spacing: 10) {
                            Zeile("Aufgenommen", Format.datum(info.date))
                            Zeile("Auflösung", "\(info.w) × \(info.h)")
                            Zeile("Größe", Format.bytes(info.bytes))
                            if info.isVideo {
                                Zeile("Länge", Format.dauer(info.duration))
                            } else if info.analysed {
                                Zeile("Schärfe", bewertung(info.sharp, grenzen: [25, 60, 150]))
                                Zeile("Helligkeit", "\(Int(info.bright * 100)) %")
                            }
                            if info.isScreenshot { Zeile("Art", "Screenshot") }
                            if info.isFavorite { Zeile("Favorit", "Ja ❤️") }
                        }
                        .padding(16)
                        .background(Theme.karte, in: RoundedRectangle(cornerRadius: 18))
                    }
                    HStack(spacing: 12) {
                        Button {
                            store.behalte([id]); dismiss()
                        } label: {
                            Label("Behalten", systemImage: "heart.fill").frame(maxWidth: .infinity).padding(.vertical, 12)
                        }
                        .buttonStyle(.bordered).tint(Theme.tuerkis)
                        Button(role: .destructive) {
                            Task { if await store.loeschen([id]) { dismiss() } }
                        } label: {
                            Label("Löschen", systemImage: "trash.fill").frame(maxWidth: .infinity).padding(.vertical, 12)
                        }
                        .buttonStyle(.borderedProminent).tint(.red)
                    }
                }
                .padding(16)
            }
            .background(Theme.hintergrund.ignoresSafeArea())
            .navigationTitle("Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Fertig") { dismiss() } } }
        }
        .presentationDragIndicator(.visible)
    }

    func bewertung(_ wert: Float, grenzen: [Float]) -> String {
        let text = wert < grenzen[0] ? "sehr unscharf" : wert < grenzen[1] ? "eher unscharf" : wert < grenzen[2] ? "ok" : "scharf"
        return "\(text) (\(Int(wert)))"
    }
}

struct Zeile: View {
    let titel: String
    let wert: String
    init(_ titel: String, _ wert: String) { self.titel = titel; self.wert = wert }
    var body: some View {
        HStack {
            Text(titel).foregroundStyle(.secondary)
            Spacer()
            Text(wert).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }
}

// MARK: - Einstellungen

struct EinstellungenView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var neuFrage = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Empfindlichkeit", selection: $store.strenge) {
                        Text("Vorsichtig").tag(0)
                        Text("Normal").tag(1)
                        Text("Gründlich").tag(2)
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("KI-Empfindlichkeit")
                } footer: {
                    Text("Vorsichtig zeigt nur eindeutige Fälle, Gründlich findet mehr (auch Grenzfälle). Wirkt sofort, ohne neuen Scan.")
                }
                Section("Daten") {
                    LabeledContent("Geprüft", value: "\(store.infos.count) Fotos & Videos")
                    LabeledContent("Als „Behalten“ markiert", value: "\(store.behalten.count)")
                    LabeledContent("Bisher freigegeben", value: Format.bytes(store.freigegeben))
                    Button("Behalten-Liste zurücksetzen") { store.behaltenZuruecksetzen() }
                    Button("Alles neu prüfen", role: .destructive) { neuFrage = true }
                        .disabled(store.scannt)
                }
                Section {
                    Label("Die Analyse läuft mit Apple Vision direkt auf dem Gerät. Es werden keine Fotos hochgeladen.", systemImage: "lock.shield")
                        .font(.footnote)
                    Label("Gelöschte Fotos liegen 30 Tage in „Zuletzt gelöscht“ in der Fotos-App.", systemImage: "trash")
                        .font(.footnote)
                }
                Section {
                    LabeledContent("Version", value: (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "–")
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Fertig") { dismiss() } } }
            .confirmationDialog("Alle Fotos neu von der KI prüfen lassen? Das dauert je nach Mediathek einige Minuten.",
                                isPresented: $neuFrage, titleVisibility: .visible) {
                Button("Neu prüfen", role: .destructive) { store.cacheLeerenUndNeu(); dismiss() }
            }
        }
    }
}
