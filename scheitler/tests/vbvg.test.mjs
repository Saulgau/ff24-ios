import test from 'node:test';
import assert from 'node:assert/strict';
import {
  betreuungsmonat, monatNrFuer, berechneFallpauschalen, fallpauschale, quartale,
  stundenAbrechnung, verfahrensbeistand, vpPauschale, ehrenamtJahr, erloeschensDatum,
} from '../web/js/vbvg.js';

const st = (ab, stationaer, mittellos) => ({ ab, stationaer, mittellos });

test('Anlage: alle 16 Werte wie im Gesetz', () => {
  const erwartet = {
    '1.1.1.1': 23300, '1.1.1.2': 11500, '1.1.2.1': 32500, '1.1.2.2': 19200,
    '1.2.1.1': 20800, '1.2.1.2': 9800, '1.2.2.1': 24700, '1.2.2.2': 14400,
    '2.1.1.1': 30500, '2.1.1.2': 15500, '2.1.2.1': 42700, '2.1.2.2': 25000,
    '2.2.1.1': 27500, '2.2.1.2': 13000, '2.2.2.1': 32400, '2.2.2.2': 19000,
  };
  for (const stufe of [1, 2]) for (const mittellos of [false, true]) for (const stationaer of [true, false]) for (const monatNr of [1, 12, 13, 40]) {
    const r = fallpauschale({ stufe, mittellos, stationaer, monatNr });
    assert.equal(r.cent, erwartet[r.nr], r.nr);
  }
});

test('Betreuungsmonate nach §§ 187 I, 188 II BGB', () => {
  assert.deepEqual(betreuungsmonat('2026-03-15', 1), { n: 1, von: '2026-03-16', bis: '2026-04-15' });
  assert.deepEqual(betreuungsmonat('2026-03-15', 2), { n: 2, von: '2026-04-16', bis: '2026-05-15' });
  // Monatsende: 31.01. -> 28.02. (§ 188 III), danach wieder 31.03.
  assert.deepEqual(betreuungsmonat('2026-01-31', 1), { n: 1, von: '2026-02-01', bis: '2026-02-28' });
  assert.deepEqual(betreuungsmonat('2026-01-31', 2), { n: 2, von: '2026-03-01', bis: '2026-03-31' });
  assert.equal(monatNrFuer('2026-03-15', '2026-03-16'), 1);
  assert.equal(monatNrFuer('2026-03-15', '2026-04-15'), 1);
  assert.equal(monatNrFuer('2026-03-15', '2026-04-16'), 2);
  assert.equal(monatNrFuer('2024-01-10', '2026-06-01'), 29);
});

test('Erstes Quartal, Stufe 2, andere Wohnform, nicht mittellos', () => {
  const r = berechneFallpauschalen({
    betreuungBeginn: '2026-01-10', von: '2026-01-11', bis: '2026-04-10',
    stufen: [{ ab: '2020-01-01', stufe: 2 }], status: [st('2026-01-01', false, false)],
  });
  assert.deepEqual(r.fehler, []);
  assert.equal(r.positionen.length, 3);
  assert.equal(r.summeCent, 3 * 42700);
  assert.equal(r.zahler, 'betreuter');
  assert.equal(r.erloeschenAm, '2027-07-10');
});

test('Wechsel ab 13. Monat innerhalb des Quartals', () => {
  const r = berechneFallpauschalen({
    betreuungBeginn: '2025-02-05', von: '2026-02-06', bis: '2026-05-05',
    stufen: [{ ab: '2020-01-01', stufe: 1 }], status: [st('2025-01-01', true, true)],
  });
  assert.deepEqual(r.fehler, []);
  assert.deepEqual(r.positionen.map((p) => p.monatNr), [13, 14, 15]);
  assert.equal(r.summeCent, 3 * 9800);
  assert.equal(r.zahler, 'staatskasse');
});

test('Monat 12 im ersten Jahr, 13 ab zweitem', () => {
  const r = berechneFallpauschalen({
    betreuungBeginn: '2025-03-01', von: '2026-01-02', bis: '2026-04-01',
    stufen: [{ ab: '2020-01-01', stufe: 2 }], status: [st('2025-01-01', false, true)],
  });
  assert.deepEqual(r.fehler, []);
  assert.deepEqual(r.positionen.map((p) => [p.monatNr, p.betragCent]), [[11, 32400], [12, 32400], [13, 19000]]);
});

test('Status zum Monatsende entscheidet (Umzug ins Heim mitten im Monat)', () => {
  const r = berechneFallpauschalen({
    betreuungBeginn: '2026-01-15', von: '2026-01-16', bis: '2026-02-15',
    stufen: [{ ab: '2020-01-01', stufe: 2 }],
    status: [st('2026-01-15', false, false), st('2026-02-01', true, false)],
  });
  assert.equal(r.positionen.length, 1);
  assert.equal(r.positionen[0].stationaer, true);
  assert.equal(r.summeCent, 30500);
});

