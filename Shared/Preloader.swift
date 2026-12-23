import Foundation
import AVFoundation

// 2026-12-23 Owner: „soll immer vorladen, auf dem Apple TV passiert das nicht“.
// AVPlayer ignoriert preferredForwardBufferDuration bei MP4 weitgehend: holt nur ~4 MB alle 5 s und beginnt nach
// jedem Sprung mit vielen 64-KB-Anfragen nacheinander (je 0,1–0,4 s von der Storage Box). Dieser Vorlader holt die
// MP4 selbst in großen Stücken (Range), hält echten Vorrat im RAM und beliefert AVPlayer daraus
// (AVAssetResourceLoader, eigenes URL-Schema). Nur Client-Seite, Server unverändert.
// Remote-Schalter (app-config.json): player.preload.on, .chunkMB (4), .aheadS (300), .maxMB (400), .parallel (1)
// Owner: darf bei mehreren Zuschauern nichts kaputt machen -> nur 1 Vorlade-Anfrage je Gerät (+1 dringende nach Sprung),
// danach zieht es nur so schnell nach, wie geschaut wird (Langzeit-Last wie vorher).
final class Preloader: NSObject, AVAssetResourceLoaderDelegate {
    static let scheme = "ff24pre"

    let realURL: URL
    let queue = DispatchQueue(label: "ff24.preloader")
    private let chunk: Int
    private let aheadS: Double
    private let maxBytes: Int
    private let parallel: Int
    private lazy var session: URLSession = {
        let c = URLSessionConfiguration.default
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.urlCache = nil
        c.timeoutIntervalForRequest = 20
        c.httpMaximumConnectionsPerHost = 4
        return URLSession(configuration: c)
    }()

    // Zustand nur auf `queue`
    private var length = -1
    private var mime = "video/mp4"
    private var chunks: [Int: Data] = [:]
    private var running: [Int: URLSessionDataTask] = [:]
    private var fails: [Int: Int] = [:]
    private var pending: [AVAssetResourceLoadingRequest] = []
    private var infoWaiting: [AVAssetResourceLoadingRequest] = []
    private var infoTask: URLSessionDataTask?
    private var readPos = 0          // wo AVPlayer gerade liest
    private var playPos = 0          // Byte-Schätzung der Wiedergabeposition
    private var byteRate = 0.0       // Bytes pro Sekunde (aus Dauer)
    private var closed = false

    init(url: URL) {
        realURL = url
        chunk = max(1, Int(RemoteCfg.num("player.preload.chunkMB", 4))) << 20
        aheadS = RemoteCfg.num("player.preload.aheadS", 300)
        maxBytes = max(64, Int(RemoteCfg.num("player.preload.maxMB", 400))) << 20
        parallel = max(1, min(4, Int(RemoteCfg.num("player.preload.parallel", 1))))
        super.init()
    }

    static var enabled: Bool { RemoteCfg.bool("player.preload.on", true) }

    /// Asset mit eigenem Schema; AVPlayer fragt dann bei uns statt beim Server.
    func makeAsset() -> AVURLAsset {
        var c = URLComponents(url: realURL, resolvingAgainstBaseURL: false)
        c?.scheme = Preloader.scheme
        let asset = AVURLAsset(url: c?.url ?? realURL)
        asset.resourceLoader.setDelegate(self, queue: queue)
        return asset
    }

    /// Wiedergabeposition aus dem Player (für Vorrat und Aufräumen).
    func update(pos: Double, dur: Double) {
        queue.async {
            guard self.length > 0, dur.isFinite, dur > 0, pos.isFinite else { return }
            self.byteRate = Double(self.length) / dur
            self.playPos = Int(Double(self.length) * min(1, max(0, pos / dur)))
            self.pump()
        }
    }

    /// Sekunden, die ab `pos` lückenlos im Vorrat liegen (für die Pufferanzeige).
    func bufferedEnd(pos: Double, dur: Double) -> Double {
        queue.sync {
            guard length > 0, dur > 0, pos.isFinite else { return 0 }
            var i = Int(Double(length) * min(1, max(0, pos / dur))) / chunk
            while chunks[i] != nil { i += 1 }
            return min(dur, Double(min(length, i * chunk)) / Double(length) * dur)
        }
    }

    func close() {
        queue.async {
            self.closed = true
            self.infoTask?.cancel()
            self.running.values.forEach { $0.cancel() }
            self.running.removeAll(); self.chunks.removeAll()
            self.pending.forEach { if !$0.isFinished { $0.finishLoading(with: URLError(.cancelled)) } }
            self.pending.removeAll(); self.infoWaiting.removeAll()
            self.session.invalidateAndCancel()
        }
    }

