import Accelerate
import Photos
import UIKit
import Vision

// Ergebnis der KI-Prüfung eines Fotos/Videos. Wird im Cache gespeichert, damit ein neuer Scan nur neue Bilder prüft.
struct KILabel: Codable, Hashable {
    var id: String
    var conf: Float
}

struct AssetInfo: Codable, Identifiable {
    var id: String
    var mod: Double
    var date: Double
    var w: Int
    var h: Int
    var isVideo: Bool
    var isScreenshot: Bool
    var isFavorite: Bool
    var bytes: Int64
    var duration: Double
    var sharp: Float      // Laplace-Varianz, -1 = nicht geprüft
    var bright: Float     // 0…1, -1 = nicht geprüft
    var dhash: Int64      // 64-Bit-Bildhash (Bitmuster)
    var labels: [KILabel]
    var fp: Data?         // Vision-Merkmalsvektor (Float32)

    var analysed: Bool { sharp >= 0 }
    var pixels: Int { w * h }
}

enum Analyse {
    // Ein Asset vollständig prüfen (läuft im Hintergrund, synchron).
    static func info(for a: PHAsset) -> AssetInfo {
        var inf = AssetInfo(
            id: a.localIdentifier,
            mod: a.modificationDate?.timeIntervalSince1970 ?? 0,
            date: a.creationDate?.timeIntervalSince1970 ?? 0,
            w: a.pixelWidth, h: a.pixelHeight,
            isVideo: a.mediaType == .video,
            isScreenshot: a.mediaSubtypes.contains(.photoScreenshot),
            isFavorite: a.isFavorite,
            bytes: size(of: a),
            duration: a.duration,
            sharp: -1, bright: -1, dhash: 0, labels: [], fp: nil)
        if inf.isVideo { return inf }

        let o = PHImageRequestOptions()
        o.isSynchronous = true
        o.deliveryMode = .highQualityFormat
        o.resizeMode = .fast
        o.isNetworkAccessAllowed = false
        var cg: CGImage?
        PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: 360, height: 360),
                                              contentMode: .aspectFit, options: o) { img, _ in
            cg = img?.cgImage
        }
        guard let cg else { return inf }
        autoreleasepool {
            let m = metrics(cg)
            inf.sharp = m.sharp
            inf.bright = m.bright
            inf.dhash = Int64(bitPattern: m.dhash)
            let v = vision(cg)
            inf.labels = v.labels
            inf.fp = v.fp
        }
        return inf
    }

    static func size(of a: PHAsset) -> Int64 {
        PHAssetResource.assetResources(for: a).reduce(Int64(0)) { sum, r in
            sum + ((r.value(forKey: "fileSize") as? NSNumber)?.int64Value ?? 0)
        }
    }

    // Schärfe (Laplace-Varianz), Helligkeit und dHash auf einer Graustufen-Verkleinerung.
    static func metrics(_ cg: CGImage) -> (sharp: Float, bright: Float, dhash: UInt64) {
        let maxSide = 256.0
        let scale = min(1, maxSide / Double(max(cg.width, cg.height)))
        let w = max(8, Int(Double(cg.width) * scale)), h = max(8, Int(Double(cg.height) * scale))
        let gray = CGColorSpaceCreateDeviceGray()
        var px = [UInt8](repeating: 0, count: w * h)
        px.withUnsafeMutableBytes { buf in
            if let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                   bytesPerRow: w, space: gray, bitmapInfo: CGImageAlphaInfo.none.rawValue) {
                ctx.interpolationQuality = .medium
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
        }
        var sum = 0.0
        for p in px { sum += Double(p) }
        let bright = Float(sum / Double(w * h) / 255)

        var lsum = 0.0, lsq = 0.0, n = 0.0
        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) {
                let i = y * w + x
                let v = 4 * Double(px[i]) - Double(px[i - 1]) - Double(px[i + 1]) - Double(px[i - w]) - Double(px[i + w])
                lsum += v; lsq += v * v; n += 1
            }
        }
        let mean = n > 0 ? lsum / n : 0
        let sharp = Float(n > 0 ? lsq / n - mean * mean : 0)

        var small = [UInt8](repeating: 0, count: 72)
        small.withUnsafeMutableBytes { buf in
            if let ctx = CGContext(data: buf.baseAddress, width: 9, height: 8, bitsPerComponent: 8,
                                   bytesPerRow: 9, space: gray, bitmapInfo: CGImageAlphaInfo.none.rawValue) {
                ctx.interpolationQuality = .high
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 9, height: 8))
            }
        }
        var hash: UInt64 = 0
        for y in 0..<8 {
            for x in 0..<8 {
                hash <<= 1
                if small[y * 9 + x] < small[y * 9 + x + 1] { hash |= 1 }
            }
        }
        return (sharp, bright, hash)
    }

    // Apple-Vision: was ist auf dem Bild (Labels) + Merkmalsvektor für Ähnlichkeit.
    static func vision(_ cg: CGImage) -> (labels: [KILabel], fp: Data?) {
        let cls = VNClassifyImageRequest()
        let fp = VNGenerateImageFeaturePrintRequest()
        fp.revision = VNGenerateImageFeaturePrintRequestRevision2
        fp.imageCropAndScaleOption = .scaleFill
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        try? handler.perform([cls, fp])
        let labels = (cls.results ?? [])
            .filter { $0.confidence > 0.2 }
            .sorted { $0.confidence > $1.confidence }
            .prefix(6)
            .map { KILabel(id: $0.identifier, conf: $0.confidence) }
        var data: Data?
        if let o = fp.results?.first, o.elementType == .float { data = o.data }
        return (Array(labels), data)
    }

    static func vector(_ d: Data?) -> [Float] {
        guard let d, d.count >= 4 else { return [] }
        var v = [Float](repeating: 0, count: d.count / 4)
        _ = v.withUnsafeMutableBytes { d.copyBytes(to: $0) }
        var norm: Float = 0
        vDSP_svesq(v, 1, &norm, vDSP_Length(v.count))
        norm = sqrt(norm)
        guard norm > 0 else { return v }
        return vDSP.multiply(1 / norm, v)
    }

    static func distance(_ a: [Float], _ b: [Float]) -> Float {
        guard !a.isEmpty, a.count == b.count else { return .greatestFiniteMagnitude }
        var r: Float = 0
        vDSP_distancesq(a, 1, b, 1, &r, vDSP_Length(a.count))
        return sqrt(r)
    }
}

