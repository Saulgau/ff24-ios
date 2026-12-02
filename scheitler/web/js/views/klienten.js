// Klientenliste mit Suche und Filter, neuen Klienten anlegen.

import * as db from '../db.js';
import { kopf, tabelle, aktionen, formularDialog, knopf, anzeige, toast } from '../ui.js';
import { esc, vollerName, datumDE, alterAm, heute } from '../util.js';
import { FALLARTEN, STATUS, ANREDEN, GESCHLECHT, FAMILIENSTAND } from '../listen.js';
import { gehe, app } from '../main.js';
import { betreuerOptionen } from './fristen.js';

export function stammdatenFelder() {
  return [
    { typ: 'ueberschrift', text: 'Person' },
    { name: 'anrede', label: 'Anrede', typ: 'auswahl', optionen: ANREDEN, breite: 'drittel' },
    { name: 'titel', label: 'Titel', breite: 'drittel' },
    { name: 'geschlecht', label: 'Geschlecht', typ: 'auswahl', optionen: GESCHLECHT, breite: 'drittel' },
    { name: 'vorname', label: 'Vorname', pflicht: true },
    { name: 'nachname', label: 'Nachname', pflicht: true },
    { name: 'geburtsname', label: 'Geburtsname' },
    { name: 'geburtsdatum', label: 'Geburtsdatum', typ: 'datum', max: heute() },
    { name: 'geburtsort', label: 'Geburtsort' },
    { name: 'staatsangehoerigkeit', label: 'Staatsangehörigkeit', platzhalter: 'deutsch' },
    { name: 'familienstand', label: 'Familienstand', typ: 'auswahl', optionen: FAMILIENSTAND },
    { name: 'religion', label: 'Religion' },
    { name: 'beruf', label: 'Beruf' },
    { name: 'sterbedatum', label: 'Verstorben am', typ: 'datum', max: heute() },
    { typ: 'ueberschrift', text: 'Anschrift & Erreichbarkeit' },
    { name: 'strasse', label: 'Straße und Hausnummer', breite: 'voll' },
    { name: 'plz', label: 'PLZ', breite: 'drittel', pruefen: (v) => (v && !/^\d{5}$/.test(v) ? 'Fünf Ziffern' : null) },
    { name: 'ort', label: 'Ort', breite: 'zweidrittel' },
    { name: 'adresszusatz', label: 'Adresszusatz', breite: 'voll', platzhalter: 'z. B. Wohnbereich 2, Zimmer 14' },
    { name: 'telefon', label: 'Telefon', typ: 'tel', breite: 'drittel' },
    { name: 'mobil', label: 'Mobil', typ: 'tel', breite: 'drittel' },
    { name: 'email', label: 'E-Mail', typ: 'email', breite: 'drittel' },
    { name: 'notfallkontakt', label: 'Notfallkontakt', breite: 'voll', platzhalter: 'Name und Telefon' },
    { typ: 'ueberschrift', text: 'Versicherung & Nummern' },
    { name: 'krankenkasse', label: 'Krankenkasse' },
    { name: 'versichertennummer', label: 'Versichertennummer' },
    { name: 'rentenversicherungsnummer', label: 'Rentenversicherungsnummer' },
    { name: 'steuer_id', label: 'Steuer-ID' },
    { name: 'pflegegrad', label: 'Pflegegrad', typ: 'auswahl', optionen: ['kein', '1', '2', '3', '4', '5', 'beantragt'], breite: 'drittel' },
    { name: 'schwerbehinderung', label: 'Schwerbehinderung (GdB/Merkzeichen)', breite: 'zweidrittel' },
    { name: 'personalausweis', label: 'Ausweisnummer' },
    { name: 'personalausweis_bis', label: 'Ausweis gültig bis', typ: 'datum' },
    { typ: 'ueberschrift', text: 'Akte' },
    { name: 'fallart', label: 'Fallart', typ: 'auswahl', pflicht: true, optionen: FALLARTEN },
    { name: 'status', label: 'Status', typ: 'auswahl', pflicht: true, optionen: STATUS },
    { name: 'betreuer_id', label: 'Zuständige/r Betreuer/in', typ: 'auswahl', pflicht: true, optionen: betreuerOptionen() },
    { name: 'nummer', label: 'Interne Aktennummer', hilfe: 'Leer lassen für automatische Nummer' },
    { name: 'notiz', label: 'Notiz', typ: 'mehrzeilig', breite: 'voll' },
  ];
}

