// Live (Owner-Wunsch 2026-12-25): Account eingeben → sehen, ob live → mitschauen ohne Wasserzeichen/Kommentare/Geschenke,
// „Nur Host“ schneidet eingeladene Gäste weg (TikTok liefert ein gemischtes Bild), Aufnahme läuft auf dem Server weiter.
import SwiftUI
import AVFoundation
import AVKit

struct LiveStatus: Decodable {
    let ok: Bool
    let live: Bool?
    let user: String?
    let title: String?
    let height: Int?
    let viewers: Int?
    let sid: String?
    let hls: String?
    let rid: String?
    let error: String?
}

struct RecItem: Decodable, Identifiable {
    let rid: String
    let user: String
    let title: String
    let state: String
    let start: Int
    let secs: Int
    let size: Int
    let file: TTFile?
    var id: String { rid }
}

struct RecList: Decodable { let ok: Bool; let recs: [RecItem]? }

enum LiveAPI {
    static func post<T: Decodable>(_ path: String, _ body: [String: Any]) async throws -> T {
        var req = URLRequest(url: TT.base.appendingPathComponent("tiktok-dl/api/" + path))
        req.httpMethod = "POST"
        req.timeoutInterval = 90
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(TT.key, forHTTPHeaderField: "X-FF24-TT")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (d, _) = try await URLSession.shared.data(for: req)
        return try JSONDecoder().decode(T.self, from: d)
    }
    static func recs() async -> [RecItem] {
        var req = URLRequest(url: TT.base.appendingPathComponent("tiktok-dl/api/rec/list"))
        req.setValue(TT.key, forHTTPHeaderField: "X-FF24-TT")
        guard let (d, _) = try? await URLSession.shared.data(for: req),
              let l = try? JSONDecoder().decode(RecList.self, from: d) else { return [] }
        return l.recs ?? []
    }
    /// Fertige Aufnahme laden und in Fotos speichern
    static func save(_ f: TTFile, status: @escaping @MainActor (String, Double) -> Void) async throws {
        guard let u = URL(string: f.url, relativeTo: TT.base) else { return }
        var r = URLRequest(url: u.absoluteURL)
        r.setValue(TT.key, forHTTPHeaderField: "X-FF24-TT")
        r.timeoutInterval = 600
        let tracker = ProgressTracker { p in Task { @MainActor in status("Lade Aufnahme …", p) } }
        let (tmp, _) = try await URLSession.shared.download(for: r, delegate: tracker)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tt-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(f.name)
        try FileManager.default.moveItem(at: tmp, to: dest)
        let res = TTResult(ok: true, kind: "video", title: nil, author: nil, files: [f], error: nil)
        let done = TTDone(result: res, local: [dest])
        await status("Speichere in Fotos …", 1)
        try await Downloader.saveToPhotos(done)
        Downloader.cleanup(done)
    }
}