// MARK: - Gruppen & Kategorien

struct FotoGruppe: Identifiable {
    var id: String { best }
    var ids: [String]
    var best: String
}

enum Kategorie: String, CaseIterable, Identifiable, Hashable {
    case duplikate, aehnlich, screenshots, unscharf, dunkel, dokumente, videos
    var id: String { rawValue }

    var titel: String {
        switch self {
        case .duplikate: "Duplikate"
        case .aehnlich: "Ähnliche Fotos"
        case .screenshots: "Screenshots"
        case .unscharf: "Unscharf"
        case .dunkel: "Zu dunkel / hell"
        case .dokumente: "Belege & Dokumente"
        case .videos: "Große Videos"
        }
    }

    var symbol: String {
        switch self {
        case .duplikate: "square.on.square"
        case .aehnlich: "rectangle.stack"
        case .screenshots: "iphone"
        case .unscharf: "drop.halffull"
        case .dunkel: "moon.fill"
        case .dokumente: "doc.text.viewfinder"
        case .videos: "video.fill"
        }
    }

    var farbe: UIColor {
        switch self {
        case .duplikate: .systemPink
        case .aehnlich: .systemPurple
        case .screenshots: .systemBlue
        case .unscharf: .systemTeal
        case .dunkel: .systemIndigo
        case .dokumente: .systemOrange
        case .videos: .systemRed
        }
    }

