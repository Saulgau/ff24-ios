// Vermögensverwaltung: Kontostände, Rechnungslegung (§ 1865 BGB), Vermögensverzeichnis (§ 1835 BGB).

import * as db from './db.js';
import { plusTage } from './util.js';

export function kontostand(kontoId, bisDatum = '9999-12-31') {
  const k = db.holen('konten', kontoId);
  if (!k) return 0;
  if (bisDatum < k.anfangsdatum) return 0;
  const summe = db.wert('SELECT COALESCE(SUM(betrag_cent),0) FROM buchungen WHERE konto_id = ? AND datum <= ?', [kontoId, bisDatum]);
  return k.anfangsbestand_cent + summe;
}

export function kontenMitStand(klientId, stichtag = '9999-12-31') {
  return db.alle('SELECT * FROM konten WHERE klient_id = ? ORDER BY aufgeloest_am IS NOT NULL, bezeichnung', [klientId])
    .map((k) => ({ ...k, stand: kontostand(k.id, stichtag) }));
}

/**
 * Rechnungslegung für einen Zeitraum: je Konto Anfangsbestand, Einnahmen und Ausgaben nach
 * Kategorien, Endbestand. Umbuchungen zwischen eigenen Konten werden getrennt ausgewiesen.
 */
export function rechnungslegung(klientId, von, bis) {
  const tagVorher = plusTage(von, -1);
  const konten = db.alle('SELECT * FROM konten WHERE klient_id = ? AND anfangsdatum <= ? AND (aufgeloest_am IS NULL OR aufgeloest_am >= ?) ORDER BY bezeichnung', [klientId, bis, von]);
  const ergebnis = { von, bis, konten: [], einnahmen: {}, ausgaben: {}, summen: { anfang: 0, einnahmen: 0, ausgaben: 0, umbuchungen: 0, ende: 0 }, ohneKategorie: 0 };
  for (const k of konten) {
    // Wird ein Konto erst im Zeitraum eröffnet, ist sein Anfangsbestand ein Zugang im Zeitraum
    const neuImZeitraum = k.anfangsdatum >= von;
    const anfang = neuImZeitraum ? 0 : kontostand(k.id, tagVorher);
    const buchungen = db.alle('SELECT * FROM buchungen WHERE konto_id = ? AND datum BETWEEN ? AND ? ORDER BY datum, erstellt', [k.id, von, bis]);
    const z = { konto: k, anfang, einnahmen: 0, ausgaben: 0, umbuchungen: 0, buchungen, ende: 0 };
    if (neuImZeitraum && k.anfangsbestand_cent) {
      const kat = 'Anfangsbestand neu eröffneter Konten';
      if (k.anfangsbestand_cent >= 0) { z.einnahmen += k.anfangsbestand_cent; ergebnis.einnahmen[kat] = (ergebnis.einnahmen[kat] || 0) + k.anfangsbestand_cent; }
      else { z.ausgaben += k.anfangsbestand_cent; ergebnis.ausgaben[kat] = (ergebnis.ausgaben[kat] || 0) + k.anfangsbestand_cent; }
    }
    for (const b of buchungen) {
      if (b.kategorie === 'Umbuchung' || b.gegenbuchung_id) { z.umbuchungen += b.betrag_cent; continue; }
      if (!b.kategorie) ergebnis.ohneKategorie++;
      const kat = b.kategorie || (b.betrag_cent >= 0 ? 'Sonstige Einnahme' : 'Sonstige Ausgabe');
      if (b.betrag_cent >= 0) { z.einnahmen += b.betrag_cent; ergebnis.einnahmen[kat] = (ergebnis.einnahmen[kat] || 0) + b.betrag_cent; }
      else { z.ausgaben += b.betrag_cent; ergebnis.ausgaben[kat] = (ergebnis.ausgaben[kat] || 0) + b.betrag_cent; }
    }
    z.ende = kontostand(k.id, bis);
    // Kontrolle: Anfang + Bewegungen = Ende
    z.stimmt = z.anfang + z.einnahmen + z.ausgaben + z.umbuchungen === z.ende;
    ergebnis.konten.push(z);
    ergebnis.summen.anfang += z.anfang;
    ergebnis.summen.einnahmen += z.einnahmen;
    ergebnis.summen.ausgaben += z.ausgaben;
    ergebnis.summen.umbuchungen += z.umbuchungen;
    ergebnis.summen.ende += z.ende;
  }
  ergebnis.stimmt = ergebnis.konten.every((k) => k.stimmt);
  if (ergebnis.summen.umbuchungen !== 0) ergebnis.umbuchungsHinweis = 'Die Umbuchungen zwischen den Konten gleichen sich nicht aus. Bitte prüfen, ob eine Gegenbuchung fehlt.';
  return ergebnis;
}

export function vermoegensverzeichnis(klientId, stichtag) {
  const konten = db.alle('SELECT * FROM konten WHERE klient_id = ? AND anfangsdatum <= ? AND (aufgeloest_am IS NULL OR aufgeloest_am > ?) ORDER BY art, bezeichnung', [klientId, stichtag, stichtag])
    .map((k) => ({ ...k, stand: kontostand(k.id, stichtag) }));
  const werte = db.alle("SELECT * FROM vermoegen WHERE klient_id = ? AND (erworben_am IS NULL OR erworben_am <= ?) AND (abgang_am IS NULL OR abgang_am > ?) ORDER BY art = 'Verbindlichkeit', art, bezeichnung", [klientId, stichtag, stichtag]);
  const aktiva = werte.filter((w) => w.art !== 'Verbindlichkeit');
  const schulden = werte.filter((w) => w.art === 'Verbindlichkeit');
  const zahlungen = db.alle('SELECT * FROM zahlungen WHERE klient_id = ? AND (von IS NULL OR von <= ?) AND (bis IS NULL OR bis >= ?) ORDER BY richtung, art', [klientId, stichtag, stichtag]);
  const summeKonten = konten.reduce((s, k) => s + k.stand, 0);
  const summeAktiva = aktiva.reduce((s, w) => s + w.wert_cent, 0);
  const summeSchulden = schulden.reduce((s, w) => s + w.wert_cent, 0);
  return { stichtag, konten, aktiva, schulden, zahlungen, summeKonten, summeAktiva, summeSchulden, rein: summeKonten + summeAktiva - summeSchulden };
}

export function monatsbetrag(z) {
  const f = { monatlich: 1, vierteljaehrlich: 1 / 3, halbjaehrlich: 1 / 6, jaehrlich: 1 / 12, einmalig: 0 }[z.rhythmus] ?? 1;
  return Math.round(z.betrag_cent * f);
}
