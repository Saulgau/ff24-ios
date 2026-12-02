// Vergütungsberechnung nach dem Vormünder- und Betreuervergütungsgesetz (VBVG)
// in der ab 01.01.2026 geltenden Fassung (BGBl. 2025 I Nr. 109).
//
// Regeln (Gesetzestext in Klammern):
// - Monatliche Fallpauschale je nach Vergütungsstufe, Vermögensstatus, Wohnform
//   und Dauer der Betreuung (§ 8 Abs. 1, § 9 Abs. 1, Anlage).
// - Dauer: erste zwölf Monate / ab dem 13. Monat (§ 9 Abs. 2).
//   Monatsberechnung nach § 187 Abs. 1 und § 188 Abs. 2 BGB: Der Tag, an dem die
//   Betreuung beginnt, zählt nicht mit; Monat 1 endet am Tag mit derselben Zahl
//   im Folgemonat.
// - Wohnform und Vermögensstatus: maßgeblich ist das Ende des Abrechnungsmonats (§ 9 Abs. 4 S. 1, 2).
// - Sonstige Änderungen innerhalb eines Monats (z. B. Ende der Betreuung,
//   Betreuerwechsel, Änderung der Vergütungsstufe): zeitanteilig nach Tagen,
//   Monat = 30 Tage (§ 9 Abs. 4 S. 3, § 191 BGB).
// - Verhinderungsbetreuer: immer nach Tagen (§ 11 Abs. 2).
// - Abrechnung jeweils nach drei Monaten (§ 14 Abs. 1), Erlöschen nach 15 Monaten (§ 15 Abs. 3).
// - Leistungen vor dem 01.01.2026: altes Recht bis zum Ende des angefangenen
//   Abrechnungsmonats (§ 19) – wird hier nicht berechnet, sondern gemeldet.

import { plusMonate, plusTage, tageInklusive, min, max, istDatum, datumDE } from './util.js';

export const RECHTSSTAND = 'VBVG in der Fassung ab 01.01.2026 (BGBl. 2025 I Nr. 109)';
export const NEUES_RECHT_AB = '2026-01-01';

// Monatliche Fallpauschalen in Cent: [stufe][mittellos][stationaer][ab13]
const ANLAGE = {
  1: {
    nichtMittellos: { stationaer: [23300, 11500], andere: [32500, 19200] },
    mittellos: { stationaer: [20800, 9800], andere: [24700, 14400] },
  },
  2: {
    nichtMittellos: { stationaer: [30500, 15500], andere: [42700, 25000] },
    mittellos: { stationaer: [27500, 13000], andere: [32400, 19000] },
  },
};

export function fallpauschale({ stufe, mittellos, stationaer, monatNr }) {
  const s = ANLAGE[stufe];
  if (!s) throw new Error(`Unbekannte Vergütungsstufe: ${stufe}`);
  const ab13 = monatNr >= 13 ? 1 : 0;
  const cent = s[mittellos ? 'mittellos' : 'nichtMittellos'][stationaer ? 'stationaer' : 'andere'][ab13];
  const nr = `${stufe}.${mittellos ? 2 : 1}.${stationaer ? 1 : 2}.${ab13 ? 2 : 1}`;
  return { cent, nr };
}

export function pauschalenTabelle() {
  const zeilen = [];
  for (const stufe of [1, 2]) for (const mittellos of [false, true]) for (const stationaer of [true, false]) {
    for (const monatNr of [1, 13]) {
      const { cent, nr } = fallpauschale({ stufe, mittellos, stationaer, monatNr });
      zeilen.push({ stufe, mittellos, stationaer, ab13: monatNr === 13, cent, nr });
    }
  }
  return zeilen;
}

// Betreuungsmonat n (1-basiert): [Beginn, Ende], beide Tage eingeschlossen.
export function betreuungsmonat(beginn, n) {
  const ende = plusMonate(beginn, n);
  const start = n === 1 ? plusTage(beginn, 1) : plusTage(plusMonate(beginn, n - 1), 1);
  return { n, von: start, bis: ende };
}

// Nummer des Betreuungsmonats, in den ein Datum fällt.
export function monatNrFuer(beginn, datum) {
  if (datum <= beginn) return 0;
  let n = Math.max(1, Math.floor(tageInklusive(beginn, datum) / 31));
  while (betreuungsmonat(beginn, n).bis < datum) n++;
  while (n > 1 && betreuungsmonat(beginn, n - 1).bis >= datum) n--;
  return n;
}

