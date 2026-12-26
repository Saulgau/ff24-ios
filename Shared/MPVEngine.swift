import Foundation
import AVFoundation
import UIKit
import SwiftUI
#if os(iOS)
import AVKit
#endif
#if canImport(MPVKit)
import MPVKit
#endif

// 2026-12-24 Owner (Variante A): Wiedergabe über libmpv (MPVKit, LGPL-3.0, Fork streamyfin/MPVKit 1.1.1-av1) statt
// AVPlayer – wie Streamyfin, das beim Owner deutlich besser vorlud und sofort spulte. Gemessen am 24.12.: mpv liest
// MP4 mit EINER offenen Range-Anfrage pro Abschnitt in einen großen Demuxer-Cache, AVPlayer mit vielen kleinen.
// Einstellungen nach Streamyfins MPVLayerRenderer (vo=avfoundation auf AVSampleBufferDisplayLayer, VideoToolbox mit
// Software-Rückfall, Apple TV: audiounit + 0,5 s Audiopuffer gegen HDMI-Aussetzer). Eigener Code, keine Kopie.
// Alle Puffer-Werte per app-config.json (player.mpv.*) änderbar, ohne neue App.
struct MPVTrack { let id: Int; let name: String; let on: Bool }

#if canImport(MPVKit)
final class MPVEngine {
    static var available: Bool { true }

    let displayLayer = AVSampleBufferDisplayLayer()
    private var h: OpaquePointer?
    private let q = DispatchQueue(label: "ff24.mpv", qos: .userInitiated)
    private var closed = false

    // Zustand, nur auf dem Hauptthread gelesen/geschrieben
    private(set) var time = 0.0
    private(set) var duration = 0.0
    private(set) var cacheEnd = 0.0           // bis hierhin liegt das Video im Demuxer-Cache (Sekunden)
    private(set) var paused = false
    private(set) var buffering = true         // wartet auf Daten (Start, Spulen, Cache leer)
    private var pfc = false, seeking = false
    private(set) var ended = false
    private(set) var audio: [MPVTrack] = []
    // Statistik (für app-stats.php, kind "mpv")
    private let created = Date()
    private(set) var startMs = -1
    private(set) var stalls = 0
    private(set) var watched = 0.0
    private(set) var dropped = 0
    private var lastTick = Date()

    var onChange: (() -> Void)?
    var onEnd: (() -> Void)?
    var onError: ((String) -> Void)?
    var onLoaded: (() -> Void)?

