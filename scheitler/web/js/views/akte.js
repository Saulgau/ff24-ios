// Klientenakte mit Reitern.

import * as db from '../db.js';
import { kopf, tabelle, aktionen, formularDialog, knopf, anzeige, toast, bestaetigen, dialog } from '../ui.js';
import { esc, vollerName, datumDE, alterAm, heute, euro, neueId } from '../util.js';
import { FALLARTEN, STATUS, AUFGABENKREISE, NOTIZ_ARTEN } from '../listen.js';
import { gehe, neuLaden, app } from '../main.js';
import { stammdatenFelder } from './klienten.js';
import { adresseWaehlen, adresseBearbeiten, adressName } from './adressen.js';
import { wvBearbeiten, terminBearbeiten, betreuerOptionen } from './fristen.js';

const REITER = [
  ['uebersicht', 'Übersicht'], ['betreuung', 'Betreuung'], ['beteiligte', 'Beteiligte'], ['notizen', 'Notizen'],
  ['fristen', 'Fristen'], ['vermoegen', 'Vermögen'], ['abrechnung', 'Abrechnung'], ['schreiben', 'Schreiben'], ['dokumente', 'Dokumente'],
];

export async function anzeigen(w, { id, reiter = 'uebersicht' }) {
  const k = db.holen('klienten', id);
  if (!k) { w.innerHTML = '<div class="innen"><div class="box fehler">Diese Akte gibt es nicht (mehr).</div><a class="knopf" href="#/klienten">Zur Klientenliste</a></div>'; return; }
  const hatAlt = db.wert('SELECT COUNT(*) FROM altdaten WHERE klient_id = ?', [id]) > 0;
  const reiterListe = hatAlt ? [...REITER, ['altdaten', 'Altdaten']] : REITER;
  const v = db.eins("SELECT * FROM verfahren WHERE klient_id = ? ORDER BY COALESCE(ende, '9999') DESC LIMIT 1", [id]);
  const unter = [
    k.geburtsdatum ? `geb. ${datumDE(k.geburtsdatum)} (${alterAm(k.geburtsdatum, k.sterbedatum || heute())} J.)` : '',
    FALLARTEN[k.fallart], v?.aktenzeichen ? `Az. ${v.aktenzeichen}` : '', k.nummer ? `Akte ${k.nummer}` : '',
  ].filter(Boolean).map(esc).join(' · ');
  w.innerHTML = `<div class="innen">
    <a class="zurueck" href="#/klienten">← Klienten</a>
    ${kopf(`${vollerName(k)}${k.sterbedatum ? ' ✝' : ''}`, `<span class="marke-chip ${k.status === 'aktiv' ? 'gruen' : ''}">${STATUS[k.status]}</span>${knopf('Datenblatt drucken', 'datenblatt', 'klein')}`, unter)}
    <nav class="reiter">${reiterListe.map(([r, t]) => `<a href="#/klient/${esc(id)}/${r}" class="${r === reiter ? 'aktiv' : ''}">${t}</a>`).join('')}</nav>
    <div id="reiterinhalt"></div>
  </div>`;
  aktionen(w.querySelector('.seitenkopf'), {
    datenblatt: async () => { const { datenblattDokument } = await import('../druck.js'); await app.plattform.drucken(datenblattDokument(id), `Datenblatt ${vollerName(k)}`); },
  });
  const ziel = w.querySelector('#reiterinhalt');
  const fn = {
    uebersicht, betreuung, beteiligte, notizen, fristen, dokumente, altdaten,
    vermoegen: async (z, kl) => (await import('./akte-vermoegen.js')).anzeigen(z, kl),
    abrechnung: async (z, kl) => (await import('./akte-abrechnung.js')).anzeigen(z, kl),
    schreiben: async (z, kl) => (await import('./akte-schreiben.js')).anzeigen(z, kl),
  }[reiter] || uebersicht;
  await fn(ziel, k);
}

function dl(paare) {
  return `<dl class="kv">${paare.map(([l, w]) => `<dt>${esc(l)}</dt><dd>${w}</dd>`).join('')}</dl>`;
}

