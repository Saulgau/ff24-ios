// Linux-Test der Saisonregel (A11). Aufruf: tools/winter-test.sh
import Foundation
var fails = 0
func iso(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }
func check(_ s: String, _ want: Bool) { let got = inSeasonBerlin(iso(s)); print(got == want ? "ok  " : "FEHLER", s, got); if got != want { fails += 1 } }
check("2026-11-30T22:59:00Z", false)   // 30.11. 23:59 Berlin
check("2026-11-30T23:00:00Z", true)    // 1.12. 00:00
check("2026-12-31T22:59:00Z", true)    // 31.12. 23:59
check("2026-12-31T23:00:00Z", false)   // 1.1. 00:00
check("2027-11-30T23:00:00Z", true)    // jedes Jahr wieder
print(fails == 0 ? "ALLE OK" : "\(fails) FEHLER")
