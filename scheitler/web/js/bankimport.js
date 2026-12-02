// Kontoauszüge einlesen: CSV (Sparkasse, Volksbank, Postbank, DKB, ING, Commerzbank, …) und CAMT.053 (XML).

import { centAusText, datumAusDE, istDatum } from './util.js';

export function textAusBytes(bytes) {
  const utf8 = new TextDecoder('utf-8', { fatal: false }).decode(bytes);
  if (!utf8.includes('�')) return utf8.replace(/^﻿/, '');
  return new TextDecoder('windows-1252').decode(bytes);
}

export function csvParsen(text, trenner = null) {
  const ersteZeilen = text.split(/\r?\n/).slice(0, 30).join('\n');
  if (!trenner) {
    const zaehl = (c) => (ersteZeilen.match(new RegExp(c === '\t' ? '\t' : `\\${c}`, 'g')) || []).length;
    trenner = [';', '\t', ','].sort((a, b) => zaehl(b) - zaehl(a))[0];
  }
  const zeilen = [];
  let feld = '', zeile = [], inAnf = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (inAnf) {
      if (c === '"') {
        if (text[i + 1] === '"') { feld += '"'; i++; } else inAnf = false;
      } else feld += c;
    } else if (c === '"') inAnf = true;
    else if (c === trenner) { zeile.push(feld); feld = ''; }
    else if (c === '\n' || c === '\r') {
      if (c === '\r' && text[i + 1] === '\n') i++;
      zeile.push(feld); feld = '';
      if (zeile.some((f) => f.trim() !== '')) zeilen.push(zeile);
      zeile = [];
    } else feld += c;
  }
  zeile.push(feld);
  if (zeile.some((f) => f.trim() !== '')) zeilen.push(zeile);
  return { zeilen, trenner };
}

const MUSTER = {
  datum: [/^buchungstag$/, /^buchungsdatum$/, /^buchung$/, /^datum$/, /^date$/, /^booking date$/, /^valutadatum$/, /^wertstellung$/, /^valuta$/],
  betrag: [/^betrag( \(eur\)| \(€\)| in eur| eur)?$/, /^umsatz( in eur)?$/, /^amount$/, /^betrag$/],
  soll: [/^soll/, /^lastschrift/, /^ausgang/, /^debit/],
  haben: [/^haben/, /^gutschrift/, /^eingang/, /^credit/],
  gegenpartei: [/beg(ue|ü)nstigter.*zahlungspflichtiger/, /^name zahlungsbeteiligter$/, /^zahlungsempf(ä|ae)nger/, /^empf(ä|ae)nger/, /^auftraggeber/, /^beg(ue|ü)nstigter/, /^zahlungspflichtige/, /^name$/, /^gegenpartei/, /^payee/, /^auftraggeber \/ beg/],
  zweck: [/^verwendungszweck$/, /^verwendungszweck/, /^buchungstext$/, /^vorgang\/verwendungszweck$/, /^beschreibung$/, /^purpose/, /^umsatzart$/],
};

function spalteFinden(kopf, liste, belegt) {
  for (const m of liste) {
    const i = kopf.findIndex((k, idx) => !belegt.has(idx) && m.test(k));
    if (i !== -1) return i;
  }
  return -1;
}

export function zuordnungErkennen(kopfzeile) {
  const kopf = kopfzeile.map((k) => k.trim().toLowerCase().replace(/\s+/g, ' '));
  const belegt = new Set();
  const z = {};
  for (const feld of ['datum', 'betrag', 'soll', 'haben', 'gegenpartei', 'zweck']) {
    const i = spalteFinden(kopf, MUSTER[feld], belegt);
    z[feld] = i;
    if (i !== -1) belegt.add(i);
  }
  // Zweite Verwendungszweck-Spalte (z. B. Buchungstext + Verwendungszweck)
  const extra = kopf.findIndex((k, i) => !belegt.has(i) && /^(buchungstext|umsatzart|vorgang)$/.test(k));
  z.zweck2 = extra;
  // Getrennte Spalten für Zahler und Empfänger (DKB, Volksbank): je nach Vorzeichen wählen
  z.zahler = kopf.findIndex((k) => /^zahlungspflichtige|^auftraggeber/.test(k));
  z.empfaenger = kopf.findIndex((k) => /^zahlungsempf(ä|ae)nger|^empf(ä|ae)nger/.test(k));
  return z;
}

function kopfzeileFinden(zeilen) {
  for (let i = 0; i < Math.min(zeilen.length, 40); i++) {
    const z = zuordnungErkennen(zeilen[i]);
    if (z.datum !== -1 && (z.betrag !== -1 || (z.soll !== -1 && z.haben !== -1))) return i;
  }
  return -1;
}

