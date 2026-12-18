import SwiftUI
import UIKit

// 2026-12-18 Owner/Master-Prompt: Weihnachts-Schnee wie auf filmfrei24.com und in der Android-App
// (gleiche Größen, Wind, Zeitraum). Aktiv jedes Jahr 1.12. 00:00 bis 1.1. 00:00 Europe/Berlin – ohne Update/Neustart,
// auch über Mitternacht (Prüfung pro Bild). Fernsteuerung app-config.json: winter.snow, winter.force.
// Nie im Player (fullScreenCover liegt darüber), fängt keine Eingaben/Fokus ab, pausiert im Hintergrund.

enum Winter {
    static let zone = TimeZone(identifier: "Europe/Berlin")!
    /// Reine Saisonregel – testbar (tools/winter-test.swift).
    static func inSeason(_ d: Date) -> Bool {
        var c = Calendar(identifier: .gregorian); c.timeZone = zone
        return c.component(.month, from: d) == 12
    }
    static func active(_ d: Date = Date()) -> Bool {
        RemoteCfg.bool("winter.force", false) || (RemoteCfg.bool("winter.snow", true) && inSeason(d))
    }
}

private struct Flake {
    var x, y: CGFloat; let z: CGFloat; let crys: Bool; let r, vy, sw, sp: CGFloat; var ph, rot: CGFloat; let vr, a: CGFloat
}

/// Kristall: 6 Arme mit Seitenästen, weich leuchtend (wie winter-schnee.php), einmal pro Größe vorgerendert.
private func crystalImage(_ r: CGFloat) -> UIImage {
    let s = r * 2 + 16
    let f = UIGraphicsImageRendererFormat.default(); f.scale = UIScreen.main.scale
    return UIGraphicsImageRenderer(size: CGSize(width: s, height: s), format: f).image { ctx in
        let c = ctx.cgContext
        c.translateBy(x: s / 2, y: s / 2)
        c.setShadow(offset: .zero, blur: r / 2.5, color: UIColor(red: 200/255, green: 225/255, blue: 1, alpha: 0.9).cgColor)
        c.setStrokeColor(UIColor(white: 1, alpha: 0.95).cgColor); c.setLineWidth(max(1, r / 7)); c.setLineCap(.round)
        for i in 0..<6 {
            c.saveGState(); c.rotate(by: CGFloat(i) * .pi / 3)
            c.move(to: .zero); c.addLine(to: CGPoint(x: 0, y: -r))
            c.move(to: CGPoint(x: 0, y: -r * 0.55)); c.addLine(to: CGPoint(x: -r * 0.28, y: -r * 0.78))
            c.move(to: CGPoint(x: 0, y: -r * 0.55)); c.addLine(to: CGPoint(x: r * 0.28, y: -r * 0.78))
            c.move(to: CGPoint(x: 0, y: -r * 0.3)); c.addLine(to: CGPoint(x: -r * 0.18, y: -r * 0.44))
            c.move(to: CGPoint(x: 0, y: -r * 0.3)); c.addLine(to: CGPoint(x: r * 0.18, y: -r * 0.44))
            c.strokePath(); c.restoreGState()
        }
        c.setFillColor(UIColor.white.cgColor); c.fillEllipse(in: CGRect(x: -r / 7, y: -r / 7, width: r * 2 / 7, height: r * 2 / 7))
    }
}

private func dotImage(_ r: CGFloat) -> UIImage {
    let s = r * 4
    return UIGraphicsImageRenderer(size: CGSize(width: s, height: s)).image { ctx in
        let cs = CGColorSpaceCreateDeviceRGB()
        let g = CGGradient(colorsSpace: cs, colors: [UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0.8).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray, locations: [0, 0.35, 1])!
        ctx.cgContext.drawRadialGradient(g, startCenter: CGPoint(x: s / 2, y: s / 2), startRadius: 0, endCenter: CGPoint(x: s / 2, y: s / 2), endRadius: s / 2, options: [])
    }
}