    init?(url: URL, start: Double, userAgent: String) {
        guard let m = mpv_create() else { return nil }
        h = m
        displayLayer.videoGravity = .resizeAspect
        displayLayer.backgroundColor = UIColor.black.cgColor
        func opt(_ k: String, _ v: String) { _ = mpv_set_option_string(m, k, v) }

        // Bild: AVFoundation-Ausgabe auf unseren Layer (wid = Zeiger, mpv hält ihn nicht fest – wir schon)
        var wid = Int64(Int(bitPattern: Unmanaged.passUnretained(displayLayer).toOpaque()))
        _ = mpv_set_option(m, "wid", MPV_FORMAT_INT64, &wid)
        opt("vo", "avfoundation")
        // Untertitel zeichnet unsere eigene Oberfläche (Forced-VTT), mpv soll keine anzeigen
        opt("avfoundation-composite-osd", "no")
        opt("sid", "no")
        opt("sub-auto", "no")
        #if targetEnvironment(simulator)
        opt("hwdec", "no")
        #else
        opt("hwdec", "videotoolbox")
        #endif
        opt("hwdec-codecs", "all")
        opt("hwdec-software-fallback", "yes")
        #if os(tvOS)
        opt("target-colorspace-hint", "yes")
        opt("ao", "audiounit")
        opt("audio-buffer", "0.5")
        #endif
        // Netz + Puffer (wie mpv/VLC: eine offene Anfrage, großer Vorrat; im Pausieren lädt mpv weiter)
        let bigRAM = ProcessInfo.processInfo.physicalMemory > UInt64(3) << 30
        opt("cache", "yes")
        opt("cache-secs", String(Int(RemoteCfg.num("player.mpv.cacheSecs", 1800))))
        // 2026-12-26 Owner: „mindestens 10 Min vorladen, pro Gerät so viel wie geht“ – 300 MB reichten nur ~5 Min.
        // Jetzt 15 % des Gerätespeichers (8 GB → 1200 MB ≈ 20 Min Full HD), höchstens 1200 MB; per app-config übersteuerbar.
        let ramMB = Double(ProcessInfo.processInfo.physicalMemory >> 20)
        let autoMB = max(150, min(1200, ramMB * 0.15))
        opt("demuxer-max-bytes", "\(Int(RemoteCfg.num(bigRAM ? "player.mpv.maxMB" : "player.mpv.maxMBsmall", autoMB)))MiB")
        opt("demuxer-max-back-bytes", "\(Int(RemoteCfg.num("player.mpv.backMB", 50)))MiB")
        opt("demuxer-readahead-secs", String(Int(RemoteCfg.num("player.mpv.readaheadS", 1800))))
        opt("cache-pause-initial", "no")
        opt("cache-pause-wait", String(RemoteCfg.num("player.mpv.pauseWaitS", 1)))
        opt("network-timeout", String(Int(RemoteCfg.num("player.mpv.timeoutS", 15))))
        opt("user-agent", userAgent)
        // TLS: GnuTLS kennt die iOS-Zertifikate nicht -> eigene Wurzeln (Let's Encrypt ISRG X1/X2) mitliefern
        if let ca = Bundle.main.path(forResource: "ff24-ca", ofType: "pem") {
            opt("tls-ca-file", ca); opt("tls-verify", "yes")
        }
        opt("keep-open", "yes")          // am Ende stehen bleiben (eof-reached), nicht entladen
        opt("idle", "yes")
        opt("input-default-bindings", "no")
        opt("input-vo-keyboard", "no")
        opt("terminal", "no")
        opt("alang", "de,deu,ger")
        if start > 1 { opt("start", String(format: "%.3f", start)) }
        guard mpv_initialize(m) >= 0 else { mpv_terminate_destroy(m); h = nil; return nil }

        for (n, f) in [("time-pos", MPV_FORMAT_DOUBLE), ("duration", MPV_FORMAT_DOUBLE), ("pause", MPV_FORMAT_FLAG),
                       ("paused-for-cache", MPV_FORMAT_FLAG), ("core-idle", MPV_FORMAT_FLAG), ("eof-reached", MPV_FORMAT_FLAG),
                       ("demuxer-cache-time", MPV_FORMAT_DOUBLE), ("track-list/count", MPV_FORMAT_INT64),
                       ("aid", MPV_FORMAT_INT64), ("frame-drop-count", MPV_FORMAT_INT64), ("seeking", MPV_FORMAT_FLAG)] {
            mpv_observe_property(m, 0, n, f)
        }
        mpv_set_wakeup_callback(m, { ctx in
            guard let ctx else { return }
            let e = Unmanaged<MPVEngine>.fromOpaque(ctx).takeUnretainedValue()
            e.q.async { e.drain() }
        }, Unmanaged.passUnretained(self).toOpaque())
        command(["loadfile", url.absoluteString, "replace"])
    }

    deinit { close() }

    // MARK: Steuerung (Hauptthread)

    func play() { setProp("pause", "no") }
    func pause() { setProp("pause", "yes") }
    func togglePause() { paused ? play() : pause() }
    /// exact: genau auf die Stelle (Intro überspringen, Fortsetzen); sonst Schlüsselbild davor (schnell)
    func seek(to t: Double, exact: Bool) {
        ended = false
        command(["seek", String(format: "%.3f", max(0, t)), exact ? "absolute+exact" : "absolute+keyframes"])
        time = t
    }
    func setSpeed(_ r: Float) { setProp("speed", String(r)) }
    func selectAudio(id: Int) { setProp("aid", String(id)) }

