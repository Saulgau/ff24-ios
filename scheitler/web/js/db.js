// Datenbank-Schicht: SQLite (sql.js) im Speicher, wird nach jeder Änderung
// über die Plattform (Windows / iPhone / Browser) in eine Datei geschrieben.

import { MIGRATIONEN } from './schema.js';
import { neueId } from './util.js';

let SQL = null;
let db = null;
let plattform = null;
let speicherTimer = null;
let ungespeichert = false;
const spaltenCache = new Map();
const beobachter = new Set();

export async function oeffnen(sqlFabrik, plattformAdapter) {
  SQL = sqlFabrik;
  plattform = plattformAdapter;
  const daten = await plattform.datenbankLaden();
  db = daten ? new SQL.Database(daten) : new SQL.Database();
  db.run('PRAGMA foreign_keys = ON');
  migrieren();
  if (!daten) await jetztSpeichern();
  return db;
}

// Nur für Tests: Datenbank direkt aus Bytes/leer öffnen, ohne Plattform.
export function oeffnenFuerTest(sqlFabrik, bytes = null) {
  SQL = sqlFabrik;
  plattform = { datenbankSpeichern: async () => {} };
  db = bytes ? new SQL.Database(bytes) : new SQL.Database();
  db.run('PRAGMA foreign_keys = ON');
  spaltenCache.clear();
  migrieren();
  return db;
}

function migrieren() {
  db.run('CREATE TABLE IF NOT EXISTS _version (nr INTEGER NOT NULL)');
  const r = db.exec('SELECT nr FROM _version');
  let version = r.length ? r[0].values[0][0] : 0;
  if (!r.length) db.run('INSERT INTO _version VALUES (0)');
  for (let i = version; i < MIGRATIONEN.length; i++) {
    db.run('BEGIN');
    try {
      db.run(MIGRATIONEN[i]);
      db.run('UPDATE _version SET nr = ?', [i + 1]);
      db.run('COMMIT');
    } catch (e) {
      db.run('ROLLBACK');
      throw new Error(`Datenbank-Aktualisierung ${i + 1} fehlgeschlagen: ${e.message}`);
    }
  }
  spaltenCache.clear();
}

// ---------- Lesen ----------

export function alle(sql, params = []) {
  const stmt = db.prepare(sql);
  try {
    stmt.bind(params);
    const zeilen = [];
    while (stmt.step()) zeilen.push(stmt.getAsObject());
    return zeilen;
  } finally {
    stmt.free();
  }
}

export function eins(sql, params = []) {
  return alle(sql, params)[0] || null;
}

export function wert(sql, params = []) {
  const z = eins(sql, params);
  return z ? Object.values(z)[0] : null;
}

export function holen(tabelle, id) {
  pruefeTabelle(tabelle);
  return eins(`SELECT * FROM ${tabelle} WHERE id = ?`, [id]);
}

// ---------- Schreiben ----------

function spalten(tabelle) {
  if (!spaltenCache.has(tabelle)) {
    const s = alle(`PRAGMA table_info(${tabelle})`).map((c) => c.name);
    if (!s.length) throw new Error(`Unbekannte Tabelle: ${tabelle}`);
    spaltenCache.set(tabelle, new Set(s));
  }
  return spaltenCache.get(tabelle);
}

function pruefeTabelle(t) {
  if (!/^[a-z_]+$/.test(t)) throw new Error('Ungültiger Tabellenname');
  spalten(t);
}

function bereinigen(tabelle, daten) {
  const erlaubt = spalten(tabelle);
  const sauber = {};
  for (const [k, v] of Object.entries(daten)) {
    if (!erlaubt.has(k)) continue;
    if (v === undefined) continue;
    sauber[k] = typeof v === 'boolean' ? (v ? 1 : 0) : v === '' ? null : v;
  }
  return sauber;
}

function zeitstempel() {
  return new Date().toISOString().slice(0, 19).replace('T', ' ');
}

export function einfuegen(tabelle, daten, { still = false } = {}) {
  pruefeTabelle(tabelle);
  const s = spalten(tabelle);
  const zeile = { ...daten };
  if (s.has('id') && !zeile.id) zeile.id = neueId();
  if (s.has('erstellt') && !zeile.erstellt) zeile.erstellt = zeitstempel();
  if (s.has('geaendert')) zeile.geaendert = zeitstempel();
  const sauber = bereinigen(tabelle, zeile);
  const keys = Object.keys(sauber);
  db.run(`INSERT INTO ${tabelle} (${keys.join(',')}) VALUES (${keys.map(() => '?').join(',')})`, keys.map((k) => sauber[k]));
  if (!still) geaendert(tabelle, sauber.id, 'neu');
  return sauber.id ?? wert('SELECT last_insert_rowid()');
}

