// Linux-Test für PlayerFocus.swift (2026-12-18 Master-Prompt A01/A02):
//   tools/focus-test.sh
var fails = 0
func eq(_ a: PF, _ b: PF, _ what: String) { if a != b { fails += 1; print("FEHLER \(what): \(a) statt \(b)") } else { print("ok   \(what)") } }
func walk(_ c: FocusCtx, _ f: PF, _ ds: [PFDir]) -> PF { ds.reduce(f) { PlayerFocus.move(c, from: $0, $1) } }

let tvNext = FocusCtx(tv: true, showCc: true, overlay: nil, nextAvail: true)
let tvFilm = FocusCtx(tv: true, showCc: true, overlay: nil, nextAvail: false)
eq(PlayerFocus.onShow(tvNext, .up), .next, "A01 hoch aus versteckt = Nächste Folge")
eq(walk(tvNext, .seek, [.up]), .next, "A01 Leiste hoch = Nächste Folge")
eq(walk(tvNext, .seek, [.up, .up]), .play, "A01 dann Play")
eq(walk(tvNext, .seek, [.up, .up, .up]), .cc, "A01 dann oben")
eq(walk(tvNext, .seek, [.up, .up, .up, .up]), .cc, "oben kein Sprung")
eq(walk(tvNext, .spd, [.down, .down, .down]), .seek, "runter umgekehrt")
eq(PlayerFocus.onShow(tvFilm, .up), .play, "A02 Film: Play")
eq(walk(tvFilm, .play, [.up, .right, .right, .right]), .set, "A02 Einstellungen erreichbar, Rand bleibt")
eq(walk(FocusCtx(tv: true, showCc: false, overlay: nil, nextAvail: false), .play, [.up, .left]), .spd, "ohne UT nie unsichtbares Symbol")
eq(walk(FocusCtx(tv: true, showCc: true, overlay: .skip, nextAvail: false), .seek, [.up]), .skip, "Skip vor Play")
eq(PlayerFocus.valid(tvFilm, .next), .play, "Nächste Folge weg → Play")
eq(walk(FocusCtx(tv: false, showCc: true, overlay: nil, nextAvail: true), .play, [.down, .down]), .next, "iPhone: Nächste Folge unter Leiste")
print(fails == 0 ? "ALLE OK" : "\(fails) FEHLER")
