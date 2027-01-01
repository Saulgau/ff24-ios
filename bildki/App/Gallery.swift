import Foundation
import UIKit
import Photos

/// Galerie: PNGs + Metadaten in Documents/Galerie (in der Dateien-App sichtbar).
@MainActor
final class Gallery: ObservableObject {
    static let shared = Gallery()

    struct Entry: Identifiable, Codable, Hashable {
        let id: String
        let prompt: String
        let negative: String
        let seed: UInt32
        let steps: Int
        let cfg: Double
        let date: Date
        let seconds: Double
        let edit: Bool
    }

    @Published private(set) var entries: [Entry] = []
    let dir: URL
    private var indexURL: URL { dir.appendingPathComponent("index.json") }

    private init() {
        dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Galerie", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let d = try? Data(contentsOf: indexURL), let e = try? JSONDecoder().decode([Entry].self, from: d) { entries = e }
    }

    func url(_ e: Entry) -> URL { dir.appendingPathComponent(e.id + ".png") }
    func image(_ e: Entry) -> UIImage? { UIImage(contentsOfFile: url(e).path) }

    @discardableResult
    func add(_ r: GenResult, settings s: GenSettings, edit: Bool) -> Entry? {
        let id = "bild-" + String(Int(Date().timeIntervalSince1970 * 1000))
        guard let png = r.image.pngData() else { return nil }
        do { try png.write(to: dir.appendingPathComponent(id + ".png")) } catch { log("Speichern fehlgeschlagen: \(error)"); return nil }
        let e = Entry(id: id, prompt: s.prompt, negative: s.negative, seed: r.seed, steps: s.steps, cfg: s.cfg, date: Date(), seconds: r.seconds, edit: edit)
        entries.insert(e, at: 0)
        save()
        return e
    }

    func delete(_ e: Entry) {
        try? FileManager.default.removeItem(at: url(e))
        entries.removeAll { $0.id == e.id }
        save()
    }

    private func save() {
        if let d = try? JSONEncoder().encode(entries) { try? d.write(to: indexURL) }
    }

    static func saveToPhotos(_ img: UIImage, done: @escaping (Bool) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { st in
            guard st == .authorized || st == .limited else { DispatchQueue.main.async { done(false) }; return }
            PHPhotoLibrary.shared().performChanges({ PHAssetChangeRequest.creationRequestForAsset(from: img) }) { ok, _ in
                DispatchQueue.main.async { done(ok) }
            }
        }
    }
}
