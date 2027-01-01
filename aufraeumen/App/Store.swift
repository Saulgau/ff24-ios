import Photos
import SwiftUI

@MainActor
final class Store: ObservableObject {
    enum Zugriff { case unbekannt, verweigert, begrenzt, voll }

    @Published var zugriff: Zugriff = .unbekannt
    @Published var scannt = false
    @Published var fortschritt: Double = 0
    @Published var fortschrittText = ""
    @Published var infos: [String: AssetInfo] = [:]
    @Published var ergebnis = ScanErgebnis()
    @Published var geladen = false
    @Published var freigegeben: Int64 = Int64(UserDefaults.standard.double(forKey: "freigegeben"))
    @Published var strenge: Int = UserDefaults.standard.object(forKey: "strenge") as? Int ?? 1 {
        didSet { UserDefaults.standard.set(strenge, forKey: "strenge"); neuGruppieren() }
    }
    private(set) var behalten: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "behalten") ?? [])

    init() {
        zugriffPruefen()
        Task.detached(priority: .userInitiated) {
            let c = Cache.load()
            await MainActor.run {
                self.infos = c
                self.geladen = true
                self.neuGruppieren()
                if self.zugriff == .voll || self.zugriff == .begrenzt { self.scannen() }
            }
        }
    }

    func zugriffPruefen() {
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized: zugriff = .voll
        case .limited: zugriff = .begrenzt
        case .denied, .restricted: zugriff = .verweigert
        default: zugriff = .unbekannt
        }
    }

    func zugriffAnfragen() {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { _ in
            Task { @MainActor in
                self.zugriffPruefen()
                if self.zugriff == .voll || self.zugriff == .begrenzt { self.scannen() }
            }
        }
    }

    // MARK: Scan

    func scannen() {
        guard !scannt, geladen else { return }
        scannt = true
        fortschritt = 0
        fortschrittText = "Fotos werden gezählt …"
        UIApplication.shared.isIdleTimerDisabled = true
        let cache = infos
        Task.detached(priority: .userInitiated) {
            let opts = PHFetchOptions()
            opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
            let alle = PHAsset.fetchAssets(with: opts)
            var assets: [PHAsset] = []
            assets.reserveCapacity(alle.count)
            alle.enumerateObjects { a, _, _ in
                if a.mediaType == .image || a.mediaType == .video { assets.append(a) }
            }
            var out: [String: AssetInfo] = [:]
            var todo: [PHAsset] = []
            for a in assets {
                let mod = a.modificationDate?.timeIntervalSince1970 ?? 0
                if var c = cache[a.localIdentifier], c.mod == mod {
                    c.isFavorite = a.isFavorite
                    out[a.localIdentifier] = c
                } else {
                    todo.append(a)
                }
            }
            let gesamt = todo.count
            var fertig = 0
            var i = 0
            while i < todo.count {
                let stueck = Array(todo[i..<min(i + 8, todo.count)])
                let neu = await withTaskGroup(of: AssetInfo.self) { g -> [AssetInfo] in
                    for a in stueck { g.addTask { Analyse.info(for: a) } }
                    var r: [AssetInfo] = []
                    for await x in g { r.append(x) }
                    return r
                }
                for x in neu { out[x.id] = x }
                i += stueck.count
                fertig += stueck.count
                if fertig % 40 < 8 || fertig == gesamt {
                    let f = fertig, letzt = neu.first?.labels.first.map { LabelText.name($0.id) }
                    await MainActor.run {
                        self.fortschritt = gesamt > 0 ? Double(f) / Double(gesamt) : 1
                        self.fortschrittText = "KI prüft \(f) von \(gesamt)" + (letzt.map { " · sieht: \($0)" } ?? "")
                    }
                }
                if fertig % 800 < 8 { Cache.save(out) }
            }
            Cache.save(out)
            let (s, b) = await MainActor.run { (self.strenge, self.behalten) }
            let erg = Gruppierer.build(out, strenge: s, behalten: b)
            await MainActor.run {
                self.infos = out
                self.ergebnis = erg
                self.scannt = false
                self.fortschritt = 1
                self.fortschrittText = ""
                UIApplication.shared.isIdleTimerDisabled = false
            }
        }
    }

    func neuGruppieren() {
        let inf = infos, s = strenge, b = behalten
        Task.detached(priority: .userInitiated) {
            let erg = Gruppierer.build(inf, strenge: s, behalten: b)
            await MainActor.run { self.ergebnis = erg }
        }
    }

    func cacheLeerenUndNeu() {
        guard !scannt else { return }
        Cache.clear()
        infos = [:]
        ergebnis = ScanErgebnis()
        scannen()
    }

    // MARK: Aktionen

    func bytes(_ ids: [String]) -> Int64 { ids.reduce(0) { $0 + (infos[$1]?.bytes ?? 0) } }

    func behalte(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        behalten.formUnion(ids)
        UserDefaults.standard.set(Array(behalten), forKey: "behalten")
        neuGruppieren()
    }

    func behaltenZuruecksetzen() {
        behalten = []
        UserDefaults.standard.removeObject(forKey: "behalten")
        neuGruppieren()
    }

    // Löschen über die Fotos-Mediathek: iOS fragt einmal nach, Bilder landen in „Zuletzt gelöscht“.
    @discardableResult
    func loeschen(_ ids: [String]) async -> Bool {
        guard !ids.isEmpty else { return false }
        let ok: Bool = await withCheckedContinuation { c in
            PHPhotoLibrary.shared().performChanges({
                let a = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
                PHAssetChangeRequest.deleteAssets(a)
            }) { erfolg, _ in c.resume(returning: erfolg) }
        }
        guard ok else { return false }
        let frei = bytes(ids)
        freigegeben += frei
        UserDefaults.standard.set(Double(freigegeben), forKey: "freigegeben")
        for id in ids { infos.removeValue(forKey: id) }
        let inf = infos
        Task.detached(priority: .utility) { Cache.save(inf) }
        neuGruppieren()
        return true
    }
}

enum Fotos {
    static func asset(_ id: String) -> PHAsset? {
        PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject
    }

    static func bild(_ id: String, seite: CGFloat, fit: Bool = false) async -> UIImage? {
        guard let a = asset(id) else { return nil }
        return await withCheckedContinuation { c in
            let o = PHImageRequestOptions()
            o.deliveryMode = .highQualityFormat
            o.resizeMode = .fast
            o.isNetworkAccessAllowed = true
            PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: seite, height: seite),
                                                  contentMode: fit ? .aspectFit : .aspectFill, options: o) { img, _ in
                c.resume(returning: img)
            }
        }
    }
}

enum Format {
    static func bytes(_ b: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: b, countStyle: .file)
    }

    static func datum(_ t: Double) -> String {
        guard t > 0 else { return "–" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: Date(timeIntervalSince1970: t))
    }

    static func dauer(_ s: Double) -> String {
        let t = Int(s.rounded())
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60)
            : String(format: "%d:%02d", t / 60, t % 60)
    }
}