// ---------- Übersicht ----------
function uebersicht(z, k) {
  const b = k.betreuer_id ? db.holen('betreuer', k.betreuer_id) : null;
  const e = k.einrichtung_id ? db.holen('adressen', k.einrichtung_id) : null;
  z.innerHTML = `<div class="raster">
    <section class="karte"><header><h2>Person</h2>${knopf('Bearbeiten', 'bearbeiten', 'klein')}</header>
      ${dl([
        ['Name', anzeige(vollerName(k))], ['Anrede', anzeige(k.anrede)], ['Geburtsname', anzeige(k.geburtsname)],
        ['Geburtsdatum', anzeige(k.geburtsdatum, 'datum')], ['Geburtsort', anzeige(k.geburtsort)], ['Staatsangehörigkeit', anzeige(k.staatsangehoerigkeit)],
        ['Familienstand', anzeige(k.familienstand)], ['Religion', anzeige(k.religion)], ['Beruf', anzeige(k.beruf)],
        ...(k.sterbedatum ? [['Verstorben am', anzeige(k.sterbedatum, 'datum')]] : []),
      ])}
    </section>
    <section class="karte"><header><h2>Anschrift & Erreichbarkeit</h2>${knopf('Bearbeiten', 'bearbeiten', 'klein')}</header>
      ${dl([
        ['Anschrift', anzeige([k.strasse, [k.plz, k.ort].filter(Boolean).join(' '), k.adresszusatz].filter(Boolean).join('\n'))],
        ['Einrichtung', e ? `${esc(adressName(e))} <button class="knopf flach klein" data-aktion="einrichtungWeg">entfernen</button>` : `${anzeige(null)} <button class="knopf flach klein" data-aktion="einrichtung">zuordnen</button>`],
        ['Telefon', k.telefon ? `<a href="tel:${esc(k.telefon)}">${esc(k.telefon)}</a>` : anzeige(null)],
        ['Mobil', k.mobil ? `<a href="tel:${esc(k.mobil)}">${esc(k.mobil)}</a>` : anzeige(null)],
        ['E-Mail', k.email ? `<a href="mailto:${esc(k.email)}">${esc(k.email)}</a>` : anzeige(null)],
        ['Notfallkontakt', anzeige(k.notfallkontakt)],
      ])}
    </section>
    <section class="karte"><header><h2>Versicherung & Nummern</h2>${knopf('Bearbeiten', 'bearbeiten', 'klein')}</header>
      ${dl([
        ['Krankenkasse', anzeige(k.krankenkasse)], ['Versichertennummer', anzeige(k.versichertennummer)], ['Rentenvers.-Nr.', anzeige(k.rentenversicherungsnummer)],
        ['Steuer-ID', anzeige(k.steuer_id)], ['Pflegegrad', anzeige(k.pflegegrad)], ['Schwerbehinderung', anzeige(k.schwerbehinderung)],
        ['Ausweis', anzeige([k.personalausweis, k.personalausweis_bis ? `gültig bis ${datumDE(k.personalausweis_bis)}` : ''].filter(Boolean).join(', '))],
      ])}
      ${k.personalausweis_bis && k.personalausweis_bis < heute() ? '<div class="box fehler">Der Ausweis ist abgelaufen.</div>' : ''}
    </section>
    <section class="karte"><header><h2>Akte</h2>${knopf('Bearbeiten', 'bearbeiten', 'klein')}</header>
      ${dl([
        ['Fallart', esc(FALLARTEN[k.fallart] || k.fallart)], ['Status', esc(STATUS[k.status])], ['Betreuer/in', anzeige(b ? vollerName(b) : null)],
        ['Aktennummer', anzeige(k.nummer)], ['Angelegt', anzeige(k.erstellt?.slice(0, 10), 'datum')], ['Notiz', anzeige(k.notiz)],
      ])}
      <div class="aktionen" style="margin-top:12px">${knopf('Akte löschen', 'loeschen', 'klein gefahr')}</div>
    </section>
  </div>`;
  aktionen(z, {
    bearbeiten: async () => {
      const r = await formularDialog('Stammdaten bearbeiten', stammdatenFelder(), k, { breit: true });
      if (!r) return;
      db.aendern('klienten', k.id, r);
      toast('Gespeichert');
      neuLaden();
    },
    einrichtung: async () => { const id = await adresseWaehlen({ titel: 'Einrichtung wählen', kategorie: 'Einrichtung' }); if (id) { db.aendern('klienten', k.id, { einrichtung_id: id }); neuLaden(); } },
    einrichtungWeg: () => { db.aendern('klienten', k.id, { einrichtung_id: '' }); neuLaden(); },
    loeschen: async () => {
      const n = db.wert('SELECT (SELECT COUNT(*) FROM abrechnungen WHERE klient_id = ?) + (SELECT COUNT(*) FROM konten WHERE klient_id = ?)', [k.id, k.id]);
      if (n) { toast('Diese Akte hat Abrechnungen oder Konten. Bitte stattdessen den Status auf „Archiviert“ setzen.', 'fehler'); return; }
      if (!(await bestaetigen(`Die Akte von ${vollerName(k)} mit allen Notizen, Fristen und Dokumenten endgültig löschen?`, { ja: 'Endgültig löschen', gefahr: true }))) return;
      for (const d of db.alle('SELECT pfad FROM dokumente WHERE klient_id = ?', [k.id])) await app.plattform.dokumentLoeschen(d.pfad);
      db.loeschen('klienten', k.id);
      toast('Akte gelöscht');
      gehe('/klienten');
    },
  });
}