export function aendern(tabelle, id, daten, { still = false } = {}) {
  pruefeTabelle(tabelle);
  const zeile = { ...daten };
  delete zeile.id;
  if (spalten(tabelle).has('geaendert')) zeile.geaendert = zeitstempel();
  const sauber = bereinigen(tabelle, zeile);
  // leere Strings wurden zu null – beim Ändern bewusst auch leeren können
  for (const [k, v] of Object.entries(daten)) if (v === '' && spalten(tabelle).has(k)) sauber[k] = null;
  const keys = Object.keys(sauber);
  if (!keys.length) return;
  db.run(`UPDATE ${tabelle} SET ${keys.map((k) => `${k} = ?`).join(', ')} WHERE id = ?`, [...keys.map((k) => sauber[k]), id]);
  if (!still) geaendert(tabelle, id, 'geändert');
}

export function speichern(tabelle, daten) {
  if (daten.id && holen(tabelle, daten.id)) {
    aendern(tabelle, daten.id, daten);
    return daten.id;
  }
  return einfuegen(tabelle, daten);
}

export function loeschen(tabelle, id) {
  pruefeTabelle(tabelle);
  db.run(`DELETE FROM ${tabelle} WHERE id = ?`, [id]);
  geaendert(tabelle, id, 'gelöscht');
}

export function ausfuehren(sql, params = []) {
  db.run(sql, params);
  vormerken();
}

export function transaktion(fn) {
  db.run('BEGIN');
  try {
    const r = fn();
    db.run('COMMIT');
    vormerken();
    return r;
  } catch (e) {
    db.run('ROLLBACK');
    throw e;
  }
}

// ---------- Einstellungen ----------

export function einstellung(schluessel, standard = '') {
  const w = wert('SELECT wert FROM einstellungen WHERE schluessel = ?', [schluessel]);
  return w ?? standard;
}

export function einstellungSetzen(schluessel, w) {
  db.run('INSERT INTO einstellungen (schluessel, wert) VALUES (?, ?) ON CONFLICT(schluessel) DO UPDATE SET wert = excluded.wert', [schluessel, w ?? '']);
  vormerken();
}

export function einstellungenAlle() {
  const o = {};
  for (const z of alle('SELECT schluessel, wert FROM einstellungen')) o[z.schluessel] = z.wert;
  return o;
}

// Fortlaufende Nummern (Rechnungen, Akten): Präfix + Jahr + laufende Nummer
export function naechsteNummer(art, jahr) {
  const key = `zaehler_${art}_${jahr}`;
  const n = Number(einstellung(key, '0')) + 1;
  einstellungSetzen(key, String(n));
  return n;
}

// ---------- Speichern auf Platte ----------

function geaendert(tabelle, id, aktion) {
  if (tabelle !== 'protokoll') {
    db.run('INSERT INTO protokoll (zeit, aktion, tabelle, datensatz) VALUES (?,?,?,?)', [zeitstempel(), aktion, tabelle, id == null ? null : String(id)]);
  }
  vormerken();
}

function vormerken() {
  ungespeichert = true;
  for (const b of beobachter) b('ungespeichert');
  clearTimeout(speicherTimer);
  speicherTimer = setTimeout(() => jetztSpeichern().catch((e) => console.error(e)), 400);
}

export async function jetztSpeichern() {
  clearTimeout(speicherTimer);
  const bytes = db.export();
  // export() schaltet Fremdschlüssel aus – wieder einschalten
  db.run('PRAGMA foreign_keys = ON');
  await plattform.datenbankSpeichern(bytes);
  ungespeichert = false;
  for (const b of beobachter) b('gespeichert');
}

export function hatUngespeichertes() {
  return ungespeichert;
}

export function beobachten(fn) {
  beobachter.add(fn);
  return () => beobachter.delete(fn);
}

export function exportBytes() {
  const b = db.export();
  db.run('PRAGMA foreign_keys = ON');
  return b;
}

// Prüft, ob Bytes eine gültige Scheitler-Datenbank sind.
export function istGueltigeSicherung(bytes) {
  try {
    const t = new SQL.Database(bytes);
    const ok = t.exec("SELECT name FROM sqlite_master WHERE type='table' AND name IN ('klienten','_version')");
    t.close();
    return ok.length && ok[0].values.length === 2;
  } catch {
    return false;
  }
}

export async function ersetzenDurch(bytes) {
  if (!istGueltigeSicherung(bytes)) throw new Error('Die Datei ist keine Sicherung der Scheitler Software.');
  db.close();
  db = new SQL.Database(bytes);
  db.run('PRAGMA foreign_keys = ON');
  migrieren();
  await jetztSpeichern();
}

export function roh() {
  return db;
}
