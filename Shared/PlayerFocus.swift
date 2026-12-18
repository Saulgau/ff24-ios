// 2026-12-18 Master-Prompt: feste, zustandsabhängige Fokus-Kette im Player statt Zufall/Geometrie.
// Apple TV (oben→unten): Einstellungen · Play · Skip/Karte · Nächste Folge · Leiste. iPhone/iPad: Nächste Folge unter der Leiste.
// Vorher stand „Nächste Folge“ nur links/rechts neben der Leiste – dort spult links/rechts aber → nie erreichbar.
// Reine Funktionen (ohne UIKit), damit tools/focus-test.swift sie unter Linux prüfen kann (Abnahme A01/A02).

enum PFDir { case up, down, left, right }

struct FocusCtx {
    let tv: Bool
    let showCc: Bool
    let overlay: PF?
    let nextAvail: Bool
}

enum PlayerFocus {
    static func topRow(_ c: FocusCtx) -> [PF] {
        let close: [PF] = c.tv ? [] : [.close]
        let rest: [PF] = c.showCc ? [.cc, .spd, .set] : [.spd, .set]
        return close + rest
    }
    static func midRow(_ c: FocusCtx) -> [PF] { let tv: [PF] = [.play], other: [PF] = [.rw, .play, .ff]; return c.tv ? tv : other }

    static func chain(_ c: FocusCtx) -> [[PF]] {
        var ch: [[PF]] = [topRow(c), midRow(c)]
        if let o = c.overlay { ch.append([o]) }
        if c.tv { if c.nextAvail { ch.append([.next]) }; ch.append([.seek]) }
        else { ch.append([.seek]); if c.nextAvail { ch.append([.next]) } }
        return ch
    }

    /// Einstieg in eine Gruppe: oben UT bzw. Tempo (nie das ausgeblendete UT-Symbol), Mitte immer Play.
    private static func entry(_ c: FocusCtx, _ g: [PF]) -> PF {
        if g == topRow(c) { return c.showCc ? .cc : .spd }
        if g.contains(.play) { return .play }
        return g[0]
    }

    /// Fokus auf etwas, das gerade nicht (mehr) da ist → nächster sinnvoller Knopf, nie „ins Leere“.
    static func valid(_ c: FocusCtx, _ f: PF) -> PF { chain(c).contains { $0.contains(f) } ? f : (c.overlay ?? .play) }

    /// Erster Fokus beim Einblenden per Pfeil (Steuerung war versteckt): hoch → „Nächste Folge“ zuerst, falls da.
    static func onShow(_ c: FocusCtx, _ d: PFDir) -> PF {
        if let o = c.overlay { return o }
        return d == .up && c.tv && c.nextAvail ? .next : .play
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