function schluessel(teile) {
  // einfacher, stabiler Hash (FNV-1a 32 bit, zweimal mit Salz)
  const s = teile.join('|');
  let h1 = 0x811c9dc5, h2 = 0x01000193 ^ 0x5bd1e995;
  for (let i = 0; i < s.length; i++) {
    const c = s.charCodeAt(i);
    h1 = Math.imul(h1 ^ c, 0x01000193) >>> 0;
    h2 = Math.imul(h2 ^ c, 0x5bd1e995) >>> 0;
  }
  return h1.toString(16).padStart(8, '0') + h2.toString(16).padStart(8, '0');
}

/**
 * Liest eine CSV-Datei. Mit `zuordnung` können Spalten manuell vorgegeben werden.
 * @returns {{buchungen: Array, kopf: string[], zuordnung: object, fehler: string[]}}
 */
export function csvEinlesen(bytes, { zuordnung = null } = {}) {
  const { zeilen } = csvParsen(textAusBytes(bytes));
  const fehler = [];
  const kopfIndex = zuordnung ? zuordnung.kopfzeile ?? 0 : kopfzeileFinden(zeilen);
  if (kopfIndex === -1) {
    return { buchungen: [], kopf: zeilen[0] || [], zuordnung: null, fehler: ['Die Spalten für Datum und Betrag wurden nicht erkannt. Bitte die Spalten unten selbst zuordnen.'], rohzeilen: zeilen.slice(0, 15) };
  }
  const kopf = zeilen[kopfIndex];
  const z = zuordnung || { ...zuordnungErkennen(kopf), kopfzeile: kopfIndex };
  const buchungen = [];
  const gesehen = new Map();
  for (let i = kopfIndex + 1; i < zeilen.length; i++) {
    const r = zeilen[i];
    const datumText = (r[z.datum] || '').trim();
    if (!datumText) continue;
    const datum = datumAusDE(datumText) || (istDatum(datumText) ? datumText : '');
    let betrag = null;
    if (z.betrag !== -1 && z.betrag !== undefined) betrag = centAusText(r[z.betrag]);
    else {
      const soll = centAusText(r[z.soll]) || 0;
      const haben = centAusText(r[z.haben]) || 0;
      betrag = haben - Math.abs(soll);
    }
    if (!datum || betrag === null) {
      // Summen-/Fußzeilen ignorieren, echte Fehler melden
      if (/\d/.test(datumText) && /\d{1,2}\.\d{1,2}\.\d{2,4}/.test(datumText)) fehler.push(`Zeile ${i + 1}: Betrag „${r[z.betrag] ?? ''}“ ist ungültig.`);
      continue;
    }
    let gegenpartei = (r[z.gegenpartei] || '').trim() || null;
    if (z.zahler >= 0 && z.empfaenger >= 0) gegenpartei = (r[betrag < 0 ? z.empfaenger : z.zahler] || '').trim() || gegenpartei;
    const zweck = [r[z.zweck2], r[z.zweck]].map((x) => (x || '').trim()).filter(Boolean).join(' – ') || null;
    const basis = [datum, betrag, gegenpartei || '', zweck || ''];
    const k = schluessel(basis);
    const n = (gesehen.get(k) || 0) + 1;
    gesehen.set(k, n);
    buchungen.push({ datum, betrag_cent: betrag, gegenpartei, verwendungszweck: zweck, import_schluessel: `csv:${k}:${n}` });
  }
  return { buchungen, kopf, zuordnung: z, fehler };
}

// ---------- CAMT.053 ----------

function tag(xml, name) {
  const m = new RegExp(`<(?:\\w+:)?${name}(?:\\s[^>]*)?>([\\s\\S]*?)</(?:\\w+:)?${name}>`).exec(xml);
  return m ? m[1] : null;
}
function alleTags(xml, name) {
  const re = new RegExp(`<(?:\\w+:)?${name}(?:\\s[^>]*)?>([\\s\\S]*?)</(?:\\w+:)?${name}>`, 'g');
  const out = [];
  let m;
  while ((m = re.exec(xml))) out.push(m[1]);
  return out;
}
function entity(s) {
  return s == null ? null : s.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&amp;/g, '&').trim();
}

