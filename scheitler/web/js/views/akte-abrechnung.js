// Akte › Abrechnung

import * as db from '../db.js';
import { tabelle, aktionen, formularDialog, knopf, anzeige, toast, dialog, bestaetigen } from '../ui.js';
import { esc, euro, datumDE, heute, plusTage, vollerName } from '../util.js';
import { quartale, erloeschensDatum, STUNDENSAETZE, stundenAbrechnung, vpPauschale, verfahrensbeistand, ehrenamtJahr, EHRENAMT_PAUSCHALE_CENT, NEUES_RECHT_AB } from '../vbvg.js';
import { vbvgBerechnen, aktuellesVerfahren, ueberschneidung, abrechnungSpeichern, abrechnungStatus, ABRECHNUNGSARTEN, statusVon, abrechenbarAb } from '../abrechnen.js';
import { neuLaden, gehe, app } from '../main.js';
import { betreuerOptionen } from './fristen.js';

export async function anzeigen(z, k) {
  const v = aktuellesVerfahren(k.id);
  const alle = db.alle('SELECT * FROM abrechnungen WHERE klient_id = ? ORDER BY datum DESC, nummer DESC', [k.id]);
  const leistungen = db.alle('SELECT * FROM leistungen WHERE klient_id = ? ORDER BY datum DESC', [k.id]);
  const offeneLeistungen = leistungen.filter((l) => !l.abrechnung_id);
  const vbvg = ['betreuung', 'verhinderung'].includes(k.fallart);
  const stunden = ['vormundschaft', 'ergaenzung', 'verfahrenspflegschaft', 'nachlasspflegschaft'].includes(k.fallart);
  let quartalHtml = '';

  if (vbvg) {
    const fehlt = [];
    if (!v?.betreuung_beginn) fehlt.push('Beginn der Betreuung (Reiter „Betreuung“)');
    if (!statusVon(k.id).length) fehlt.push('Vergütungsstatus: Wohnform und Vermögen (Reiter „Betreuung“)');
    if (!k.betreuer_id || !db.wert('SELECT COUNT(*) FROM betreuer_stufe WHERE betreuer_id = ?', [k.betreuer_id])) fehlt.push('Vergütungsstufe des Betreuers (Einstellungen › Betreuer)');
    if (fehlt.length) {
      quartalHtml = `<div class="box warn"><b>Für die VBVG-Abrechnung fehlt noch:</b><ul>${fehlt.map((f) => `<li>${esc(f)}</li>`).join('')}</ul></div>`;
    } else {
      const ende = v.ende || k.sterbedatum || null;
      const liste = quartale(v.betreuung_beginn, plusTage(heute(), 92), ende)
        .map((q) => ({ ...q, altVon: q.von, von: abrechenbarAb(v.betreuung_beginn, q.von) }))
        .filter((q) => q.von <= q.bis).reverse();
      quartalHtml = tabelle([
        { titel: 'Quartal', wert: (q) => `${q.nr}. <span class="klein">(Monate ${q.monate.join(', ')})</span>` },
        { titel: 'Zeitraum', wert: (q) => `${datumDE(q.von)} – ${datumDE(q.bis)}${q.altVon !== q.von ? `<div class="klein">Monate ab ${datumDE(q.altVon)} nach altem Recht (§ 19 VBVG) separat</div>` : ''}` },
        { titel: 'Status', wert: (q) => {
          const a = ueberschneidung(k.id, q.von, q.bis);
          if (a.length) return a.map((x) => `<a class="marke-chip ${abrechnungStatus(x).farbe}" href="#/abrechnung/${x.id}">${esc(x.nummer)} · ${abrechnungStatus(x).text}</a>`).join(' ');
          const fertig = q.abgeschlossen || (ende && q.bis === ende && ende <= heute());
          if (!fertig) return `<span class="marke-chip">läuft bis ${datumDE(q.bis)}</span>`;
          const tage = Math.round((Date.parse(erloeschensDatum(q.bis)) - Date.now()) / 86400000);
          return `<span class="marke-chip ${tage < 0 ? 'rot' : tage < 60 ? 'gelb' : 'blau'}">${tage < 0 ? 'verfallen' : 'abrechenbar'} · Frist ${datumDE(erloeschensDatum(q.bis))}</span>`;
        } },
        { titel: '', klasse: 'rechts', wert: (q) => (ueberschneidung(k.id, q.von, q.bis).length ? '' : `<button class="knopf klein ${q.abgeschlossen ? 'haupt' : ''}" data-aktion="vbvg" data-von="${q.von}" data-bis="${q.bis}">${q.abgeschlossen ? 'Abrechnen' : 'Vorschau'}</button>`) },
      ], liste, { leer: 'Noch keine Quartale ab 2026.' });
    }
  }

  z.innerHTML = `
    ${vbvg ? `<section class="karte"><header><h2>Fallpauschalen nach VBVG</h2>${knopf('Freier Zeitraum', 'vbvgFrei', 'klein')}</header>
      <p class="klein">Abrechnung jeweils nach drei Betreuungsmonaten (§ 14 VBVG). Der Anspruch erlischt 15 Monate nach seiner Entstehung (§ 15 Abs. 3 VBVG).</p>${quartalHtml}</section>` : ''}
    <section class="karte"><header><h2>Weitere Abrechnungen</h2></header><div class="aktionen">
      ${stunden || !vbvg ? knopf('Stundenabrechnung aus erfassten Zeiten', 'stunden', stunden ? 'haupt' : '') : ''}
      ${k.fallart === 'verfahrenspflegschaft' ? knopf('Verfahrenspflegschaft pauschal', 'vp') : ''}
      ${k.fallart === 'verfahrensbeistand' ? knopf('Verfahrensbeistand § 158c FamFG', 'vb', 'haupt') : ''}
      ${k.fallart === 'ehrenamt' ? knopf('Aufwandspauschale § 1878 BGB', 'ehrenamt', 'haupt') : ''}
      ${knopf('Freie Rechnung', 'frei')}</div></section>
    ${stunden || offeneLeistungen.length || !vbvg ? `<section class="karte"><header><h2>Erfasste Zeiten & Auslagen</h2>${knopf('+ Zeit erfassen', 'leistungNeu', 'klein haupt')}</header>
      ${tabelle([
        { titel: 'Datum', wert: (l) => datumDE(l.datum) },
        { titel: 'Tätigkeit', wert: (l) => `${esc(l.taetigkeit)}${l.sonderzeit ? ' <span class="marke-chip gelb">außerhalb Geschäftszeit</span>' : ''}` },
        { titel: 'Zeit', klasse: 'rechts', wert: (l) => (l.minuten ? `${l.minuten} Min.` : anzeige(null)) },
        { titel: 'km', klasse: 'rechts', wert: (l) => (l.kilometer ? String(l.kilometer).replace('.', ',') : anzeige(null)) },
        { titel: 'Auslagen', klasse: 'rechts', wert: (l) => (l.auslagen_cent ? euro(l.auslagen_cent) : anzeige(null)) },
        { titel: 'Abgerechnet', wert: (l) => (l.abrechnung_id ? `<a href="#/abrechnung/${l.abrechnung_id}" class="marke-chip gruen">ja</a>` : '<span class="marke-chip">offen</span>') },
      ], leistungen, { leer: 'Noch keine Zeiten erfasst.', zeilenAttr: (l) => `data-leistung="${l.id}" data-link` })}</section>` : ''}
    <section class="karte"><header><h2>Alle Abrechnungen dieser Akte</h2></header>
      ${tabelle([
        { titel: 'Nr.', wert: (a) => `<a href="#/abrechnung/${a.id}"><b>${esc(a.nummer)}</b></a>` },
        { titel: 'Art', wert: (a) => esc(ABRECHNUNGSARTEN[a.art] || a.art) },
        { titel: 'Zeitraum', wert: (a) => (a.von ? `${datumDE(a.von)} – ${datumDE(a.bis)}` : anzeige(null)) },
        { titel: 'Betrag', klasse: 'rechts', wert: (a) => euro(a.brutto_cent) },
        { titel: 'Status', wert: (a) => { const s = abrechnungStatus(a); return `<span class="marke-chip ${s.farbe}">${s.text}</span>`; } },
      ], alle, { leer: 'Noch keine Abrechnungen.', zeilenAttr: (a) => `data-link="#/abrechnung/${a.id}"` })}
    </section>`;

  aktionen(z, {
    vbvg: (d) => vbvgDialog(k, d.von, d.bis),
    vbvgFrei: async () => {
      const r = await formularDialog('VBVG – freier Zeitraum', [
        { typ: 'hinweis', text: 'Zum Beispiel bei Ende der Betreuung, Betreuerwechsel oder für einen Restzeitraum.' },
        { name: 'von', label: 'Von', typ: 'datum', pflicht: true }, { name: 'bis', label: 'Bis', typ: 'datum', pflicht: true, pruefen: (b, w) => (b < w.von ? '„Bis“ liegt vor „Von“' : null) },
      ], { von: v?.betreuung_beginn ? plusTage(v.betreuung_beginn, 1) : heute(), bis: v?.ende || heute() }, { speichernText: 'Berechnen' });
      if (r) vbvgDialog(k, r.von, r.bis);
    },
    stunden: () => stundenDialog(k, offeneLeistungen),
    vp: () => vpDialog(k),
    vb: () => vbDialog(k),
    ehrenamt: () => ehrenamtDialog(k, v),
    frei: () => freiDialog(k),
    leistungNeu: () => leistungBearbeiten(k, {}),
  });
  z.addEventListener('click', (e) => {
    if (e.target.closest('a, button')) return;
    const tr = e.target.closest('tr[data-leistung], tr[data-link^="#/abrechnung"]');
    if (!tr) return;
    if (tr.dataset.leistung) leistungBearbeiten(k, db.holen('leistungen', tr.dataset.leistung));
    else location.hash = tr.dataset.link.slice(1);
  });
}