export function naechsteAktennummer() {
  const jahr = heute().slice(0, 4);
  let n;
  do { n = `${jahr}-${String(db.naechsteNummer('akte', jahr)).padStart(3, '0')}`; } while (db.wert('SELECT 1 FROM klienten WHERE nummer = ?', [n]));
  return n;
}

export async function klientNeu() {
  const ersterBetreuer = db.wert('SELECT id FROM betreuer WHERE aktiv = 1 ORDER BY erstellt LIMIT 1');
  const felder = [
    { name: 'anrede', label: 'Anrede', typ: 'auswahl', optionen: ANREDEN, breite: 'drittel' },
    { name: 'vorname', label: 'Vorname', pflicht: true, breite: 'drittel' },
    { name: 'nachname', label: 'Nachname', pflicht: true, breite: 'drittel' },
    { name: 'geburtsdatum', label: 'Geburtsdatum', typ: 'datum', max: heute() },
    { name: 'fallart', label: 'Fallart', typ: 'auswahl', pflicht: true, optionen: FALLARTEN },
    { name: 'strasse', label: 'Straße und Hausnummer', breite: 'voll' },
    { name: 'plz', label: 'PLZ', breite: 'drittel', pruefen: (v) => (v && !/^\d{5}$/.test(v) ? 'Fünf Ziffern' : null) },
    { name: 'ort', label: 'Ort', breite: 'zweidrittel' },
    { name: 'betreuer_id', label: 'Zuständige/r Betreuer/in', typ: 'auswahl', pflicht: true, optionen: betreuerOptionen() },
    { name: 'status', label: 'Status', typ: 'auswahl', pflicht: true, optionen: STATUS },
    { typ: 'hinweis', text: 'Weitere Angaben (Gericht, Aufgabenkreise, Vergütung, Konten …) tragen Sie danach in der Akte ein.' },
  ];
  const r = await formularDialog('Neuer Klient', felder, { fallart: 'betreuung', status: 'aktiv', betreuer_id: ersterBetreuer }, { breit: true, speichernText: 'Anlegen' });
  if (!r) return null;
  const vorhanden = db.eins(`SELECT id FROM klienten WHERE lower(nachname) = lower(?) AND lower(COALESCE(vorname,'')) = lower(?) AND COALESCE(geburtsdatum,'') = ?`, [r.nachname, r.vorname || '', r.geburtsdatum || '']);
  if (vorhanden) {
    toast('Diesen Klienten gibt es schon – die bestehende Akte wird geöffnet.', 'fehler');
    return vorhanden.id;
  }
  const id = db.einfuegen('klienten', { ...r, nummer: naechsteAktennummer() });
  toast('Klient angelegt');
  return id;
}