    func close() {
        guard !closed, let m = h else { return }
        closed = true; h = nil
        onChange = nil; onEnd = nil; onError = nil; onLoaded = nil
        mpv_set_wakeup_callback(m, nil, nil)
        // Layer festhalten, bis mpv wirklich weg ist (vo greift sonst ins Leere)
        let pinned = Unmanaged.passRetained(displayLayer)
        q.async {
            "quit".withCString { s in
                var a: [UnsafePointer<CChar>?] = [s, nil]
                a.withUnsafeMutableBufferPointer { _ = mpv_command(m, $0.baseAddress) }
            }
            DispatchQueue.global(qos: .userInitiated).async {
                mpv_terminate_destroy(m)
                DispatchQueue.main.async { pinned.release() }
            }
        }
    }

    /// Bild hängt (Layer meldet Fehler, z. B. nach Hintergrund): Decoder neu aufsetzen, wie Streamyfin
    func recoverIfNeeded() {
        guard displayLayer.status == .failed || displayLayer.requiresFlushToResumeDecoding else { return }
        displayLayer.flush()
        #if !targetEnvironment(simulator)
        setProp("hwdec", "no"); setProp("hwdec", "videotoolbox")
        #endif
    }

    // MARK: intern

    private func setProp(_ k: String, _ v: String) {
        guard let m = h else { return }
        q.async { _ = mpv_set_property_string(m, k, v) }
    }

    private func command(_ args: [String]) {
        guard let m = h else { return }
        q.async {
            var c: [UnsafeMutablePointer<CChar>?] = args.map { strdup($0) }
            c.append(nil)
            defer { c.forEach { free($0) } }
            c.withUnsafeMutableBufferPointer { b in
                b.baseAddress!.withMemoryRebound(to: UnsafePointer<CChar>?.self, capacity: b.count) { p in
                    _ = mpv_command_async(m, 0, UnsafeMutablePointer(mutating: p))
                }
            }
        }
    }

    private func str(_ m: OpaquePointer, _ k: String) -> String? {
        guard let c = mpv_get_property_string(m, k) else { return nil }
        defer { mpv_free(c) }
        return String(cString: c)
    }