function empfaengerOptionen(k) {
  const v = aktuellesVerfahren(k.id);
  const opts = [];
  if (v?.gericht_id) { const g = db.holen('adressen', v.gericht_id); opts.push({ wert: g.id, text: `${g.firma || vollerName(g)} (Gericht)` }); }
  for (const b of db.alle('SELECT a.* FROM beteiligte b JOIN adressen a ON a.id = b.adresse_id WHERE b.klient_id = ?', [k.id])) if (!opts.some((o) => o.wert === b.id)) opts.push({ wert: b.id, text: b.firma || vollerName(b) });
  return opts;
}

async function nachSpeichern(id) {
  toast('Abrechnung gespeichert');
  if (await bestaetigen('Abrechnung jetzt drucken bzw. als PDF speichern?', { ja: 'Drucken / PDF', nein: 'Später' })) {
    const { abrechnungDokument } = await import('../druck.js');
    const a = db.holen('abrechnungen', id);
    await app.plattform.pdfSpeichern(abrechnungDokument(id), `${a.nummer}.pdf`);
  }
  gehe(`/abrechnung/${id}`);
}

async function vbvgDialog(k, von, bis) {
  const r = vbvgBerechnen(k.id, von, bis);
  const doppelt = ueberschneidung(k.id, von, bis);
  if (doppelt.length) r.fehler.unshift(`Der Zeitraum überschneidet sich mit ${doppelt.map((a) => a.nummer).join(', ')}.`);
  const fertig = bis <= heute();
  const v = aktuellesVerfahren(k.id);
  const inhalt = `
    ${r.fehler.length ? `<div class="box fehler"><b>So kann nicht abgerechnet werden:</b><ul>${r.fehler.map((f) => `<li>${esc(f)}</li>`).join('')}</ul></div>` : ''}
    ${r.hinweise.length ? `<div class="box info"><ul>${r.hinweise.map((f) => `<li>${esc(f)}</li>`).join('')}</ul></div>` : ''}
    ${!fertig ? '<div class="box warn">Der Zeitraum ist noch nicht abgelaufen – das ist eine Vorschau. Abrechnen ist erst nach Ablauf möglich (§ 14 Abs. 1 VBVG).</div>' : ''}
    ${tabelle([
      { titel: 'Monat', wert: (p) => `${p.monatNr}.<div class="klein">${datumDE(p.von)} – ${datumDE(p.bis)}</div>` },
      { titel: 'Nr.', wert: (p) => esc(p.nr) },
      { titel: 'Grundlage', wert: (p) => `${p.mittellos ? 'mittellos' : 'nicht mittellos'}, ${p.stationaer ? 'stationär' : 'andere Wohnform'}, Stufe ${p.stufe}` },
      { titel: 'Berechnung', wert: (p) => `${euro(p.monatsCent)} · ${esc(p.anteil)}` },
      { titel: 'Betrag', klasse: 'rechts', wert: (p) => euro(p.betragCent) },
    ], r.positionen, { leer: 'Keine abrechenbaren Monate.' })}
    <div class="summenzeile"><span>Summe:</span><b>${euro(r.summeCent)}</b></div>
    ${r.zahler ? `<p class="klein">Zahlung ${r.zahler === 'staatskasse' ? 'aus der Staatskasse' : r.zahler === 'betreuter' ? 'aus dem Vermögen der betreuten Person' : 'teils Staatskasse, teils Betreute/r'} · Frist zur Geltendmachung bis ${datumDE(r.erloeschenAm)}</p>` : ''}
    <div class="formular" style="margin-top:12px">
      <div class="feld"><label class="label" for="vb_emp">Antrag an</label><select id="vb_emp">${empfaengerOptionen(k).map((o) => `<option value="${esc(o.wert)}">${esc(o.text)}</option>`).join('') || '<option value="">– zuerst Gericht in der Akte wählen –</option>'}</select></div>
      <div class="feld"><label class="label" for="vb_datum">Datum</label><input id="vb_datum" type="date" value="${heute()}"></div>
      <div class="feld voll"><label class="label" for="vb_bem">Bemerkung im Antrag (optional)</label><textarea id="vb_bem" rows="2"></textarea></div>
    </div>`;
  const kannSpeichern = !r.fehler.length && r.positionen.length && fertig && v?.gericht_id;
  let eingaben = null;
  const { wert } = await dialog({
    titel: `VBVG-Abrechnung ${datumDE(von)} – ${datumDE(bis)}`, breit: true, inhalt,
    knoepfe: [{ text: 'Schließen', wert: '__abbruch' }, ...(kannSpeichern ? [{ text: 'Abrechnung erstellen', wert: 'ok', art: 'haupt', pruefen: (box) => { eingaben = { emp: box.querySelector('#vb_emp').value, datum: box.querySelector('#vb_datum').value || heute(), bem: box.querySelector('#vb_bem').value.trim() }; return true; } }] : [])],
  });
  if (!kannSpeichern && fertig && !r.fehler.length && r.positionen.length && !v?.gericht_id) toast('Bitte zuerst im Reiter „Betreuung“ das Gericht wählen.', 'fehler');
  if (wert !== 'ok') return;
  const id = abrechnungSpeichern({
    klient_id: k.id, art: 'vbvg', von, bis, zahler: r.zahler, empfaenger_id: eingaben.emp || null, positionen: r.positionen,
    netto_cent: r.summeCent, ust_cent: 0, brutto_cent: r.summeCent, datum: eingaben.datum, bemerkung: eingaben.bem || null,
  });
  await nachSpeichern(id);
}