// Wert aus einem Verlauf [{ab:'JJJJ-MM-TT', ...}] zum Stichtag.
export function wertAm(verlauf, datum) {
  let treffer = null;
  for (const e of [...verlauf].sort((a, b) => (a.ab < b.ab ? -1 : 1))) {
    if (e.ab <= datum) treffer = e;
  }
  return treffer;
}

// Vorschläge für Abrechnungszeiträume zu je drei Betreuungsmonaten (§ 14 Abs. 1).
export function quartale(beginn, bisDatum, ende = null) {
  const liste = [];
  for (let q = 0; q < 400; q++) {
    const von = betreuungsmonat(beginn, q * 3 + 1).von;
    let bis = betreuungsmonat(beginn, q * 3 + 3).bis;
    if (ende && von > ende) break;
    if (von > bisDatum) break;
    if (ende && bis > ende) bis = ende;
    liste.push({ nr: q + 1, von, bis, monate: [q * 3 + 1, q * 3 + 2, q * 3 + 3], abgeschlossen: bis <= bisDatum });
  }
  return liste;
}

// Letzter Tag, an dem der Anspruch für einen Zeitraum noch geltend gemacht werden kann (§ 15 Abs. 3).
export function erloeschensDatum(zeitraumBis) {
  return plusMonate(zeitraumBis, 15);
}

/**
 * Berechnet die Fallpauschalen für einen Abrechnungszeitraum.
 * @param {object} p
 * @param {string} p.betreuungBeginn  Beginn der Betreuung (erstmalige Bestellung, maßgeblich für die Dauer)
 * @param {string} p.von, p.bis       Abrechnungszeitraum
 * @param {string} [p.taetigVon]      Bestellung dieses Betreuers (bei Betreuerwechsel), Tag zählt nicht mit
 * @param {string} [p.taetigBis]      Ende der Betreuung / Entlassung (Tag zählt mit)
 * @param {Array}  p.stufen           [{ab, stufe}]  Vergütungsstufe des Betreuers
 * @param {Array}  p.status           [{ab, stationaer:boolean, mittellos:boolean}]
 * @param {boolean}[p.verhinderung]   Verhinderungsbetreuer (§ 11 Abs. 2)
 */
