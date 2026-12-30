#if !FF24NEU
import SwiftUI
import AVFoundation

// 2026-12-30 Owner: Live TV wie auf der Website (web6 #/live) in allen Apps. Sender + Programm aus /api/live.php
// (gleiche Anmeldung/Cookies wie die App). Alles Einstellbare kommt vom Server: app-config.json → "live"
// (wird von live.php als "cfg" mitgeschickt, sonst RemoteCfg "live.*"), damit ohne neue App-Version geändert werden kann.
// Ansichten: tvOS LiveTV6.swift (Live6TV), iPhone LivePhone.swift (Live5).

struct LiveProg: Hashable {
    let t: String
    let s: Double
    let e: Double
    let d: String
}

struct LiveCh: Identifiable, Hashable {
    let id: String
    let nr: Int
    let name: String
    let logo: String
    let url: String
    let epg: [LiveProg]
    static func == (a: LiveCh, b: LiveCh) -> Bool { a.id == b.id && a.epg.count == b.epg.count && a.url == b.url }
    func hash(into h: inout Hasher) { h.combine(id) }
    func at(_ t: Double) -> LiveProg? { epg.first { $0.s <= t && t < $0.e } }
    func next(after t: Double, _ n: Int) -> [LiveProg] { Array(epg.filter { $0.s > t }.prefix(max(0, n))) }
}

/// Server-Einstellungen (live.php "cfg" → RemoteCfg "live.*" → eingebauter Wert)
enum LiveCfg {
    static var o: J = [:]
    static func n(_ k: String, _ d: Double) -> Double {
        if let v = o[k] as? NSNumber { return v.doubleValue }
        return RemoteCfg.num("live." + k, d)
    }
    static func b(_ k: String, _ d: Bool) -> Bool {
        if let v = o[k] as? Bool { return v }
        return RemoteCfg.bool("live." + k, d)
    }
    static func s(_ k: String, _ d: String) -> String {
        let v = o.s(k)
        if !v.isEmpty { return v }
        return RemoteCfg.str("live." + k) ?? d
    }
    static var on: Bool { b("on", true) && (b("kids", false) || !KidsCfg.active) }
    static var title: String { s("title", "Live TV") }
    /// Owner 30.12. 23:40: Uhr im Vollbild – "always" | "bar" (nur solange die Infoleiste da ist) | "off"
    static func fsClock(barVisible: Bool) -> Bool {
        guard b("clock", true) else { return false }
        switch s("clockFs", "bar") { case "off": return false; case "always": return true; default: return barVisible }
    }
    static var accent: Color { color(s("accent", "#A855F7"), 0xA855F7) }
    static var accent2: Color { color(s("accent2", "#7C3AED"), 0x7C3AED) }
    static func color(_ hex: String, _ def: UInt32) -> Color {
        let h = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard h.count == 6, let v = UInt32(h, radix: 16) else { return Color(hex: def) }
        return Color(hex: v)
    }
}

/// Sendungs-Info (spätere Sendung im Programm) – Owner 30.12.
struct LiveProgInfo: Identifiable {
    let c: LiveCh
    let p: LiveProg
    var id: String { c.id + "|\(p.s)" }
}

enum LiveFmt {
    static let hm: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "de_DE"); f.dateFormat = "HH:mm"; return f }()
    static let wd: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "de_DE"); f.dateFormat = "EEEE"; return f }()
    static let day: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "de_DE"); f.dateFormat = "EEEE, d. MMMM"; return f }()
    static func t(_ s: Double) -> String { hm.string(from: Date(timeIntervalSince1970: s)) }
    /// „20:15 – 22:35 Uhr · noch 128 Min.“ bzw. „morgen …“/„in 3 Std. 51 Min.“
    static func line(_ p: LiveProg, now: Double) -> String {
        let live = p.s <= now && now < p.e
        let otherDay = !Calendar.current.isDate(Date(timeIntervalSince1970: p.s), inSameDayAs: Date(timeIntervalSince1970: now))
        let dayTxt = otherDay ? wd.string(from: Date(timeIntervalSince1970: p.s)) + ", " : ""
        let mins = max(1, Int((((live ? p.e : p.s) - now) / 60).rounded()))
        let rel: String
        if live { rel = "noch \(mins) Min." }
        else if mins >= 60 { rel = "in \(mins / 60) Std." + (mins % 60 > 0 ? " \(mins % 60) Min." : "") }
        else { rel = "in \(mins) Min." }
        return dayTxt + t(p.s) + " – " + t(p.e) + " Uhr · " + rel
    }
    static func pct(_ p: LiveProg?, _ now: Double) -> Double {
        guard let p, p.e > p.s else { return 0 }
        return max(0, min(1, (now - p.s) / (p.e - p.s)))
    }
}