async function leistungBearbeiten(k, l) {
  const neu = !l.id;
  if (l.abrechnung_id) { toast('Diese Zeit ist bereits abgerechnet und kann nicht mehr geändert werden.', 'fehler'); return; }
  const r = await formularDialog(neu ? 'Zeit / Auslage erfassen' : 'Eintrag bearbeiten', [
    { name: 'datum', label: 'Datum', typ: 'datum', pflicht: true, breite: 'drittel' },
    { name: 'minuten', label: 'Dauer (Minuten)', typ: 'zahl', min: 0, breite: 'drittel' },
    { name: 'kilometer', label: 'Gefahrene km', typ: 'zahl', min: 0, breite: 'drittel' },
    { name: 'taetigkeit', label: 'Tätigkeit', pflicht: true, breite: 'voll', liste: ['Telefonat', 'Persönliches Gespräch', 'Hausbesuch', 'Schriftverkehr', 'Aktenstudium', 'Termin bei Gericht', 'Termin bei Behörde', 'Fahrtzeit'] },
    { name: 'auslagen_cent', label: 'Auslagen (Porto, Kopien …)', typ: 'geld' },
    { name: 'sonderzeit', label: 'Zuschlag', typ: 'ja', text: 'Außerhalb der Geschäftszeiten (§ 16 VBVG, nur Verfahrenspfleger)' },
    { name: 'betreuer_id', label: 'Erbracht von', typ: 'auswahl', optionen: betreuerOptionen() },
  ], { datum: heute(), betreuer_id: k.betreuer_id, ...l }, { loeschen: !neu, breit: true });
  if (!r) return;
  if (r === '__loeschen') db.loeschen('leistungen', l.id);
  else {
    const daten = { ...r, minuten: Math.round(r.minuten || 0), kilometer: r.kilometer || 0, auslagen_cent: r.auslagen_cent || 0 };
    if (!daten.minuten && !daten.kilometer && !daten.auslagen_cent) { toast('Bitte Dauer, Kilometer oder Auslagen angeben.', 'fehler'); return; }
    if (neu) db.einfuegen('leistungen', { ...daten, klient_id: k.id }); else db.aendern('leistungen', l.id, daten);
  }
  neuLaden();
}

