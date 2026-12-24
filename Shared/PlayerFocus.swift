// 2026-12-18 Master-Prompt: feste, zustandsabhängige Fokus-Kette im Player statt Zufall/Geometrie.
// 2026-12-24 Owner (endgültig, gleich wie Android TV): die Kette folgt dem Bild.
//   Apple TV: oben Zurück links + UT · Tempo · Zahnrad rechts · Play (Mitte) · Skip/„Nächste Folge“ (Pille unten rechts
//   über der Leiste) · Leiste. Hoch von Play landet auf Zurück (nie von selbst auf den Einstellungen).
//   iPhone/iPad: oben ✕ + Einstellungen, Mitte 10 s · Play · 10 s, Skip, Leiste, „Nächste Folge“ unter der Leiste.
// Reine Funktionen (ohne UIKit), damit tools/focus-test.swift sie unter Linux prüfen kann.

enum PFDir { case up, down, left, right }

struct FocusCtx {
    let tv: Bool
    let showCc: Bool
    let overlay: PF?
    let nextAvail: Bool
}

enum PlayerFocus {
    static func topRow(_ c: FocusCtx) -> [PF] {
        let rest: [PF] = c.showCc ? [.cc, .spd, .set] : [.spd, .set]
        return [.close] + rest
    }
    static func midRow(_ c: FocusCtx) -> [PF] { let tv: [PF] = [.play], other: [PF] = [.rw, .play, .ff]; return c.tv ? tv : other }
    /// Pille unten rechts (Apple TV): eingeblendeter Skip-/Nächste-Folge-Knopf, sonst „Nächste Folge“, falls es eine gibt.
    static func pill(_ c: FocusCtx) -> PF? { c.overlay ?? (c.nextAvail ? .next : nil) }

    static func chain(_ c: FocusCtx) -> [[PF]] {
        var ch: [[PF]] = [topRow(c), midRow(c)]
        if c.tv {
            if let p = pill(c) { ch.append([p]) }
            ch.append([.seek])
        } else {
            if let o = c.overlay { ch.append([o]) }
            ch.append([.seek]); if c.nextAvail { ch.append([.next]) }
        }
        return ch
    }

    /// Einstieg in eine Gruppe: oben am TV Zurück, sonst UT bzw. Tempo (nie das ausgeblendete UT-Symbol), Mitte immer Play.
    private static func entry(_ c: FocusCtx, _ g: [PF]) -> PF {
        if g == topRow(c) { return c.tv ? .close : (c.showCc ? .cc : .spd) }
        if g.contains(.play) { return .play }
        return g[0]
    }

    /// Fokus auf etwas, das gerade nicht (mehr) da ist → nächster sinnvoller Knopf, nie „ins Leere“.
    static func valid(_ c: FocusCtx, _ f: PF) -> PF { chain(c).contains { $0.contains(f) } ? f : (c.overlay ?? .play) }

    /// Erster Fokus beim Einblenden per Pfeil (Steuerung war versteckt): am TV trifft hoch zuerst die Leiste (unten),
    /// sonst der eingeblendete Knopf bzw. Play.
    static func onShow(_ c: FocusCtx, _ d: PFDir) -> PF {
        if c.tv && d == .up { return .seek }
        return c.overlay ?? .play
    }

    static func move(_ c: FocusCtx, from: PF, _ d: PFDir) -> PF {
        let f = valid(c, from)
        let ch = chain(c)
        let gi = ch.firstIndex { $0.contains(f) } ?? 0
        let row = ch[gi]
        switch d {
        case .left, .right:
            guard let i = row.firstIndex(of: f) else { return f }
            let j = i + (d == .right ? 1 : -1)
            return row.indices.contains(j) ? row[j] : f          // am Rand: stehen bleiben, kein Sprung
        case .up: return gi > 0 ? entry(c, ch[gi - 1]) : f
        case .down: return gi < ch.count - 1 ? entry(c, ch[gi + 1]) : f
        }
    }
}