    var erklaerung: String {
        switch self {
        case .duplikate: "Gleiche Bilder mehrfach gespeichert. Das beste (Favorit, höchste Auflösung, schärfste) bleibt, die anderen sind vorausgewählt."
        case .aehnlich: "Serienbilder und fast gleiche Fotos kurz nacheinander. Die KI schlägt das beste Bild vor."
        case .screenshots: "Bildschirmfotos – meistens nach kurzer Zeit nicht mehr nötig."
        case .unscharf: "Die KI hat wenig Schärfe erkannt (verwackelt, unscharf, Hosentaschen-Fotos)."
        case .dunkel: "Fast schwarze oder komplett überbelichtete Bilder."
        case .dokumente: "Kassenzettel, Dokumente, Notizen und Texte, die die KI erkannt hat."
        case .videos: "Videos, die viel Speicher belegen – größte zuerst."
        }
    }

    var istGruppe: Bool { self == .duplikate || self == .aehnlich }
}

struct ScanErgebnis {
    var duplikate: [FotoGruppe] = []
    var aehnlich: [FotoGruppe] = []
    var listen: [Kategorie: [String]] = [:]
    var fotos = 0
    var videos = 0
    var gesamtBytes: Int64 = 0

    func gruppen(_ k: Kategorie) -> [FotoGruppe] {
        k == .duplikate ? duplikate : k == .aehnlich ? aehnlich : []
    }

    // Alle Vorschläge einer Kategorie (bei Gruppen: alle außer dem besten Bild).
    func vorschlag(_ k: Kategorie) -> [String] {
        k.istGruppe ? gruppen(k).flatMap { g in g.ids.filter { $0 != g.best } } : (listen[k] ?? [])
    }
}

final class UnionFind {
    private var p: [Int]
    init(_ n: Int) { p = Array(0..<n) }
    func find(_ x: Int) -> Int {
        var x = x
        while p[x] != x { p[x] = p[p[x]]; x = p[x] }
        return x
    }
    func union(_ a: Int, _ b: Int) { let ra = find(a), rb = find(b); if ra != rb { p[rb] = ra } }
}

enum Gruppierer {
    // Empfindlichkeit: 0 = vorsichtig, 1 = normal, 2 = gründlich
    static let aehnlichGrenze: [Float] = [0.30, 0.40, 0.50]
    static let unscharfGrenze: [Float] = [25, 45, 80]
    static let dunkelGrenze: [Float] = [0.05, 0.09, 0.13]
    static let videoGrenze: [Int64] = [300_000_000, 100_000_000, 40_000_000]
    static let dokuLabels: Set<String> = ["document", "receipt", "handwriting", "printed_page", "text", "paper",
                                          "whiteboard", "menu", "envelope", "invoice", "letter", "screenshot",
                                          "chart", "diagram", "blackboard", "notebook", "ticket"]

    static func besser(_ a: AssetInfo, _ b: AssetInfo) -> Bool {
        if a.isFavorite != b.isFavorite { return a.isFavorite }
        if a.pixels != b.pixels { return a.pixels > b.pixels }
        if abs(a.sharp - b.sharp) > 1 { return a.sharp > b.sharp }
        return a.bytes > b.bytes
    }

