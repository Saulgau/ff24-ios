// Abrechnung auf Basis der gespeicherten Daten: offene Quartale finden, VBVG berechnen, Abrechnung anlegen.

import * as db from './db.js';
import { heute, plusTage, max, vollerName } from './util.js';
import { berechneFallpauschalen, quartale, erloeschensDatum, NEUES_RECHT_AB, betreuungsmonat, monatNrFuer } from './vbvg.js';

export const ABRECHNUNGSARTEN = {
  vbvg: 'Fallpauschalen nach VBVG',
  stunden: 'Abrechnung nach Stunden (§ 3 VBVG)',
  vp_pauschal: 'Verfahrenspflegschaft pauschal (§ 277 Abs. 3 FamFG)',
  verfahrensbeistand: 'Verfahrensbeistand (§ 158c FamFG)',
  ehrenamt: 'Aufwandspauschale Ehrenamt (§ 1878 BGB)',
  frei: 'Freie Rechnung',
};

// Erster Tag, ab dem nach neuem Recht abgerechnet wird: Beginn des ersten Betreuungsmonats,
// der am oder nach dem 01.01.2026 anfängt (§ 19 VBVG: altes Recht bis Ende des angefangenen Monats).
export function abrechenbarAb(betreuungBeginn, von) {
  if (von >= NEUES_RECHT_AB) return von;
  let n = Math.max(1, monatNrFuer(betreuungBeginn, NEUES_RECHT_AB));
  while (betreuungsmonat(betreuungBeginn, n).von < NEUES_RECHT_AB) n++;
  const start = betreuungsmonat(betreuungBeginn, n).von;
  return start > von ? start : von;
}

export function aktuellesVerfahren(klientId) {
  return db.eins("SELECT * FROM verfahren WHERE klient_id = ? ORDER BY COALESCE(ende, '9999') DESC, betreuung_beginn DESC LIMIT 1", [klientId]);
}

export function stufenVon(betreuerId) {
  if (!betreuerId) return [];
  return db.alle('SELECT ab, stufe FROM betreuer_stufe WHERE betreuer_id = ? ORDER BY ab', [betreuerId]);
}

export function statusVon(klientId) {
  return db.alle('SELECT ab, stationaer, mittellos FROM verguetungsstatus WHERE klient_id = ? ORDER BY ab', [klientId])
    .map((s) => ({ ab: s.ab, stationaer: !!s.stationaer, mittellos: !!s.mittellos }));
}

export function vbvgBerechnen(klientId, von, bis) {
  const k = db.holen('klienten', klientId);
  const v = aktuellesVerfahren(klientId);
  if (!v || !v.betreuung_beginn) {
    return { positionen: [], summeCent: 0, fehler: ['In der Akte fehlt der Beginn der Betreuung (Reiter „Betreuung“).'], hinweise: [] };
  }
  return berechneFallpauschalen({
    betreuungBeginn: v.betreuung_beginn,
    taetigVon: v.bestellt_am && v.bestellt_am > v.betreuung_beginn ? v.bestellt_am : null,
    taetigBis: v.ende || k.sterbedatum || null,
    von, bis,
    stufen: stufenVon(k.betreuer_id),
    status: statusVon(klientId),
    verhinderung: !!v.verhinderung || k.fallart === 'verhinderung',
  });
}

// Ist der Zeitraum bereits (ganz oder teilweise) abgerechnet?
export function ueberschneidung(klientId, von, bis, ohneId = null) {
  return db.alle("SELECT * FROM abrechnungen WHERE klient_id = ? AND art = 'vbvg' AND von <= ? AND bis >= ? AND id IS NOT ?", [klientId, bis, von, ohneId]);
}

/** Alle abgeschlossenen, noch nicht abgerechneten VBVG-Quartale aller Klienten. */
export function offeneQuartale(stichtag = heute()) {
  const liste = [];
  const klienten = db.alle("SELECT * FROM klienten WHERE fallart IN ('betreuung','verhinderung') AND status != 'anfrage'");
  for (const k of klienten) {
    const v = aktuellesVerfahren(k.id);
    if (!v?.betreuung_beginn) continue;
    const ende = v.ende || k.sterbedatum || null;
    const abgerechnet = db.alle("SELECT von, bis FROM abrechnungen WHERE klient_id = ? AND art = 'vbvg'", [k.id]);
    for (const q of quartale(v.betreuung_beginn, stichtag, ende)) {
      const startTaetig = v.bestellt_am && v.bestellt_am > v.betreuung_beginn ? plusTage(v.bestellt_am, 1) : q.von;
      if (q.bis < startTaetig) continue;
      if (abrechenbarAb(v.betreuung_beginn, q.von) > q.bis) continue; // komplett altes Recht
      const fertig = q.abgeschlossen || (ende && q.bis === ende && ende <= stichtag);
      if (!fertig) continue;
      if (abgerechnet.some((a) => a.von <= q.bis && a.bis >= q.von)) continue;
      const erloeschen = erloeschensDatum(q.bis);
      liste.push({
        klient: k, name: vollerName(k), verfahren: v, von: abrechenbarAb(v.betreuung_beginn, max(q.von, startTaetig)), bis: q.bis, quartal: q.nr,
        altesRecht: q.von < NEUES_RECHT_AB,
        erloeschen, tageBisErloeschen: Math.round((Date.parse(erloeschen) - Date.parse(stichtag)) / 86400000),
      });
    }
  }
  return liste.sort((a, b) => (a.erloeschen < b.erloeschen ? -1 : 1));
}

export function neueNummer(datum = heute()) {
  const jahr = datum.slice(0, 4);
  const praefix = db.einstellung('rechnung_praefix', 'R');
  let n;
  do {
    n = `${praefix}${jahr}-${String(db.naechsteNummer('rechnung', jahr)).padStart(4, '0')}`;
  } while (db.wert('SELECT 1 FROM abrechnungen WHERE nummer = ?', [n]));
  return n;
}

export function abrechnungSpeichern(daten) {
  const datum = daten.datum || heute();
  const id = db.einfuegen('abrechnungen', {
    ...daten,
    nummer: daten.nummer || neueNummer(datum),
    datum,
    positionen: JSON.stringify(daten.positionen || []),
    erloeschen_am: daten.bis ? erloeschensDatum(daten.bis) : null,
  });
  if (daten.leistungIds?.length) {
    for (const lid of daten.leistungIds) db.aendern('leistungen', lid, { abrechnung_id: id }, { still: true });
  }
  return id;
}

export function abrechnungStatus(a) {
  if (a.bezahlt_am) return { text: 'Bezahlt', farbe: 'gruen' };
  if (a.eingereicht_am) return { text: 'Eingereicht', farbe: 'blau' };
  if (a.erloeschen_am && a.erloeschen_am < heute()) return { text: 'Frist abgelaufen', farbe: 'rot' };
  return { text: 'Entwurf', farbe: 'gelb' };
}
