import Foundation
import CoreML
import CoreImage
import StableDiffusion
import SwiftUI
import UIKit

/// Leistungsprofile: bestimmen Rechenwerk, Speicher-Modus und Standard-Schritte.
enum Profil: String, CaseIterable, Identifiable {
    case schnell = "Schnell", ausgewogen = "Ausgewogen", qualitaet = "Maximale Qualität"
    var id: String { rawValue }
    var steps: Int { switch self { case .schnell: 15; case .ausgewogen: 25; case .qualitaet: 40 } }
    var info: String {
        switch self {
        case .schnell: "15 Schritte, Neural Engine, spart Akku"
        case .ausgewogen: "25 Schritte, Neural Engine – empfohlen"
        case .qualitaet: "40 Schritte, GPU + Neural Engine"
        }
    }
    var units: MLComputeUnits { self == .qualitaet ? .all : .cpuAndNeuralEngine }
}

enum Sampler: String, CaseIterable, Identifiable {
    case dpm = "DPM++ 2M", pndm = "PNDM"
    var id: String { rawValue }
    var sd: StableDiffusionScheduler { self == .dpm ? .dpmSolverMultistepScheduler : .pndmScheduler }
}

struct GenSettings {
    var prompt = ""
    var negative = "(worst quality, low quality, illustration, 3d, 2d, painting, cartoons, sketch), open mouth, deformed, blurry"
    var steps = 25
    var cfg: Double = 5.0
    var seed: UInt32? = nil          // nil = zufällig
    var sampler: Sampler = .dpm
    var strength: Double = 0.55      // nur Foto-zu-Bild
}

struct GenResult {
    let image: UIImage
    let seed: UInt32
    let seconds: Double
}

/// Führt die Bildgenerierung aus. Die Pipeline wird bei Bedarf geladen und bei Speicherwarnung/Hintergrund entladen.
@MainActor
final class Generator: ObservableObject {
    static let shared = Generator()

    enum State: Equatable { case idle, loading(String), running, done, failed(String) }

    @Published var state: State = .idle
    @Published var step = 0
    @Published var stepCount = 0
    @Published var preview: UIImage?
    @Published var etaSeconds: Double?
    @Published var thermal: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState
    /// Start des laufenden Ladevorgangs (für die Anzeige der vergangenen Zeit)
    @Published var loadStarted: Date?
    var isReady: Bool { pipeline != nil && loadedKey == (ModelStore.shared.active.map { $0.id + "|" + profil.rawValue } ?? "") }

    @Published var profilRaw: String = UserDefaults.standard.string(forKey: "profil") ?? Profil.ausgewogen.rawValue {
        didSet { UserDefaults.standard.set(profilRaw, forKey: "profil") }
    }
    @Published var livePreview: Bool = UserDefaults.standard.object(forKey: "liveVorschau") as? Bool ?? true {
        didSet { UserDefaults.standard.set(livePreview, forKey: "liveVorschau") }
    }
    var profil: Profil { Profil(rawValue: profilRaw) ?? .ausgewogen }

    private var pipeline: StableDiffusionXLPipeline?
    private var loadedKey = ""
    private let cancel = CancelBox()
    private let work = DispatchQueue(label: "bildki.generate", qos: .userInitiated)

    /// Feste Bildgröße des umgewandelten Modells (Core ML braucht feste Maße).
    static let side: CGFloat = 1024