    static func build(_ infos: [String: AssetInfo], strenge: Int, behalten: Set<String>) -> ScanErgebnis {
        let s = max(0, min(2, strenge))
        var r = ScanErgebnis()
        r.fotos = infos.values.filter { !$0.isVideo }.count
        r.videos = infos.values.filter { $0.isVideo }.count
        r.gesamtBytes = infos.values.reduce(0) { $0 + $1.bytes }

        let alle = infos.values.filter { !behalten.contains($0.id) }.sorted { $0.date < $1.date }
        let fotos = alle.filter { !$0.isVideo && $0.analysed }
        let n = fotos.count
        let vec = fotos.map { Analyse.vector($0.fp) }
        let hashes = fotos.map { UInt64(bitPattern: $0.dhash) }
        let quer = fotos.map { $0.w >= $0.h }

        // 1) Duplikate: global über Bildhash, bestätigt durch KI-Vektor
        let dupUF = UnionFind(n)
        if n > 1 {
            for i in 0..<(n - 1) {
                let hi = hashes[i]
                for j in (i + 1)..<n where quer[i] == quer[j] {
                    if (hi ^ hashes[j]).nonzeroBitCount <= 5 {
                        let d = Analyse.distance(vec[i], vec[j])
                        if d < 0.18 || (vec[i].isEmpty && (hi ^ hashes[j]).nonzeroBitCount <= 1) {
                            dupUF.union(i, j)
                        }
                    }
                }
            }
        }
        var dupGruppen: [Int: [Int]] = [:]
        for i in 0..<n { dupGruppen[dupUF.find(i), default: []].append(i) }
        var nichtBeste = Set<Int>()
        for (_, g) in dupGruppen where g.count > 1 {
            let sortiert = g.sorted { besser(fotos[$0], fotos[$1]) }
            let b = sortiert[0]
            for i in g where i != b { nichtBeste.insert(i) }
            r.duplikate.append(FotoGruppe(ids: sortiert.map { fotos[$0].id }, best: fotos[b].id))
        }

        // 2) Ähnliche Fotos: Zeitfenster (15 Min, max. 60 Bilder), KI-Vektor-Abstand
        let simUF = UnionFind(n)
        let grenze = aehnlichGrenze[s]
        for i in 0..<n where !nichtBeste.contains(i) && !fotos[i].isScreenshot && !vec[i].isEmpty {
            var j = i + 1
            while j < n && j < i + 60 && fotos[j].date - fotos[i].date < 900 {
                if !nichtBeste.contains(j) && !fotos[j].isScreenshot && Analyse.distance(vec[i], vec[j]) < grenze {
                    simUF.union(i, j)
                }
                j += 1
            }
        }
        var simGruppen: [Int: [Int]] = [:]
        for i in 0..<n where !nichtBeste.contains(i) { simGruppen[simUF.find(i), default: []].append(i) }
        for (_, g) in simGruppen where g.count > 1 {
            let sortiert = g.sorted { besser(fotos[$0], fotos[$1]) }
            r.aehnlich.append(FotoGruppe(ids: sortiert.map { fotos[$0].id }, best: fotos[sortiert[0]].id))
        }
        let gruppenDatum: (FotoGruppe) -> Double = { g in infos[g.best]?.date ?? 0 }
        r.duplikate.sort { gruppenDatum($0) > gruppenDatum($1) }
        r.aehnlich.sort { gruppenDatum($0) > gruppenDatum($1) }

        // 3) Einzel-Kategorien
        let neu = alle.reversed()
        func istDoku(_ a: AssetInfo) -> Bool {
            a.labels.prefix(3).contains { $0.conf >= 0.45 && dokuLabels.contains($0.id) }
        }
        r.listen[.screenshots] = neu.filter { $0.isScreenshot }.map(\.id)
        r.listen[.dokumente] = neu.filter { !$0.isVideo && !$0.isScreenshot && istDoku($0) }.map(\.id)
        r.listen[.unscharf] = neu.filter {
            !$0.isVideo && !$0.isScreenshot && $0.analysed && $0.sharp < unscharfGrenze[s]
                && $0.bright >= dunkelGrenze[s] && !istDoku($0)
        }.map(\.id)
        r.listen[.dunkel] = neu.filter {
            !$0.isVideo && !$0.isScreenshot && $0.analysed
                && ($0.bright < dunkelGrenze[s] || ($0.bright > 0.97 && $0.sharp < unscharfGrenze[s] * 2 && !istDoku($0)))
        }.map(\.id)
        r.listen[.videos] = alle.filter { $0.isVideo && $0.bytes >= videoGrenze[s] }
            .sorted { $0.bytes > $1.bytes }.map(\.id)
        return r
    }
}

// MARK: - Cache

enum Cache {
    static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("scan-v1.plist")
    }

    static func load() -> [String: AssetInfo] {
        guard let d = try? Data(contentsOf: url),
              let list = try? PropertyListDecoder().decode([AssetInfo].self, from: d) else { return [:] }
        return Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    static func save(_ infos: [String: AssetInfo]) {
        let enc = PropertyListEncoder()
        enc.outputFormat = .binary
        if let d = try? enc.encode(Array(infos.values)) { try? d.write(to: url, options: .atomic) }
    }

    static func clear() { try? FileManager.default.removeItem(at: url) }
}

// MARK: - Deutsche Namen für KI-Labels