async function stundenDialog(k, offen) {
  if (!offen.length) { toast('Es gibt keine offenen erfassten Zeiten. Bitte zuerst Zeiten erfassen.', 'fehler'); return; }
  const b = k.betreuer_id ? db.holen('betreuer', k.betreuer_id) : null;
  const ustStandard = db.einstellung('ust_stundensatz', '0');
  const r = await formularDialog('Stundenabrechnung', [
    { typ: 'hinweis', html: `<p>${offen.length} offene Einträge vom ${datumDE(offen[offen.length - 1].datum)} bis ${datumDE(offen[0].datum)} werden abgerechnet.</p>` },
    { name: 'satz', label: 'Stundensatz', typ: 'auswahl', pflicht: true, breite: 'voll', optionen: Object.fromEntries(Object.entries(STUNDENSAETZE).map(([key, s]) => [key, `${euro(s.cent)} – ${s.text}`])) },
    { name: 'ust', label: 'Umsatzsteuer %', typ: 'zahl', min: 0, max: 19, hilfe: '0 bei Steuerbefreiung oder Kleinunternehmerregelung' },
    { name: 'empfaenger_id', label: 'An', typ: 'auswahl', optionen: empfaengerOptionen(k) },
    { name: 'zahler', label: 'Zahlung', typ: 'auswahl', pflicht: true, optionen: { staatskasse: 'Staatskasse', betreuter: 'Vermögen der betreuten Person' } },
  ], { satz: b?.qualifikation || 'hochschule', ust: Number(ustStandard), zahler: k.fallart === 'verfahrenspflegschaft' ? 'staatskasse' : 'betreuter' }, { speichernText: 'Berechnen', breit: true });
  if (!r) return;
  const minuten = offen.reduce((s, l) => s + l.minuten, 0);
  const sonder = offen.filter((l) => l.sonderzeit).reduce((s, l) => s + l.minuten, 0);
  const km = offen.reduce((s, l) => s + (l.kilometer || 0), 0);
  const auslagen = offen.reduce((s, l) => s + (l.auslagen_cent || 0), 0);
  const e = stundenAbrechnung({ minuten, satz: r.satz, ustProzent: r.ust || 0, kilometer: km, auslagenCent: auslagen, sonderzeitMinuten: k.fallart === 'verfahrenspflegschaft' ? sonder : 0 });
  const positionen = [
    { text: `Zeitaufwand ${Math.floor(minuten / 60)} Std. ${minuten % 60} Min. × ${euro(e.stdSatz)}`, cent: e.verguetung },
    ...(e.zuschlag ? [{ text: `Zuschlag 25 % für ${sonder} Min. außerhalb der Geschäftszeiten (§ 16 VBVG)`, cent: e.zuschlag }] : []),
    ...(e.fahrt ? [{ text: `Fahrtkosten ${String(km).replace('.', ',')} km × 0,42 € (§ 5 JVEG)`, cent: e.fahrt }] : []),
    ...(e.auslagen ? [{ text: 'Auslagen', cent: e.auslagen }] : []),
  ];
  const von = offen[offen.length - 1].datum;
  const bis = offen[0].datum;
  const ok = await dialog({
    titel: 'Stundenabrechnung prüfen', breit: true,
    inhalt: tabelle([{ titel: 'Position', wert: (p) => esc(p.text) }, { titel: 'Betrag', klasse: 'rechts', wert: (p) => euro(p.cent) }], positionen)
      + `<div class="summenzeile"><span>Netto ${euro(e.netto)}${e.ust ? ` + USt ${euro(e.ust)}` : ''} =</span><b>${euro(e.brutto)}</b></div>
      <h3 style="margin-top:14px">Einzelnachweis</h3>${tabelle([{ titel: 'Datum', wert: (l) => datumDE(l.datum) }, { titel: 'Tätigkeit', wert: (l) => esc(l.taetigkeit) }, { titel: 'Min.', klasse: 'rechts', wert: (l) => String(l.minuten) }], offen)}`,
    knoepfe: [{ text: 'Abbrechen', wert: '__abbruch' }, { text: 'Abrechnung erstellen', wert: 'ok', art: 'haupt' }],
  });
  if (ok.wert !== 'ok') return;
  const nachweis = offen.slice().reverse().map((l) => ({ text: `${datumDE(l.datum)} – ${l.taetigkeit}${l.minuten ? ` (${l.minuten} Min.)` : ''}${l.kilometer ? `, ${l.kilometer} km` : ''}`, cent: 0, nachweis: true }));
  const id = abrechnungSpeichern({
    klient_id: k.id, art: 'stunden', von, bis, zahler: r.zahler, empfaenger_id: r.empfaenger_id, positionen: [...positionen, ...nachweis],
    netto_cent: e.netto, ust_cent: e.ust, brutto_cent: e.brutto, leistungIds: offen.map((l) => l.id),
  });
  await nachSpeichern(id);
}