// ---------- Betreuung ----------
function verfahrenFelder() {
  return [
    { name: 'aktenzeichen', label: 'Aktenzeichen des Gerichts', platzhalter: 'z. B. XVII 123/26' },
    { name: 'einwilligungsvorbehalt', label: 'Einwilligungsvorbehalt', platzhalter: 'z. B. Vermögenssorge – leer = keiner' },
    { name: 'betreuung_beginn', label: 'Beginn der Betreuung', typ: 'datum', pflicht: true, hilfe: 'Erstmalige Anordnung (Wirksamkeit des Beschlusses). Maßgeblich für die Dauer nach § 9 Abs. 2 VBVG.' },
    { name: 'bestellt_am', label: 'Bestellung dieses Betreuers', typ: 'datum', hilfe: 'Nur bei Betreuerwechsel abweichend vom Beginn. Der Bestellungstag zählt nicht mit (§ 187 Abs. 1 BGB).' },
    { name: 'ueberpruefung_bis', label: 'Überprüfung spätestens bis', typ: 'datum' },
    { name: 'ende', label: 'Ende (Aufhebung, Entlassung, Tod)', typ: 'datum' },
    { name: 'verhinderung', label: 'Verhinderungsbetreuung', typ: 'ja', text: 'Ich bin Verhinderungsbetreuer/in (Vergütung nach Tagen, § 11 Abs. 2 VBVG)' },
    { name: 'aufgabenkreise', label: 'Aufgabenkreise', typ: 'mehrfach', optionen: AUFGABENKREISE, eigene: true, breite: 'voll' },
    { name: 'bemerkung', label: 'Bemerkung', typ: 'mehrzeilig', breite: 'voll', zeilen: 3 },
  ];
}