final class LiveModel: ObservableObject {
    static let shared = LiveModel()

    @Published var ch: [LiveCh] = []
    @Published var cur: LiveCh?
    @Published var state: LoadState = .idle
    @Published var loading = true
    @Published var error: String?
    @Published var now: Double = Date().timeIntervalSince1970
    @Published var barUntil: Date = .distantPast

    enum LoadState: Equatable { case idle, loading, ok, login, failed(String), off }

    let player = AVPlayer()
    private var skew: Double = 0
    private var loadedAt = Date.distantPast
    private var retry = 0
    private var lastT: Double = -1
    private var stuck = 0
    private var obs: [NSKeyValueObservation] = []
    private var itemObs: NSKeyValueObservation?
    private var notes: [NSObjectProtocol] = []
    private var timer: Timer?
    private var refreshTimer: Timer?
    private var retryTok = 0
    private(set) var active = false

    init() {
        player.automaticallyWaitsToMinimizeStalling = true
        obs.append(player.observe(\.timeControlStatus, options: [.new]) { [weak self] p, _ in
            let st = p.timeControlStatus
            Task { @MainActor in
                guard let self else { return }
                if st == .playing { self.loading = false; self.error = nil; self.retry = 0 }
                else if st == .waitingToPlayAtSpecifiedRate { self.loading = true }
            }
        })
    }

    var clockNow: Double { now }

