// Programmstart, Navigation und Ersteinrichtung.

import * as db from './db.js';
import { plattformErkennen } from './plattform.js';
import { formularDialog, toast, fehlerAnzeigen, meldung } from './ui.js';
import { STANDARD_VORLAGEN } from './platzhalter.js';
import { heute, esc } from './util.js';

window.SCHEITLER_VERSION = '1.0.0';

export const app = {
  plattform: null,
  wurzel: null,
  aktuelleRoute: '',
};

const ROUTEN = [
  [/^\/start$/, () => import('./views/start.js')],
  [/^\/klienten$/, () => import('./views/klienten.js')],
  [/^\/klient\/([^/]+)(?:\/([^/]+))?$/, () => import('./views/akte.js'), ['id', 'reiter']],
  [/^\/fristen$/, () => import('./views/fristen.js')],
  [/^\/abrechnung$/, () => import('./views/abrechnung.js')],
  [/^\/abrechnung\/([^/]+)$/, () => import('./views/abrechnung.js'), ['id']],
  [/^\/adressen$/, () => import('./views/adressen.js')],
  [/^\/vorlagen$/, () => import('./views/vorlagen.js')],
  [/^\/einstellungen(?:\/([^/]+))?$/, () => import('./views/einstellungen.js'), ['reiter']],
];

export function gehe(pfad) {
  if (location.hash === `#${pfad}`) zeigen();
  else location.hash = pfad;
}

export function neuLaden() {
  zeigen({ scrollHalten: true });
}

