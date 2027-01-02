import Foundation
import CoreML
import SwiftUI

/// Verwaltet die Modelle unter Application Support/Modelle/<id>/ (fertig übersetzte .mlmodelc + vocab.json + merges.txt).
/// Quelle 1: einmaliger Download des vorbereiteten RealVisXL-V5.0-Pakets vom FilmFrei24-Server (Core ML, 6 Bit).
/// Quelle 2: Ordner-Import aus der Dateien-App (Core-ML-Pakete .mlpackage/.mlmodelc).
@MainActor
final class ModelStore: ObservableObject {
    static let shared = ModelStore()

    struct Model: Identifiable, Hashable {
        let id: String
        var name: String
        var url: URL
        var hasEncoder: Bool    // VAE-Encoder vorhanden → Foto-zu-Bild möglich
        var sizeBytes: Int64
    }

    enum Phase: Equatable {
        case idle
        case downloading(done: Int64, total: Int64, file: String)
        case compiling(String)
        case failed(String)
    }

    /// Server-Paket (Manifest mit Dateiliste). Der Pfad enthält einen geheimen Schlüssel, das Paket ist nicht öffentlich verlinkt.
    static let packageBase = URL(string: "https://tv.filmfrei24.com/bildki-modelle/rv5-7f3c9a2e41/")!
    static let packageID = "realvisxl-v5"

    @Published private(set) var models: [Model] = []
    @Published var phase: Phase = .idle
    @Published var activeID: String = UserDefaults.standard.string(forKey: "aktivesModell") ?? "" {
        didSet { UserDefaults.standard.set(activeID, forKey: "aktivesModell") }
    }

    private let cancelBox = CancelBox()
    private var cancelFlag: Bool { get { cancelBox.value } set { cancelBox.value = newValue } }
    let root: URL

    private init() {
        root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Modelle", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var r = root; var v = URLResourceValues(); v.isExcludedFromBackup = true; try? r.setResourceValues(v)
        reload()
    }

    var active: Model? { models.first { $0.id == activeID } ?? models.first }

    static let required = ["TextEncoder2.mlmodelc", "VAEDecoder.mlmodelc", "vocab.json", "merges.txt"]

    static func isComplete(_ dir: URL) -> Bool {
        let fm = FileManager.default
        guard required.allSatisfy({ fm.fileExists(atPath: dir.appendingPathComponent($0).path) }) else { return false }
        let unet = fm.fileExists(atPath: dir.appendingPathComponent("Unet.mlmodelc").path)
            || (fm.fileExists(atPath: dir.appendingPathComponent("UnetChunk1.mlmodelc").path) && fm.fileExists(atPath: dir.appendingPathComponent("UnetChunk2.mlmodelc").path))
        return unet && fm.fileExists(atPath: dir.appendingPathComponent("TextEncoder.mlmodelc").path)
    }

