// Linux-Test für PlayerFocus.swift (gleiche Fälle wie Android PlayerFocusTest, Stand 2026-12-24):
//   tools/focus-test.sh
var fails = 0
func eq(_ a: PF, _ b: PF, _ what: String) { if a != b { fails += 1; print("FEHLER \(what): \(a) statt \(b)") } else { print("ok   \(what)") } }
func walk(_ c: FocusCtx, _ f: PF, _ ds: [PFDir]) -> PF { ds.reduce(f) { PlayerFocus.move(c, from: $0, $1) } }

let tvNext = FocusCtx(tv: true, showCc: true, overlay: nil, nextAvail: true)
let tvFilm = FocusCtx(tv: true, showCc: true, overlay: nil, nextAvail: false)
eq(PlayerFocus.onShow(tvNext, .up), .seek, "hoch aus versteckt = Leiste")
eq(PlayerFocus.onShow(tvNext, .down), .play, "runter aus versteckt = Play")
eq(walk(tvNext, .seek, [.up]), .next, "Leiste hoch = Nächste Folge")
eq(walk(tvNext, .seek, [.up, .up]), .play, "dann Play")
eq(walk(tvNext, .seek, [.up, .up, .up]), .close, "dann Zurück")
eq(walk(tvNext, .seek, [.up, .up, .up, .up]), .close, "oben kein Sprung")
eq(walk(tvFilm, .seek, [.up]), .play, "Film ohne Pille: Leiste hoch = Play")
eq(walk(tvNext, .play, [.up]), .close, "Play hoch = Zurück, nie Einstellungen")
eq(walk(tvFilm, .play, [.up, .right]), .cc, "rechts von Zurück = UT")
eq(walk(tvFilm, .play, [.up, .right, .right, .right, .right]), .set, "Einstellungen, Rand bleibt")
eq(walk(tvFilm, .set, [.down]), .play, "Einstellungen runter = Play")
eq(walk(tvNext, .play, [.down]), .next, "Play runter = Nächste Folge")
eq(walk(tvNext, .play, [.down, .down]), .seek, "dann Leiste")
eq(walk(FocusCtx(tv: true, showCc: false, overlay: nil, nextAvail: false), .play, [.up, .right]), .spd, "ohne UT nie unsichtbares Symbol")
let sk = FocusCtx(tv: true, showCc: true, overlay: .skip, nextAvail: false)
eq(PlayerFocus.onShow(sk, .down), .skip, "Skip eingeblendet: runter = Skip")
eq(walk(sk, .seek, [.up]), .skip, "Leiste hoch = Skip")
eq(walk(sk, .skip, [.up]), .play, "Skip hoch = Play")
eq(PlayerFocus.valid(tvFilm, .next), .play, "Nächste Folge weg → Play")
eq(walk(FocusCtx(tv: false, showCc: true, overlay: nil, nextAvail: true), .play, [.down, .down]), .next, "iPhone: Nächste Folge unter Leiste")
print(fails == 0 ? "ALLE OK" : "\(fails) FEHLER")