async function vpDialog(k) {
  const r = await formularDialog('Verfahrenspflegschaft – Pauschale (§ 277 Abs. 3 FamFG)', [
    { typ: 'hinweis', text: 'Nur wenn das Gericht eine Pauschale bewilligt hat: veranschlagte Stunden × Stundensatz + 4 € je Stunde.' },
    { name: 'stunden', label: 'Veranschlagte Stunden laut Beschluss', typ: 'zahl', pflicht: true, min: 0.25, schritt: 0.25 },
    { name: 'satz', label: 'Stundensatz', typ: 'auswahl', pflicht: true, optionen: Object.fromEntries(Object.entries(STUNDENSAETZE).map(([key, s]) => [key, `${euro(s.cent)} – ${s.text}`])), breite: 'voll' },
    { name: 'von', label: 'Bestellt am', typ: 'datum', pflicht: true }, { name: 'bis', label: 'Beendet am', typ: 'datum', pflicht: true },
    { name: 'empfaenger_id', label: 'An', typ: 'auswahl', optionen: empfaengerOptionen(k) },
  ], { satz: 'hochschule', bis: heute() }, { breit: true, speichernText: 'Erstellen' });
  if (!r) return;
  const e = vpPauschale({ stunden: r.stunden, satz: r.satz });
  const id = abrechnungSpeichern({
    klient_id: k.id, art: 'vp_pauschal', von: r.von, bis: r.bis, zahler: 'staatskasse', empfaenger_id: r.empfaenger_id,
    positionen: [{ text: `${String(r.stunden).replace('.', ',')} Std. × ${euro(e.stdSatz)}`, cent: e.verguetung }, { text: `Aufwandspauschale ${String(r.stunden).replace('.', ',')} Std. × 4,00 €`, cent: e.aufwand }],
    netto_cent: e.brutto, ust_cent: 0, brutto_cent: e.brutto,
  });
  await nachSpeichern(id);
}