    // MARK: AVAssetResourceLoaderDelegate (läuft auf `queue`)

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader, shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest) -> Bool {
        guard !closed else { return false }
        if length < 0 {
            infoWaiting.append(loadingRequest)
            fetchInfo()
            return true
        }
        accept(loadingRequest)
        return true
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader, didCancel loadingRequest: AVAssetResourceLoadingRequest) {
        pending.removeAll { $0 === loadingRequest }
        infoWaiting.removeAll { $0 === loadingRequest }
    }

    // MARK: intern

    private func accept(_ r: AVAssetResourceLoadingRequest) {
        if let ci = r.contentInformationRequest {
            ci.contentType = mime.contains("quicktime") ? AVFileType.mov.rawValue : AVFileType.mp4.rawValue
            ci.contentLength = Int64(length)
            ci.isByteRangeAccessSupported = true
        }
        guard let d = r.dataRequest else { r.finishLoading(); return }
        readPos = Int(d.currentOffset != 0 ? d.currentOffset : d.requestedOffset)
        pending.append(r)
        serve()
        pump()
    }

    /// Infos (Länge, Typ) mit einer Mini-Range-Anfrage holen; das erste Stück gleich mit.
    private func fetchInfo() {
        guard infoTask == nil else { return }
        var req = URLRequest(url: realURL)
        req.setValue("bytes=0-\(chunk - 1)", forHTTPHeaderField: "Range")
        infoTask = session.dataTask(with: req) { [weak self] data, resp, err in
            guard let self else { return }
            self.queue.async {
                self.infoTask = nil
                guard !self.closed else { return }
                let h = resp as? HTTPURLResponse
                var total = -1
                if let cr = h?.value(forHTTPHeaderField: "Content-Range"), let s = cr.split(separator: "/").last, let n = Int(s) { total = n }
                else if h?.statusCode == 200 { total = Int(h?.expectedContentLength ?? -1) }
                guard err == nil, let data, total > 0 else {
                    let e = err ?? URLError(.badServerResponse)
                    self.infoWaiting.forEach { $0.finishLoading(with: e) }
                    self.infoWaiting.removeAll()
                    return
                }
                self.length = total
                if let t = h?.mimeType { self.mime = t }
                if h?.statusCode == 206 || data.count <= self.chunk { self.chunks[0] = data.prefix(min(self.chunk, total)) }
                let w = self.infoWaiting; self.infoWaiting.removeAll()
                w.forEach { self.accept($0) }
            }
        }
        infoTask?.resume()
    }

    /// Wartende AVPlayer-Anfragen aus dem Vorrat beliefern.
    private func serve() {
        pending.removeAll { r in
            if r.isCancelled || r.isFinished { return true }
            guard let d = r.dataRequest else { r.finishLoading(); return true }
            let end = d.requestsAllDataToEndOfResource ? length : min(length, Int(d.requestedOffset) + d.requestedLength)
            var off = Int(d.currentOffset)
            while off < end, let c = chunks[off / chunk] {
                let base = (off / chunk) * chunk
                let upto = min(end, base + c.count)
                guard upto > off else { break }
                d.respond(with: c.subdata(in: (off - base)..<(upto - base)))
                off = upto
            }
            if off >= end { r.finishLoading(); return true }
            readPos = off
            return false
        }
    }

    /// Fehlende Stücke laden: zuerst das, worauf AVPlayer wartet, dann Vorrat ab der Leseposition.
    private func pump() {
        guard !closed, length > 0 else { return }
        var want: [Int] = []
        for r in pending { if let d = r.dataRequest { want.append(Int(d.currentOffset) / chunk) } }
        let ahead = byteRate > 0 ? Int(aheadS * byteRate) : 64 << 20
        let from = max(readPos, playPos) / chunk
        let last = min((length - 1) / chunk, (max(readPos, playPos) + min(ahead, maxBytes - 2 * chunk)) / chunk)
        if from <= last { want.append(contentsOf: from...last) }
        trim()
        for i in want where running.count < parallel {
            if chunks[i] == nil, running[i] == nil { fetch(i) }
        }
        // AVPlayer wartet auf etwas, das nicht läuft und keinen Platz bekam -> trotzdem holen
        for r in pending { if let d = r.dataRequest { let i = Int(d.currentOffset) / chunk; if chunks[i] == nil, running[i] == nil { fetch(i) } } }
    }

    private func fetch(_ i: Int) {
        let start = i * chunk, end = min(length, start + chunk) - 1
        guard start <= end else { return }
        var req = URLRequest(url: realURL)
        req.setValue("bytes=\(start)-\(end)", forHTTPHeaderField: "Range")
        let t = session.dataTask(with: req) { [weak self] data, resp, err in
            guard let self else { return }
            self.queue.async {
                self.running[i] = nil
                guard !self.closed else { return }
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                if err == nil, code == 206, let data, data.count == end - start + 1 {
                    self.chunks[i] = data; self.fails[i] = nil
                    self.serve()
                } else if (err as? URLError)?.code != .cancelled {
                    let n = (self.fails[i] ?? 0) + 1; self.fails[i] = n
                    if n >= 4 {
                        // AVPlayer den Fehler melden, damit der normale Neuversuch im Player greift
                        self.pending.removeAll { r in
                            guard let d = r.dataRequest, Int(d.currentOffset) / self.chunk == i else { return false }
                            r.finishLoading(with: err ?? URLError(.badServerResponse)); return true
                        }
                        self.fails[i] = nil
                    } else {
                        self.queue.asyncAfter(deadline: .now() + Double(n)) { self.pump() }
                        return
                    }
                }
                self.pump()
            }
        }
        running[i] = t
        t.resume()
    }

    /// RAM-Grenze: erst weit hinter der Wiedergabe, dann am weitesten voraus wegwerfen.
    private func trim() {
        var size = chunks.values.reduce(0) { $0 + $1.count }
        guard size > maxBytes - parallel * chunk else { return }
        let p = min(readPos, playPos) / chunk
        let order = chunks.keys.sorted { a, b in
            let da = a < p ? (p - a) * 4 : a - p, db = b < p ? (p - b) * 4 : b - p
            return da > db
        }
        for k in order where size > maxBytes - parallel * chunk {
            if pending.contains(where: { r in r.dataRequest.map { d in Int(d.currentOffset) / chunk } == k }) { continue }
            size -= chunks[k]?.count ?? 0
            chunks[k] = nil
        }
    }
}