test('Ende der Betreuung mitten im Monat: Tage/30', () => {
  const r = berechneFallpauschalen({
    betreuungBeginn: '2026-01-15', von: '2026-01-16', bis: '2026-04-15', taetigBis: '2026-03-25',
    stufen: [{ ab: '2020-01-01', stufe: 2 }], status: [st('2026-01-01', false, false)],
  });
  assert.deepEqual(r.fehler, []);
  // Monat 1 und 2 voll, Monat 3: 16.03.-25.03. = 10 Tage
  assert.deepEqual(r.positionen.map((p) => p.betragCent), [42700, 42700, Math.round(42700 * 10 / 30)]);
  assert.equal(r.positionen[2].tage, 10);
});

test('Betreuerwechsel: Bestellungstag zählt nicht mit', () => {
  const r = berechneFallpauschalen({
    betreuungBeginn: '2026-01-15', taetigVon: '2026-02-20', von: '2026-01-16', bis: '2026-04-15',
    stufen: [{ ab: '2020-01-01', stufe: 1 }], status: [st('2026-01-01', true, true)],
  });
  // Monat 2 (16.02.-15.03.) ab 21.02. = 23 Tage
  assert.equal(r.positionen[0].monatNr, 2);
  assert.equal(r.positionen[0].tage, 23);
  assert.equal(r.positionen[0].betragCent, Math.round(20800 * 23 / 30));
  assert.equal(r.positionen[1].betragCent, 20800);
});

test('Stufenwechsel im vollen Monat ergibt zusammen genau einen Monat', () => {
  const r = berechneFallpauschalen({
    betreuungBeginn: '2026-01-31', von: '2026-03-01', bis: '2026-03-31',
    stufen: [{ ab: '2020-01-01', stufe: 1 }, { ab: '2026-03-16', stufe: 2 }],
    status: [st('2026-01-01', false, false)],
  });
  assert.deepEqual(r.fehler, []);
  assert.equal(r.positionen.length, 2);
  assert.equal(r.positionen[0].tage + r.positionen[1].tage, 31);
  assert.equal(r.summeCent, Math.round(32500 * 15 / 31) + Math.round(42700 * 16 / 31));
});

test('Altes Recht vor 2026 wird erkannt und nicht berechnet', () => {
  const r = berechneFallpauschalen({
    betreuungBeginn: '2025-11-20', von: '2025-11-21', bis: '2026-02-20',
    stufen: [{ ab: '2020-01-01', stufe: 2 }], status: [st('2025-01-01', false, false)],
  });
  assert.equal(r.fehler.length, 2); // Monat 1 (21.11.) und Monat 2 (21.12.) beginnen 2025
  assert.equal(r.positionen.length, 1);
  assert.equal(r.positionen[0].monatNr, 3);
});

test('Fehlende Angaben werden klar gemeldet', () => {
  const r = berechneFallpauschalen({ betreuungBeginn: '', von: '2026-01-01', bis: '2026-03-31', stufen: [], status: [] });
  assert.ok(r.fehler.length >= 3);
  assert.equal(r.summeCent, 0);
});

test('Verhinderungsbetreuer immer nach Tagen', () => {
  const r = berechneFallpauschalen({
    betreuungBeginn: '2026-01-15', von: '2026-02-16', bis: '2026-03-15', verhinderung: true,
    stufen: [{ ab: '2020-01-01', stufe: 2 }], status: [st('2026-01-01', false, false)],
  });
  // voller Monat mit 28 Tagen -> 28/30
  assert.equal(r.positionen[0].tage, 28);
  assert.equal(r.summeCent, Math.round(42700 * 28 / 30));
});

test('Quartale', () => {
  const q = quartale('2026-01-10', '2026-12-31');
  assert.equal(q[0].von, '2026-01-11');
  assert.equal(q[0].bis, '2026-04-10');
  assert.equal(q[1].von, '2026-04-11');
  assert.equal(q[3].bis, '2027-01-10');
  assert.equal(q[3].abgeschlossen, false);
});

test('Stundenabrechnung, VP-Pauschale, Verfahrensbeistand, Ehrenamt', () => {
  const s = stundenAbrechnung({ minuten: 90, satz: 'hochschule', kilometer: 10, ustProzent: 19 });
  assert.equal(s.verguetung, 6600);
  assert.equal(s.fahrt, 420);
  assert.equal(s.netto, 7020);
  assert.equal(s.ust, 1334);
  assert.equal(vpPauschale({ stunden: 3, satz: 'lehre' }).brutto, 3 * 3300 + 1200);
  assert.equal(verfahrensbeistand({ kinder: 3 }).brutto, 69000 + 2 * 55500);
  assert.deepEqual(ehrenamtJahr('2026-02-01', 1), { von: '2026-02-02', bis: '2027-02-01', cent: 45000, faellig: '2027-02-01' });
  assert.equal(erloeschensDatum('2026-04-10'), '2027-07-10');
});
