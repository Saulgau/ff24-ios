import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import * as db from '../web/js/db.js';
import { importieren, istBdbOrdner } from '../web/js/bdbimport.js';
import { leseDbf, rtfZuText } from '../web/js/dbf.js';

const hier = path.dirname(fileURLToPath(import.meta.url));
const require = createRequire(import.meta.url);
const initSqlJs = require('../web/vendor/sql-wasm.js');
const SQL = await initSqlJs({ locateFile: () => path.join(hier, '../web/vendor/sql-wasm.wasm') });

function ordnerLesen(dir) {
  const o = {};
  for (const f of fs.readdirSync(dir)) o[f] = new Uint8Array(fs.readFileSync(path.join(dir, f)));
  return o;
}

test('RTF wird zu lesbarem Text', () => {
  assert.equal(rtfZuText("{\\rtf1\\ansi{\\fonttbl{\\f0 Arial;}}\\f0 H\\'f6rger\\'e4t\\par Zeile 2}"), 'Hörgerät\nZeile 2');
  assert.equal(rtfZuText('kein rtf'), 'kein rtf');
});

test('Vollständiger Import der Testdaten', () => {
  db.oeffnenFuerTest(SQL);
  const dateien = ordnerLesen(path.join(hier, 'fixtures/bdb'));
  assert.ok(istBdbOrdner(dateien));
  const bericht = importieren(dateien);

  assert.equal(bericht.anzahl.Klienten, 2, 'gelöschter Klient darf nicht übernommen werden');
  assert.equal(bericht.anzahl.Betreuer, 2);
  assert.equal(bericht.anzahl.Buchungen, 3);

  const k = db.eins("SELECT * FROM klienten WHERE nachname = 'Österreicher'");
  assert.equal(k.vorname, 'Jürgen');
  assert.equal(k.geburtsdatum, '1950-05-17');
  assert.equal(k.notiz, 'Klient ist hörbehindert.\nBitte laut sprechen.');
  assert.equal(k.status, 'aktiv');
  assert.equal(db.eins('SELECT nachname FROM betreuer WHERE id = ?', [k.betreuer_id]).nachname, 'Müller');

  const v = db.eins('SELECT * FROM verfahren WHERE klient_id = ?', [k.id]);
  assert.equal(v.aktenzeichen, 'XVII 123/25');
  assert.equal(v.betreuung_beginn, '2025-03-14');
  assert.equal(v.ueberpruefung_bis, '2032-03-13');
  assert.equal(db.eins('SELECT firma FROM adressen WHERE id = ?', [v.gericht_id]).firma, 'Amtsgericht Sigmaringen');
  assert.equal(db.eins('SELECT nachname FROM adressen WHERE id = ?', [v.rechtspfleger_id]).nachname, 'Weber');

  const st = db.eins('SELECT * FROM verguetungsstatus WHERE klient_id = ?', [k.id]);
  assert.equal(st.mittellos, 1);
  assert.equal(st.stationaer, 1);

  const e = db.eins("SELECT * FROM klienten WHERE nachname = 'Schmidt'");
  assert.equal(e.fallart, 'ehrenamt');
  assert.equal(e.status, 'beendet');

  assert.equal(db.wert('SELECT COUNT(*) FROM beteiligte WHERE klient_id = ?', [k.id]), 2);
  assert.equal(db.wert('SELECT COUNT(*) FROM notizen WHERE klient_id = ?', [k.id]), 2);
  const wv = db.alle('SELECT * FROM wiedervorlagen ORDER BY faellig');
  assert.equal(wv.length, 2);
  assert.equal(wv[0].erledigt_am !== null, true);
  assert.equal(wv[1].faellig, '2026-03-14');
  assert.equal(wv[1].prioritaet, 1);

  const t = db.eins('SELECT * FROM termine');
  assert.deepEqual([t.datum, t.von, t.bis], ['2026-12-03', '10:00', '11:30']);

  const konto = db.eins("SELECT * FROM konten WHERE bezeichnung = 'Girokonto Sparkasse'");
  assert.equal(konto.anfangsbestand_cent, 150050);
  assert.equal(konto.iban, 'DE89370400440532013000');
  assert.equal(db.wert('SELECT SUM(betrag_cent) FROM buchungen WHERE konto_id = ?', [konto.id]), 123456 - 98000);

  const dm = db.eins("SELECT * FROM konten WHERE bezeichnung = 'Altes Sparbuch'");
  assert.equal(dm.anfangsbestand_cent, 100000, '1.955,83 DM = 1.000,00 €');
  assert.equal(db.wert('SELECT betrag_cent FROM buchungen WHERE konto_id = ?', [dm.id]), 10000, '195,58 DM = 100,00 €');

  assert.equal(db.wert("SELECT wert_cent FROM vermoegen WHERE bezeichnung = 'Pkw VW Golf'"), 350000);
  assert.equal(db.wert('SELECT betrag_cent FROM zahlungen'), 123456);
  assert.equal(db.wert('SELECT minuten FROM leistungen'), 15);
  assert.equal(db.wert('SELECT brutto_cent FROM abrechnungen'), 128100);
  assert.equal(db.einstellung('buero_name'), 'Betreuungsbüro Müller');

  // Nichts verloren: unbekannte Tabelle RSS liegt in den Altdaten
  assert.equal(db.wert("SELECT COUNT(*) FROM altdaten WHERE tabelle = 'rss'"), 1);
  assert.ok(db.wert("SELECT COUNT(*) FROM altdaten WHERE tabelle = 'klient_x'") === 1);
  assert.ok(bericht.pruefen.length >= 2);
});

test('Falscher Ordner wird abgelehnt', () => {
  db.oeffnenFuerTest(SQL);
  assert.throws(() => importieren({ 'foo.txt': new Uint8Array(3) }), /keine Daten von „BdB at work“/);
});

// Gegenprobe mit echten Dateien aus dem Original-Installer (falls vorhanden)
const ECHT = process.env.BDB_ECHT;
test('Echte FoxPro-Dateien aus dem Installer', { skip: !ECHT }, () => {
  const erwartet = JSON.parse(fs.readFileSync(path.join(ECHT, 'erwartet.json'), 'utf8'));
  for (const [datei, info] of Object.entries(erwartet)) {
    const b = new Uint8Array(fs.readFileSync(path.join(ECHT, datei)));
    const memoName = info.memo ? path.join(ECHT, info.memo) : null;
    const r = leseDbf(b, memoName ? new Uint8Array(fs.readFileSync(memoName)) : null);
    assert.equal(r.zeilen.length, info.anzahl, datei);
    for (const [i, probe] of info.proben) {
      for (const [k, w] of Object.entries(probe)) {
        let ist = r.zeilen[i][k];
        if (typeof ist === 'string') ist = ist.trimEnd() || null;
        if (typeof w === 'number') assert.ok(Math.abs(ist - w) < 1e-6, `${datei}[${i}].${k}: ${ist} != ${w}`);
        else assert.equal(ist ?? null, w, `${datei}[${i}].${k}`);
      }
    }
  }
});