    func reload() {
        let fm = FileManager.default
        let dirs = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        models = dirs.filter { Self.isComplete($0) }.map { d in
            let name = (try? String(contentsOf: d.appendingPathComponent("name.txt"), encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? d.lastPathComponent
            return Model(id: d.lastPathComponent, name: name, url: d,
                         hasEncoder: fm.fileExists(atPath: d.appendingPathComponent("VAEEncoder.mlmodelc").path),
                         sizeBytes: Self.folderSize(d))
        }.sorted { $0.name < $1.name }
        if active == nil || !models.contains(where: { $0.id == activeID }) { activeID = models.first?.id ?? "" }
    }

    static func folderSize(_ url: URL) -> Int64 {
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var n: Int64 = 0
        for case let f as URL in e { n += Int64((try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        return n
    }

    func delete(_ m: Model) {
        try? FileManager.default.removeItem(at: m.url)
        log("Modell gelöscht: \(m.name)")
        reload()
    }

    func cancel() { cancelFlag = true }

    // MARK: Download vom Server

    struct Manifest: Decodable {
        struct File: Decodable { let path: String; let size: Int64 }
        let name: String
        let files: [File]
    }

    func downloadRealVis() async {
        cancelFlag = false
        let work = root.appendingPathComponent(Self.packageID + ".download", isDirectory: true)
        let final = root.appendingPathComponent(Self.packageID, isDirectory: true)
        do {
            phase = .downloading(done: 0, total: 0, file: "Dateiliste")
            let (mdata, mresp) = try await URLSession.shared.data(from: Self.packageBase.appendingPathComponent("manifest.json"))
            guard (mresp as? HTTPURLResponse)?.statusCode == 200 else { throw Fehler("Modell-Paket ist auf dem Server noch nicht bereit. Bitte später nochmal versuchen.") }
            let manifest = try JSONDecoder().decode(Manifest.self, from: mdata)
            let total = manifest.files.reduce(0) { $0 + $1.size }
            try Self.checkFreeSpace(need: total * 2 + 500_000_000)
            log("Download startet: \(manifest.name), \(manifest.files.count) Dateien, \(ByteCountFormatter.string(fromByteCount: total, countStyle: .file))")
            var done: Int64 = 0
            let fm = FileManager.default
            for f in manifest.files {
                if cancelFlag { throw Fehler("Abgebrochen") }
                let dest = work.appendingPathComponent(f.path)
                if let s = try? fm.attributesOfItem(atPath: dest.path)[.size] as? Int64, s == f.size { done += f.size; continue }  // schon vollständig (Fortsetzen)
                try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                let base = done
                let shortName = f.path.components(separatedBy: "/").first ?? f.path
                let src = Self.packageBase.appendingPathComponent(f.path)
                let box = cancelBox
                let tmp = try await Downloader.fetch(src) { [weak self] got in
                    Task { @MainActor in self?.phase = .downloading(done: base + got, total: total, file: shortName) }
                    return !box.value
                }
                try? fm.removeItem(at: dest)
                try fm.moveItem(at: tmp, to: dest)
                guard (try? fm.attributesOfItem(atPath: dest.path)[.size] as? Int64) == f.size else { throw Fehler("Datei unvollständig: \(f.path)") }
                done += f.size
            }
            // Übersetzen (.mlpackage → .mlmodelc) direkt auf dem Gerät
            try await compilePackages(in: work, to: final, name: manifest.name)
            try? fm.removeItem(at: work)
            phase = .idle
            reload()
            activeID = Self.packageID
            log("Modell bereit: \(manifest.name)")
            Task { await Generator.shared.prepare() }   // gleich für die Neural Engine vorbereiten (sichtbar unter Erstellen)
        } catch {
            log("Download/Einrichtung fehlgeschlagen: \(error.localizedDescription)")
            phase = cancelFlag ? .idle : .failed(error.localizedDescription)
        }
    }

    /// Übersetzt alle .mlpackage in `src` zu .mlmodelc in `dst` und kopiert vocab/merges/name.
    func compilePackages(in src: URL, to dst: URL, name: String) async throws {
        let fm = FileManager.default
        try fm.createDirectory(at: dst, withIntermediateDirectories: true)
        let items = try fm.contentsOfDirectory(at: src, includingPropertiesForKeys: nil)
        for it in items {
            let n = it.lastPathComponent
            if n.hasSuffix(".mlpackage") {
                let target = dst.appendingPathComponent(Self.canonical(n.replacingOccurrences(of: ".mlpackage", with: "")) + ".mlmodelc")
                if fm.fileExists(atPath: target.path) { continue }
                phase = .compiling(target.deletingPathExtension().lastPathComponent)
                log("Übersetze \(n) …")
                let compiled = try await MLModel.compileModel(at: it)
                try? fm.removeItem(at: target)
                try fm.moveItem(at: compiled, to: target)
                try? fm.removeItem(at: it)   // Platz sparen
            } else if n.hasSuffix(".mlmodelc") {
                let target = dst.appendingPathComponent(Self.canonical(n.replacingOccurrences(of: ".mlmodelc", with: "")) + ".mlmodelc")
                if !fm.fileExists(atPath: target.path) { try fm.copyItem(at: it, to: target) }
            } else if n == "vocab.json" || n == "merges.txt" {
                let target = dst.appendingPathComponent(n)
                if !fm.fileExists(atPath: target.path) { try fm.copyItem(at: it, to: target) }
            }
        }
        try name.write(to: dst.appendingPathComponent("name.txt"), atomically: true, encoding: .utf8)
        guard Self.isComplete(dst) else {
            let have = ((try? fm.contentsOfDirectory(atPath: dst.path)) ?? []).joined(separator: ", ")
            throw Fehler("Modell unvollständig. Vorhanden: \(have). Benötigt: TextEncoder, TextEncoder2, Unet, VAEDecoder, vocab.json, merges.txt")
        }
    }

    /// Dateinamen aus torch2coreml („…_text_encoder_2“) auf die Namen der Swift-Pipeline abbilden.
    static func canonical(_ raw: String) -> String {
        let s = raw.lowercased()
        if s.hasSuffix("text_encoder_2") || s == "textencoder2" { return "TextEncoder2" }
        if s.hasSuffix("text_encoder") || s == "textencoder" { return "TextEncoder" }
        if s.hasSuffix("unet_chunk1") || s == "unetchunk1" { return "UnetChunk1" }
        if s.hasSuffix("unet_chunk2") || s == "unetchunk2" { return "UnetChunk2" }
        if s.hasSuffix("unet") { return "Unet" }
        if s.hasSuffix("vae_decoder") || s == "vaedecoder" { return "VAEDecoder" }
        if s.hasSuffix("vae_encoder") || s == "vaeencoder" { return "VAEEncoder" }
        return raw
    }

    // MARK: Ordner-Import (Dateien-App)

    func importFolder(_ picked: URL) async {
        let access = picked.startAccessingSecurityScopedResource()
        defer { if access { picked.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        do {
            let all = (fm.enumerator(at: picked, includingPropertiesForKeys: nil, options: [.skipsPackageDescendants])?.allObjects as? [URL]) ?? []
            let names = all.map { $0.lastPathComponent.lowercased() }
            let coreml = all.filter { ["mlpackage", "mlmodelc"].contains($0.pathExtension.lowercased()) }
            if coreml.isEmpty {
                if names.contains(where: { $0.contains("tensordata") || ($0.hasSuffix(".ckpt") && $0.contains("_f16")) }) || names.contains("custom_configs.json") {
                    throw Fehler("Das ist ein Draw-Things-Modellordner. Dieses Format ist Draw-Things-intern (eigene Datenbank-Struktur) und kann von Core ML nicht gelesen werden. Bitte RealVisXL über „Modell laden“ einrichten – deine Draw-Things-Dateien bleiben unverändert.")
                }
                if names.contains(where: { $0.hasSuffix(".safetensors") || $0.hasSuffix(".ckpt") }) {
                    throw Fehler("Safetensors/CKPT müssen einmal für Core ML umgewandelt werden (das iPhone kann das nicht selbst). Schick dem Betreiber den Modellnamen, dann wird ein Paket vorbereitet.")
                }
                throw Fehler("Keine Core-ML-Modelle (.mlpackage/.mlmodelc) in diesem Ordner gefunden.")
            }
            guard names.contains("vocab.json"), names.contains("merges.txt") else { throw Fehler("vocab.json und merges.txt fehlen im Ordner.") }
            // Dateien liegen evtl. in Unterordnern → flach in einen Arbeitsordner kopieren (Originale bleiben unverändert)
            let id = "import-" + String(Int(Date().timeIntervalSince1970))
            let work = root.appendingPathComponent(id + ".import", isDirectory: true)
            try fm.createDirectory(at: work, withIntermediateDirectories: true)
            for u in coreml + all.filter({ ["vocab.json", "merges.txt"].contains($0.lastPathComponent.lowercased()) }) {
                phase = .compiling("Kopiere \(u.lastPathComponent)")
                try fm.copyItem(at: u, to: work.appendingPathComponent(u.lastPathComponent))
            }
            try await compilePackages(in: work, to: root.appendingPathComponent(id), name: picked.lastPathComponent)
            try? fm.removeItem(at: work)
            phase = .idle
            reload()
            activeID = id
            log("Import fertig: \(picked.lastPathComponent)")
        } catch {
            log("Import fehlgeschlagen: \(error.localizedDescription)")
            phase = .failed(error.localizedDescription)
        }
    }

    static func checkFreeSpace(need: Int64) throws {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        if let v = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let free = v.volumeAvailableCapacityForImportantUsage, free < need {
            throw Fehler("Zu wenig freier Speicher: benötigt ca. \(ByteCountFormatter.string(fromByteCount: need, countStyle: .file)), frei \(ByteCountFormatter.string(fromByteCount: free, countStyle: .file)).")
        }
    }
}

/// Thread-sicherer Abbruch-Schalter (wird vom Download-Thread gelesen).
final class CancelBox: @unchecked Sendable {
    private let lock = NSLock()
    private var v = false
    var value: Bool {
        get { lock.lock(); defer { lock.unlock() }; return v }
        set { lock.lock(); v = newValue; lock.unlock() }
    }
}

struct Fehler: LocalizedError {
    let text: String
    init(_ t: String) { text = t }
    var errorDescription: String? { text }
}

/// Einzelner Datei-Download mit Fortschritt; der Callback liefert false → Abbruch.
final class Downloader: NSObject, URLSessionDownloadDelegate {
    private var cont: CheckedContinuation<URL, Error>?
    private let onProgress: (Int64) -> Bool
    private var session: URLSession!

    private init(onProgress: @escaping (Int64) -> Bool) { self.onProgress = onProgress }

    static func fetch(_ url: URL, onProgress: @escaping (Int64) -> Bool) async throws -> URL {
        let d = Downloader(onProgress: onProgress)
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 60
        cfg.timeoutIntervalForResource = 6 * 3600
        d.session = URLSession(configuration: cfg, delegate: d, delegateQueue: nil)
        defer { d.session.finishTasksAndInvalidate() }
        return try await withCheckedThrowingContinuation { c in
            d.cont = c
            d.session.downloadTask(with: url).resume()
        }
    }

    func urlSession(_ s: URLSession, downloadTask: URLSessionDownloadTask, didWriteData _: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite _: Int64) {
        if !onProgress(totalBytesWritten) { downloadTask.cancel() }
    }

    func urlSession(_ s: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let keep = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do {
            if let r = downloadTask.response as? HTTPURLResponse, r.statusCode != 200 { throw Fehler("Server antwortet \(r.statusCode)") }
            try FileManager.default.moveItem(at: location, to: keep)
            cont?.resume(returning: keep); cont = nil
        } catch { cont?.resume(throwing: error); cont = nil }
    }

    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error { cont?.resume(throwing: error); cont = nil }
    }
}
