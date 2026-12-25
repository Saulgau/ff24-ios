// TikTok Downloader – private App (Owner-Wunsch 2026-12-25).
// Link rein (Einfügen, Zwischenablage beim Öffnen, Teilen aus TikTok oder fftiktok://dl?url=…) → lädt in bester
// Qualität ohne Wasserzeichen → speichert automatisch in Fotos.
import SwiftUI
import UIKit
import AVFoundation

@main
struct TikTokDLApp: App {
    @StateObject private var model = Model()
    var body: some Scene {
        WindowGroup {
            TabView {
                ContentView()
                    .tabItem { Label("Download", systemImage: "arrow.down.circle") }
                LiveView()
                    .tabItem { Label("Live", systemImage: "dot.radiowaves.left.and.right") }
            }
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    // fftiktok://dl?url=<Link> (z. B. aus einem Kurzbefehl)
                    if let c = URLComponents(url: url, resolvingAgainstBaseURL: false),
                       let v = c.queryItems?.first(where: { $0.name == "url" })?.value { model.start(v) }
                }
        }
    }
}

@MainActor
final class Model: ObservableObject {
    enum Phase: Equatable { case idle, working, done, failed }
    @Published var phase: Phase = .idle
    @Published var status = ""
    @Published var progress = 0.0
    @Published var thumbs: [UIImage] = []
    @Published var info = ""
    @Published var history: [HistoryItem] = History.load()
    @Published var link = ""
    @Published var autoClipboard = UserDefaults.standard.object(forKey: "tt.autoClipboard") as? Bool ?? true {
        didSet { UserDefaults.standard.set(autoClipboard, forKey: "tt.autoClipboard") }
    }
    private var lastAuto = UserDefaults.standard.string(forKey: "tt.lastAuto") ?? ""

    var busy: Bool { phase == .working }

    func start(_ text: String) {
        guard !busy else { return }
        guard let l = Downloader.link(in: text) else {
            phase = .failed; status = "Das ist kein TikTok-Link."; return
        }
        link = l
        phase = .working; progress = 0; thumbs = []; info = ""
        let gen = UINotificationFeedbackGenerator()
        Task {
            do {
                let done = try await Downloader.fetch(l) { [weak self] s, p in self?.status = s; self?.progress = p }
                status = "Speichere in Fotos …"; progress = 0.95
                try await Downloader.saveToPhotos(done)
                thumbs = done.local.prefix(12).compactMap { Self.thumb($0) }
                let n = done.local.count
                status = done.isPhoto ? (n == 1 ? "1 Bild in Fotos gespeichert" : "\(n) Bilder in Fotos gespeichert")
                                      : "Video in Fotos gespeichert"
                let a = done.result.author ?? ""
                info = [a.isEmpty ? nil : "@" + a, done.result.title].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                progress = 1; phase = .done
                History.add(done, link: l); history = History.load()
                Downloader.cleanup(done)
                gen.notificationOccurred(.success)
            } catch {
                phase = .failed; status = error.localizedDescription
                gen.notificationOccurred(.error)
            }
        }
    }

    /// Beim Öffnen: steht ein neuer TikTok-Link in der Zwischenablage, sofort laden.
    func checkClipboard() {
        guard autoClipboard, !busy, UIPasteboard.general.hasURLs || UIPasteboard.general.hasStrings else { return }
        let text = UIPasteboard.general.url?.absoluteString ?? UIPasteboard.general.string ?? ""
        guard let l = Downloader.link(in: text), l != lastAuto else { return }
        lastAuto = l
        UserDefaults.standard.set(l, forKey: "tt.lastAuto")
        start(l)
    }

    static func thumb(_ url: URL) -> UIImage? {
        if url.pathExtension.lowercased() == "mp4" {
            let g = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            g.appliesPreferredTrackTransform = true
            g.maximumSize = CGSize(width: 400, height: 400)
            guard let cg = try? g.copyCGImage(at: CMTime(seconds: 0.5, preferredTimescale: 600), actualTime: nil) else { return nil }
            return UIImage(cgImage: cg)
        }
        guard let img = UIImage(contentsOfFile: url.path) else { return nil }
        return img.preparingThumbnail(of: CGSize(width: 300, height: 300 * img.size.height / max(1, img.size.width)))
    }
}

private let pink = Color(red: 254 / 255, green: 44 / 255, blue: 85 / 255)
private let cyan = Color(red: 37 / 255, green: 244 / 255, blue: 238 / 255)