    private init() {
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.memoryWarning() }
        }
        NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.thermal = ProcessInfo.processInfo.thermalState
                if ProcessInfo.processInfo.thermalState == .critical { log("Temperatur kritisch – Generierung wird pausiert/abgebrochen"); self?.stop() }
            }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in if self?.state != .running { self?.unload(reason: "App im Hintergrund") } }
        }
    }

    var isBusy: Bool { if case .loading = state { return true }; return state == .running }

    func stop() { cancel.value = true }

    func unload(reason: String) {
        guard pipeline != nil else { return }
        pipeline?.unloadResources()
        pipeline = nil
        loadedKey = ""
        log("Modell entladen (\(reason))")
    }

    private func memoryWarning() {
        log("Speicherwarnung von iOS")
        if state == .running { return }   // während der Generierung lädt reduceMemory ohnehin stückweise
        unload(reason: "Speicherwarnung")
    }

    /// Owner 02.01.: Modell schon beim App-Start im Hintergrund vorbereiten – sichtbar mit Zeitangabe.
    func prepare() async {
        guard state != .running, let model = ModelStore.shared.active else { return }
        let key = model.id + "|" + profil.rawValue
        if pipeline != nil && loadedKey == key { return }
        if await ensureLoaded(model: model, key: key, units: profil.units) { state = .idle }
    }

    /// Lädt die Pipeline. Beim allerersten Mal übersetzt iOS die Modelle für die Neural Engine (einmalig, dauert lange);
    /// danach liegt das Ergebnis im System-Cache und das Laden geht schnell.
    private var loadTask: (key: String, task: Task<Bool, Never>)?

    private func ensureLoaded(model: ModelStore.Model, key: String, units: MLComputeUnits) async -> Bool {
        if pipeline != nil && loadedKey == key { return true }
        // Läuft schon ein Laden (z. B. vom App-Start), darauf warten statt doppelt zu laden
        if let lt = loadTask, lt.key == key { return await lt.task.value }
        let task = Task { await self.load(model: model, key: key, units: units) }
        loadTask = (key, task)
        let ok = await task.value
        loadTask = nil
        return ok
    }

    private func load(model: ModelStore.Model, key: String, units: MLComputeUnits) async -> Bool {
        unload(reason: "Modellwechsel")
        let firstKey = "neFertig|" + key
        let first = !UserDefaults.standard.bool(forKey: firstKey)
        state = .loading(first
            ? "Modell wird einmalig für die Neural Engine übersetzt. Das kann beim ersten Mal 5–15 Minuten dauern – App bitte geöffnet lassen. Danach geht es in Sekunden."
            : "Modell wird geladen …")
        loadStarted = Date()
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false; loadStarted = nil }
        log("Lade \(model.name), Profil \(profil.rawValue)\(first ? " (erstes Mal: Neural-Engine-Übersetzung)" : "")")
        let t0 = Date()
        do {
            let url = model.url
            let p: StableDiffusionXLPipeline = try await withCheckedThrowingContinuation { c in
                work.async {
                    do {
                        let mc = MLModelConfiguration()
                        mc.computeUnits = units
                        let p = try StableDiffusionXLPipeline(resourcesAt: url, configuration: mc, reduceMemory: true)
                        try p.loadResources()
                        c.resume(returning: p)
                    } catch { c.resume(throwing: error) }
                }
            }
            pipeline = p; loadedKey = key
            UserDefaults.standard.set(true, forKey: firstKey)
            log(String(format: "Modell geladen in %.0f s", Date().timeIntervalSince(t0)))
            return true
        } catch {
            log("Laden fehlgeschlagen: \(error)")
            state = .failed("Modell konnte nicht geladen werden: \(error.localizedDescription)")
            return false
        }
    }

    /// Erzeugt ein Bild. `start` = Ausgangsfoto für Foto-zu-Bild.
    func generate(_ s: GenSettings, start: UIImage? = nil) async -> GenResult? {
        guard state != .running else { return nil }
        guard let model = ModelStore.shared.active else { state = .failed("Kein Modell eingerichtet – bitte unter „Modelle“ laden."); return nil }
        if start != nil && !model.hasEncoder { state = .failed("Dieses Modell hat keinen Bild-Encoder – Foto-Bearbeitung nicht möglich."); return nil }
        if ProcessInfo.processInfo.thermalState == .critical { state = .failed("Das iPhone ist zu heiß. Bitte kurz abkühlen lassen."); return nil }

        cancel.value = false
        step = 0; stepCount = s.steps; preview = nil; etaSeconds = nil
        let key = model.id + "|" + profil.rawValue
        let units = profil.units
        let wantPreview = livePreview
        let seed = s.seed ?? UInt32.random(in: 0...UInt32.max)
        // Owner 01.01.: Originalformat behalten – Foto ins 1024er-Feld einpassen (Rand = unscharfe Bildverlängerung), Ergebnis wieder zuschneiden
        let fitted = start.flatMap { ImageUtil.fitPadded($0, side: Self.side) }
        let startCG = fitted?.image
        let cropRect = fitted?.content
        let cancelBox = cancel

        var cfg = StableDiffusionXLPipeline.Configuration(prompt: s.prompt)
        cfg.negativePrompt = s.negative
        cfg.stepCount = s.steps
        cfg.guidanceScale = Float(s.cfg)
        cfg.seed = seed
        cfg.schedulerType = s.sampler.sd
        cfg.rngType = .numpyRNG
        cfg.encoderScaleFactor = 0.13025   // SDXL-VAE
        cfg.decoderScaleFactor = 0.13025
        cfg.originalSize = Float32(Self.side)
        cfg.targetSize = Float32(Self.side)
        cfg.disableSafety = true
        if let startCG {
            cfg.startingImage = startCG
            cfg.strength = Float(s.strength)
        }

        if !(await ensureLoaded(model: model, key: key, units: units)) { return nil }
        guard let pipe = pipeline else { return nil }

        state = .running
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }
        UserDefaults.standard.set(true, forKey: "laeuft")   // für die Absturz-Erkennung beim nächsten Start
        defer { UserDefaults.standard.set(false, forKey: "laeuft") }
        log("Start: \(s.steps) Schritte, CFG \(s.cfg), Seed \(seed)\(startCG != nil ? ", Foto-zu-Bild Stärke \(s.strength)" : "")")
        let t0 = Date()
        do {
            let images: [CGImage?] = try await withCheckedThrowingContinuation { c in
                work.async {
                    do {
                        let r = try pipe.generateImages(configuration: cfg) { prog in
                            let n = prog.step + 1, total = prog.stepCount
                            let elapsed = Date().timeIntervalSince(t0)
                            var img: UIImage? = nil
                            // Vorschau nur alle 5 Schritte – das Dekodieren kostet Zeit und Speicher
                            if wantPreview && n % 5 == 0 && n < total, let cg = prog.currentImages.first ?? nil { img = UIImage(cgImage: cg) }
                            Task { @MainActor in
                                self.step = n; self.stepCount = total
                                self.etaSeconds = n > 0 ? elapsed / Double(n) * Double(total - n) : nil
                                if let img { self.preview = img }
                            }
                            return !cancelBox.value
                        }
                        c.resume(returning: r)
                    } catch { c.resume(throwing: error) }
                }
            }
            if cancel.value { state = .idle; log("Abgebrochen"); return nil }
            guard let cg = images.first ?? nil else { state = .failed("Kein Bild erhalten."); return nil }
            let secs = Date().timeIntervalSince(t0)
            log(String(format: "Fertig in %.0f s", secs))
            state = .done
            var out = cg
            if let cropRect, let c = cg.cropping(to: cropRect.integral) { out = c }
            return GenResult(image: UIImage(cgImage: out), seed: seed, seconds: secs)
        } catch {
            log("Generierung fehlgeschlagen: \(error)")
            state = .failed("Fehler: \(error.localizedDescription)")
            unload(reason: "Fehler")
            return nil
        }
    }
}

