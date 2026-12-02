// Hilfsfunktionen für Datum, Geld und Text.
// Datumswerte werden überall als Text 'JJJJ-MM-TT' gespeichert (keine Zeitzonen-Probleme).
// Geldbeträge werden überall als ganze Cent gespeichert (keine Rundungsfehler).

// ---------- Datum ----------

export function heute() {
  const d = new Date();
  return isoAusTeilen(d.getFullYear(), d.getMonth() + 1, d.getDate());
}

export function isoAusTeilen(j, m, t) {
  return `${String(j).padStart(4, '0')}-${String(m).padStart(2, '0')}-${String(t).padStart(2, '0')}`;
}

export function teile(iso) {
  const [j, m, t] = iso.split('-').map(Number);
  return { j, m, t };
}

export function istDatum(iso) {
  if (typeof iso !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(iso)) return false;
  const { j, m, t } = teile(iso);
  return m >= 1 && m <= 12 && t >= 1 && t <= tageImMonat(j, m);
}

export function tageImMonat(j, m) {
  return new Date(Date.UTC(j, m, 0)).getUTCDate();
}

function alsTagNummer(iso) {
  const { j, m, t } = teile(iso);
  return Math.round(Date.UTC(j, m - 1, t) / 86400000);
}

function ausTagNummer(n) {
  const d = new Date(n * 86400000);
  return isoAusTeilen(d.getUTCFullYear(), d.getUTCMonth() + 1, d.getUTCDate());
}

export function plusTage(iso, n) {
  return ausTagNummer(alsTagNummer(iso) + n);
}

// Anzahl Tage von a bis b, beide Tage eingeschlossen.
export function tageInklusive(a, b) {
  return alsTagNummer(b) - alsTagNummer(a) + 1;
}

// Monate addieren wie § 188 BGB: fehlt der Tag im Zielmonat, gilt der letzte Tag des Monats.
export function plusMonate(iso, n) {
  const { j, m, t } = teile(iso);
  const gesamt = (j * 12 + (m - 1)) + n;
  const zj = Math.floor(gesamt / 12);
  const zm = (gesamt % 12) + 1;
  return isoAusTeilen(zj, zm, Math.min(t, tageImMonat(zj, zm)));
}

export function min(a, b) { return a < b ? a : b; }
export function max(a, b) { return a > b ? a : b; }

export function datumDE(iso) {
  if (!iso) return '';
  if (!istDatum(iso)) return String(iso);
  const { j, m, t } = teile(iso);
  return `${String(t).padStart(2, '0')}.${String(m).padStart(2, '0')}.${j}`;
}

// Akzeptiert '01.02.2026', '1.2.26', '2026-02-01'. Gibt ISO oder '' zurück.
export function datumAusDE(text) {
  if (!text) return '';
  text = String(text).trim();
  if (istDatum(text)) return text;
  const m = text.match(/^(\d{1,2})\.(\d{1,2})\.(\d{2}|\d{4})$/);
  if (!m) return '';
  let j = Number(m[3]);
  if (j < 100) j += j > 50 ? 1900 : 2000;
  const iso = isoAusTeilen(j, Number(m[2]), Number(m[1]));
  return istDatum(iso) ? iso : '';
}

export function alterAm(geburt, stichtag = heute()) {
  if (!istDatum(geburt)) return null;
  const g = teile(geburt), s = teile(stichtag);
  let a = s.j - g.j;
  if (s.m < g.m || (s.m === g.m && s.t < g.t)) a--;
  return a;
}

// ---------- Geld ----------

export function euro(cent) {
  if (cent === null || cent === undefined || cent === '') return '';
  const negativ = cent < 0;
  const abs = Math.abs(Math.round(cent));
  const e = Math.floor(abs / 100).toString().replace(/\B(?=(\d{3})+(?!\d))/g, '.');
  const c = String(abs % 100).padStart(2, '0');
  return `${negativ ? '−' : ''}${e},${c} €`;
}

// '1.234,56' / '1234.56' / '-12,5' / '12' -> Cent (Ganzzahl) oder null bei ungültig.
export function centAusText(text) {
  if (text === null || text === undefined) return null;
  if (typeof text === 'number') return Math.round(text * 100);
  let s = String(text).replace(/[€\s]/g, '').replace('−', '-');
  if (s === '') return null;
  if (/^-?\d{1,3}(\.\d{3})+(,\d{1,2})?$/.test(s)) s = s.replace(/\./g, '').replace(',', '.');
  else if (/^-?\d+(,\d{1,2})?$/.test(s)) s = s.replace(',', '.');
  else if (/^-?\d{1,3}(,\d{3})+(\.\d{1,2})?$/.test(s)) s = s.replace(/,/g, '');
  else if (!/^-?\d+(\.\d{1,2})?$/.test(s)) return null;
  return Math.round(parseFloat(s) * 100);
}

export function zahlFeld(cent) {
  if (cent === null || cent === undefined || cent === '') return '';
  return (cent / 100).toFixed(2).replace('.', ',');
}

// ---------- Text ----------

export function esc(s) {
  return String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

export function vollerName(p) {
  if (!p) return '';
  return [p.titel, p.vorname, p.nachname].filter(Boolean).join(' ').trim() || p.firma || '';
}

export function sortName(p) {
  return [p.nachname, p.vorname].filter(Boolean).join(', ') || p.firma || '';
}

export function anschriftZeilen(p) {
  const z = [];
  if (p.firma) z.push(p.firma);
  const n = [p.anrede, p.titel, p.vorname, p.nachname].filter(Boolean).join(' ');
  if (n) z.push(n);
  if (p.zusatz) z.push(p.zusatz);
  if (p.strasse) z.push(p.strasse);
  const o = [p.plz, p.ort].filter(Boolean).join(' ');
  if (o) z.push(o);
  return z;
}

// IBAN-Prüfung nach ISO 13616 (Modulo 97).
export function ibanGueltig(iban) {
  const s = String(iban || '').replace(/\s/g, '').toUpperCase();
  if (!/^[A-Z]{2}\d{2}[A-Z0-9]{10,30}$/.test(s)) return false;
  if (s.startsWith('DE') && s.length !== 22) return false;
  const umgestellt = s.slice(4) + s.slice(0, 4);
  let rest = 0;
  for (const ch of umgestellt) {
    const v = ch >= 'A' ? (ch.charCodeAt(0) - 55).toString() : ch;
    for (const z of v) rest = (rest * 10 + Number(z)) % 97;
  }
  return rest === 1;
}

export function ibanFormat(iban) {
  return String(iban || '').replace(/\s/g, '').toUpperCase().replace(/(.{4})/g, '$1 ').trim();
}

export function neueId() {
  if (globalThis.crypto?.randomUUID) return globalThis.crypto.randomUUID();
  return 'id-' + Date.now().toString(36) + Math.random().toString(36).slice(2);
}
