// Sicherung: Datenbank + alle Dokumente in einer einzigen Datei (.scheitler).
// Technisch eine SQLite-Datei mit zusätzlicher Tabelle _dateien.

import * as db from './db.js';

export async function sicherungErstellen(plattform, SQL) {
  const bytes = db.exportBytes();
  const kopie = new SQL.Database(bytes);
  kopie.run('CREATE TABLE IF NOT EXISTS _dateien (pfad TEXT PRIMARY KEY, daten BLOB NOT NULL)');
  let fehlend = 0;
  for (const d of db.alle('SELECT pfad FROM dokumente')) {
    const inhalt = await plattform.dokumentLesen(d.pfad);
    if (inhalt) kopie.run('INSERT OR REPLACE INTO _dateien VALUES (?, ?)', [d.pfad, inhalt]);
    else fehlend++;
  }
  const out = kopie.export();
  kopie.close();
  return { bytes: out, fehlend };
}

export async function sicherungEinspielen(plattform, SQL, bytes) {
  if (!db.istGueltigeSicherung(bytes)) throw new Error('Die Datei ist keine Sicherung der Scheitler Software.');
  const t = new SQL.Database(bytes);
  let dateien = [];
  const hat = t.exec("SELECT name FROM sqlite_master WHERE name = '_dateien'");
  if (hat.length) {
    const r = t.exec('SELECT pfad, daten FROM _dateien');
    dateien = r.length ? r[0].values : [];
    t.run('DROP TABLE _dateien');
  }
  const sauber = t.export();
  t.close();
  for (const [pfad, daten] of dateien) await plattform.dokumentSpeichern(pfad, daten);
  await db.ersetzenDurch(sauber);
  return { dokumente: dateien.length };
}
