import Foundation
import AVFoundation

// 2026-12-23 Owner: „soll immer vorladen, auf dem Apple TV passiert das nicht“.
// AVPlayer ignoriert preferredForwardBufferDuration bei MP4 weitgehend: holt nur ~4 MB alle 5 s und beginnt nach
// jedem Sprung mit vielen 64-KB-Anfragen nacheinander (je 0,1–0,4 s von der Storage Box). Dieser Vorlader holt die
// MP4 selbst in großen Stücken (Range), hält echten Vorrat im RAM und beliefert AVPlayer daraus
// (AVAssetResourceLoader, eigenes URL-Schema). Nur Client-Seite, Server unverändert.
// Remote-Schalter (app-config.json): player.preload.on, .chunkMB (4), .aheadS (300), .maxMB (300), .parallel (1),
// .newestOnly (true), .keepSpare (true) – beide 2026-12-24, false = Verhalten von Build 32 ohne neue App
// Owner: darf bei mehreren Zuschauern nichts kaputt machen -> nur 1 Vorlade-Anfrage je Gerät (+ dringende),
// danach zieht es nur so schnell nach, wie geschaut wird (Langzeit-Last wie vorher).
// Start: Unsere MP4s haben vorne eine 3–8 MB große Inhaltsangabe (moov), ohne die AVPlayer kein Bild zeigt →
// Größe aus den ersten Bytes lesen und alle Stücke dafür sofort parallel holen. Daten gehen an AVPlayer,
// sobald sie ankommen (nicht erst, wenn ein Stück komplett ist).
final class Preloader: NSObject, AVAssetResourceLoaderDelegate, URLSessionDataDelegate {
    static let scheme = "ff24pre"

    let realURL: URL
    let queue = DispatchQueue(label: "ff24.preloader")
    private let chunk: Int
    private let aheadS: Double
    private let maxBytes: Int
    private let parallel: Int
    private let newestOnly: Bool     // Fenster nur nach neuester Anfrage statt nach jeder (gegen Hin-und-her-Laden)
    private let keepSpare: Bool      // Stücke außerhalb des Fensters bis maxMB behalten statt sofort wegwerfen
    private var session: URLSession!

    // Zustand nur auf `queue`
    private var length = -1
    private var mime = "video/mp4"
    private var chunks: [Int: Data] = [:]          // fertige Stücke
    private var partial: [Int: Data] = [:]         // Stücke, die gerade ankommen (lückenlos ab Stück-Anfang)
    private var running: [Int: URLSessionDataTask] = [:]
    private var taskChunk: [Int: Int] = [:]        // taskIdentifier -> Stück
    private var fails: [Int: Int] = [:]
    private var pending: [AVAssetResourceLoadingRequest] = []
    private var infoWaiting: [AVAssetResourceLoadingRequest] = []
    private var readPos = 0          // wo AVPlayer zuletzt angefragt hat (nur die neueste Anfrage)
    private var newest: AVAssetResourceLoadingRequest?   // neueste AVPlayer-Anfrage (nach Sprung = neue Stelle)
    private var playPos = 0          // Byte-Schätzung der Wiedergabeposition
    private var byteRate = 0.0       // Bytes pro Sekunde (aus Dauer)
    private var headEnd = 0          // Ende der Inhaltsangabe (moov), 0 = noch unbekannt
    private var closed = false