async function vbDialog(k) {
  const r = await formularDialog('Verfahrensbeistand (§ 158c FamFG)', [
    { name: 'kinder', label: 'Anzahl Kinder im selben Haushalt in diesem Verfahren', typ: 'zahl', pflicht: true, min: 1, schritt: 1 },
    { name: 'rechtszug', label: 'Rechtszug', typ: 'auswahl', pflicht: true, optionen: ['1. Instanz', 'Beschwerdeinstanz', 'Rechtsbeschwerde'] },
    { name: 'von', label: 'Bestellt am', typ: 'datum', pflicht: true }, { name: 'bis', label: 'Abgeschlossen am', typ: 'datum' },
    { name: 'empfaenger_id', label: 'An', typ: 'auswahl', optionen: empfaengerOptionen(k) },
  ], { kinder: 1, rechtszug: '1. Instanz' }, { breit: true, speichernText: 'Erstellen' });
  if (!r) return;
  const e = verfahrensbeistand({ kinder: r.kinder });
  const id = abrechnungSpeichern({
    klient_id: k.id, art: 'verfahrensbeistand', von: r.von, bis: r.bis || heute(), zahler: 'staatskasse', empfaenger_id: r.empfaenger_id,
    positionen: e.positionen.map((p) => ({ ...p, text: `${p.text} – ${r.rechtszug}` })), netto_cent: e.brutto, ust_cent: 0, brutto_cent: e.brutto,
  });
  await nachSpeichern(id);
}