@MainActor
final class LiveModel: ObservableObject {
    @Published var input = ""
    @Published var favorites: [String] = UserDefaults.standard.stringArray(forKey: "tt.liveFavs") ?? []
    @Published var status: [String: LiveStatus] = [:]
    @Published var checking: Set<String> = []
    @Published var busy = false
    @Published var message = ""
    @Published var recs: [RecItem] = []
    @Published var saved: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "tt.savedRecs") ?? [])
    @Published var saving: [String: Double] = [:]
    @Published var player: PlayerInfo?

    struct PlayerInfo: Identifiable { let id = UUID(); let user: String; let url: URL; let title: String }

    static func clean(_ s: String) -> String {
        var u = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = u.range(of: "tiktok.com/@") { u = String(u[r.upperBound...]).components(separatedBy: CharacterSet(charactersIn: "/?")).first ?? u }
        return u.trimmingCharacters(in: CharacterSet(charactersIn: "@ "))
    }

    func addFavorite(_ u: String) {
        let u = Self.clean(u)
        guard !u.isEmpty, !favorites.contains(u) else { return }
        favorites.insert(u, at: 0)
        UserDefaults.standard.set(favorites, forKey: "tt.liveFavs")
    }
    func removeFavorite(_ u: String) {
        favorites.removeAll { $0 == u }
        UserDefaults.standard.set(favorites, forKey: "tt.liveFavs")
    }

    func check(_ raw: String) async {
        let u = Self.clean(raw)
        guard !u.isEmpty else { return }
        checking.insert(u)
        defer { checking.remove(u) }
        if let s: LiveStatus = try? await LiveAPI.post("live/check", ["user": u]) {
            status[u] = s
            if !s.ok { message = s.error ?? "Fehler" }
        } else { message = "Server nicht erreichbar." }
    }

    func checkAll() async {
        await withTaskGroup(of: Void.self) { g in
            for f in favorites { g.addTask { await self.check(f) } }
        }
        await refreshRecs()
    }

    // 2026-12-27: Live wird jetzt AUF DEM HANDY aufgelöst (TikTok sperrt den Server). Nimmt @Name ODER geteilten Link.
    func watch(_ raw: String) async {
        var display = Self.clean(raw)
        if display.lowercased().hasPrefix("http") || display.contains("tiktok.com") { display = "live" }
        guard !Self.clean(raw).isEmpty else { return }
        message = "Suche Live …"
        busy = true
        defer { busy = false }
        do {
            let r = try await LiveResolver().resolve(raw)
            if display != "live" { addFavorite(display) }
            message = ""
            player = PlayerInfo(user: display == "live" ? (r.title.isEmpty ? "live" : r.title) : display, url: r.hls, title: r.title)
        } catch {
            message = (error as? TTError)?.msg ?? error.localizedDescription
        }
    }

    func startRec(_ u: String) async -> String? {
        guard let s: LiveStatus = try? await LiveAPI.post("rec/start", ["user": u]) else { message = "Server nicht erreichbar."; return nil }
        if !s.ok { message = s.error ?? "Fehler"; return nil }
        if s.live != true { message = "@\(u) ist gerade nicht live."; return nil }
        await refreshRecs()
        return s.rid
    }

    func stopRec(_ rid: String, crop: [Double]?) async {
        var body: [String: Any] = ["rid": rid]
        if let c = crop { body["crop"] = c }
        let _: LiveStatus? = try? await LiveAPI.post("rec/stop", body)
        await refreshRecs()
        await autoSave()
    }

    func refreshRecs() async { recs = await LiveAPI.recs() }

    /// Fertige Aufnahmen automatisch in Fotos (einmal pro Aufnahme)
    func autoSave() async {
        for _ in 0..<240 {
            await refreshRecs()
            for r in recs where r.state == "done" && !saved.contains(r.rid) && saving[r.rid] == nil {
                await save(r)
            }
            if !recs.contains(where: { $0.state == "saving" }) { break }
            try? await Task.sleep(nanoseconds: 3_000_000_000)
        }
    }

    func save(_ r: RecItem) async {
        guard let f = r.file else { return }
        saving[r.rid] = 0
        do {
            try await LiveAPI.save(f) { [weak self] _, p in self?.saving[r.rid] = p }
            saved.insert(r.rid)
            UserDefaults.standard.set(Array(saved), forKey: "tt.savedRecs")
            message = "Aufnahme von @\(r.user) in Fotos gespeichert."
        } catch { message = error.localizedDescription }
        saving[r.rid] = nil
    }
}

private let pink = Color(red: 254 / 255, green: 44 / 255, blue: 85 / 255)
private let cyan = Color(red: 37 / 255, green: 244 / 255, blue: 238 / 255)

