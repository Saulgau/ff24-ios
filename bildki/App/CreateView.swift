import SwiftUI

/// Fortschritt, Restzeit, Live-Vorschau und Abbrechen – gemeinsam für Erstellen und Bearbeiten.
struct ProgressPanel: View {
    @EnvironmentObject var gen: Generator
    var body: some View {
        switch gen.state {
        case .loading(let t):
            // Owner 02.01.: sichtbar, dass wirklich geladen wird – mit laufender Zeit
            HStack(alignment: .top, spacing: 12) {
                ProgressView()
                VStack(alignment: .leading, spacing: 6) {
                    Text(t).font(.subheadline)
                    if let s = gen.loadStarted {
                        TimelineView(.periodic(from: .now, by: 1)) { ctx in
                            Text("Läuft seit \(zeit(ctx.date.timeIntervalSince(s)))").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }
            }.card()
        case .running:
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Schritt \(gen.step) von \(gen.stepCount)").font(.subheadline.weight(.semibold))
                    Spacer()
                    if let eta = gen.etaSeconds { Text("noch ca. \(zeit(eta))").font(.subheadline).foregroundStyle(.secondary) }
                }
                ProgressView(value: Double(gen.step), total: Double(max(gen.stepCount, 1)))
                Button(role: .destructive) { gen.stop() } label: {
                    Label("Abbrechen", systemImage: "stop.circle").frame(maxWidth: .infinity)
                }.buttonStyle(.bordered)
            }.card()
        case .failed(let t):
            Label(t, systemImage: "exclamationmark.triangle").font(.subheadline).foregroundStyle(.orange).card()
        default:
            EmptyView()
        }
    }
}

struct SettingsBlock: View {
    @Binding var s: GenSettings
    @State private var seedText = ""
    @State private var open = false

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            VStack(alignment: .leading, spacing: 14) {
                TextField("Negativer Prompt", text: $s.negative, axis: .vertical).lineLimit(2...4)
                    .padding(10).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                Stepper("Schritte: \(s.steps)", value: $s.steps, in: 8...60)
                VStack(alignment: .leading) {
                    Text(String(format: "CFG (Prompt-Treue): %.1f", s.cfg))
                    Slider(value: $s.cfg, in: 1...12, step: 0.5)
                }
                Picker("Sampler", selection: $s.sampler) { ForEach(Sampler.allCases) { Text($0.rawValue).tag($0) } }
                HStack {
                    TextField("Seed (leer = zufällig)", text: $seedText).keyboardType(.numberPad)
                        .padding(10).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                        .onChange(of: seedText) { _, v in s.seed = UInt32(v.filter(\.isNumber)) }
                    Button { seedText = ""; s.seed = nil } label: { Image(systemName: "dice") }.buttonStyle(.bordered)
                }
                Text("Bildgröße: 1024 × 1024 (fest, vom Modell vorgegeben)").font(.caption).foregroundStyle(.secondary)
            }.padding(.top, 10)
        } label: {
            Label("Einstellungen", systemImage: "slider.horizontal.3").font(.subheadline.weight(.semibold))
        }
        .onAppear { seedText = s.seed.map(String.init) ?? "" }
        .card()
    }
}

struct CreateView: View {
    @EnvironmentObject var gen: Generator
    @EnvironmentObject var models: ModelStore
    @EnvironmentObject var gallery: Gallery
    @State private var s = GenSettings()
    @State private var result: UIImage?
    @State private var lastSeed: UInt32?
    @FocusState private var focus: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    imageArea
                    if models.active == nil {
                        Label("Noch kein Modell – tippe unten auf „Modelle“ und lade RealVisXL.", systemImage: "arrow.down.circle").font(.subheadline).card()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Was soll zu sehen sein?").font(.subheadline.weight(.semibold))
                        TextField("z. B. Porträt einer Frau am Meer bei Sonnenuntergang, fotorealistisch, 85 mm", text: $s.prompt, axis: .vertical)
                            .lineLimit(3...6).focused($focus)
                            .padding(12).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                    }.card()
                    SettingsBlock(s: $s)
                    ProgressPanel()
                    BigButton(title: gen.isBusy ? "Läuft …" : "Bild erstellen", icon: "sparkles", busy: gen.isBusy) {
                        focus = false
                        Task {
                            if let r = await gen.generate(s) {
                                result = r.image; lastSeed = r.seed
                                gallery.add(r, settings: s, edit: false)
                            }
                        }
                    }
                    .disabled(gen.isBusy || s.prompt.trimmingCharacters(in: .whitespaces).isEmpty || models.active == nil)
                    .opacity(gen.isBusy || s.prompt.isEmpty || models.active == nil ? 0.6 : 1)
                    if let lastSeed, !gen.isBusy {
                        Button { s.seed = lastSeed } label: { Label("Seed \(lastSeed) übernehmen", systemImage: "pin") }
                            .font(.footnote)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Erstellen")
        }
    }

    @ViewBuilder private var imageArea: some View {
        let shown = gen.state == .running ? (gen.preview ?? result) : result
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white.opacity(0.04))
            if let shown {
                Image(uiImage: shown).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .contextMenu { if let result { ShareLink(item: Image(uiImage: result), preview: SharePreview("Bild", image: Image(uiImage: result))) } }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "sparkles").font(.system(size: 40)).foregroundStyle(Theme.accent)
                    Text("Dein Bild erscheint hier").foregroundStyle(.secondary)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(.easeInOut(duration: 0.3), value: shown)
    }
}
