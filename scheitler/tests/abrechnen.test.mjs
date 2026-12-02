import test from 'node:test';
import assert from 'node:assert/strict';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import * as db from '../web/js/db.js';
import { abrechenbarAb, offeneQuartale, vbvgBerechnen } from '../web/js/abrechnen.js';

const hier = path.dirname(fileURLToPath(import.meta.url));
const require = createRequire(import.meta.url);
const SQL = await require('../web/vendor/sql-wasm.js')({ locateFile: () => path.join(hier, '../web/vendor/sql-wasm.wasm') });

test('Quartal über den Jahreswechsel 2025/26: erst ab erstem Monat neuen Rechts', () => {
  // Beginn 14.03.2025: Monat 10 = 15.12.2025–14.01.2026 (altes Recht), Monat 11 ab 15.01.2026
  assert.equal(abrechenbarAb('2025-03-14', '2025-12-15'), '2026-01-15');
  assert.equal(abrechenbarAb('2025-03-14', '2026-03-15'), '2026-03-15');
  assert.equal(abrechenbarAb('2025-12-31', '2026-01-01'), '2026-01-01');
});

test('Offene Quartale und Berechnung aus der Datenbank', () => {
  db.oeffnenFuerTest(SQL);
  const b = db.einfuegen('betreuer', { nachname: 'Test' });
  db.einfuegen('betreuer_stufe', { betreuer_id: b, ab: '2020-01-01', stufe: 1 });
  const k = db.einfuegen('klienten', { nachname: 'Muster', betreuer_id: b });
  db.einfuegen('verfahren', { klient_id: k, betreuung_beginn: '2025-03-14' });
  db.einfuegen('verguetungsstatus', { klient_id: k, ab: '2025-03-14', stationaer: 1, mittellos: 1 });
  const q = offeneQuartale('2026-12-02');
  assert.equal(q[0].von, '2026-01-15');
  assert.equal(q[0].bis, '2026-03-14');
  const r = vbvgBerechnen(k, q[0].von, q[0].bis);
  assert.deepEqual(r.fehler, []);
  // Monate 11 und 12: 208 €, ab 13: n/a -> 2 × 208
  assert.equal(r.summeCent, 2 * 20800);
  assert.equal(q.length, 3); // Quartal bis 14.12.2026 läuft noch
  db.einfuegen('abrechnungen', { klient_id: k, nummer: 'X1', art: 'vbvg', von: q[0].von, bis: q[0].bis, positionen: '[]', datum: '2026-04-01' });
  assert.equal(offeneQuartale('2026-12-02').length, 2);
});
