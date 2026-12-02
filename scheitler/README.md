# Scheitler Software

Verwaltung für rechtliche Betreuungen: Klientenakte, Fristen, VBVG-Abrechnung, Vermögensverwaltung mit Rechnungslegung, Briefe und Dokumente. Nachfolger von „BdB at work“, mit Datenübernahme.

Läuft als **Windows-Programm** (Electron) und als **iPhone/iPad-App** (Capacitor). Beide nutzen dieselbe Oberfläche aus `web/`. Kein Konto, kein Abo, keine Internetverbindung nötig.

## Aufbau

| Ordner | Inhalt |
|---|---|
| `web/` | Oberfläche (HTML/CSS/JavaScript-Module, ohne Build-Schritt), Datenbank sql.js |
| `web/js/vbvg.js` | Vergütungsrecht (VBVG 2026, § 3 VBVG, § 1878 BGB, § 158c/§ 277 FamFG) |
| `web/js/bdbimport.js`, `dbf.js` | Übernahme aus BdB at work (FoxPro-DBF/FPT, RTF-Memos, DM → Euro) |
| `web/js/bankimport.js` | Kontoauszüge CSV (alle gängigen Banken) und CAMT.053 |
| `web/js/schema.js` | Datenbankschema; Änderungen immer als neue Migration anhängen |
| `desktop/` | Windows-Programm (Datenordner, tägliche Sicherung, PDF, Sperrdatei) |
| `ios/` | iOS-App-Konfiguration; das Xcode-Projekt entsteht im Build |
| `tests/` | `node --test tests/*.test.mjs`; Browsertest: `tests/e2e/ablauf.mjs` |

## Bauen

GitHub Actions (`.github/workflows/scheitler.yml`): Tests → Windows-Installer (NSIS) und unsignierte IPA.

Lokal: `cd desktop && npm install && npm start`.

## Rechtsstand

VBVG in der Fassung ab 01.01.2026 (BGBl. 2025 I Nr. 109). Bei Gesetzesänderungen `web/js/vbvg.js` und `tests/vbvg.test.mjs` anpassen.
