// Fristen & Termine: Wiedervorlagen, Termine, Überprüfungsfristen.

import * as db from '../db.js';
import { kopf, tabelle, aktionen, formularDialog, knopf, anzeige, toast } from '../ui.js';
import { heute, plusTage, datumDE, esc, vollerName, sortName } from '../util.js';
import { WV_VORLAGEN } from '../listen.js';
import { neuLaden } from '../main.js';

export function klientOptionen(auchBeendete = false) {
  return db.alle(`SELECT id, vorname, nachname FROM klienten ${auchBeendete ? '' : "WHERE status IN ('aktiv','anfrage')"} ORDER BY nachname, vorname`)
    .map((k) => ({ wert: k.id, text: sortName(k) }));
}

export function betreuerOptionen() {
  return db.alle('SELECT id, vorname, nachname FROM betreuer WHERE aktiv = 1 ORDER BY nachname').map((b) => ({ wert: b.id, text: vollerName(b) }));
}

export async function wvBearbeiten(wv, { klientFest = false } = {}) {
  const neu = !wv.id;
  const felder = [
    { name: 'betreff', label: 'Betreff', pflicht: true, breite: 'voll', liste: WV_VORLAGEN },
    { name: 'faellig', label: 'Fällig am', typ: 'datum', pflicht: true, breite: 'drittel' },
    { name: 'prioritaet', label: 'Priorität', typ: 'auswahl', pflicht: true, breite: 'drittel', optionen: { 1: 'Hoch', 2: 'Normal', 3: 'Niedrig' } },
    { name: 'betreuer_id', label: 'Zuständig', typ: 'auswahl', breite: 'drittel', optionen: betreuerOptionen(), leerText: '– alle –' },
    klientFest ? null : { name: 'klient_id', label: 'Klient', typ: 'auswahl', breite: 'voll', optionen: klientOptionen(true), leerText: '– ohne Klient –' },
    { name: 'text', label: 'Notiz', typ: 'mehrzeilig', breite: 'voll' },
    neu ? null : { name: 'erledigt', label: 'Status', typ: 'ja', text: 'Erledigt', breite: 'voll' },
  ].filter(Boolean);
  const werte = { prioritaet: 2, faellig: plusTage(heute(), 7), ...wv, erledigt: wv.erledigt_am ? 1 : 0 };
  const r = await formularDialog(neu ? 'Neue Wiedervorlage' : 'Wiedervorlage bearbeiten', felder, werte, { loeschen: !neu });
  if (!r) return false;
  if (r === '__loeschen') { db.loeschen('wiedervorlagen', wv.id); toast('Gelöscht'); return true; }
  const daten = { ...r, prioritaet: Number(r.prioritaet), klient_id: klientFest ? wv.klient_id : r.klient_id };
  if (!neu) daten.erledigt_am = r.erledigt ? (wv.erledigt_am || heute()) : null;
  delete daten.erledigt;
  if (neu) db.einfuegen('wiedervorlagen', daten); else db.aendern('wiedervorlagen', wv.id, daten);
  toast('Gespeichert');
  return true;
}

export async function terminBearbeiten(t, { klientFest = false } = {}) {
  const neu = !t.id;
  const felder = [
    { name: 'titel', label: 'Was', pflicht: true, breite: 'voll', platzhalter: 'z. B. Hausbesuch, Anhörung, Arzttermin' },
    { name: 'datum', label: 'Datum', typ: 'datum', pflicht: true, breite: 'drittel' },
    { name: 'von', label: 'Von', typ: 'zeit', breite: 'drittel' },
    { name: 'bis', label: 'Bis', typ: 'zeit', breite: 'drittel', pruefen: (v, w) => (v && w.von && v < w.von ? '„Bis“ liegt vor „Von“' : null) },
    { name: 'ort', label: 'Ort', breite: 'voll' },
    klientFest ? null : { name: 'klient_id', label: 'Klient', typ: 'auswahl', optionen: klientOptionen(true), leerText: '– ohne Klient –' },
    { name: 'betreuer_id', label: 'Wer', typ: 'auswahl', optionen: betreuerOptionen(), leerText: '– alle –' },
    { name: 'notiz', label: 'Notiz', typ: 'mehrzeilig', breite: 'voll' },
  ].filter(Boolean);
  const r = await formularDialog(neu ? 'Neuer Termin' : 'Termin bearbeiten', felder, { datum: heute(), ...t }, { loeschen: !neu });
  if (!r) return false;
  if (r === '__loeschen') { db.loeschen('termine', t.id); toast('Gelöscht'); return true; }
  const daten = { ...r, klient_id: klientFest ? t.klient_id : r.klient_id };
  if (neu) db.einfuegen('termine', daten); else db.aendern('termine', t.id, daten);
  toast('Gespeichert');
  return true;
}