async function ehrenamtDialog(k, v) {
  const beginn = v?.bestellt_am || v?.betreuung_beginn;
  if (!beginn) { toast('Bitte zuerst im Reiter „Betreuung“ den Beginn eintragen.', 'fehler'); return; }
  const jahre = [];
  for (let n = 1; n < 60; n++) { const j = ehrenamtJahr(beginn, n); if (j.von > heute()) break; jahre.push({ wert: String(n), text: `${n}. Betreuungsjahr: ${datumDE(j.von)} – ${datumDE(j.bis)}${j.bis > heute() ? ' (läuft noch)' : ''}` }); }
  const r = await formularDialog('Aufwandspauschale (§ 1878 BGB)', [
    { typ: 'hinweis', text: `Die Pauschale beträgt ${euro(EHRENAMT_PAUSCHALE_CENT)} pro Jahr (18 × 25 € nach § 22 JVEG) und wird jeweils nach Ablauf des Betreuungsjahres fällig.` },
    { name: 'jahr', label: 'Betreuungsjahr', typ: 'auswahl', pflicht: true, optionen: jahre, breite: 'voll' },
    { name: 'erhalten', label: 'Bereits erhaltener Vorschuss/Ersatz für dieses Jahr', typ: 'geld', hilfe: 'Wird abgezogen (§ 1878 Abs. 1 S. 3 BGB)' },
    { name: 'zahler', label: 'Zahlung', typ: 'auswahl', pflicht: true, optionen: { betreuter: 'Vermögen der betreuten Person', staatskasse: 'Staatskasse (mittellos)' } },
    { name: 'empfaenger_id', label: 'An', typ: 'auswahl', optionen: empfaengerOptionen(k) },
  ], { jahr: String(jahre.length), zahler: statusVon(k.id).slice(-1)[0]?.mittellos ? 'staatskasse' : 'betreuter' }, { breit: true, speichernText: 'Erstellen' });
  if (!r) return;
  const j = ehrenamtJahr(beginn, Number(r.jahr));
  if (j.bis > heute() && !(await bestaetigen('Das Betreuungsjahr ist noch nicht abgelaufen. Trotzdem erstellen?'))) return;
  if (db.wert("SELECT 1 FROM abrechnungen WHERE klient_id = ? AND art = 'ehrenamt' AND von = ?", [k.id, j.von])) { toast('Für dieses Jahr gibt es schon eine Abrechnung.', 'fehler'); return; }
  const abzug = r.erhalten || 0;
  const pos = [{ text: `Aufwandspauschale ${datumDE(j.von)} – ${datumDE(j.bis)}`, cent: j.cent }, ...(abzug ? [{ text: 'abzüglich bereits erhaltener Ersatz', cent: -abzug }] : [])];
  const summe = Math.max(0, j.cent - abzug);
  const id = abrechnungSpeichern({ klient_id: k.id, art: 'ehrenamt', von: j.von, bis: j.bis, zahler: r.zahler, empfaenger_id: r.empfaenger_id, positionen: pos, netto_cent: summe, ust_cent: 0, brutto_cent: summe });
  await nachSpeichern(id);
}