private final class SnowSim {
    var flakes: [Flake] = []
    var last: Date?
    var t0 = Date()
    var wind: CGFloat = 0
    var alpha: CGFloat = 0
    var size: CGSize = .zero
    let reduce = UIAccessibility.isReduceMotionEnabled
    let weak = ProcessInfo.processInfo.physicalMemory < 2_500_000_000 || ProcessInfo.processInfo.isLowPowerModeEnabled
    static let sprites: [Image] = ([4, 6, 8, 10, 12] as [CGFloat]).map { Image(uiImage: crystalImage($0)) }
    static let spriteR: [CGFloat] = [4, 6, 8, 10, 12]
    static let soft = Image(uiImage: dotImage(2))

    func make(_ top: Bool) -> Flake {
        func rnd(_ m: CGFloat) -> CGFloat { CGFloat.random(in: 0..<m) }
        let z = rnd(1), crys = z > 0.72
        let r: CGFloat = crys ? 4 + (z - 0.72) * 26 : 0.8 + z * 2.2
        let x = rnd(max(1, size.width))
        let y: CGFloat = top ? rnd(max(1, size.height)) : -r * 2 - rnd(40)
        let vy: CGFloat = (reduce ? 0.35 : 1) * (14 + z * 46 + rnd(10))
        let vr: CGFloat = crys ? (rnd(1) - 0.5) * 0.9 : 0
        let a: CGFloat = crys ? 0.75 + rnd(0.25) : 0.35 + z * 0.6
        return Flake(x: x, y: y, z: z, crys: crys, r: r, vy: vy, sw: 10 + rnd(25), sp: 0.4 + rnd(1.1),
                     ph: rnd(7), rot: rnd(7), vr: vr, a: a)
    }

    func step(_ now: Date, _ sz: CGSize) {
        if sz != size { size = sz }
        let want = Int(min(170, max(45, sz.width * sz.height / 9000)) * (reduce ? 0.3 : weak ? 0.5 : 1))
        while flakes.count < want { flakes.append(make(true)) }
        if flakes.count > want { flakes.removeLast(flakes.count - want) }
        let dt = min(0.05, CGFloat(now.timeIntervalSince(last ?? now))); last = now
        let t = CGFloat(now.timeIntervalSince(t0))
        let gust = sin(t * 0.13) * 18 + sin(t * 0.47) * 7
        wind += (gust - wind) * min(1, dt * 0.8)
        for i in flakes.indices {
            var f = flakes[i]
            f.y += f.vy * dt; f.ph += f.sp * dt
            f.x += sin(f.ph) * f.sw * dt + wind * (0.4 + f.z) * dt; f.rot += f.vr * dt
            if f.y > sz.height + f.r * 2 { flakes[i] = make(false); continue }
            if f.x < -30 { f.x += sz.width + 60 } else if f.x > sz.width + 30 { f.x -= sz.width + 60 }
            flakes[i] = f
        }
        if alpha < 1 { alpha = min(1, alpha + dt / 1.6) }
    }
}

/// Über den Inhalt legen: `.overlay(SnowOverlay())`. Zeichnet außerhalb der Saison nichts.
struct SnowOverlay: View {
    @Environment(\.scenePhase) private var phase
    @State private var sim = SnowSim()
    @State private var on = Winter.active()
    @AppStorage("ff24.snow") private var wanted = true   // Abschalter in den Einstellungen
    private let tick = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if on && wanted && phase == .active {
                TimelineView(.animation) { tl in
                    Canvas { ctx, size in
                        sim.step(tl.date, size)
                        for f in sim.flakes {
                            var c = ctx
                            c.opacity = Double(f.a * sim.alpha)
                            if f.crys {
                                let i = min(SnowSim.sprites.count - 1, max(0, Int((f.r - 4) / 2)))
                                let s = (SnowSim.spriteR[i] * 2 + 16) * (f.r / SnowSim.spriteR[i])
                                c.translateBy(x: f.x, y: f.y); c.rotate(by: .radians(Double(f.rot)))
                                c.draw(SnowSim.sprites[i], in: CGRect(x: -s / 2, y: -s / 2, width: s, height: s))
                            } else {
                                let ds = f.r * 4
                                c.draw(SnowSim.soft, in: CGRect(x: f.x - ds / 2, y: f.y - ds / 2, width: ds, height: ds))
                            }
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .ignoresSafeArea()
        .onReceive(tick) { _ in on = Winter.active() }   // Jahreswechsel bei laufender App
        .onChange(of: phase) { _ in on = Winter.active() }
    }
}