export async function anzeigen(w) {
  const h = heute();
  const zeigeErledigt = sessionStorage.getItem('wv_erledigt') === '1';
  const wv = db.alle(`SELECT w.*, k.vorname, k.nachname, b.vorname AS bv, b.nachname AS bn FROM wiedervorlagen w
    LEFT JOIN klienten k ON k.id = w.klient_id LEFT JOIN betreuer b ON b.id = w.betreuer_id
    WHERE ${zeigeErledigt ? 'w.erledigt_am IS NOT NULL' : 'w.erledigt_am IS NULL'} ORDER BY ${zeigeErledigt ? 'w.erledigt_am DESC' : 'w.faellig, w.prioritaet'} LIMIT 500`);
  const termine = db.alle(`SELECT t.*, k.vorname, k.nachname FROM termine t LEFT JOIN klienten k ON k.id = t.klient_id
    WHERE t.datum >= ? ORDER BY t.datum, t.von LIMIT 300`, [plusTage(h, -1)]);
  const pruef = db.alle(`SELECT v.*, k.vorname, k.nachname, k.id AS kid FROM verfahren v JOIN klienten k ON k.id = v.klient_id
    WHERE v.ende IS NULL AND k.status = 'aktiv' ORDER BY v.ueberpruefung_bis IS NULL, v.ueberpruefung_bis`);
  const name = (z) => (z.nachname ? `<a href="#/klient/${esc(z.klient_id || z.kid)}">${esc([z.vorname, z.nachname].filter(Boolean).join(' '))}</a>` : '<span class="leer">–</span>');

  w.innerHTML = `<div class="innen">
    ${kopf('Fristen & Termine', `${knopf('+ Wiedervorlage', 'neueWv', 'haupt')}${knopf('+ Termin', 'neuerTermin')}`)}
    <section class="karte"><header><h2>Wiedervorlagen</h2>
      <div class="aktionen">${knopf(zeigeErledigt ? 'Offene zeigen' : 'Erledigte zeigen', 'umschalten', 'klein')}${knopf('Liste drucken', 'drucken', 'klein')}</div></header>
      ${tabelle([
        { titel: 'Fällig', wert: (z) => `<span class="marke-chip ${!z.erledigt_am && z.faellig < h ? 'rot' : !z.erledigt_am && z.faellig === h ? 'gelb' : ''}">${datumDE(z.faellig)}</span>` },
        { titel: 'Betreff', wert: (z) => `${z.prioritaet === 1 ? '<span class="marke-chip rot">wichtig</span> ' : ''}${esc(z.betreff)}${z.text ? `<div class="klein">${esc(z.text.slice(0, 120))}</div>` : ''}` },
        { titel: 'Klient', wert: name },
        { titel: 'Zuständig', wert: (z) => (z.bn ? esc(`${z.bv || ''} ${z.bn}`.trim()) : '<span class="leer">alle</span>') },
        { titel: '', klasse: 'rechts', wert: (z) => (z.erledigt_am ? `<span class="klein">erledigt ${datumDE(z.erledigt_am)}</span>` : `<button class="knopf klein" data-aktion="erledigt" data-id="${z.id}">Erledigt</button>`) },
      ], wv, { leer: zeigeErledigt ? 'Noch nichts erledigt.' : 'Keine offenen Wiedervorlagen. 👍', zeilenAttr: (z) => `data-wv="${z.id}" data-link` })}
    </section>
    <section class="karte"><header><h2>Termine ab heute</h2></header>
      ${tabelle([
        { titel: 'Datum', wert: (z) => `${datumDE(z.datum)}` },
        { titel: 'Uhrzeit', wert: (z) => (z.von ? `${esc(z.von)}${z.bis ? `–${esc(z.bis)}` : ''}` : '<span class="leer">ganztägig</span>') },
        { titel: 'Was', wert: (z) => `${esc(z.titel)}${z.ort ? `<div class="klein">${esc(z.ort)}</div>` : ''}` },
        { titel: 'Klient', wert: name },
      ], termine, { leer: 'Keine anstehenden Termine.', zeilenAttr: (z) => `data-termin="${z.id}" data-link` })}
    </section>
    <section class="karte"><header><h2>Überprüfungsfristen aller aktiven Betreuungen</h2></header>
      ${tabelle([
        { titel: 'Überprüfung bis', wert: (z) => (z.ueberpruefung_bis ? `<span class="marke-chip ${z.ueberpruefung_bis < h ? 'rot' : z.ueberpruefung_bis < plusTage(h, 90) ? 'gelb' : ''}">${datumDE(z.ueberpruefung_bis)}</span>` : '<span class="marke-chip rot">nicht eingetragen</span>') },
        { titel: 'Klient', wert: name },
        { titel: 'Aktenzeichen', wert: (z) => anzeige(z.aktenzeichen) },
        { titel: 'Beginn', wert: (z) => anzeige(z.betreuung_beginn, 'datum') },
      ], pruef, { leer: 'Keine aktiven Betreuungen.' })}
    </section>
  </div>`;

  aktionen(w, {
    neueWv: async () => { if (await wvBearbeiten({})) neuLaden(); },
    neuerTermin: async () => { if (await terminBearbeiten({})) neuLaden(); },
    erledigt: (d) => { db.aendern('wiedervorlagen', d.id, { erledigt_am: heute() }); toast('Erledigt'); neuLaden(); },
    umschalten: () => { sessionStorage.setItem('wv_erledigt', zeigeErledigt ? '0' : '1'); neuLaden(); },
    drucken: async () => {
      const { listeDokument } = await import('../druck.js');
      const { app } = await import('../main.js');
      await app.plattform.drucken(listeDokument('Wiedervorlagen', ['Fällig', 'Betreff', 'Klient', 'Notiz'], wv.map((z) => [datumDE(z.faellig), z.betreff, z.nachname ? [z.vorname, z.nachname].filter(Boolean).join(' ') : '', z.text || ''])), 'Wiedervorlagen');
    },
  });
  w.addEventListener('click', async (e) => {
    if (e.target.closest('a, button')) return;
    const tr = e.target.closest('tr[data-wv], tr[data-termin]');
    if (!tr) return;
    if (tr.dataset.wv && await wvBearbeiten(db.holen('wiedervorlagen', tr.dataset.wv))) neuLaden();
    if (tr.dataset.termin && await terminBearbeiten(db.holen('termine', tr.dataset.termin))) neuLaden();
  });
}