    init(url: URL) {
        realURL = url
        chunk = max(1, Int(RemoteCfg.num("player.preload.chunkMB", 4))) << 20
        aheadS = RemoteCfg.num("player.preload.aheadS", 300)
        // Apple TV HD hat nur 2 GB RAM -> dort halber Vorrat (tvOS beendet Apps bei zu viel Speicher)
        let bigRAM = ProcessInfo.processInfo.physicalMemory > UInt64(3) << 30
        maxBytes = max(64, Int(RemoteCfg.num(bigRAM ? "player.preload.maxMB" : "player.preload.maxMBsmall", bigRAM ? 300 : 150))) << 20
        parallel = max(1, min(4, Int(RemoteCfg.num("player.preload.parallel", 1))))
        newestOnly = RemoteCfg.bool("player.preload.newestOnly", true)
        keepSpare = RemoteCfg.bool("player.preload.keepSpare", true)
        super.init()
        let c = URLSessionConfiguration.default
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.urlCache = nil
        c.timeoutIntervalForRequest = 10   // hängendes Stück lieber neu anfragen
        c.httpMaximumConnectionsPerHost = 4
        let oq = OperationQueue(); oq.underlyingQueue = queue; oq.maxConcurrentOperationCount = 1
        session = URLSession(configuration: c, delegate: self, delegateQueue: oq)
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
            self.byteRate = Double(self.length - max(0, self.headEnd)) / dur
            self.playPos = self.bytePos(pos, dur)
            self.pump()
        }
    }

    /// Sekunden, die ab `pos` lückenlos im Vorrat liegen (für Pufferanzeige und Startfreigabe).
    func bufferedEnd(pos: Double, dur: Double) -> Double {
        queue.sync {
            guard length > 0, dur > 0, pos.isFinite else { return 0 }
            var i = bytePos(pos, dur) / chunk
            while chunks[i] != nil { i += 1 }
            let h = Double(max(0, headEnd))
            return min(dur, max(0, Double(min(length, i * chunk)) - h) / (Double(length) - h) * dur)
        }
    }

    /// Byte-Schätzung zu einer Zeit: Filmdaten beginnen hinter der Inhaltsangabe (sonst zählte die als Vorrat).
    private func bytePos(_ pos: Double, _ dur: Double) -> Int {
        let h = Double(max(0, headEnd))
        return Int(h + (Double(length) - h) * min(1, max(0, pos / dur)))
    }

    func close() {
        queue.async {
            self.closed = true
            self.running.values.forEach { $0.cancel() }
            self.running.removeAll(); self.taskChunk.removeAll(); self.chunks.removeAll(); self.partial.removeAll()
            self.pending.forEach { if !$0.isFinished { $0.finishLoading(with: URLError(.cancelled)) } }
            self.infoWaiting.forEach { if !$0.isFinished { $0.finishLoading(with: URLError(.cancelled)) } }
            self.pending.removeAll(); self.infoWaiting.removeAll(); self.newest = nil
            self.session.invalidateAndCancel()   // löst auch den Verweis Session -> Vorlader
        }
    }

    // MARK: AVAssetResourceLoaderDelegate (läuft auf `queue`)

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader, shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest) -> Bool {
        guard !closed else { return false }
        if length < 0 {
            infoWaiting.append(loadingRequest)
            if running[0] == nil { fetch(0) }   // erstes Stück liefert auch Länge/Typ
            return true
        }
        accept(loadingRequest)
        return true
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader, didCancel loadingRequest: AVAssetResourceLoadingRequest) {
        pending.removeAll { $0 === loadingRequest }
        infoWaiting.removeAll { $0 === loadingRequest }
    }

    // MARK: URLSessionDataDelegate (läuft auf `queue`)

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard !closed, let i = taskChunk[dataTask.taskIdentifier], let h = response as? HTTPURLResponse, h.statusCode == 206 else {
            completionHandler(.cancel); return
        }
        if length < 0 {
            guard let cr = h.value(forHTTPHeaderField: "Content-Range"), let s = cr.split(separator: "/").last, let n = Int(s), n > 0 else {
                completionHandler(.cancel); return
            }
            length = n
            if let t = h.mimeType { mime = t }
            let w = infoWaiting; infoWaiting.removeAll()
            w.forEach { accept($0) }
        }
        partial[i] = Data(capacity: chunk)
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard !closed, let i = taskChunk[dataTask.taskIdentifier] else { return }
        partial[i, default: Data()].append(data)
        if i == 0, headEnd == 0 { findHead() }
        serve()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let i = taskChunk.removeValue(forKey: task.taskIdentifier) else { return }
        running[i] = nil
        guard !closed else { return }
        let got = partial.removeValue(forKey: i)
        let want = min(length, (i + 1) * chunk) - i * chunk
        if error == nil, length > 0, let got, got.count == want {
            chunks[i] = got; fails[i] = nil
            serve()
        } else {
            // auch .cancel aus didReceive (kein 206) zählt als Fehler; close() kommt oben schon nicht hierher
            let n = (fails[i] ?? 0) + 1; fails[i] = n
            if n >= 4 {
                // AVPlayer den Fehler melden, damit der normale Neuversuch im Player greift
                let e = error ?? URLError(.badServerResponse)
                pending.removeAll { r in
                    guard let d = r.dataRequest, Int(d.currentOffset) / chunk == i else { return false }
                    r.finishLoading(with: e); return true
                }
                if length < 0 { infoWaiting.forEach { $0.finishLoading(with: e) }; infoWaiting.removeAll() }
                fails[i] = nil
            } else {
                queue.asyncAfter(deadline: .now() + 0.5 * Double(n)) { [weak self] in
                    guard let self, !self.closed else { return }
                    if self.length < 0, !self.infoWaiting.isEmpty, self.running[0] == nil { self.fetch(0) }
                    self.pump()
                }
                return
            }
        }
        pump()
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
        newest = r
        pending.append(r)
        serve()
        pump()
    }

    /// Lage der Inhaltsangabe (moov) aus den Box-Köpfen am Dateianfang lesen; alle Stücke dafür sofort holen.
    private func findHead() {
        guard let d = partial[0] ?? chunks[0] else { return }
        var off = 0
        while off + 8 <= d.count {
            let b = d.subdata(in: off..<(off + 8))
            var n = Int(b.prefix(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) })
            let type = String(decoding: b.suffix(4), as: UTF8.self)
            if n == 1 {
                guard off + 16 <= d.count else { return }
                n = Int(d.subdata(in: (off + 8)..<(off + 16)).reduce(UInt64(0)) { $0 << 8 | UInt64($1) })
            }
            guard n >= 8 else { headEnd = -1; return }   // unbekannt -> normal weiter
            if type == "moov" { headEnd = off + n; break }
            if type == "mdat" { headEnd = -1; return }   // moov am Ende: AVPlayer fragt selbst danach
            off += n
        }
        guard headEnd > 0, length > 0 else { return }
        for i in 1...max(1, min((length - 1) / chunk, (headEnd - 1) / chunk + 1)) where chunks[i] == nil && running[i] == nil {
            fetch(i)   // Inhaltsangabe + erstes Stück Film parallel, unabhängig von `parallel`
        }
    }

    /// Wartende AVPlayer-Anfragen aus dem Vorrat beliefern (auch aus Stücken, die gerade ankommen).
    private func serve() {
        guard length > 0 else { return }
        pending.removeAll { r in
            if r.isCancelled || r.isFinished { return true }
            guard let d = r.dataRequest else { r.finishLoading(); return true }
            let end = d.requestsAllDataToEndOfResource ? length : min(length, Int(d.requestedOffset) + d.requestedLength)
            var off = Int(d.currentOffset)
            while off < end, let c = chunks[off / chunk] ?? partial[off / chunk] {
                let base = (off / chunk) * chunk
                let upto = min(end, base + c.count)
                guard upto > off else { break }
                d.respond(with: c.subdata(in: (off - base)..<(upto - base)))
                off = upto
            }
            if off >= end { r.finishLoading(); return true }
            // 2026-12-24 (84m, Build 32): AVPlayer hält zusätzlich alte Anfragen weit hinter der Wiedergabe offen.
            // Früher setzte JEDE Anfrage readPos -> Fenster sprang zum Anfang und zurück, trim() warf den Vorrat
            // weg, Stücke wurden bis zu 26x geladen (3,9 GB in 9 Min). Jetzt zählt nur die neueste Anfrage.
            if !newestOnly || r === newest { readPos = off }
            return false
        }
    }

    /// Vorrat-Fenster in Stück-Nummern: ab knapp hinter der Wiedergabe bis aheadS voraus, nie mehr als maxMB.
    private func window() -> (lo: Int, from: Int, hi: Int) {
        var anchor = byteRate > 0 ? playPos : readPos
        let ahead = byteRate > 0 ? Int(aheadS * byteRate) : 64 << 20
        if abs(readPos - anchor) > ahead { anchor = readPos }   // gerade gesprungen, Position kommt gleich nach
        let lo = max(0, min(readPos, anchor) / chunk - 1)        // 1 Stück zurück für kurzes Zurückspulen
        let maxChunks = max(2, maxBytes / chunk - 1)
        let hi = min((length - 1) / chunk, (anchor + ahead) / chunk, lo + maxChunks - 1)
        return (lo, anchor / chunk, hi)
    }

    /// Fehlende Stücke laden: zuerst das, worauf AVPlayer wartet, dann Vorrat ab der Wiedergabe.
    private func pump() {
        guard !closed, length > 0 else { return }
        let w = window()
        trim(w)
        // AVPlayer wartet -> sofort holen (zählt nicht gegen `parallel`), das folgende Stück gleich mit,
        // damit es nach einem Sprung ohne Pause weitergeht
        // ältere Nebenanfragen bekommen nur das eine Stück, auf das sie gerade warten
        for r in pending {
            guard let d = r.dataRequest else { continue }
            let i = Int(d.currentOffset) / chunk
            for k in (!newestOnly || r === newest ? [i, i + 1] : [i]) where k <= (length - 1) / chunk && chunks[k] == nil && running[k] == nil { fetch(k) }
        }
        guard w.from <= w.hi else { return }
        for i in w.from...w.hi {
            if running.count >= parallel { break }
            if chunks[i] == nil, running[i] == nil { fetch(i) }
        }
    }

    private func fetch(_ i: Int) {
        let start = i * chunk
        let end = length > 0 ? min(length, start + chunk) - 1 : start + chunk - 1
        guard start <= end else { return }
        var req = URLRequest(url: realURL)
        req.setValue("bytes=\(start)-\(end)", forHTTPHeaderField: "Range")
        let t = session.dataTask(with: req)
        if i == 0 || pending.contains(where: { ($0.dataRequest.map { d in Int(d.currentOffset) / chunk }) == i }) {
            t.priority = URLSessionTask.highPriority
        }
        running[i] = t
        taskChunk[t.taskIdentifier] = i
        t.resume()
    }

    /// RAM-Grenze: Fenster, wartende Stücke und Inhaltsangabe bleiben immer. Andere Stücke (z. B. für
    /// Nebenanfragen von AVPlayer) bleiben auch, solange insgesamt höchstens maxMB im RAM liegen; erst
    /// darüber fliegt das am weitesten von der Wiedergabe entfernte Stück zuerst raus. So wird nichts
    /// weggeworfen, was gleich wieder gebraucht und neu geladen würde.
    private func trim(_ w: (lo: Int, from: Int, hi: Int)) {
        let maxChunks = keepSpare ? max(2, maxBytes / chunk) : 0
        guard chunks.count > maxChunks else { return }
        let needed = Set(pending.compactMap { r in r.dataRequest.map { d in Int(d.currentOffset) / chunk } })
        let head = headEnd > 0 ? (headEnd - 1) / chunk : -1   // Inhaltsangabe behalten (AVPlayer liest sie evtl. erneut)
        let spare = chunks.keys.filter { k in (k < w.lo || k > w.hi) && !needed.contains(k) && k > head }
            .sorted { a, b in abs(a - w.from) > abs(b - w.from) }
        var n = chunks.count
        for k in spare where n > maxChunks {
            chunks[k] = nil; n -= 1
        }
    }
}