export async function anzeigen(w) {
  const filter = JSON.parse(sessionStorage.getItem('klientenfilter') || '{"status":"aktiv","text":"","betreuer":""}');
  const betreuer = betreuerOptionen();

  w.innerHTML = `<div class="innen">
    ${kopf('Klienten', `${knopf('+ Neuer Klient', 'neu', 'haupt')}${knopf('Liste drucken', 'drucken')}`)}
    <div class="suche">
      <input type="search" id="suchtext" placeholder="Suchen nach Name, Ort, Aktenzeichen, Nummer …" value="${esc(filter.text)}" autocomplete="off">
      <select id="statusfilter"><option value="">Alle Status</option>${Object.entries(STATUS).map(([k, v]) => `<option value="${k}"${filter.status === k ? ' selected' : ''}>${v}</option>`).join('')}</select>
      ${betreuer.length > 1 ? `<select id="betreuerfilter"><option value="">Alle Betreuer</option>${betreuer.map((b) => `<option value="${esc(b.wert)}"${filter.betreuer === b.wert ? ' selected' : ''}>${esc(b.text)}</option>`).join('')}</select>` : ''}
    </div>
    <div id="liste"></div>
  </div>`;

  let zeilen = [];
  const liste = w.querySelector('#liste');
  const laden = () => {
    const t = `%${filter.text.trim().toLowerCase()}%`;
    zeilen = db.alle(`SELECT k.*, v.aktenzeichen, v.ueberpruefung_bis, g.firma AS gericht FROM klienten k
      LEFT JOIN verfahren v ON v.id = (SELECT id FROM verfahren WHERE klient_id = k.id ORDER BY COALESCE(ende, '9999') DESC LIMIT 1)
      LEFT JOIN adressen g ON g.id = v.gericht_id
      WHERE (? = '' OR k.status = ?) AND (? = '' OR k.betreuer_id = ?)
        AND (? = '%%' OR lower(k.nachname || ' ' || COALESCE(k.vorname,'') || ' ' || COALESCE(k.vorname,'') || ' ' || k.nachname || ' ' || COALESCE(k.ort,'') || ' ' || COALESCE(k.nummer,'') || ' ' || COALESCE(v.aktenzeichen,'') || ' ' || COALESCE(k.geburtsname,'')) LIKE ?)
      ORDER BY k.nachname COLLATE NOCASE, k.vorname COLLATE NOCASE`, [filter.status, filter.status, filter.betreuer, filter.betreuer, t, t]);
    liste.innerHTML = `<p class="klein">${zeilen.length} ${zeilen.length === 1 ? 'Klient' : 'Klienten'}</p>` + tabelle([
      { titel: 'Name', wert: (k) => `<b>${esc(k.nachname)}</b>${k.vorname ? `, ${esc(k.vorname)}` : ''}${k.sterbedatum ? ' ✝' : ''}` },
      { titel: 'Geboren', wert: (k) => (k.geburtsdatum ? `${datumDE(k.geburtsdatum)} <span class="klein">(${alterAm(k.geburtsdatum, k.sterbedatum || heute())})</span>` : anzeige(null)) },
      { titel: 'Ort', wert: (k) => anzeige(k.ort) },
      { titel: 'Fallart', wert: (k) => esc(FALLARTEN[k.fallart] || k.fallart) },
      { titel: 'Aktenzeichen', wert: (k) => anzeige(k.aktenzeichen) },
      { titel: 'Status', wert: (k) => `<span class="marke-chip ${k.status === 'aktiv' ? 'gruen' : k.status === 'anfrage' ? 'blau' : ''}">${STATUS[k.status] || esc(k.status)}</span>` },
    ], zeilen, { leer: filter.text ? 'Keine Treffer.' : 'Noch keine Klienten. Legen Sie den ersten an oder übernehmen Sie Ihre Daten unter Einstellungen › Datenübernahme.', zeilenAttr: (k) => `data-link="#/klient/${esc(k.id)}"` });
  };
  const speichern = () => sessionStorage.setItem('klientenfilter', JSON.stringify(filter));
  let timer;
  w.querySelector('#suchtext').addEventListener('input', (e) => { filter.text = e.target.value; clearTimeout(timer); timer = setTimeout(() => { speichern(); laden(); }, 120); });
  w.querySelector('#statusfilter').addEventListener('change', (e) => { filter.status = e.target.value; speichern(); laden(); });
  w.querySelector('#betreuerfilter')?.addEventListener('change', (e) => { filter.betreuer = e.target.value; speichern(); laden(); });
  liste.addEventListener('click', (e) => { const tr = e.target.closest('tr[data-link]'); if (tr) location.hash = tr.dataset.link.slice(1); });
  laden();
  w.querySelector('#suchtext').focus();

  aktionen(w, {
    neu: async () => { const id = await klientNeu(); if (id) gehe(`/klient/${id}`); },
    drucken: async () => {
      const { listeDokument } = await import('../druck.js');
      await app.plattform.drucken(listeDokument('Klientenliste', ['Name', 'Geboren', 'Anschrift', 'Aktenzeichen', 'Gericht', 'Status'],
        zeilen.map((k) => [vollerName(k), datumDE(k.geburtsdatum), [k.strasse, [k.plz, k.ort].filter(Boolean).join(' ')].filter(Boolean).join(', '), k.aktenzeichen, k.gericht, STATUS[k.status]])), 'Klientenliste');
    },
  });
}