    /// Ereignisse abholen (auf q), Ergebnis gebündelt auf den Hauptthread
    private func drain() {
        guard let m = h else { return }
        var props: [(String, Any)] = []
        var endEOF = false, loaded = false
        var err: String?
        while let ev = mpv_wait_event(m, 0)?.pointee, ev.event_id != MPV_EVENT_NONE {
            switch ev.event_id {
            case MPV_EVENT_PROPERTY_CHANGE:
                guard let p = ev.data?.assumingMemoryBound(to: mpv_event_property.self).pointee, let n = p.name else { break }
                let name = String(cString: n)
                if p.format == MPV_FORMAT_DOUBLE, let d = p.data?.assumingMemoryBound(to: Double.self).pointee { props.append((name, d)) }
                else if p.format == MPV_FORMAT_FLAG, let f = p.data?.assumingMemoryBound(to: Int32.self).pointee { props.append((name, f != 0)) }
                else if p.format == MPV_FORMAT_INT64, let i = p.data?.assumingMemoryBound(to: Int64.self).pointee { props.append((name, Int(i))) }
                if name == "track-list/count" || name == "aid" { props.append(("audio", readAudio(m))) }
                // keep-open=yes: am Ende kommt kein END_FILE, sondern eof-reached=yes
                if name == "eof-reached", p.format == MPV_FORMAT_FLAG, p.data?.assumingMemoryBound(to: Int32.self).pointee ?? 0 != 0 { endEOF = true }
            case MPV_EVENT_FILE_LOADED:
                loaded = true
                props.append(("audio", readAudio(m)))
            case MPV_EVENT_END_FILE:
                if let e = ev.data?.assumingMemoryBound(to: mpv_event_end_file.self).pointee {
                    if e.reason == MPV_END_FILE_REASON_EOF { endEOF = true }
                    if e.reason == MPV_END_FILE_REASON_ERROR { err = String(cString: mpv_error_string(e.error)) }
                }
            case MPV_EVENT_SHUTDOWN:
                return
            default: break
            }
        }
        guard !props.isEmpty || endEOF || loaded || err != nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.closed else { return }
            self.apply(props)
            if loaded { self.onLoaded?() }
            if let err { self.onError?(err) }
            if endEOF { self.ended = true; self.onEnd?() }
            self.onChange?()
        }
    }

    private func readAudio(_ m: OpaquePointer) -> [MPVTrack] {
        let n = Int(str(m, "track-list/count") ?? "0") ?? 0
        let de = Locale(identifier: "de_DE")
        var out: [MPVTrack] = []
        for i in 0..<n where str(m, "track-list/\(i)/type") == "audio" {
            let id = Int(str(m, "track-list/\(i)/id") ?? "") ?? (out.count + 1)
            let lang = str(m, "track-list/\(i)/lang") ?? ""
            let title = str(m, "track-list/\(i)/title") ?? ""
            var name = lang.isEmpty ? "" : (de.localizedString(forLanguageCode: lang) ?? lang)
            if name.isEmpty || lang == "und" { name = title.isEmpty ? "Tonspur \(out.count + 1)" : title }
            out.append(MPVTrack(id: id, name: name.prefix(1).uppercased() + name.dropFirst(), on: str(m, "track-list/\(i)/selected") == "yes"))
        }
        if Set(out.map(\.name)).count < out.count { out = out.enumerated().map { MPVTrack(id: $0.element.id, name: "\($0.element.name) \($0.offset + 1)", on: $0.element.on) } }
        return out
    }

    private func apply(_ props: [(String, Any)]) {
        let now = Date()
        if !paused && !buffering { watched += now.timeIntervalSince(lastTick) }
        lastTick = now
        for (k, v) in props {
            switch k {
            case "time-pos": if let d = v as? Double { time = d }
            case "duration": if let d = v as? Double, d > 0 { duration = d }
            case "pause": if let b = v as? Bool { paused = b }
            case "paused-for-cache":
                if let b = v as? Bool {
                    if b && !pfc && !seeking && startMs >= 0 { stalls += 1 }
                    pfc = b
                }
            case "seeking": if let b = v as? Bool { seeking = b }
            case "core-idle":
                if let b = v as? Bool, !b, startMs < 0, !paused {
                    startMs = Int(now.timeIntervalSince(created) * 1000)
                }
            case "eof-reached": if let b = v as? Bool, b { ended = true }
            case "demuxer-cache-time": if let d = v as? Double { cacheEnd = d }
            case "frame-drop-count": if let i = v as? Int { dropped = i }
            case "audio": if let a = v as? [MPVTrack] { audio = a }
            default: break
            }
        }
        buffering = startMs < 0 || pfc || seeking
    }
}
#else
/// Ohne MPVKit (z. B. lokaler Bau ohne Framework): immer AVPlayer
final class MPVEngine {
    static var available: Bool { false }
    let displayLayer = AVSampleBufferDisplayLayer()
    private(set) var time = 0.0, duration = 0.0, cacheEnd = 0.0
    private(set) var paused = false, buffering = false, ended = false
    private(set) var audio: [MPVTrack] = []
    private(set) var startMs = -1, stalls = 0, dropped = 0
    private(set) var watched = 0.0
    var onChange: (() -> Void)?, onEnd: (() -> Void)?, onError: ((String) -> Void)?, onLoaded: (() -> Void)?
    init?(url: URL, start: Double, userAgent: String) { return nil }
    func play() {}
    func pause() {}
    func togglePause() {}
    func seek(to t: Double, exact: Bool) {}
    func setSpeed(_ r: Float) {}
    func selectAudio(id: Int) {}
    func close() {}
    func recoverIfNeeded() {}
}
#endif