export function berechneFallpauschalen(p) {
  const fehler = [];
  const hinweise = [];
  const positionen = [];

  for (const [feld, name] of [['betreuungBeginn', 'Beginn der Betreuung'], ['von', 'Zeitraum von'], ['bis', 'Zeitraum bis']]) {
    if (!istDatum(p[feld])) fehler.push(`${name} fehlt oder ist kein gültiges Datum.`);
  }
  if (!p.stufen?.length) fehler.push('Die Vergütungsstufe des Betreuers ist nicht hinterlegt (Einstellungen › Betreuer).');
  if (!p.status?.length) fehler.push('Wohnform und Vermögensstatus des Klienten sind nicht hinterlegt (Akte › Betreuung › Vergütungsstatus).');
  if (fehler.length) return { positionen, summeCent: 0, fehler, hinweise };
  if (p.bis < p.von) return { positionen, summeCent: 0, fehler: ['„Zeitraum bis“ liegt vor „Zeitraum von“.'], hinweise };

  // Tatsächlicher Abrechnungsbereich
  const ersterTag = plusTage(p.betreuungBeginn, 1);
  let start = max(p.von, ersterTag);
  if (p.taetigVon && istDatum(p.taetigVon)) start = max(start, plusTage(p.taetigVon, 1));
  let ende = p.bis;
  if (p.taetigBis && istDatum(p.taetigBis)) ende = min(ende, p.taetigBis);
  if (ende < start) {
    return { positionen, summeCent: 0, fehler: ['Im gewählten Zeitraum war keine vergütungsfähige Betreuung (Beginn/Ende prüfen).'], hinweise };
  }

  const stufenWechsel = p.stufen.map((s) => s.ab).filter((d) => d > start && d <= ende);
  let n = monatNrFuer(p.betreuungBeginn, start);

  while (true) {
    const m = betreuungsmonat(p.betreuungBeginn, n);
    if (m.von > ende) break;
    const segVon = max(m.von, start);
    const segBis = min(m.bis, ende);
    const monatVoll = segVon === m.von && segBis === m.bis;

    if (m.von < NEUES_RECHT_AB) {
      fehler.push(`Betreuungsmonat ${n} (${datumDE(m.von)}–${datumDE(m.bis)}) hat vor dem 01.01.2026 begonnen. Dafür gilt nach § 19 VBVG noch das alte Recht. Bitte diesen Monat getrennt abrechnen.`);
      n++;
      continue;
    }

    // Status zum Ende des Abrechnungsmonats (bei vorzeitigem Ende: zum letzten Tag)
    const stichtag = monatVoll ? m.bis : segBis;
    const st = wertAm(p.status, stichtag);
    if (!st) {
      fehler.push(`Für den ${datumDE(stichtag)} sind Wohnform und Vermögensstatus nicht erfasst.`);
      n++;
      continue;
    }

    // Unterabschnitte bei Stufenwechsel innerhalb des Monats
    const grenzen = [segVon, ...stufenWechsel.filter((d) => d > segVon && d <= segBis), plusTage(segBis, 1)];
    const teile = [];
    for (let i = 0; i < grenzen.length - 1; i++) {
      const tv = grenzen[i];
      const tb = plusTage(grenzen[i + 1], -1);
      const stufeEintrag = wertAm(p.stufen, tv);
      if (!stufeEintrag) {
        fehler.push(`Für den ${datumDE(tv)} ist keine Vergütungsstufe hinterlegt.`);
        continue;
      }
      teile.push({ von: tv, bis: tb, stufe: Number(stufeEintrag.stufe), tage: tageInklusive(tv, tb) });
    }

    const monatsTage = tageInklusive(m.von, m.bis);
    for (const t of teile) {
      const { cent, nr } = fallpauschale({ stufe: t.stufe, mittellos: !!st.mittellos, stationaer: !!st.stationaer, monatNr: n });
      let betrag, anteil;
      if (monatVoll && teile.length === 1 && !p.verhinderung) {
        betrag = cent;
        anteil = 'voller Monat';
      } else if (monatVoll && teile.length > 1) {
        // Stufenwechsel im vollen Monat: tagesgenau aufteilen, Summe ergibt genau einen Monat
        betrag = Math.round((cent * t.tage) / monatsTage);
        anteil = `${t.tage} von ${monatsTage} Tagen`;
      } else {
        const tage = Math.min(t.tage, 30);
        betrag = Math.min(cent, Math.round((cent * tage) / 30));
        anteil = `${t.tage} ${t.tage === 1 ? 'Tag' : 'Tage'} × 1/30`;
      }
      positionen.push({
        monatNr: n,
        von: t.von,
        bis: t.bis,
        tage: t.tage,
        stufe: t.stufe,
        mittellos: !!st.mittellos,
        stationaer: !!st.stationaer,
        nr,
        monatsCent: cent,
        anteil,
        betragCent: betrag,
        text: `Monat ${n}: ${datumDE(t.von)}–${datumDE(t.bis)}, Nr. ${nr} (${st.mittellos ? 'mittellos' : 'nicht mittellos'}, ${st.stationaer ? 'stationäre Einrichtung' : 'andere Wohnform'}, ${n >= 13 ? 'ab 13. Monat' : 'erste 12 Monate'})`,
      });
    }
    if (!monatVoll) hinweise.push(`Monat ${n} ist nur teilweise im Zeitraum und wird tageweise berechnet (§ 9 Abs. 4 S. 3 VBVG, Monat = 30 Tage).`);
    n++;
  }

  const summeCent = positionen.reduce((s, x) => s + x.betragCent, 0);
  const allesMittellos = positionen.length > 0 && positionen.every((x) => x.mittellos);
  const keinerMittellos = positionen.every((x) => !x.mittellos);
  const zahler = allesMittellos ? 'staatskasse' : keinerMittellos ? 'betreuter' : 'gemischt';
  if (zahler === 'gemischt') hinweise.push('Im Zeitraum wechselt der Vermögensstatus. Die Monate „mittellos“ trägt die Staatskasse (§ 15 Abs. 1 VBVG), die übrigen der Betreute.');
  const frist = erloeschensDatum(p.bis);
  return { positionen, summeCent, fehler, hinweise, zahler, erloeschenAm: frist };
}