function betreuung(z, k) {
  const verf = db.alle('SELECT * FROM verfahren WHERE klient_id = ? ORDER BY betreuung_beginn DESC', [k.id]);
  const status = db.alle('SELECT * FROM verguetungsstatus WHERE klient_id = ? ORDER BY ab DESC', [k.id]);
  const verguetet = ['betreuung', 'verhinderung'].includes(k.fallart);
  z.innerHTML = `
    ${!verf.length ? '<div class="box warn">Noch keine Betreuungsdaten erfasst. Bitte Gericht, Aktenzeichen und Beginn eintragen – sonst sind keine Fristen und Abrechnungen möglich.</div>' : ''}
    ${verf.map((v) => {
      const g = v.gericht_id ? db.holen('adressen', v.gericht_id) : null;
      const rp = v.rechtspfleger_id ? db.holen('adressen', v.rechtspfleger_id) : null;
      let auf = []; try { auf = JSON.parse(v.aufgabenkreise || '[]'); } catch { auf = []; }
      return `<section class="karte"><header><h2>${v.ende ? 'Frühere Betreuung' : 'Betreuung'}${v.aktenzeichen ? ` · ${esc(v.aktenzeichen)}` : ''}</h2>
        <div class="aktionen">${knopf('Gericht wählen', 'gericht', 'klein', `data-id="${v.id}"`)}${knopf('Rechtspfleger/in', 'rechtspfleger', 'klein', `data-id="${v.id}"`)}${knopf('Bearbeiten', 'verfahren', 'klein', `data-id="${v.id}"`)}</div></header>
        ${dl([
          ['Gericht', g ? `${esc(adressName(g))}${g.ort ? `, ${esc(g.ort)}` : ''}` : '<span class="marke-chip rot">nicht gewählt</span>'],
          ['Rechtspfleger/in', anzeige(rp ? vollerName(rp) + (rp.telefon ? ` · ${rp.telefon}` : '') : null)],
          ['Aktenzeichen', anzeige(v.aktenzeichen)], ['Beginn der Betreuung', anzeige(v.betreuung_beginn, 'datum')],
          ...(v.bestellt_am && v.bestellt_am !== v.betreuung_beginn ? [['Bestellung dieses Betreuers', anzeige(v.bestellt_am, 'datum')]] : []),
          ['Überprüfung bis', v.ueberpruefung_bis ? `<span class="marke-chip ${v.ueberpruefung_bis < heute() ? 'rot' : ''}">${datumDE(v.ueberpruefung_bis)}</span>` : anzeige(null)],
          ['Ende', anzeige(v.ende, 'datum')], ['Einwilligungsvorbehalt', anzeige(v.einwilligungsvorbehalt || 'keiner')],
          ['Aufgabenkreise', auf.length ? auf.map((a) => `<span class="marke-chip blau">${esc(a)}</span>`).join(' ') : '<span class="marke-chip gelb">keine eingetragen</span>'],
          ...(v.verhinderung ? [['Art', 'Verhinderungsbetreuung']] : []),
          ['Bemerkung', anzeige(v.bemerkung)],
        ])}</section>`;
    }).join('')}
    <div class="aktionen" style="margin-bottom:16px">${knopf(verf.length ? '+ Weitere Betreuung / neues Verfahren' : '+ Betreuungsdaten erfassen', 'verfahrenNeu', verf.length ? '' : 'haupt')}</div>
    ${verguetet ? `<section class="karte"><header><h2>Vergütungsstatus (§ 9 VBVG)</h2>${knopf('+ Änderung eintragen', 'statusNeu', 'klein haupt')}</header>
      <p class="klein">Wohnform und Vermögensstatus bestimmen die Fallpauschale. Maßgeblich ist der Stand am Ende des jeweiligen Abrechnungsmonats. Tragen Sie jede Änderung mit Datum ein (z. B. Umzug ins Heim, Vermögen aufgebraucht).</p>
      ${tabelle([
        { titel: 'Ab', wert: (s) => datumDE(s.ab) },
        { titel: 'Wohnform', wert: (s) => (s.stationaer ? 'Stationäre Einrichtung' : 'Andere Wohnform (ambulant)') },
        { titel: 'Vermögen', wert: (s) => (s.mittellos ? '<span class="marke-chip gelb">mittellos – Staatskasse</span>' : '<span class="marke-chip gruen">nicht mittellos – Betreute/r zahlt</span>') },
        { titel: 'Bemerkung', wert: (s) => anzeige(s.bemerkung) },
      ], status, { leer: 'Noch nicht erfasst – ohne diese Angabe ist keine VBVG-Abrechnung möglich.', zeilenAttr: (s) => `data-status="${s.id}" data-link` })}
    </section>` : ''}`;

  aktionen(z, {
    verfahrenNeu: async () => {
      const r = await formularDialog('Betreuungsdaten erfassen', verfahrenFelder(), { aufgabenkreise: [] }, { breit: true });
      if (!r) return;
      const id = db.einfuegen('verfahren', { ...r, klient_id: k.id, aufgabenkreise: JSON.stringify(r.aufgabenkreise) });
      if (r.ueberpruefung_bis) wvAnlegenFuerUeberpruefung(k, r.ueberpruefung_bis);
      toast('Gespeichert');
      if (!db.wert('SELECT gericht_id FROM verfahren WHERE id = ?', [id])) {
        const g = await adresseWaehlen({ titel: 'Zuständiges Betreuungsgericht wählen', kategorie: 'Gericht' });
        if (g) db.aendern('verfahren', id, { gericht_id: g });
      }
      neuLaden();
    },
    verfahren: async (d) => {
      const v = db.holen('verfahren', d.id);
      const r = await formularDialog('Betreuungsdaten bearbeiten', verfahrenFelder(), v, { breit: true, loeschen: true });
      if (!r) return;
      if (r === '__loeschen') { db.loeschen('verfahren', d.id); neuLaden(); return; }
      db.aendern('verfahren', d.id, { ...r, aufgabenkreise: JSON.stringify(r.aufgabenkreise) });
      if (r.ueberpruefung_bis && r.ueberpruefung_bis !== v.ueberpruefung_bis) wvAnlegenFuerUeberpruefung(k, r.ueberpruefung_bis);
      if (r.ende && !v.ende && k.status === 'aktiv' && await bestaetigen('Die Betreuung ist beendet. Soll der Status der Akte auf „Beendet“ gesetzt werden?')) db.aendern('klienten', k.id, { status: 'beendet' });
      toast('Gespeichert');
      neuLaden();
    },
    gericht: async (d) => { const g = await adresseWaehlen({ titel: 'Betreuungsgericht wählen', kategorie: 'Gericht' }); if (g) { db.aendern('verfahren', d.id, { gericht_id: g }); neuLaden(); } },
    rechtspfleger: async (d) => { const g = await adresseWaehlen({ titel: 'Rechtspfleger/in wählen', kategorie: 'Gericht' }); if (g) { db.aendern('verfahren', d.id, { rechtspfleger_id: g }); neuLaden(); } },
    statusNeu: () => statusBearbeiten(k, {}),
  });
  z.addEventListener('click', (e) => { const tr = e.target.closest('tr[data-status]'); if (tr) statusBearbeiten(k, db.holen('verguetungsstatus', tr.dataset.status)); });
}

function wvAnlegenFuerUeberpruefung(k, datum) {
  const vorlauf = new Date(Date.parse(datum) - 120 * 86400000).toISOString().slice(0, 10);
  const schon = db.wert("SELECT 1 FROM wiedervorlagen WHERE klient_id = ? AND betreff LIKE 'Überprüfungsfrist%' AND erledigt_am IS NULL AND faellig = ?", [k.id, vorlauf]);
  if (schon) return;
  db.einfuegen('wiedervorlagen', { klient_id: k.id, faellig: vorlauf < heute() ? heute() : vorlauf, betreff: `Überprüfungsfrist ${datumDE(datum)} – Bericht/Verlängerung vorbereiten`, prioritaet: 1, betreuer_id: k.betreuer_id });
  toast('Wiedervorlage 4 Monate vor der Überprüfungsfrist angelegt');
}