enum LabelText {
    static let de: [String: String] = [
        "people": "Menschen", "adult": "Erwachsener", "child": "Kind", "baby": "Baby", "portrait": "Porträt",
        "selfie": "Selfie", "crowd": "Menschenmenge", "face": "Gesicht", "hand": "Hand",
        "animal": "Tier", "dog": "Hund", "cat": "Katze", "bird": "Vogel", "horse": "Pferd", "fish": "Fisch",
        "food": "Essen", "drink": "Getränk", "meal": "Mahlzeit", "dessert": "Dessert", "pizza": "Pizza",
        "coffee": "Kaffee", "fruit": "Obst", "vegetable": "Gemüse", "cake": "Kuchen", "beverage": "Getränk",
        "document": "Dokument", "receipt": "Kassenzettel", "handwriting": "Handschrift", "text": "Text",
        "printed_page": "Gedruckte Seite", "paper": "Papier", "whiteboard": "Whiteboard", "menu": "Speisekarte",
        "envelope": "Briefumschlag", "screenshot": "Screenshot", "chart": "Diagramm", "diagram": "Diagramm",
        "blackboard": "Tafel", "notebook": "Notizbuch", "ticket": "Ticket", "book": "Buch", "sign": "Schild",
        "computer": "Computer", "screen": "Bildschirm", "monitor": "Monitor", "television": "Fernseher",
        "phone": "Handy", "keyboard": "Tastatur", "electronics": "Elektronik", "cable": "Kabel",
        "sky": "Himmel", "cloud": "Wolken", "sunset_sunrise": "Sonnenuntergang", "sun": "Sonne", "night_sky": "Nachthimmel",
        "outdoor": "Draußen", "indoor": "Drinnen", "nature": "Natur", "tree": "Baum", "plant": "Pflanze",
        "flower": "Blume", "grass": "Gras", "forest": "Wald", "mountain": "Berg", "beach": "Strand",
        "water": "Wasser", "water_body": "Gewässer", "sea": "Meer", "ocean": "Ozean", "lake": "See", "river": "Fluss",
        "snow": "Schnee", "ice": "Eis", "rocks": "Steine", "sand": "Sand", "landscape": "Landschaft",
        "city": "Stadt", "building": "Gebäude", "house": "Haus", "street": "Straße", "road": "Straße",
        "car": "Auto", "vehicle": "Fahrzeug", "bicycle": "Fahrrad", "motorcycle": "Motorrad", "train": "Zug",
        "airplane": "Flugzeug", "boat": "Boot", "bus": "Bus", "truck": "LKW",
        "room": "Raum", "furniture": "Möbel", "table": "Tisch", "chair": "Stuhl", "bed": "Bett", "sofa": "Sofa",
        "kitchen": "Küche", "bathroom": "Bad", "floor": "Boden", "wall": "Wand", "ceiling": "Decke",
        "window": "Fenster", "door": "Tür", "lamp": "Lampe", "light": "Licht",
        "clothing": "Kleidung", "shoes": "Schuhe", "hat": "Hut", "bag": "Tasche", "jewelry": "Schmuck",
        "toy": "Spielzeug", "ball": "Ball", "sport": "Sport", "game": "Spiel", "art": "Kunst",
        "painting": "Gemälde", "drawing": "Zeichnung", "cartoon": "Comic", "illustration": "Illustration",
        "concert": "Konzert", "party": "Feier", "christmas_tree": "Weihnachtsbaum", "fireworks": "Feuerwerk",
        "money": "Geld", "credit_card": "Kreditkarte", "map": "Karte", "logo": "Logo", "pattern": "Muster",
        "textile": "Stoff", "wood_processed": "Holz", "structure": "Bauwerk", "machine": "Maschine",
        "tool": "Werkzeug", "container": "Behälter", "bottle": "Flasche", "cup": "Tasse", "glass": "Glas",
        "blurry": "Unscharf", "dark": "Dunkel", "darkness": "Dunkelheit", "black": "Schwarz",
    ]

    static func name(_ id: String) -> String {
        de[id] ?? id.replacingOccurrences(of: "_", with: " ").capitalized
    }
}