struct LiveView: View {
    @StateObject private var m = LiveModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    searchCard
                    if !m.message.isEmpty {
                        Text(m.message).font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                    }
                    if !m.favorites.isEmpty { favCard }
                    if !m.recs.isEmpty { recCard }
                }
                .padding(16)
            }
            .background(LinearGradient(colors: [Color(white: 0.05), Color(red: 0.09, green: 0.05, blue: 0.13)],
                                       startPoint: .top, endPoint: .bottom).ignoresSafeArea())
            .navigationTitle("Live")
            .refreshable { await m.checkAll() }
        }
        .tint(pink)
        .task { await m.checkAll(); await m.autoSave() }
        .onChange(of: scenePhase) { p in if p == .active { Task { await m.checkAll() } } }
        .fullScreenCover(item: $m.player) { p in LivePlayerView(info: p, model: m) }
    }

    private var searchCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Account").font(.headline)
            HStack {
                Text("@").foregroundStyle(.secondary)
                TextField("name oder geteilter Link", text: $m.input)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.go)
                    .onSubmit { Task { await m.watch(m.input) } }
                if !m.input.isEmpty {
                    Button { m.input = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            HStack(spacing: 10) {
                Button { Task { await m.watch(m.input) } } label: {
                    HStack(spacing: 8) {
                        if m.busy { ProgressView().tint(.white) } else { Image(systemName: "play.fill") }
                        Text(m.busy ? "Suche Live …" : "Live ansehen")
                    }.font(.headline).frame(maxWidth: .infinity).padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                Button { m.addFavorite(m.input); Task { await m.check(m.input) }; m.input = "" } label: {
                    Image(systemName: "star").padding(.vertical, 10).padding(.horizontal, 6)
                }
                .buttonStyle(.bordered).buttonBorderShape(.capsule)
            }
            .disabled(LiveModel.clean(m.input).isEmpty || m.busy)
            Text("Nur der Stream: ohne Wasserzeichen, Kommentare und Geschenke. „Nur Host“ schneidet eingeladene Gäste weg.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18))
    }

    private var favCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Gemerkte Accounts").font(.headline)
            ForEach(m.favorites, id: \.self) { u in
                let s = m.status[u]
                let live = s?.live == true
                HStack(spacing: 12) {
                    Circle().fill(live ? pink : Color.gray.opacity(0.4)).frame(width: 10, height: 10)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("@" + u).foregroundStyle(.primary)
                        Text(live ? ((s?.title).flatMap { $0.isEmpty ? nil : $0 } ?? "LIVE") : (s == nil ? "…" : "nicht live"))
                            .font(.caption).foregroundStyle(live ? pink : .secondary).lineLimit(1)
                    }
                    Spacer()
                    if m.checking.contains(u) { ProgressView() }
                    else if live {
                        Button("Ansehen") { Task { await m.watch(u) } }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                        Button { Task { _ = await m.startRec(u) } } label: { Image(systemName: "record.circle") }
                            .buttonStyle(.bordered).buttonBorderShape(.capsule)
                            .disabled(m.recs.contains { $0.user == u && $0.state == "running" })
                    } else {
                        Button { Task { await m.check(u) } } label: { Image(systemName: "arrow.clockwise") }.buttonStyle(.bordered).buttonBorderShape(.capsule)
                    }
                }
                .contextMenu { Button(role: .destructive) { m.removeFavorite(u) } label: { Label("Entfernen", systemImage: "trash") } }
                Divider().opacity(0.3)
            }
            Text("Gedrückt halten zum Entfernen · nach unten ziehen zum Aktualisieren").font(.caption2).foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18))
    }

    private var recCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Aufnahmen").font(.headline)
            ForEach(m.recs) { r in
                HStack(spacing: 12) {
                    Image(systemName: r.state == "running" ? "record.circle.fill" : "film")
                        .foregroundStyle(r.state == "running" ? pink : cyan).font(.title3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("@" + r.user)
                        Text(detail(r)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if r.state == "running" {
                        Button("Stopp") { Task { await m.stopRec(r.rid, crop: nil) } }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                    } else if let p = m.saving[r.rid] {
                        ProgressView(value: p).frame(width: 60)
                    } else if r.state == "done" {
                        Button { Task { await m.save(r) } } label: {
                            Image(systemName: m.saved.contains(r.rid) ? "checkmark.circle.fill" : "square.and.arrow.down")
                        }
                        .buttonStyle(.bordered).buttonBorderShape(.capsule)
                    } else if r.state == "saving" { ProgressView() }
                }
                Divider().opacity(0.3)
            }
            Text("Aufnahmen laufen auf dem Server weiter, auch wenn die App zu ist, und bleiben 24 Stunden abrufbar.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18))
    }

    private func detail(_ r: RecItem) -> String {
        let t = String(format: "%d:%02d:%02d", r.secs / 3600, r.secs / 60 % 60, r.secs % 60)
        let mb = String(format: "%.0f MB", Double(r.size) / 1_000_000)
        switch r.state {
        case "running": return "nimmt auf · \(t) · \(mb)"
        case "saving": return "wird zugeschnitten … · \(t)"
        case "done": return (m.saved.contains(r.rid) ? "in Fotos · " : "fertig · ") + "\(t) · \(mb)"
        default: return "fehlgeschlagen"
        }
    }
}

/// AVPlayerLayer als View (Seitenverhältnis bleibt, Zoom/Verschieben macht die SwiftUI-Hülle)
final class PlayerUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    func makeUIView(context: Context) -> PlayerUIView {
        let v = PlayerUIView()
        v.playerLayer.player = player
        v.playerLayer.videoGravity = .resizeAspect
        v.backgroundColor = .black
        return v
    }
    func updateUIView(_ uiView: PlayerUIView, context: Context) {}
}