async function statusBearbeiten(k, s) {
  const neu = !s.id;
  const felder = [
    { name: 'ab', label: 'Gilt ab', typ: 'datum', pflicht: true },
    { name: 'stationaer', label: 'Gewöhnlicher Aufenthalt', typ: 'auswahl', pflicht: true, optionen: { 0: 'Andere Wohnform (eigene Wohnung, betreutes Wohnen …)', 1: 'Stationäre Einrichtung (Heim mit umfassender Versorgung)' } },
    { name: 'mittellos', label: 'Vermögensstatus', typ: 'auswahl', pflicht: true, optionen: { 0: 'Nicht mittellos – Vergütung aus dem Vermögen', 1: 'Mittellos (§ 1880 BGB) – Vergütung aus der Staatskasse' } },
    { name: 'bemerkung', label: 'Bemerkung', breite: 'voll' },
  ];
  const v0 = db.eins('SELECT betreuung_beginn FROM verfahren WHERE klient_id = ? ORDER BY betreuung_beginn LIMIT 1', [k.id]);
  const r = await formularDialog(neu ? 'Vergütungsstatus eintragen' : 'Vergütungsstatus bearbeiten', felder,
    { ab: neu ? (db.wert('SELECT COUNT(*) FROM verguetungsstatus WHERE klient_id = ?', [k.id]) ? heute() : v0?.betreuung_beginn || heute()) : s.ab, stationaer: String(s.stationaer ?? ''), mittellos: String(s.mittellos ?? ''), bemerkung: s.bemerkung },
    { loeschen: !neu });
  if (!r) return;
  if (r === '__loeschen') { db.loeschen('verguetungsstatus', s.id); neuLaden(); return; }
  const daten = { ab: r.ab, stationaer: Number(r.stationaer), mittellos: Number(r.mittellos), bemerkung: r.bemerkung };
  const doppelt = db.wert('SELECT id FROM verguetungsstatus WHERE klient_id = ? AND ab = ? AND id IS NOT ?', [k.id, r.ab, s.id || null]);
  if (doppelt) { toast('Für dieses Datum gibt es schon einen Eintrag – bitte den vorhandenen bearbeiten.', 'fehler'); return; }
  if (neu) db.einfuegen('verguetungsstatus', { ...daten, klient_id: k.id }); else db.aendern('verguetungsstatus', s.id, daten);
  const offen = db.wert("SELECT COUNT(*) FROM abrechnungen WHERE klient_id = ? AND art = 'vbvg' AND bis >= ?", [k.id, r.ab]);
  toast(offen ? 'Gespeichert. Achtung: Es gibt bereits Abrechnungen ab diesem Datum – bitte prüfen.' : 'Gespeichert', offen ? 'fehler' : 'ok');
  neuLaden();
}

// ---------- Beteiligte ----------
function beteiligte(z, k) {
  const liste = db.alle('SELECT b.id AS bid, b.rolle, b.aktenzeichen AS baz, b.von, b.bis, b.bemerkung AS bbem, a.* FROM beteiligte b JOIN adressen a ON a.id = b.adresse_id WHERE b.klient_id = ? ORDER BY b.bis IS NOT NULL, b.rolle, a.firma', [k.id]);
  z.innerHTML = `<section class="karte"><header><h2>Beteiligte & Kontakte</h2>${knopf('+ Beteiligten hinzufügen', 'neu', 'haupt klein')}</header>
    <p class="klein">Ärzte, Bank, Einrichtung, Sozialamt, Angehörige … – mit dem Aktenzeichen, unter dem der Klient dort geführt wird.</p>
    ${tabelle([
      { titel: 'Rolle', wert: (b) => `<span class="marke-chip">${esc(b.rolle || b.kategorie)}</span>${b.bis ? ' <span class="klein">(bis ' + datumDE(b.bis) + ')</span>' : ''}` },
      { titel: 'Name', wert: (b) => `<b>${esc(adressName(b))}</b>${b.strasse ? `<div class="klein">${esc([b.strasse, [b.plz, b.ort].filter(Boolean).join(' ')].join(', '))}</div>` : ''}` },
      { titel: 'Kontakt', wert: (b) => [b.telefon ? `<a href="tel:${esc(b.telefon)}">${esc(b.telefon)}</a>` : '', b.email ? `<a href="mailto:${esc(b.email)}">${esc(b.email)}</a>` : ''].filter(Boolean).join('<br>') || anzeige(null) },
      { titel: 'Aktenzeichen / Kd.-Nr.', wert: (b) => anzeige(b.baz) },
      { titel: '', klasse: 'rechts', wert: (b) => `<button class="knopf klein" data-aktion="adresse" data-id="${esc(b.id)}">Adresse</button> <button class="knopf klein" data-aktion="bearbeiten" data-id="${esc(b.bid)}">Bearbeiten</button>` },
    ], liste, { leer: 'Noch keine Beteiligten.' })}</section>`;
  const felder = [
    { name: 'rolle', label: 'Rolle', pflicht: true, liste: ['Hausarzt', 'Facharzt', 'Bank', 'Einrichtung', 'Pflegedienst', 'Sozialamt', 'Jobcenter', 'Krankenkasse', 'Pflegekasse', 'Rentenversicherung', 'Vermieter', 'Angehörige/r', 'Bevollmächtigte/r', 'Gläubiger', 'Versicherung', 'Rechtsanwalt'] },
    { name: 'aktenzeichen', label: 'Aktenzeichen / Kundennummer dort' },
    { name: 'von', label: 'Von', typ: 'datum' }, { name: 'bis', label: 'Bis', typ: 'datum' },
    { name: 'bemerkung', label: 'Bemerkung', breite: 'voll' },
  ];
  aktionen(z, {
    neu: async () => {
      const aid = await adresseWaehlen({ titel: 'Beteiligten wählen' });
      if (!aid) return;
      const a = db.holen('adressen', aid);
      const r = await formularDialog(`Beteiligt: ${adressName(a)}`, felder, { rolle: a.kategorie });
      if (!r) return;
      db.einfuegen('beteiligte', { ...r, klient_id: k.id, adresse_id: aid });
      toast('Hinzugefügt');
      neuLaden();
    },
    bearbeiten: async (d) => {
      const b = db.holen('beteiligte', d.id);
      const r = await formularDialog('Beteiligung bearbeiten', felder, b, { loeschen: true, speichernText: 'Speichern' });
      if (!r) return;
      if (r === '__loeschen') db.loeschen('beteiligte', d.id); else db.aendern('beteiligte', d.id, r);
      neuLaden();
    },
    adresse: async (d) => { if (await adresseBearbeiten(db.holen('adressen', d.id))) neuLaden(); },
  });
}