async function zeigen({ scrollHalten = false } = {}) {
  const pfad = location.hash.replace(/^#/, '') || '/start';
  const scroll = app.wurzel.scrollTop;
  for (const [re, laden, namen = []] of ROUTEN) {
    const m = re.exec(pfad);
    if (!m) continue;
    const params = {};
    namen.forEach((n, i) => { if (m[i + 1] !== undefined) params[n] = decodeURIComponent(m[i + 1]); });
    const bereich = pfad.split('/')[1];
    document.querySelectorAll('#navigation a').forEach((a) => a.classList.toggle('aktiv', a.dataset.nav === bereich || (bereich === 'klient' && a.dataset.nav === 'klienten')));
    try {
      const modul = await laden();
      app.aktuelleRoute = pfad;
      const neu = app.wurzel.cloneNode(false);
      app.wurzel.replaceWith(neu);
      app.wurzel = neu;
      await modul.anzeigen(neu, params);
      if (scrollHalten) neu.scrollTop = scroll;
      else neu.scrollTop = 0;
    } catch (e) {
      fehlerAnzeigen(e);
      app.wurzel.innerHTML = `<div class="innen"><div class="box fehler"><b>Diese Seite konnte nicht angezeigt werden.</b><br>${esc(e.message)}</div><a class="knopf" href="#/start">Zur Übersicht</a></div>`;
    }
    return;
  }
  location.hash = '/start';
}

async function ersteinrichtung() {
  const hatBetreuer = db.wert('SELECT COUNT(*) FROM betreuer') > 0;
  if (db.einstellung('buero_name') && hatBetreuer) return;
  if (!db.wert('SELECT COUNT(*) FROM vorlagen')) vorlagenAnlegen();
  const felder = [
    { typ: 'hinweis', html: '<p><b>Willkommen bei der Scheitler Software!</b></p><p>Bitte geben Sie einmalig Ihr Büro und den ersten Betreuer ein. Alles lässt sich später unter <i>Einstellungen</i> ändern. Wenn Sie bisher „BdB at work“ benutzt haben, können Sie danach unter <i>Einstellungen › Datenübernahme</i> alle Daten übernehmen.</p>' },
    { typ: 'ueberschrift', text: 'Büro' },
    { name: 'buero_name', label: 'Name des Büros', pflicht: true, breite: 'voll', platzhalter: 'z. B. Betreuungsbüro Scheitler' },
    { name: 'buero_strasse', label: 'Straße und Hausnummer', pflicht: true },
    { name: 'buero_plz', label: 'PLZ', pflicht: true, breite: 'drittel', pruefen: (v) => (v && !/^\d{5}$/.test(v) ? 'Fünf Ziffern' : null) },
    { name: 'buero_ort', label: 'Ort', pflicht: true, breite: 'drittel' },
    { name: 'buero_telefon', label: 'Telefon', typ: 'tel' },
    { name: 'buero_email', label: 'E-Mail', typ: 'email' },
    { typ: 'ueberschrift', text: 'Erster Betreuer / erste Betreuerin' },
    { name: 'anrede', label: 'Anrede', typ: 'auswahl', optionen: ['Frau', 'Herr', 'Divers'], breite: 'drittel' },
    { name: 'vorname', label: 'Vorname', pflicht: true, breite: 'drittel' },
    { name: 'nachname', label: 'Nachname', pflicht: true, breite: 'drittel' },
    { name: 'stufe', label: 'Vergütungsstufe (§ 8 VBVG)', typ: 'auswahl', pflicht: true, optionen: { 2: 'Stufe 2 – Hochschulabschluss oder vergleichbar', 1: 'Stufe 1 – übrige' } },
    { name: 'stufe_ab', label: 'Festgestellt ab', typ: 'datum', pflicht: true, hilfe: 'Datum der Antragstellung bzw. Feststellung (§ 8 Abs. 3 VBVG)' },
  ];
  let werte = { stufe: '2', stufe_ab: '2023-01-01' };
  while (true) {
    const r = await formularDialog('Ersteinrichtung', felder, werte, { breit: true, speichernText: 'Los geht’s' });
    if (r) { werte = r; break; }
    await meldung('Ersteinrichtung', '<p>Ohne Büro- und Betreuerangaben können keine Briefe und Abrechnungen erstellt werden. Bitte füllen Sie die Pflichtfelder aus.</p>');
  }
  db.transaktion(() => {
    for (const k of ['buero_name', 'buero_strasse', 'buero_plz', 'buero_ort', 'buero_telefon', 'buero_email']) db.einstellungSetzen(k, werte[k] || '');
    if (!hatBetreuer) {
      const id = db.einfuegen('betreuer', { anrede: werte.anrede, vorname: werte.vorname, nachname: werte.nachname, qualifikation: werte.stufe === '2' ? 'hochschule' : 'lehre' });
      db.einfuegen('betreuer_stufe', { betreuer_id: id, ab: werte.stufe_ab, stufe: Number(werte.stufe) });
    }
    db.einstellungSetzen('eingerichtet_am', heute());
  });
  await db.jetztSpeichern();
  toast('Eingerichtet – willkommen!');
}

export function vorlagenAnlegen() {
  for (const v of STANDARD_VORLAGEN) db.einfuegen('vorlagen', { ...v, system: 1 }, { still: true });
}

async function start() {
  app.plattform = plattformErkennen();
  app.wurzel = document.getElementById('inhalt');
  const SQL = await window.initSqlJs({ locateFile: (f) => `vendor/${f}` });
  await db.oeffnen(SQL, app.plattform);

  const status = document.getElementById('speicherstatus');
  db.beobachten((z) => {
    status.textContent = z === 'gespeichert' ? '● Gespeichert' : '● Speichert …';
    status.classList.toggle('offen', z !== 'gespeichert');
  });
  window.addEventListener('beforeunload', (e) => { if (db.hatUngespeichertes()) { db.jetztSpeichern(); e.preventDefault(); } });
  document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden' && db.hatUngespeichertes()) db.jetztSpeichern(); });
  window.scheitlerVorBeenden = () => db.jetztSpeichern();

  const thema = db.einstellung('thema', 'auto');
  if (thema !== 'auto') document.documentElement.dataset.theme = thema;

  document.getElementById('start-ladebild').remove();
  document.getElementById('app').hidden = false;
  window.addEventListener('hashchange', () => zeigen());
  await ersteinrichtung();
  await zeigen();
}

start().catch((e) => {
  console.error(e);
  const l = document.getElementById('start-ladebild');
  if (l) l.innerHTML = `<p style="color:#c0392b"><b>Die Scheitler Software konnte nicht starten.</b></p><p>${esc(e.message)}</p>`;
});