async function freiDialog(k) {
  const zeilen = 6;
  const felder = [
    { name: 'empfaenger_id', label: 'An', typ: 'auswahl', optionen: empfaengerOptionen(k), leerText: '– an den Klienten –' },
    { name: 'zahler', label: 'Zahlung durch', typ: 'auswahl', pflicht: true, optionen: { betreuter: 'Betreute Person', staatskasse: 'Staatskasse', sonstige: 'Sonstige' } },
    { name: 'von', label: 'Leistungszeitraum von', typ: 'datum', pflicht: true }, { name: 'bis', label: 'bis', typ: 'datum', pflicht: true },
    { name: 'ust', label: 'Umsatzsteuer %', typ: 'zahl', min: 0, max: 19 },
  ];
  for (let i = 1; i <= zeilen; i++) felder.push({ name: `t${i}`, label: `Position ${i}`, breite: 'zweidrittel', pflicht: i === 1 }, { name: `b${i}`, label: 'Betrag', typ: 'geld', breite: 'drittel', pflicht: i === 1 });
  felder.push({ name: 'bemerkung', label: 'Bemerkung', typ: 'mehrzeilig', breite: 'voll', zeilen: 2 });
  const r = await formularDialog('Freie Rechnung', felder, { zahler: 'betreuter', ust: Number(db.einstellung('ust_stundensatz', '0')), von: heute(), bis: heute() }, { breit: true, speichernText: 'Erstellen' });
  if (!r) return;
  const positionen = [];
  for (let i = 1; i <= zeilen; i++) {
    if (r[`t${i}`] && r[`b${i}`] !== null) positionen.push({ text: r[`t${i}`], cent: r[`b${i}`] });
    else if (r[`t${i}`] || r[`b${i}`]) { toast(`Position ${i}: Bitte Text und Betrag angeben.`, 'fehler'); return; }
  }
  const netto = positionen.reduce((s, p) => s + p.cent, 0);
  const ust = Math.round((netto * (r.ust || 0)) / 100);
  const id = abrechnungSpeichern({ klient_id: k.id, art: 'frei', von: r.von, bis: r.bis, zahler: r.zahler, empfaenger_id: r.empfaenger_id, positionen, netto_cent: netto, ust_cent: ust, brutto_cent: netto + ust, bemerkung: r.bemerkung });
  await nachSpeichern(id);
}