// ---------- Notizen ----------
function notizen(z, k) {
  const liste = db.alle('SELECT n.*, b.vorname AS bv, b.nachname AS bn FROM notizen n LEFT JOIN betreuer b ON b.id = n.betreuer_id WHERE n.klient_id = ? ORDER BY n.datum DESC, n.uhrzeit DESC, n.erstellt DESC', [k.id]);
  const minuten = liste.reduce((s, n) => s + (n.minuten || 0), 0);
  z.innerHTML = `<section class="karte"><header><h2>Aktennotizen & Kontakte</h2><div class="aktionen">${knopf('+ Notiz', 'neu', 'haupt klein')}${knopf('Drucken', 'drucken', 'klein')}</div></header>
    <div class="suche"><input type="search" id="notizsuche" placeholder="In Notizen suchen …"></div>
    <div id="notizliste"></div>
    ${minuten ? `<p class="klein">Erfasste Zeit gesamt: ${Math.floor(minuten / 60)} Std. ${minuten % 60} Min.</p>` : ''}</section>`;
  const zeichnen = (text = '') => {
    const t = text.toLowerCase();
    const gefiltert = t ? liste.filter((n) => `${n.betreff || ''} ${n.text || ''} ${n.art}`.toLowerCase().includes(t)) : liste;
    z.querySelector('#notizliste').innerHTML = tabelle([
      { titel: 'Datum', wert: (n) => `${datumDE(n.datum)}${n.uhrzeit ? `<div class="klein">${esc(n.uhrzeit)}</div>` : ''}` },
      { titel: 'Art', wert: (n) => `<span class="marke-chip">${esc(n.art)}</span>` },
      { titel: 'Inhalt', wert: (n) => `${n.betreff ? `<b>${esc(n.betreff)}</b><br>` : ''}${esc(n.text || '').replace(/\n/g, '<br>')}` },
      { titel: 'Dauer', klasse: 'rechts', wert: (n) => (n.minuten ? `${n.minuten} Min.` : anzeige(null)) },
    ], gefiltert, { leer: t ? 'Keine Treffer.' : 'Noch keine Notizen.', zeilenAttr: (n) => `data-notiz="${n.id}" data-link` });
  };
  zeichnen();
  z.querySelector('#notizsuche').addEventListener('input', (e) => zeichnen(e.target.value));
  const bearbeiten = async (n) => {
    const neu = !n.id;
    const felder = [
      { name: 'datum', label: 'Datum', typ: 'datum', pflicht: true, breite: 'drittel' },
      { name: 'uhrzeit', label: 'Uhrzeit', typ: 'zeit', breite: 'drittel' },
      { name: 'art', label: 'Art', typ: 'auswahl', pflicht: true, optionen: NOTIZ_ARTEN, breite: 'drittel' },
      { name: 'betreff', label: 'Betreff', breite: 'voll' },
      { name: 'text', label: 'Notiz', typ: 'mehrzeilig', pflicht: true, breite: 'voll', zeilen: 8 },
      { name: 'minuten', label: 'Dauer (Minuten)', typ: 'zahl', min: 0, breite: 'drittel' },
      { name: 'kilometer', label: 'Gefahrene km', typ: 'zahl', min: 0, breite: 'drittel' },
      { name: 'betreuer_id', label: 'Von', typ: 'auswahl', optionen: betreuerOptionen(), breite: 'drittel' },
    ];
    const jetzt = new Date();
    const r = await formularDialog(neu ? 'Neue Notiz' : 'Notiz bearbeiten', felder, { datum: heute(), uhrzeit: `${String(jetzt.getHours()).padStart(2, '0')}:${String(jetzt.getMinutes()).padStart(2, '0')}`, art: 'Aktennotiz', betreuer_id: k.betreuer_id, ...n }, { loeschen: !neu, breit: true });
    if (!r) return;
    if (r === '__loeschen') db.loeschen('notizen', n.id);
    else if (neu) db.einfuegen('notizen', { ...r, klient_id: k.id });
    else db.aendern('notizen', n.id, r);
    toast('Gespeichert');
    neuLaden();
  };
  z.addEventListener('click', (e) => { const tr = e.target.closest('tr[data-notiz]'); if (tr) bearbeiten(db.holen('notizen', tr.dataset.notiz)); });
  aktionen(z, {
    neu: () => bearbeiten({}),
    drucken: async () => {
      const { bericht } = await import('../druck.js');
      const html = liste.map((n) => `<h3>${esc(datumDE(n.datum))} ${esc(n.uhrzeit || '')} – ${esc(n.art)}${n.betreff ? `: ${esc(n.betreff)}` : ''}</h3><p>${esc(n.text || '').replace(/\n/g, '<br>')}</p>`).join('');
      await app.plattform.drucken(bericht(`Aktennotizen ${vollerName(k)}`, html || '<p>Keine Notizen.</p>'), 'Aktennotizen');
    },
  });
}