struct LivePlayerView: View {
    let info: LiveModel.PlayerInfo
    @ObservedObject var model: LiveModel
    @Environment(\.dismiss) private var dismiss
    @State private var player = AVPlayer()
    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var baseScale: CGFloat = 1
    @State private var baseOffset: CGSize = .zero
    @State private var hostOnly = false
    @State private var showUI = true
    @State private var recId: String?
    @State private var recStart = Date()
    @State private var videoSize = CGSize(width: 9, height: 16)
    @State private var ended = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()
                PlayerLayerView(player: player)
                    .scaleEffect(scale)
                    .offset(offset)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .gesture(SimultaneousGesture(
                        MagnificationGesture()
                            .onChanged { v in scale = min(5, max(1, baseScale * v)) }
                            .onEnded { _ in baseScale = scale; clamp(geo.size) },
                        DragGesture()
                            .onChanged { v in offset = CGSize(width: baseOffset.width + v.translation.width, height: baseOffset.height + v.translation.height) }
                            .onEnded { _ in clamp(geo.size) }))
                    .onTapGesture { withAnimation { showUI.toggle() } }
                    .ignoresSafeArea()
                if ended {
                    Text("Live ist beendet").font(.headline).padding(12).background(.ultraThinMaterial, in: Capsule())
                }
                if showUI { controls(geo.size) }
            }
        }
        .statusBarHidden(!showUI)
        .onAppear {
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
            try? AVAudioSession.sharedInstance().setActive(true)
            let item = AVPlayerItem(url: info.url)
            item.preferredForwardBufferDuration = 4
            player.replaceCurrentItem(with: item)
            player.automaticallyWaitsToMinimizeStalling = true
            player.play()
            Task { await watchSize(item) }
        }
        .onDisappear { player.pause(); player.replaceCurrentItem(with: nil) }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime)) { _ in ended = true }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime)) { _ in ended = true }
    }

    private func controls(_ size: CGSize) -> some View {
        VStack {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Circle().fill(pink).frame(width: 8, height: 8)
                    Text("LIVE").font(.caption.bold())
                    Text("@" + info.user).font(.caption).lineLimit(1)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.headline).padding(10).background(.ultraThinMaterial, in: Circle())
                }
            }
            .padding(.horizontal, 16).padding(.top, 8)
            Spacer()
            HStack(spacing: 12) {
                Button {
                    withAnimation(.spring()) { toggleHost(size) }
                } label: {
                    Label(hostOnly ? "Alle zeigen" : "Nur Host", systemImage: hostOnly ? "rectangle.split.2x1" : "person.crop.rectangle")
                        .font(.subheadline.bold()).padding(.horizontal, 14).padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                Spacer()
                if let rid = recId {
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        let s = Int(ctx.date.timeIntervalSince(recStart))
                        Text(String(format: "%d:%02d", s / 60, s % 60)).font(.subheadline.monospacedDigit())
                    }
                    Button {
                        let c = crop(size)
                        recId = nil
                        Task { await model.stopRec(rid, crop: c) }
                    } label: {
                        Label("Stopp", systemImage: "stop.fill").font(.subheadline.bold())
                            .padding(.horizontal, 14).padding(.vertical, 10).background(pink, in: Capsule())
                    }
                } else {
                    Button {
                        Task { if let r = await model.startRec(info.user) { recId = r; recStart = Date() } }
                    } label: {
                        Label("Aufnehmen", systemImage: "record.circle").font(.subheadline.bold())
                            .padding(.horizontal, 14).padding(.vertical, 10).background(.ultraThinMaterial, in: Capsule())
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.bottom, 12)
            Text("Zwei Finger: zoomen · ziehen: verschieben · Aufnahme wird so zugeschnitten wie angezeigt")
                .font(.caption2).foregroundStyle(.white.opacity(0.7)).padding(.bottom, 8)
        }
        .foregroundStyle(.white)
    }

    private func watchSize(_ item: AVPlayerItem) async {
        for _ in 0..<40 {
            let s = item.presentationSize
            if s.width > 0 { videoSize = s; return }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
    }

    /// Fläche, die das Video in der Ansicht einnimmt (seitenrichtig eingepasst)
    private func videoRect(_ size: CGSize) -> CGRect {
        let k = min(size.width / videoSize.width, size.height / videoSize.height)
        let w = videoSize.width * k, h = videoSize.height * k
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }

    /// „Nur Host“: TikTok legt Gäste neben/unter den Host; der Host ist links bzw. oben links → linke Hälfte groß.
    private func toggleHost(_ size: CGSize) {
        hostOnly.toggle()
        if hostOnly {
            let vr = videoRect(size)
            scale = min(5, max(1, min(size.width / (vr.width / 2), size.height / vr.height)))
            // Mitte der linken Videohälfte in die Bildmitte holen
            let targetX = vr.minX + vr.width / 4
            offset = CGSize(width: (size.width / 2 - targetX) * scale, height: 0)
        } else {
            scale = 1; offset = .zero
        }
        baseScale = scale; baseOffset = offset
    }

    private func clamp(_ size: CGSize) {
        if scale <= 1.01 { scale = 1; offset = .zero; hostOnly = false }
        let maxX = size.width * (scale - 1) / 2, maxY = size.height * (scale - 1) / 2
        offset = CGSize(width: min(maxX, max(-maxX, offset.width)), height: min(maxY, max(-maxY, offset.height)))
        baseScale = scale; baseOffset = offset
    }

    /// Sichtbarer Ausschnitt in Video-Anteilen [x, y, w, h] (nil = ganzes Bild)
    private func crop(_ size: CGSize) -> [Double]? {
        guard scale > 1.01 else { return nil }
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        func inv(_ v: CGPoint) -> CGPoint { CGPoint(x: c.x + (v.x - c.x - offset.width) / scale, y: c.y + (v.y - c.y - offset.height) / scale) }
        let p0 = inv(.zero), p1 = inv(CGPoint(x: size.width, y: size.height))
        let vr = videoRect(size)
        let x0 = max(0, (p0.x - vr.minX) / vr.width), y0 = max(0, (p0.y - vr.minY) / vr.height)
        let x1 = min(1, (p1.x - vr.minX) / vr.width), y1 = min(1, (p1.y - vr.minY) / vr.height)
        guard x1 > x0, y1 > y0 else { return nil }
        return [Double(x0), Double(y0), Double(x1 - x0), Double(y1 - y0)]
    }
}