enum ImageUtil {
    /// Passt das Foto unverzerrt ins side×side-Feld (Seitenverhältnis bleibt). Die freien Ränder werden mit einer
    /// stark unscharfen, gestreckten Version des Fotos gefüllt – so entsteht keine harte Kante, die die KI „mitmalt“.
    /// `content` = Bereich des eigentlichen Fotos (zum späteren Zuschneiden des Ergebnisses).
    static func fitPadded(_ img: UIImage, side: CGFloat) -> (image: CGImage, content: CGRect)? {
        let s = img.size
        guard s.width > 0, s.height > 0 else { return nil }
        let scale = min(side / s.width, side / s.height)
        let w = (s.width * scale).rounded(), h = (s.height * scale).rounded()
        // auf Vielfache von 8 runden (Latent-Raster), damit der Zuschnitt sauber auf Pixelgrenzen liegt
        let cw = max(64, (w / 8).rounded(.down) * 8), ch = max(64, (h / 8).rounded(.down) * 8)
        let content = CGRect(x: ((side - cw) / 2 / 8).rounded(.down) * 8, y: ((side - ch) / 2 / 8).rounded(.down) * 8, width: cw, height: ch)
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = true
        let bg = blurredFill(img, side: side)
        let r = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: fmt)
        let out = r.image { _ in
            if let bg { UIImage(cgImage: bg).draw(in: CGRect(x: 0, y: 0, width: side, height: side)) }
            img.draw(in: content)
        }
        guard let cg = out.cgImage else { return nil }
        return (cg, content)
    }

    /// Foto auf das ganze Feld gestreckt und stark weichgezeichnet (Core Image).
    private static func blurredFill(_ img: UIImage, side: CGFloat) -> CGImage? {
        guard let ci = CIImage(image: img) else { return nil }
        let sx = side / ci.extent.width, sy = side / ci.extent.height
        let scaled = ci.transformed(by: CGAffineTransform(scaleX: sx, y: sy))
        let blurred = scaled.clampedToExtent().applyingGaussianBlur(sigma: 40).cropped(to: CGRect(x: 0, y: 0, width: side, height: side))
        return CIContext(options: [.useSoftwareRenderer: false]).createCGImage(blurred, from: CGRect(x: 0, y: 0, width: side, height: side))
    }
}