// ---------- Fristen ----------
function fristen(z, k) {
  const wv = db.alle('SELECT * FROM wiedervorlagen WHERE klient_id = ? ORDER BY erledigt_am IS NOT NULL, faellig', [k.id]);
  const termine = db.alle('SELECT * FROM termine WHERE klient_id = ? ORDER BY datum DESC, von', [k.id]);
  z.innerHTML = `<div class="raster">
    <section class="karte"><header><h2>Wiedervorlagen</h2>${knopf('+ Neu', 'wvNeu', 'haupt klein')}</header>
    ${tabelle([
      { titel: 'Fällig', wert: (x) => `<span class="marke-chip ${x.erledigt_am ? 'gruen' : x.faellig < heute() ? 'rot' : ''}">${datumDE(x.faellig)}</span>` },
      { titel: 'Betreff', wert: (x) => `${x.erledigt_am ? '<s>' : ''}${esc(x.betreff)}${x.erledigt_am ? '</s>' : ''}` },
    ], wv, { leer: 'Keine Wiedervorlagen.', zeilenAttr: (x) => `data-wv="${x.id}" data-link` })}</section>
    <section class="karte"><header><h2>Termine</h2>${knopf('+ Neu', 'terminNeu', 'haupt klein')}</header>
    ${tabelle([
      { titel: 'Datum', wert: (x) => `${datumDE(x.datum)}${x.von ? ` ${esc(x.von)}` : ''}` },
      { titel: 'Was', wert: (x) => esc(x.titel) },
    ], termine, { leer: 'Keine Termine.', zeilenAttr: (x) => `data-termin="${x.id}" data-link` })}</section></div>`;
  aktionen(z, {
    wvNeu: async () => { if (await wvBearbeiten({ klient_id: k.id, betreuer_id: k.betreuer_id }, { klientFest: true })) neuLaden(); },
    terminNeu: async () => { if (await terminBearbeiten({ klient_id: k.id }, { klientFest: true })) neuLaden(); },
  });
  z.addEventListener('click', async (e) => {
    const tr = e.target.closest('tr[data-wv], tr[data-termin]');
    if (!tr) return;
    if (tr.dataset.wv && await wvBearbeiten(db.holen('wiedervorlagen', tr.dataset.wv), { klientFest: true })) neuLaden();
    if (tr.dataset.termin && await terminBearbeiten(db.holen('termine', tr.dataset.termin), { klientFest: true })) neuLaden();
  });
}

