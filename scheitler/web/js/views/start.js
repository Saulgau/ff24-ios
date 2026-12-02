// Übersicht: was heute zu tun ist.

import * as db from '../db.js';
import { kopf, tabelle, aktionen, anzeige } from '../ui.js';
import { heute, plusTage, datumDE, esc, vollerName, euro, teile, alterAm } from '../util.js';
import { offeneQuartale, abrechnungStatus } from '../abrechnen.js';
import { wvBearbeiten, terminBearbeiten } from './fristen.js';
import { neuLaden } from '../main.js';

export async function anzeigen(w) {
  const h = heute();
  const in7 = plusTage(h, 7);
  const in90 = plusTage(h, 90);
  const wv = db.alle(`SELECT w.*, k.vorname, k.nachname FROM wiedervorlagen w LEFT JOIN klienten k ON k.id = w.klient_id
    WHERE w.erledigt_am IS NULL AND w.faellig <= ? ORDER BY w.faellig, w.prioritaet LIMIT 50`, [in7]);
  const termine = db.alle(`SELECT t.*, k.vorname, k.nachname FROM termine t LEFT JOIN klienten k ON k.id = t.klient_id
    WHERE t.datum BETWEEN ? AND ? ORDER BY t.datum, t.von`, [h, in7]);
  const pruef = db.alle(`SELECT v.*, k.vorname, k.nachname, k.id AS kid FROM verfahren v JOIN klienten k ON k.id = v.klient_id
    WHERE v.ende IS NULL AND k.status = 'aktiv' AND v.ueberpruefung_bis IS NOT NULL AND v.ueberpruefung_bis <= ? ORDER BY v.ueberpruefung_bis`, [in90]);
  const quartale = offeneQuartale(h);
  const offen = db.alle(`SELECT a.*, k.vorname, k.nachname FROM abrechnungen a JOIN klienten k ON k.id = a.klient_id
    WHERE a.bezahlt_am IS NULL ORDER BY a.datum DESC LIMIT 30`);
  const aktiv = db.wert("SELECT COUNT(*) FROM klienten WHERE status = 'aktiv'");
  const geburtstage = db.alle("SELECT id, vorname, nachname, geburtsdatum FROM klienten WHERE status = 'aktiv' AND geburtsdatum IS NOT NULL")
    .filter((k) => { const g = teile(k.geburtsdatum); for (let i = 0; i <= 7; i++) { const t = teile(plusTage(h, i)); if (t.m === g.m && t.t === g.t) return true; } return false; });
  const ueberfaellig = wv.filter((x) => x.faellig < h).length;
  const kritisch = quartale.filter((q) => q.tageBisErloeschen <= 60).length;
  const name = (z) => (z.nachname ? `<a href="#/klient/${esc(z.klient_id || z.kid || z.id)}">${esc([z.vorname, z.nachname].filter(Boolean).join(' '))}</a>` : '<span class="leer">ohne Klient</span>');

  w.innerHTML = `<div class="innen">
    ${kopf('Übersicht', '', `Heute ist ${esc(new Date().toLocaleDateString('de-DE', { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' }))}`)}
    <div class="kennzahlen">
      <a class="kennzahl" href="#/klienten"><b>${aktiv}</b><span>aktive Klienten</span></a>
      <a class="kennzahl ${ueberfaellig ? 'warnung' : ''}" href="#/fristen"><b>${wv.filter((x) => x.faellig <= h).length}</b><span>Wiedervorlagen fällig${ueberfaellig ? `, ${ueberfaellig} überfällig` : ''}</span></a>
      <a class="kennzahl ${kritisch ? 'warnung' : ''}" href="#/abrechnung"><b>${quartale.length}</b><span>Quartale abrechenbar${kritisch ? `, ${kritisch} bald verfallen` : ''}</span></a>
      <a class="kennzahl" href="#/abrechnung"><b>${euro(offen.reduce((s, a) => s + a.brutto_cent - (a.bezahlt_cent || 0), 0))}</b><span>offene Vergütung</span></a>
    </div>
    <div class="raster">
      <section class="karte"><header><h2>Wiedervorlagen bis ${datumDE(in7)}</h2><button class="knopf klein" data-aktion="neueWv">+ Neu</button></header>
        ${tabelle([
          { titel: 'Fällig', wert: (z) => `<span class="marke-chip ${z.faellig < h ? 'rot' : z.faellig === h ? 'gelb' : ''}">${datumDE(z.faellig)}</span>` },
          { titel: 'Betreff', wert: (z) => `${z.prioritaet === 1 ? '<span class="marke-chip rot">wichtig</span> ' : ''}${esc(z.betreff)}` },
          { titel: 'Klient', wert: name },
          { titel: '', klasse: 'rechts', wert: (z) => `<button class="knopf klein" data-aktion="erledigt" data-id="${z.id}">Erledigt</button>` },
        ], wv, { leer: 'Keine Wiedervorlagen in den nächsten 7 Tagen. 👍', zeilenAttr: (z) => `data-wv="${z.id}" data-link` })}
      </section>
      <section class="karte"><header><h2>Termine (7 Tage)</h2><button class="knopf klein" data-aktion="neuerTermin">+ Neu</button></header>
        ${tabelle([
          { titel: 'Wann', wert: (z) => `${datumDE(z.datum)}${z.von ? ` ${esc(z.von)}` : ''}` },
          { titel: 'Was', wert: (z) => `${esc(z.titel)}${z.ort ? `<div class="klein">${esc(z.ort)}</div>` : ''}` },
          { titel: 'Klient', wert: name },
        ], termine, { leer: 'Keine Termine in den nächsten 7 Tagen.', zeilenAttr: (z) => `data-termin="${z.id}" data-link` })}
      </section>
      <section class="karte"><header><h2>Abrechenbare Quartale</h2><a class="knopf klein" href="#/abrechnung">Alle</a></header>
        ${tabelle([
          { titel: 'Klient', wert: (z) => `<a href="#/klient/${esc(z.klient.id)}/abrechnung">${esc(z.name)}</a>` },
          { titel: 'Zeitraum', wert: (z) => `${datumDE(z.von)} – ${datumDE(z.bis)}` },
          { titel: 'Verfällt', wert: (z) => `<span class="marke-chip ${z.tageBisErloeschen <= 30 ? 'rot' : z.tageBisErloeschen <= 60 ? 'gelb' : ''}">${datumDE(z.erloeschen)}</span>` },
        ], quartale.slice(0, 10), { leer: 'Alle abgeschlossenen Quartale sind abgerechnet. 👍' })}
      </section>
      <section class="karte"><header><h2>Überprüfungsfristen (90 Tage)</h2></header>
        ${tabelle([
          { titel: 'Frist', wert: (z) => `<span class="marke-chip ${z.ueberpruefung_bis < h ? 'rot' : 'gelb'}">${datumDE(z.ueberpruefung_bis)}</span>` },
          { titel: 'Klient', wert: name },
          { titel: 'Aktenzeichen', wert: (z) => anzeige(z.aktenzeichen) },
        ], pruef, { leer: 'Keine Überprüfungsfrist in den nächsten 90 Tagen.' })}
      </section>
      <section class="karte"><header><h2>Offene Abrechnungen</h2></header>
        ${tabelle([
          { titel: 'Nr.', wert: (z) => `<a href="#/abrechnung/${esc(z.id)}">${esc(z.nummer)}</a>` },
          { titel: 'Klient', wert: name },
          { titel: 'Betrag', klasse: 'rechts', wert: (z) => euro(z.brutto_cent) },
          { titel: 'Status', wert: (z) => { const s = abrechnungStatus(z); return `<span class="marke-chip ${s.farbe}">${s.text}</span>`; } },
        ], offen.slice(0, 10), { leer: 'Keine offenen Abrechnungen.' })}
      </section>
      ${geburtstage.length ? `<section class="karte"><header><h2>🎂 Geburtstage (7 Tage)</h2></header>
        ${tabelle([{ titel: 'Klient', wert: name }, { titel: 'Geburtstag', wert: (z) => `${datumDE(z.geburtsdatum).slice(0, 6)} (${(alterAm(z.geburtsdatum, plusTage(h, 7)) ?? 0)} J.)` }], geburtstage)}</section>` : ''}
    </div>
  </div>`;

  aktionen(w, {
    neueWv: async () => { if (await wvBearbeiten({})) neuLaden(); },
    neuerTermin: async () => { if (await terminBearbeiten({})) neuLaden(); },
    erledigt: (d) => { db.aendern('wiedervorlagen', d.id, { erledigt_am: heute() }); neuLaden(); },
  });
  w.addEventListener('click', async (e) => {
    if (e.target.closest('a, button')) return;
    const tr = e.target.closest('tr[data-wv], tr[data-termin]');
    if (!tr) return;
    if (tr.dataset.wv && await wvBearbeiten(db.holen('wiedervorlagen', tr.dataset.wv))) neuLaden();
    if (tr.dataset.termin && await terminBearbeiten(db.holen('termine', tr.dataset.termin))) neuLaden();
  });
}