export function camtEinlesen(bytes) {
  const xml = textAusBytes(bytes);
  if (!/camt\.05[234]/.test(xml) && !/<(\w+:)?BkToCstmrStmt/.test(xml)) {
    return { buchungen: [], iban: null, fehler: ['Die Datei ist keine CAMT-Datei (camt.052/053/054).'] };
  }
  const iban = entity(tag(tag(xml, 'Acct') || '', 'IBAN'));
  const buchungen = [];
  const fehler = [];
  const gesehen = new Map();
  for (const ntry of alleTags(xml, 'Ntry')) {
    const status = tag(ntry, 'Sts');
    if (status && /PDNG/.test(status)) continue; // vorgemerkte Umsätze nicht übernehmen
    const betragText = tag(ntry, 'Amt');
    const richtung = (tag(ntry, 'CdtDbtInd') || '').trim();
    const datum = (tag(tag(ntry, 'BookgDt') || '', 'Dt') || tag(tag(ntry, 'ValDt') || '', 'Dt') || '').trim().slice(0, 10);
    const betrag = betragText ? Math.round(parseFloat(betragText) * 100) : null;
    if (!istDatum(datum) || betrag === null || Number.isNaN(betrag)) { fehler.push('Ein Umsatz ohne Datum oder Betrag wurde übersprungen.'); continue; }
    const vorzeichen = richtung === 'DBIT' ? -1 : 1;
    const istSoll = richtung === 'DBIT';
    const parteien = tag(ntry, 'RltdPties') || '';
    const partei = istSoll ? (tag(parteien, 'Cdtr') || tag(parteien, 'UltmtCdtr')) : (tag(parteien, 'Dbtr') || tag(parteien, 'UltmtDbtr'));
    const gegenpartei = entity(partei ? tag(partei, 'Nm') : null);
    const zweck = entity(alleTags(ntry, 'Ustrd').join(' ')) || entity(tag(ntry, 'AddtlNtryInf'));
    const ref = entity(tag(ntry, 'AcctSvcrRef'));
    const basis = ref ? [ref] : [datum, betrag * vorzeichen, gegenpartei || '', zweck || ''];
    const k = schluessel(basis);
    const n = (gesehen.get(k) || 0) + 1;
    gesehen.set(k, n);
    buchungen.push({ datum, betrag_cent: betrag * vorzeichen, gegenpartei, verwendungszweck: zweck, import_schluessel: `camt:${k}:${n}` });
  }
  return { buchungen, iban, fehler };
}

export function dateiEinlesen(name, bytes, optionen) {
  if (/\.xml$/i.test(name) || /^\s*<\?xml/.test(textAusBytes(bytes.subarray(0, 200)))) return { art: 'camt', ...camtEinlesen(bytes) };
  return { art: 'csv', ...csvEinlesen(bytes, optionen) };
}

// Kategorie anhand typischer Begriffe vorschlagen
const REGELN = [
  [/rente|rentenversicherung|drv\b|versorgungsamt/i, 'Rente', 1],
  [/grundsicherung|sozialamt|sozialhilfe|landratsamt.*sgb|sgb ?xii/i, 'Grundsicherung / Sozialhilfe', 1],
  [/jobcenter|b(ü|ue)rgergeld/i, 'Bürgergeld', 1],
  [/wohngeld/i, 'Wohngeld', 1],
  [/pflegekasse|pflegegeld/i, 'Pflegegeld', 1],
  [/kindergeld|familienkasse/i, 'Kindergeld', 1],
  [/zins|ertrag|dividende/i, 'Zinsen / Erträge', 1],
  [/lohn|gehalt|werkstatt|wfbm/i, 'Lohn / Gehalt', 1],
  [/miete|nebenkosten|wohnungsbau|hausverwaltung/i, 'Miete / Nebenkosten', -1],
  [/heim|pflegeheim|seniorenzentrum|wohnstift/i, 'Heimkosten', -1],
  [/barbetrag|taschengeld/i, 'Barbetrag / Taschengeld', -1],
  [/stadtwerke|strom|energie|gas|wasser|enbw|eon|e\.on|vattenfall/i, 'Strom / Gas / Wasser', -1],
  [/telekom|vodafone|o2|1&1|rundfunk|beitragsservice/i, 'Telefon / Internet / Rundfunk', -1],
  [/versicherung|allianz|huk|axa|ergo|r\+v|debeka/i, 'Versicherungen', -1],
  [/apotheke|arzt|klinik|krankenhaus|zuzahlung|aok|barmer|dak|tk\b|ikk|bkk/i, 'Krankheit / Pflege', -1],
  [/kontof(ü|ue)hrung|entgelt|geb(ü|ue)hr|abschluss/i, 'Bankgebühren', -1],
  [/betreuerverg(ü|ue)tung|verg(ü|ue)tung.*betreu/i, 'Betreuervergütung', -1],
];

export function kategorieVorschlag(b) {
  const text = `${b.gegenpartei || ''} ${b.verwendungszweck || ''}`;
  for (const [re, kat, richtung] of REGELN) {
    if (re.test(text) && Math.sign(b.betrag_cent) === richtung) return kat;
  }
  return b.betrag_cent >= 0 ? 'Sonstige Einnahme' : 'Sonstige Ausgabe';
}
