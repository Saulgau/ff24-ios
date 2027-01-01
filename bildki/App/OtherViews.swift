import SwiftUI
import UniformTypeIdentifiers

struct GalleryView: View {
    @EnvironmentObject var gallery: Gallery
    @State private var open: Gallery.Entry?
    private let cols = [GridItem(.adaptive(minimum: 110), spacing: 6)]

    var body: some View {
        NavigationStack {
            ScrollView {
                if gallery.entries.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "photo.on.rectangle").font(.system(size: 44)).foregroundStyle(Theme.accent)
                        Text("Noch keine Bilder").foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity).padding(.top, 120)
                }
                LazyVGrid(columns: cols, spacing: 6) {
                    ForEach(gallery.entries) { e in
                        Button { open = e } label: {
                            Thumb(url: gallery.url(e)).aspectRatio(1, contentMode: .fill)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }.padding(8)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Galerie")
            .sheet(item: $open) { e in GalleryDetail(entry: e) }
        }
    }
}

struct Thumb: View {
    let url: URL
    @State private var img: UIImage?
    var body: some View {
        Color.white.opacity(0.05)
            .overlay { if let img { Image(uiImage: img).resizable().scaledToFill() } }
            .clipped()
            .task(id: url) {
                img = await Task.detached(priority: .utility) {
                    UIImage(contentsOfFile: url.path)?.preparingThumbnail(of: CGSize(width: 300, height: 300))
                }.value
            }
    }
}

struct GalleryDetail: View {
    let entry: Gallery.Entry
    @EnvironmentObject var gallery: Gallery
    @Environment(\.dismiss) private var dismiss
    @State private var saved: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let img = gallery.image(entry) {
                        Image(uiImage: img).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        HStack {
                            ShareLink(item: gallery.url(entry)) { Label("Teilen", systemImage: "square.and.arrow.up") }.buttonStyle(.bordered)
                            Button { Gallery.saveToPhotos(img) { saved = $0 ? "In Fotos gespeichert" : "Kein Zugriff auf Fotos" } } label: {
                                Label("In Fotos", systemImage: "photo.badge.plus")
                            }.buttonStyle(.bordered)
                            Spacer()
                            Button(role: .destructive) { gallery.delete(entry); dismiss() } label: { Image(systemName: "trash") }.buttonStyle(.bordered)
                        }
                        if let saved { Text(saved).font(.footnote).foregroundStyle(.secondary) }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.prompt).font(.body)
                        Text("Seed \(entry.seed) · \(entry.steps) Schritte · CFG \(String(format: "%.1f", entry.cfg)) · \(zeit(entry.seconds))\(entry.edit ? " · bearbeitet" : "")")
                            .font(.caption).foregroundStyle(.secondary)
                        Button { UIPasteboard.general.string = entry.prompt } label: { Label("Prompt kopieren", systemImage: "doc.on.doc") }.font(.footnote)
                    }.card()
                }.padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
    }
}