// ---------- Dokumente ----------
function dokumente(z, k) {
  const liste = db.alle('SELECT * FROM dokumente WHERE klient_id = ? ORDER BY datum DESC, erstellt DESC', [k.id]);
  const groesse = (b) => (b > 1048576 ? `${(b / 1048576).toFixed(1).replace('.', ',')} MB` : `${Math.max(1, Math.round(b / 1024))} KB`);
  z.innerHTML = `<section class="karte"><header><h2>Dokumente</h2>${knopf('+ Dateien hinzufügen', 'hinzu', 'haupt klein')}</header>
    <p class="klein">Beschlüsse, Bescheide, Gutachten, Scans … Die Dateien werden im Datenordner der Scheitler Software gespeichert und sind in der Sicherung enthalten.</p>
    ${tabelle([
      { titel: 'Datum', wert: (d) => anzeige(d.datum, 'datum') },
      { titel: 'Titel', wert: (d) => `<b>${esc(d.titel)}</b><div class="klein">${esc(d.dateiname)} · ${groesse(d.groesse || 0)}</div>` },
      { titel: 'Kategorie', wert: (d) => anzeige(d.kategorie) },
      { titel: '', klasse: 'rechts', wert: (d) => `<button class="knopf klein" data-aktion="oeffnen" data-id="${d.id}">Öffnen</button> <button class="knopf klein" data-aktion="bearbeiten" data-id="${d.id}">…</button>` },
    ], liste, { leer: 'Noch keine Dokumente.' })}</section>`;
  const felder = [
    { name: 'titel', label: 'Titel', pflicht: true, breite: 'voll' },
    { name: 'datum', label: 'Datum des Dokuments', typ: 'datum' },
    { name: 'kategorie', label: 'Kategorie', liste: ['Beschluss', 'Betreuerausweis', 'Bescheid', 'Gutachten', 'Arztbrief', 'Vertrag', 'Kontoauszug', 'Schriftverkehr', 'Sonstiges'] },
  ];
  aktionen(z, {
    hinzu: async () => {
      const dateien = await app.plattform.dateienWaehlen({ mehrere: true });
      for (const f of dateien) {
        if (f.bytes.length > 200 * 1048576) { toast(`${f.name} ist größer als 200 MB und wurde nicht übernommen.`, 'fehler'); continue; }
        const id = neueId();
        const sicher = f.name.replace(/[^\wäöüÄÖÜß.\- ]+/g, '_');
        const pfad = `${k.id}/${id}-${sicher}`;
        await app.plattform.dokumentSpeichern(pfad, f.bytes);
        db.einfuegen('dokumente', { id, klient_id: k.id, titel: f.name.replace(/\.[^.]+$/, ''), dateiname: f.name, mime: f.mime, groesse: f.bytes.length, pfad, datum: heute() });
      }
      if (dateien.length) { toast(`${dateien.length} ${dateien.length === 1 ? 'Datei' : 'Dateien'} hinzugefügt`); neuLaden(); }
    },
    oeffnen: async (d) => { const doc = db.holen('dokumente', d.id); await app.plattform.dokumentOeffnen(doc.pfad); },
    bearbeiten: async (d) => {
      const doc = db.holen('dokumente', d.id);
      const r = await formularDialog('Dokument', felder, doc, { loeschen: true });
      if (!r) return;
      if (r === '__loeschen') { await app.plattform.dokumentLoeschen(doc.pfad); db.loeschen('dokumente', d.id); } else db.aendern('dokumente', d.id, r);
      neuLaden();
    },
  });
}

// ---------- Altdaten ----------
function altdaten(z, k) {
  const liste = db.alle('SELECT * FROM altdaten WHERE klient_id = ? ORDER BY tabelle, id', [k.id]);
  const namen = { klient: 'Stammdaten', klient_x: 'Betreuungsdaten', klient_y: 'Weitere Falldaten', klient_c: 'Beziehungen', klient_d: 'Notizen', klient_n: 'Protokoll', vorlage: 'Wiedervorlagen', termine: 'Termine', konten: 'Konten', vermverz: 'Vermögensverzeichnis', klient_h: 'Einnahmen/Ausgaben', klient_l: 'Leistungen', rechnung: 'Rechnungen', klient_f: 'Fallsteuerung', klient_z: 'Zahlungen' };
  z.innerHTML = `<section class="karte"><header><h2>Originaldaten aus „BdB at work“</h2></header>
    <p class="klein">Hier stehen alle Datensätze dieses Klienten genau so, wie sie im alten Programm gespeichert waren – auch Felder, für die es in der Scheitler Software kein eigenes Feld gibt. Nichts geht verloren.</p>
    ${tabelle([
      { titel: 'Bereich', wert: (a) => esc(namen[a.tabelle] || a.tabelle.toUpperCase()) },
      { titel: 'Inhalt', wert: (a) => { const d = JSON.parse(a.daten); const t = Object.entries(d).filter(([kk, v]) => v !== null && v !== '' && v !== false && v !== 0 && !['allowmod', 'lastsync', 'moduser', 'moddate'].includes(kk)); return `<span class="klein">${t.slice(0, 8).map(([kk, v]) => `<b>${esc(kk)}</b>: ${esc(String(v).slice(0, 60))}`).join(' · ')}${t.length > 8 ? ` · … (+${t.length - 8})` : ''}</span>`; } },
      { titel: '', klasse: 'rechts', wert: (a) => `<button class="knopf klein" data-aktion="zeigen" data-id="${a.id}">Alle Felder</button>` },
    ], liste)}</section>`;
  aktionen(z, {
    zeigen: async (d) => {
      const a = db.eins('SELECT * FROM altdaten WHERE id = ?', [Number(d.id)]);
      const daten = Object.entries(JSON.parse(a.daten)).filter(([, v]) => v !== null && v !== '');
      await dialog({ titel: `Altdaten: ${namen[a.tabelle] || a.tabelle}`, breit: true, inhalt: `<dl class="kv">${daten.map(([kk, v]) => `<dt>${esc(kk)}</dt><dd>${esc(String(v)).replace(/\n/g, '<br>')}</dd>`).join('')}</dl>`, knoepfe: [{ text: 'Schließen', wert: 'ok', art: 'haupt' }] });
    },
  });
}