struct ContentView: View {
    @EnvironmentObject var m: Model
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var focused: Bool
    @State private var showHelp = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    inputCard
                    if m.phase != .idle { statusCard }
                    if !m.history.isEmpty { historyCard }
                }
                .padding(16)
            }
            .background(LinearGradient(colors: [Color(white: 0.05), Color(red: 0.09, green: 0.05, blue: 0.13)],
                                       startPoint: .top, endPoint: .bottom).ignoresSafeArea())
            .navigationTitle("TikTok Downloader")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showHelp = true } label: { Image(systemName: "questionmark.circle") }
                }
            }
            .sheet(isPresented: $showHelp) { HelpView() }
        }
        .tint(pink)
        .onChange(of: scenePhase) { p in if p == .active { m.checkClipboard() } }
        .onAppear { m.checkClipboard() }
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("TikTok-Link").font(.headline)
            HStack {
                Image(systemName: "link").foregroundStyle(.secondary)
                TextField("https://www.tiktok.com/…", text: $m.link)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .keyboardType(.URL).submitLabel(.go).focused($focused)
                    .onSubmit { m.start(m.link) }
                if !m.link.isEmpty {
                    Button { m.link = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                }
            }
            .padding(12)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            HStack(spacing: 10) {
                PasteButton(payloadType: String.self) { items in
                    guard let s = items.first else { return }
                    Task { @MainActor in m.link = s; m.start(s) }
                }
                .buttonBorderShape(.capsule)
                .labelStyle(.titleAndIcon)
                .disabled(m.busy)
                Button {
                    focused = false; m.start(m.link)
                } label: {
                    Label("Herunterladen", systemImage: "arrow.down.circle.fill")
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                .disabled(m.busy || m.link.isEmpty)
            }
            Toggle("Link aus Zwischenablage beim Öffnen automatisch laden", isOn: $m.autoClipboard)
                .font(.footnote).foregroundStyle(.secondary).tint(cyan)
        }
        .padding(16)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18))
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                switch m.phase {
                case .working: ProgressView().tint(cyan)
                case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.title2)
                case .failed: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.title2)
                case .idle: EmptyView()
                }
                Text(m.status).font(.headline)
                Spacer()
            }
            if m.phase == .working {
                ProgressView(value: m.progress).tint(pink)
            }
            if !m.info.isEmpty {
                Text(m.info).font(.footnote).foregroundStyle(.secondary).lineLimit(3)
            }
            if !m.thumbs.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(m.thumbs.enumerated()), id: \.offset) { _, img in
                            Image(uiImage: img).resizable().scaledToFill()
                                .frame(width: 90, height: 140).clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
                Button {
                    if let u = URL(string: "photos-redirect://") { UIApplication.shared.open(u) }
                } label: { Label("Fotos öffnen", systemImage: "photo.on.rectangle") }
                    .buttonStyle(.bordered).buttonBorderShape(.capsule)
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18))
        .animation(.default, value: m.phase)
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Zuletzt geladen").font(.headline)
                Spacer()
                Button("Leeren") { History.clear(); m.history = [] }.font(.footnote)
            }
            ForEach(m.history.prefix(20)) { h in
                Button { m.start(h.link) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: h.kind == "photo" ? "photo.stack" : "play.rectangle.fill")
                            .font(.title3).foregroundStyle(h.kind == "photo" ? cyan : pink).frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(h.title.isEmpty ? h.link : h.title).lineLimit(1).foregroundStyle(.primary)
                            Text([h.author.isEmpty ? nil : "@" + h.author,
                                  h.kind == "photo" ? "\(h.count) Bilder" : "Video",
                                  h.date.formatted(date: .abbreviated, time: .shortened)]
                                .compactMap { $0 }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "arrow.clockwise").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .disabled(m.busy)
                Divider().opacity(0.3)
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18))
    }
}

struct HelpView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("So geht's") {
                    Label("In TikTok bei einem Video oder Foto-Post auf „Teilen“ → „Link kopieren“ tippen.", systemImage: "1.circle")
                    Label("Diese App öffnen – der Link wird automatisch erkannt und geladen. Oder auf „Einfügen“ tippen.", systemImage: "2.circle")
                    Label("Fertig: Video bzw. alle Bilder liegen in bester Qualität ohne Wasserzeichen in Fotos.", systemImage: "3.circle")
                }
                Section("Noch schneller") {
                    Label("In TikTok „Teilen“ → „Mehr“ (…) → „TikTok DL“: lädt direkt, ohne die App zu öffnen.", systemImage: "square.and.arrow.up")
                    Label("Fragt iOS jedes Mal nach dem Einfügen: Einstellungen → TikTok DL → „Aus anderen Apps einsetzen“ → „Erlauben“.", systemImage: "doc.on.clipboard")
                }
            }
            .navigationTitle("Hilfe")
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Fertig") { dismiss() } } }
        }
        .preferredColorScheme(.dark)
    }
}