    // MARK: Daten
    @MainActor func load(force: Bool = false) async {
        if !force && !ch.isEmpty && Date().timeIntervalSince(loadedAt) < 60 { return }
        if ch.isEmpty { state = .loading }
        // Simulator-Fotos (GitHub, ohne Anmeldung): Programm echt, Bild = Apple-Teststream
        let demo = ProcessInfo.processInfo.arguments.contains("-ff24screen")
        var req = URLRequest(url: API.url(demo ? "/api/live.php?demo=1" : "/api/live.php"))
        req.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (data, resp) = try await API.http.data(for: req)
            CookieKeeper.save()
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code == 401 { state = .login; return }
            guard let j = (try? JSONSerialization.jsonObject(with: data)) as? J, j.b("ok") else {
                if ch.isEmpty { state = .failed("Serverfehler (\(code))") }
                return
            }
            LiveCfg.o = j.o("cfg") ?? [:]
            if !LiveCfg.on { state = .off; return }
            skew = (j.d("now") ?? Date().timeIntervalSince1970) - Date().timeIntervalSince1970
            ch = j.a("channels").map { c in
                LiveCh(id: c.s("id"), nr: c.i("nr") ?? 0, name: c.s("name"), logo: c.s("logo"), url: c.s("url"),
                       epg: c.a("epg").map { LiveProg(t: $0.s("t"), s: $0.d("s") ?? 0, e: $0.d("e") ?? 0, d: $0.s("d")) })
            }
            if let c = cur { cur = ch.first { $0.id == c.id } ?? c }
            loadedAt = Date()
            now = Date().timeIntervalSince1970 + skew
            state = .ok
        } catch {
            if ch.isEmpty { state = .failed(error.localizedDescription) }
        }
    }

    // MARK: Abspielen
    func start() {
        active = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in Task { @MainActor in self?.tick() } }
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in Task { @MainActor in await self?.load(force: true) } }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    func stop() {
        active = false
        timer?.invalidate(); timer = nil
        refreshTimer?.invalidate(); refreshTimer = nil
        retryTok += 1
        player.pause()
        player.replaceCurrentItem(with: nil)
        notes.forEach { NotificationCenter.default.removeObserver($0) }
        notes = []
        itemObs = nil
    }

    func tune(_ c: LiveCh, again: Bool = false) {
        guard let u = URL(string: c.url) else { return }
        if !again { retry = 0 }
        retryTok += 1
        cur = c
        loading = true
        lastT = -1; stuck = 0
        if !again { error = nil }
        notes.forEach { NotificationCenter.default.removeObserver($0) }
        notes = []
        let item = AVPlayerItem(url: u)
        item.preferredForwardBufferDuration = 6
        itemObs = item.observe(\.status, options: [.new]) { [weak self] it, _ in
            let failed = it.status == .failed
            Task { @MainActor in if failed { self?.reconnect(c) } }
        }
        let nc = NotificationCenter.default
        notes.append(nc.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.reconnect(c) }
        })
        notes.append(nc.addObserver(forName: .AVPlayerItemPlaybackStalled, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.loading = true; self?.player.play() }
        })
        player.replaceCurrentItem(with: item)
        player.play()
    }

    /// Owner 20:31: keine Ladefehler – still neu verbinden (Lade-Kreis bleibt), Meldung erst nach mehreren Versuchen
    private func reconnect(_ c: LiveCh) {
        guard active, cur?.id == c.id else { return }
        retry += 1
        if retry > Int(LiveCfg.n("silentRetries", 6)) { error = LiveCfg.s("msgOffline", "Sender gerade nicht erreichbar – neuer Versuch …") }
        loading = true
        let delay = min(LiveCfg.n("maxRetryDelayS", 10), 1.5 * Double(retry))
        retryTok += 1
        let tok = retryTok
        mainAfter(delay) { [weak self] in
            guard let self, tok == self.retryTok, self.active, self.cur?.id == c.id else { return }
            self.tune(c, again: true)
        }
    }

    private func tick() {
        now = Date().timeIntervalSince1970 + skew
        // Bild steht (nicht pausiert) länger als stallS → neu verbinden
        guard active, let c = cur, player.currentItem != nil, player.rate > 0 || player.timeControlStatus != .paused else { return }
        let t = player.currentTime().seconds
        if t.isFinite && t == lastT {
            stuck += 1
            if stuck >= max(2, Int((LiveCfg.n("stallS", 15) / 5).rounded())) { stuck = 0; reconnect(c) }
        } else { stuck = 0; lastT = t }
    }

    func zap(_ d: Int) {
        guard !ch.isEmpty else { return }
        let i = ch.firstIndex { $0.id == cur?.id } ?? 0
        tune(ch[(i + d + ch.count) % ch.count])
        showBar()
    }

    func showBar(long: Bool = false) {
        barUntil = Date().addingTimeInterval(long ? LiveCfg.n("barLongS", 10) : LiveCfg.n("barS", 5))
        let until = barUntil
        mainAfter(max(0, until.timeIntervalSinceNow) + 0.05) { [weak self] in self?.objectWillChange.send() }
    }
    var barVisible: Bool { barUntil > Date() }
}

/// Video ohne Systemsteuerung (AVPlayerLayer)
struct LiveVideo: UIViewRepresentable {
    let player: AVPlayer
    final class V: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var pl: AVPlayerLayer { layer as! AVPlayerLayer }
    }
    func makeUIView(context: Context) -> V {
        let v = V()
        v.backgroundColor = .black
        v.pl.videoGravity = .resizeAspect
        v.pl.player = player
        v.isUserInteractionEnabled = false
        return v
    }
    func updateUIView(_ v: V, context: Context) { if v.pl.player !== player { v.pl.player = player } }
}

/// Fortschrittsbalken (lila Verlauf)
struct LiveBarLine: View {
    let pct: Double
    var h: CGFloat = 4
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.16))
                Capsule().fill(LinearGradient(colors: [LiveCfg.accent2, LiveCfg.accent], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(0, g.size.width * pct))
            }
        }
        .frame(height: h)
    }
}

/// Senderlogo (oder Name, wenn kein Logo)
struct LiveLogo: View {
    let c: LiveCh
    var font: Font
    @State private var failed = false
    var body: some View {
        if c.logo.isEmpty || failed {
            Text(c.name).font(font).foregroundColor(.white).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.6)
        } else {
            Img(url: c.logo, mode: .fit, onFail: { failed = true }).scaleEffect(1.35)
        }
    }
}
#endif