struct ModelsView: View {
    @EnvironmentObject var models: ModelStore
    @EnvironmentObject var gen: Generator
    @State private var importing = false
    @State private var confirmDelete: ModelStore.Model?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    ForEach(models.models) { m in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(m.name).font(.headline)
                                Text("\(ByteCountFormatter.string(fromByteCount: m.sizeBytes, countStyle: .file)) · \(m.hasEncoder ? "Erstellen + Bearbeiten" : "nur Erstellen")")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if models.active?.id == m.id { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent) }
                            else { Button("Nutzen") { models.activeID = m.id }.buttonStyle(.bordered) }
                            Menu { Button("Löschen", role: .destructive) { confirmDelete = m } } label: { Image(systemName: "ellipsis.circle") }
                        }.card()
                    }
                    phaseView
                    if !models.models.contains(where: { $0.id == ModelStore.packageID }) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("RealVisXL V5.0").font(.headline)
                            Text("Fotorealistisches SDXL-Modell, für das iPhone vorbereitet (Core ML, 6 Bit, ca. 3 GB). Wird einmal geladen und auf dem iPhone übersetzt, danach komplett offline.")
                                .font(.subheadline).foregroundStyle(.secondary)
                            BigButton(title: "Modell laden", icon: "arrow.down.circle", busy: isWorking) { Task { await models.downloadRealVis() } }
                                .disabled(isWorking).opacity(isWorking ? 0.6 : 1)
                        }.card()
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Eigenes Modell importieren").font(.headline)
                        Text("Ordner mit Core-ML-Modellen (.mlpackage/.mlmodelc) samt vocab.json und merges.txt. Die Originaldateien werden nicht verändert.\n\nHinweis: Draw-Things-Modelle (.ckpt + tensordata) nutzen ein Draw-Things-internes Format und lassen sich nicht direkt verwenden.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Button { importing = true } label: { Label("Ordner auswählen", systemImage: "folder").frame(maxWidth: .infinity).frame(height: 44) }
                            .buttonStyle(.bordered).disabled(isWorking)
                    }.card()
                }.padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Modelle")
            .fileImporter(isPresented: $importing, allowedContentTypes: [.folder]) { r in
                if case .success(let url) = r { Task { await models.importFolder(url) } }
            }
            .confirmationDialog("Modell löschen?", isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }), presenting: confirmDelete) { m in
                Button("\(m.name) löschen", role: .destructive) { gen.unload(reason: "Modell gelöscht"); models.delete(m) }
            }
        }
    }

    private var isWorking: Bool { switch models.phase { case .downloading, .compiling: true; default: false } }

    @ViewBuilder private var phaseView: some View {
        switch models.phase {
        case .downloading(let done, let total, let file):
            VStack(alignment: .leading, spacing: 8) {
                Text("Lädt \(file) …").font(.subheadline.weight(.semibold))
                if total > 0 {
                    ProgressView(value: Double(done), total: Double(total))
                    Text("\(ByteCountFormatter.string(fromByteCount: done, countStyle: .file)) von \(ByteCountFormatter.string(fromByteCount: total, countStyle: .file)) – App bitte geöffnet lassen").font(.caption).foregroundStyle(.secondary)
                } else { ProgressView() }
                Button("Abbrechen", role: .destructive) { models.cancel() }.font(.footnote)
            }.card()
        case .compiling(let what):
            HStack(spacing: 12) { ProgressView(); Text("Übersetze für dieses iPhone: \(what) (kann einige Minuten dauern)").font(.subheadline) }.card()
        case .failed(let t):
            Label(t, systemImage: "exclamationmark.triangle").font(.subheadline).foregroundStyle(.orange).card()
        case .idle:
            EmptyView()
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var gen: Generator
    @EnvironmentObject var logStore: AppLog
    @State private var showLog = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Leistung") {
                    Picker("Profil", selection: $gen.profilRaw) {
                        ForEach(Profil.allCases) { p in Text(p.rawValue).tag(p.rawValue) }
                    }
                    Text(gen.profil.info).font(.caption).foregroundStyle(.secondary)
                    Toggle("Live-Vorschau (alle 5 Schritte)", isOn: $gen.livePreview)
                }
                Section("Gerät") {
                    LabeledContent("Gerät", value: Geraet.beschreibung)
                    LabeledContent("Für die App verfügbar", value: String(format: "%.1f GB", Geraet.verfuegbarGB))
                    LabeledContent("Temperatur", value: thermalText)
                    Button("Modell aus dem Speicher entladen") { gen.unload(reason: "von Hand") }
                }
                Section("Protokoll") {
                    Button("Protokoll anzeigen (\(logStore.lines.count))") { showLog = true }
                    Button("Protokoll leeren", role: .destructive) { logStore.clear() }
                }
                Section("Datenschutz") {
                    Text("Alles läuft auf dem iPhone. Keine Anmeldung, keine Werbung, keine Telemetrie. Bilder und Prompts verlassen das Gerät nicht. Einzige Verbindung: der einmalige Modell-Download.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("Modell: RealVisXL V5.0 (SG161222), Lizenz CreativeML Open RAIL++-M. Die Nutzungsbeschränkungen der Lizenz gelten.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section { Text("Bild-KI \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""))").font(.footnote).foregroundStyle(.secondary) }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Einstellungen")
            .sheet(isPresented: $showLog) {
                NavigationStack {
                    ScrollView { Text(logStore.text).font(.system(.caption, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding() }
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) { ShareLink(item: logStore.text) { Image(systemName: "square.and.arrow.up") } }
                            ToolbarItem(placement: .confirmationAction) { Button("Fertig") { showLog = false } }
                        }
                        .navigationTitle("Protokoll").navigationBarTitleDisplayMode(.inline)
                }
            }
        }
    }

    private var thermalText: String {
        switch gen.thermal {
        case .nominal: "normal"
        case .fair: "leicht warm"
        case .serious: "warm – langsamer"
        case .critical: "zu heiß"
        @unknown default: "?"
        }
    }
}