// ---------- Weitere Vergütungsarten ----------

// § 3 Abs. 1 VBVG: Stundensätze für Vormünder, Ergänzungs-/Sterilisationsbetreuer (§ 11 Abs. 1),
// berufsmäßige Verfahrenspfleger (§ 277 Abs. 2 FamFG).
export const STUNDENSAETZE = {
  ohne: { cent: 2600, text: 'ohne besondere Kenntnisse (§ 3 Abs. 1 S. 1 VBVG)' },
  lehre: { cent: 3300, text: 'Lehre oder vergleichbare Ausbildung (§ 3 Abs. 1 S. 2 Nr. 1 VBVG)' },
  hochschule: { cent: 4400, text: 'Hochschule oder vergleichbare Ausbildung (§ 3 Abs. 1 S. 2 Nr. 2 VBVG)' },
};

// § 1878 BGB: 18 × Höchstsatz Zeugenentschädigung (§ 22 JVEG: 25 €) = 450 € pro Jahr.
export const EHRENAMT_PAUSCHALE_CENT = 45000;

// § 158c Abs. 1 FamFG
export const VERFAHRENSBEISTAND_CENT = 69000;
export const VERFAHRENSBEISTAND_WEITERES_KIND_CENT = 55500;

// § 277 Abs. 3 FamFG: Aufwandspauschale je veranschlagter Stunde
export const VP_AUFWAND_JE_STUNDE_CENT = 400;

// § 5 Abs. 2 S. 1 Nr. 2 JVEG: Fahrtkosten je gefahrenem Kilometer
export const KM_SATZ_CENT = 42;

export function stundenAbrechnung({ minuten, satz = 'hochschule', satzCent = null, ustProzent = 0, kilometer = 0, auslagenCent = 0, sonderzeitMinuten = 0 }) {
  const stdSatz = satzCent ?? STUNDENSAETZE[satz]?.cent;
  if (!stdSatz) throw new Error('Stundensatz fehlt');
  const verguetung = Math.round((stdSatz * minuten) / 60);
  // § 16 VBVG: +25 % für Zeiten außerhalb der Geschäftszeiten (nur Verfahrens-/Umgangspfleger)
  const zuschlag = Math.round((stdSatz * 0.25 * sonderzeitMinuten) / 60);
  const fahrt = Math.round(kilometer * KM_SATZ_CENT);
  const netto = verguetung + zuschlag + fahrt + auslagenCent;
  const ust = Math.round((netto * ustProzent) / 100);
  return { stdSatz, verguetung, zuschlag, fahrt, auslagen: auslagenCent, netto, ust, brutto: netto + ust };
}

export function vpPauschale({ stunden, satz = 'hochschule' }) {
  const stdSatz = STUNDENSAETZE[satz].cent;
  const verguetung = Math.round(stdSatz * stunden);
  const aufwand = Math.round(VP_AUFWAND_JE_STUNDE_CENT * stunden);
  return { stdSatz, verguetung, aufwand, brutto: verguetung + aufwand };
}

export function verfahrensbeistand({ kinder = 1 }) {
  const k = Math.max(1, Math.floor(kinder));
  const positionen = [{ text: 'Vergütung 1. Kind (§ 158c Abs. 1 S. 1 FamFG)', cent: VERFAHRENSBEISTAND_CENT }];
  for (let i = 2; i <= k; i++) positionen.push({ text: `Pauschale ${i}. Kind im selben Haushalt (§ 158c Abs. 1 S. 2 FamFG)`, cent: VERFAHRENSBEISTAND_WEITERES_KIND_CENT });
  return { positionen, brutto: positionen.reduce((s, p) => s + p.cent, 0) };
}

// Ehrenamtliche Aufwandspauschale für das Betreuungsjahr, das am Jahrestag der Bestellung endet.
export function ehrenamtJahr(bestellung, jahrNr) {
  const von = plusTage(plusMonate(bestellung, (jahrNr - 1) * 12), 1);
  const bis = plusMonate(bestellung, jahrNr * 12);
  return { von, bis, cent: EHRENAMT_PAUSCHALE_CENT, faellig: bis };
}
