// TikTok Downloader (Owner-Wunsch 2026-12-25): gemeinsamer Code für App und Teilen-Erweiterung.
// Der Server (tv.filmfrei24.com/tiktok-dl, Dienst ff24-tiktok auf 107) holt Video/Bilder in bester Qualität
// ohne Wasserzeichen; hier wird geladen und in Fotos gespeichert.
import Foundation
import Photos

enum TT {
    static let base = URL(string: "https://tv.filmfrei24.com")!
    static let key = "Nj5z4_hjrtdoQ3uuyo9RCdNV97pFrsET"
}

struct TTFile: Decodable {
    let url: String
    let type: String
    let name: String
    let size: Int
    let w: Int?
    let h: Int?
}

struct TTResult: Decodable {
    let ok: Bool
    let kind: String?
    let title: String?
    let author: String?
    let files: [TTFile]?
    let error: String?
}

struct TTError: LocalizedError {
    let msg: String
    var errorDescription: String? { msg }
}

struct TTDone {
    let result: TTResult
    let local: [URL]
    var isPhoto: Bool { result.kind == "photo" }
}

enum Downloader {
    /// Erster TikTok-Link aus beliebigem Text (Teilen-Text, Zwischenablage …)
    static func link(in text: String) -> String? {
        let pattern = "https?://(?:[a-zA-Z0-9-]+\\.)*tiktok\\.com/[^\\s\"'<>]+"
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let r = Range(m.range, in: text) else { return nil }
        return String(text[r])
    }

    /// Link auflösen, alle Dateien laden. status(Text, Fortschritt 0…1)
    static func fetch(_ link: String, status: @escaping @MainActor (String, Double) -> Void) async throws -> TTDone {
        await status("Link wird geprüft …", 0.05)
        var req = URLRequest(url: TT.base.appendingPathComponent("tiktok-dl/api/get"))
        req.httpMethod = "POST"
        req.timeoutInterval = 240
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(TT.key, forHTTPHeaderField: "X-FF24-TT")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["url": link])
        let (data, _) = try await URLSession.shared.data(for: req)
        guard let res = try? JSONDecoder().decode(TTResult.self, from: data) else {
            throw TTError(msg: "Server antwortet nicht richtig.")
        }
        guard res.ok, let files = res.files, !files.isEmpty else {
            throw TTError(msg: res.error ?? "Nichts gefunden.")
        }
        let total = max(1, files.reduce(0) { $0 + $1.size })
        var doneBytes = 0
        var local: [URL] = []
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tt-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for (i, f) in files.enumerated() {
            let label = files.count > 1 ? "Lade Bild \(i + 1) von \(files.count) …" : (f.type == "video" ? "Lade Video …" : "Lade Bild …")
            guard let u = URL(string: f.url, relativeTo: TT.base) else { continue }
            var r = URLRequest(url: u.absoluteURL)
            r.setValue(TT.key, forHTTPHeaderField: "X-FF24-TT")
            r.timeoutInterval = 300
            let before = doneBytes
            let tracker = ProgressTracker { frac in
                let p = 0.1 + 0.8 * (Double(before) + frac * Double(f.size)) / Double(total)
                Task { @MainActor in status(label, p) }
            }
            await status(label, 0.1 + 0.8 * Double(before) / Double(total))
            let (tmp, resp) = try await URLSession.shared.download(for: r, delegate: tracker)
            if let h = resp as? HTTPURLResponse, h.statusCode >= 400 {
                throw TTError(msg: "Download fehlgeschlagen (\(h.statusCode)).")
            }
            let dest = dir.appendingPathComponent(f.name)
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.moveItem(at: tmp, to: dest)
            local.append(dest)
            doneBytes += f.size
        }
        return TTDone(result: res, local: local)
    }

    /// In die Fotos-Mediathek speichern (nur Hinzufügen-Recht nötig), Reihenfolge bleibt erhalten.
    static func saveToPhotos(_ done: TTDone) async throws {
        var st = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if st == .notDetermined { st = await PHPhotoLibrary.requestAuthorization(for: .addOnly) }
        guard st == .authorized || st == .limited else {
            throw TTError(msg: "Kein Zugriff auf Fotos. Bitte in Einstellungen → TikTok DL → Fotos erlauben.")
        }
        let files = done.local
        let types = done.result.files?.map { $0.type } ?? []
        try await PHPhotoLibrary.shared().performChanges {
            for (i, url) in files.enumerated() {
                let req = PHAssetCreationRequest.forAsset()
                let opt = PHAssetResourceCreationOptions()
                opt.shouldMoveFile = false
                let isVideo = i < types.count ? types[i] == "video" : url.pathExtension.lowercased() == "mp4"
                req.addResource(with: isVideo ? .video : .photo, fileURL: url, options: opt)
            }
        }
    }

    static func cleanup(_ done: TTDone) {
        if let d = done.local.first?.deletingLastPathComponent() { try? FileManager.default.removeItem(at: d) }
    }
}

/// Fortschritt eines Downloads (URLSession-Task-Delegate, beobachtet task.progress).
final class ProgressTracker: NSObject, URLSessionTaskDelegate {
    private let onChange: (Double) -> Void
    private var obs: NSKeyValueObservation?
    init(_ onChange: @escaping (Double) -> Void) { self.onChange = onChange }
    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        obs = task.progress.observe(\.fractionCompleted) { [weak self] p, _ in self?.onChange(p.fractionCompleted) }
    }
}

/// Verlauf der letzten Downloads (App + Erweiterung teilen ihn nicht; jede Seite für sich).
struct HistoryItem: Codable, Identifiable {
    var id = UUID()
    let link: String
    let title: String
    let author: String
    let kind: String
    let count: Int
    let date: Date
}

enum History {
    static let key = "tt.history"
    static func load() -> [HistoryItem] {
        guard let d = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([HistoryItem].self, from: d)) ?? []
    }
    static func add(_ done: TTDone, link: String) {
        var all = load()
        all.insert(HistoryItem(link: link, title: done.result.title ?? "", author: done.result.author ?? "",
                               kind: done.result.kind ?? "video", count: done.local.count, date: Date()), at: 0)
        if all.count > 50 { all = Array(all.prefix(50)) }
        if let d = try? JSONEncoder().encode(all) { UserDefaults.standard.set(d, forKey: key) }
    }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}