/// Bildfläche für mpv (AVSampleBufferDisplayLayer als Unter-Layer, folgt der View-Größe)
struct MPVSurface: UIViewRepresentable {
    let engine: MPVEngine
    final class V: UIView {
        var dl: AVSampleBufferDisplayLayer?
        #if os(iOS)
        // 2026-12-26 Owner: Bild im Bild beim Schließen der App auch mit dem mpv-Player (wie bisher beim AVPlayer)
        var pip: AVPictureInPictureController?
        var pipDelegate: PiPBridge?
        #endif
        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            dl?.frame = bounds
            CATransaction.commit()
        }
    }
    func makeUIView(context: Context) -> V {
        let v = V(); v.backgroundColor = .black
        v.dl = engine.displayLayer
        v.layer.addSublayer(engine.displayLayer)
        setupPiP(v)
        return v
    }
    func updateUIView(_ v: V, context: Context) {
        if v.dl !== engine.displayLayer {
            v.dl?.removeFromSuperlayer()
            v.dl = engine.displayLayer
            v.layer.addSublayer(engine.displayLayer)
            v.setNeedsLayout()
            setupPiP(v)
        }
        #if os(iOS)
        v.pip?.invalidatePlaybackState()
        #endif
    }
    private func setupPiP(_ v: V) {
        #if os(iOS)
        guard AVPictureInPictureController.isPictureInPictureSupported(), RemoteCfg.bool("player.mpv.pip", true) else { return }
        let d = PiPBridge(engine: engine)
        let src = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: engine.displayLayer, playbackDelegate: d)
        let c = AVPictureInPictureController(contentSource: src)
        c.canStartPictureInPictureAutomaticallyFromInline = true
        v.pip = c; v.pipDelegate = d
        #endif
    }
}

#if os(iOS)
/// Steuerung im Bild-im-Bild-Fenster (Play/Pause, ±Sprung) → mpv
final class PiPBridge: NSObject, AVPictureInPictureSampleBufferPlaybackDelegate {
    weak var engine: MPVEngine?
    init(engine: MPVEngine) { self.engine = engine }
    func pictureInPictureController(_ c: AVPictureInPictureController, setPlaying playing: Bool) {
        DispatchQueue.main.async { if playing { self.engine?.play() } else { self.engine?.pause() } }
    }
    func pictureInPictureControllerTimeRangeForPlayback(_ c: AVPictureInPictureController) -> CMTimeRange {
        let d = engine?.duration ?? 0, t = engine?.time ?? 0
        guard d > 0 else { return CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity) }
        // Zeitbereich relativ zur aktuellen Hostzeit, damit die Leiste im Fenster stimmt
        let now = CMClockGetTime(CMClockGetHostTimeClock())
        return CMTimeRange(start: CMTimeSubtract(now, CMTime(seconds: t, preferredTimescale: 600)), duration: CMTime(seconds: d, preferredTimescale: 600))
    }
    func pictureInPictureControllerIsPlaybackPaused(_ c: AVPictureInPictureController) -> Bool { engine?.paused ?? true }
    func pictureInPictureController(_ c: AVPictureInPictureController, didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}
    func pictureInPictureController(_ c: AVPictureInPictureController, skipByInterval skipInterval: CMTime, completion: @escaping () -> Void) {
        DispatchQueue.main.async {
            if let e = self.engine { e.seek(to: max(0, e.time + skipInterval.seconds), exact: false) }
            completion()
        }
    }
}
#endif
