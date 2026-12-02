// Abrechnung: Übersicht über alle Klienten und Detailansicht einer Abrechnung.

import * as db from '../db.js';
import { kopf, tabelle, aktionen, formularDialog, knopf, anzeige, toast, bestaetigen } from '../ui.js';
import { esc, euro, datumDE, heute, vollerName } from '../util.js';
import { offeneQuartale, abrechnungStatus, ABRECHNUNGSARTEN } from '../abrechnen.js';
import { neuLaden, gehe, app } from '../main.js';
import { adressName } from './adressen.js';

export async function anzeigen(w, { id } = {}) {
  if (id) return detail(w, id);
  const jahr = sessionStorage.getItem('abr_jahr') || heute().slice(0, 4);
  const quartale = offeneQuartale();
  const alle = db.alle(`SELECT a.*, k.vorname, k.nachname FROM abrechnungen a JOIN klienten k ON k.id = a.klient_id
    WHERE substr(a.datum,1,4) = ? ORDER BY a.datum DESC, a.nummer DESC`, [jahr]);
  const offen = db.alle('SELECT a.*, k.vorname, k.nachname FROM abrechnungen a JOIN klienten k ON k.id = a.klient_id WHERE a.bezahlt_am IS NULL ORDER BY a.datum');
  const jahre = db.alle('SELECT DISTINCT substr(datum,1,4) AS j FROM abrechnungen ORDER BY j DESC').map((x) => x.j);
  if (!jahre.includes(heute().slice(0, 4))) jahre.unshift(heute().slice(0, 4));
  const bezahltJahr = alle.filter((a) => a.bezahlt_am).reduce((s, a) => s + (a.bezahlt_cent ?? a.brutto_cent), 0);
  const name = (z) => `<a href="#/klient/${esc(z.klient_id || z.klient?.id)}/abrechnung">${esc(z.name || vollerName(z))}</a>`;
  const statusChip = (a) => { const s = abrechnungStatus(a); return `<span class="marke-chip ${s.farbe}">${s.text}</span>`; };

  w.innerHTML = `<div class="innen">
    ${kopf('Abrechnung', `${knopf('Liste drucken', 'drucken')}`)}
    <div class="kennzahlen">
      <div class="kennzahl ${quartale.some((q) => q.tageBisErloeschen <= 60) ? 'warnung' : ''}"><b>${quartale.length}</b><span>Quartale abrechenbar</span></div>
      <div class="kennzahl"><b>${euro(offen.reduce((s, a) => s + a.brutto_cent - (a.bezahlt_cent || 0), 0))}</b><span>noch nicht bezahlt</span></div>
      <div class="kennzahl"><b>${euro(alle.reduce((s, a) => s + a.brutto_cent, 0))}</b><span>abgerechnet ${esc(jahr)}</span></div>
      <div class="kennzahl"><b>${euro(bezahltJahr)}</b><span>eingegangen ${esc(jahr)}</span></div>
    </div>
    <section class="karte"><header><h2>Abrechenbare VBVG-Quartale</h2></header>
      <p class="klein">Sortiert nach Frist: Der Anspruch erlischt 15 Monate nach Ende des Quartals (§ 15 Abs. 3 VBVG).</p>
      ${tabelle([
        { titel: 'Klient', wert: name },
        { titel: 'Zeitraum', wert: (q) => `${datumDE(q.von)} – ${datumDE(q.bis)}` },
        { titel: 'Frist', wert: (q) => `<span class="marke-chip ${q.tageBisErloeschen < 0 ? 'rot' : q.tageBisErloeschen <= 60 ? 'gelb' : ''}">${datumDE(q.erloeschen)}${q.tageBisErloeschen < 0 ? ' – abgelaufen' : ` (${q.tageBisErloeschen} Tage)`}</span>` },
        { titel: '', klasse: 'rechts', wert: (q) => `<a class="knopf klein haupt" href="#/klient/${esc(q.klient.id)}/abrechnung">Abrechnen</a>` },
      ], quartale, { leer: 'Alle abgeschlossenen Quartale sind abgerechnet. 👍' })}
    </section>
    <section class="karte"><header><h2>Abrechnungen</h2>
      <select id="jahr" style="width:auto">${jahre.map((j) => `<option${j === jahr ? ' selected' : ''}>${esc(j)}</option>`).join('')}</select></header>
      ${tabelle([
        { titel: 'Nr.', wert: (a) => `<a href="#/abrechnung/${a.id}"><b>${esc(a.nummer)}</b></a>` },
        { titel: 'Datum', wert: (a) => datumDE(a.datum) },
        { titel: 'Klient', wert: name },
        { titel: 'Art', wert: (a) => `<span class="klein">${esc(ABRECHNUNGSARTEN[a.art] || a.art)}</span>` },
        { titel: 'Betrag', klasse: 'rechts', wert: (a) => euro(a.brutto_cent) },
        { titel: 'Status', wert: statusChip },
      ], alle, { leer: `Keine Abrechnungen im Jahr ${jahr}.`, zeilenAttr: (a) => `data-link="#/abrechnung/${a.id}"` })}
    </section>
  </div>`;
  w.querySelector('#jahr').addEventListener('change', (e) => { sessionStorage.setItem('abr_jahr', e.target.value); neuLaden(); });
  w.addEventListener('click', (e) => { if (e.target.closest('a, button, select')) return; const tr = e.target.closest('tr[data-link]'); if (tr) location.hash = tr.dataset.link.slice(1); });
  aktionen(w, {
    drucken: async () => {
      const { listeDokument } = await import('../druck.js');
      await app.plattform.drucken(listeDokument(`Abrechnungen ${jahr}`, ['Nr.', 'Datum', 'Klient', 'Zeitraum', 'Betrag', 'Status'],
        alle.map((a) => [a.nummer, datumDE(a.datum), vollerName(a), a.von ? `${datumDE(a.von)}–${datumDE(a.bis)}` : '', euro(a.brutto_cent), abrechnungStatus(a).text])), 'Abrechnungen');
    },
  });
}

async function detail(w, id) {
  const a = db.holen('abrechnungen', id);
  if (!a) { w.innerHTML = '<div class="innen"><div class="box fehler">Diese Abrechnung gibt es nicht.</div></div>'; return; }
  const k = db.holen('klienten', a.klient_id);
  const emp = a.empfaenger_id ? db.holen('adressen', a.empfaenger_id) : null;
  const pos = JSON.parse(a.positionen || '[]');
  const s = abrechnungStatus(a);
  w.innerHTML = `<div class="innen">
    <a class="zurueck" href="#/klient/${esc(k.id)}/abrechnung">← ${esc(vollerName(k))}</a>
    ${kopf(`${a.art === 'frei' ? 'Rechnung' : 'Abrechnung'} ${a.nummer}`, `${knopf('Drucken / PDF', 'pdf', 'haupt')}${!a.eingereicht_am ? knopf('Als eingereicht markieren', 'eingereicht') : ''}${!a.bezahlt_am ? knopf('Zahlung erfassen', 'bezahlt') : ''}${knopf('Bearbeiten', 'bearbeiten')}`, `<span class="marke-chip ${s.farbe}">${s.text}</span> · ${esc(ABRECHNUNGSARTEN[a.art] || a.art)}`)}
    <div class="raster">
      <section class="karte"><header><h2>Angaben</h2></header>
        <dl class="kv"><dt>Klient</dt><dd><a href="#/klient/${esc(k.id)}">${esc(vollerName(k))}</a></dd>
        <dt>Zeitraum</dt><dd>${a.von ? `${datumDE(a.von)} – ${datumDE(a.bis)}` : anzeige(null)}</dd>
        <dt>An</dt><dd>${anzeige(emp ? adressName(emp) : a.art === 'frei' ? vollerName(k) : null)}</dd>
        <dt>Zahlung durch</dt><dd>${anzeige({ staatskasse: 'Staatskasse', betreuter: 'Betreute Person', gemischt: 'Staatskasse und betreute Person', sonstige: 'Sonstige' }[a.zahler])}</dd>
        <dt>Erstellt am</dt><dd>${datumDE(a.datum)}</dd>
        <dt>Eingereicht am</dt><dd>${anzeige(a.eingereicht_am, 'datum')}</dd>
        <dt>Bezahlt am</dt><dd>${a.bezahlt_am ? `${datumDE(a.bezahlt_am)} – ${euro(a.bezahlt_cent ?? a.brutto_cent)}${a.bezahlt_cent !== null && a.bezahlt_cent !== a.brutto_cent ? ` <span class="marke-chip gelb">Differenz ${euro(a.brutto_cent - a.bezahlt_cent)}</span>` : ''}` : anzeige(null)}</dd>
        ${a.erloeschen_am ? `<dt>Frist zur Geltendmachung</dt><dd>${datumDE(a.erloeschen_am)}</dd>` : ''}
        <dt>Bemerkung</dt><dd>${anzeige(a.bemerkung)}</dd></dl>
      </section>
      <section class="karte"><header><h2>Positionen</h2></header>
        ${tabelle([
          { titel: 'Position', wert: (p) => esc(p.text || `Monat ${p.monatNr}: ${datumDE(p.von)} – ${datumDE(p.bis)} (Nr. ${p.nr}, ${p.anteil})`) },
          { titel: 'Betrag', klasse: 'rechts', wert: (p) => (p.nachweis ? '' : euro(p.betragCent ?? p.cent)) },
        ], pos)}
        ${a.ust_cent ? `<div class="summenzeile"><span>Netto ${euro(a.netto_cent)} + USt ${euro(a.ust_cent)}</span></div>` : ''}
        <div class="summenzeile"><span>Gesamt:</span><b>${euro(a.brutto_cent)}</b></div>
      </section>
    </div>
    <div class="aktionen" style="margin-top:8px">${knopf('Abrechnung löschen', 'loeschen', 'gefahr klein')}</div>
  </div>`;
  aktionen(w, {
    pdf: async () => { const { abrechnungDokument } = await import('../druck.js'); await app.plattform.pdfSpeichern(abrechnungDokument(id), `${a.nummer}.pdf`); },
    eingereicht: () => { db.aendern('abrechnungen', id, { eingereicht_am: heute() }); toast('Als eingereicht markiert'); neuLaden(); },
    bezahlt: async () => {
      const r = await formularDialog('Zahlungseingang', [
        { name: 'bezahlt_am', label: 'Eingegangen am', typ: 'datum', pflicht: true },
        { name: 'bezahlt_cent', label: 'Betrag', typ: 'geld', pflicht: true, hilfe: 'Bei Kürzung durch das Gericht den tatsächlich gezahlten Betrag eintragen.' },
      ], { bezahlt_am: heute(), bezahlt_cent: a.brutto_cent });
      if (!r) return;
      db.aendern('abrechnungen', id, { ...r, eingereicht_am: a.eingereicht_am || r.bezahlt_am });
      toast('Zahlung erfasst');
      neuLaden();
    },
    bearbeiten: async () => {
      const r = await formularDialog('Abrechnung bearbeiten', [
        { name: 'datum', label: 'Erstellt am', typ: 'datum', pflicht: true },
        { name: 'eingereicht_am', label: 'Eingereicht am', typ: 'datum' },
        { name: 'bezahlt_am', label: 'Bezahlt am', typ: 'datum' },
        { name: 'bezahlt_cent', label: 'Bezahlter Betrag', typ: 'geld' },
        { name: 'bemerkung', label: 'Bemerkung', typ: 'mehrzeilig', breite: 'voll' },
        { typ: 'hinweis', text: 'Beträge und Positionen lassen sich nicht ändern. Bei Fehlern die Abrechnung löschen und neu erstellen.' },
      ], a);
      if (!r) return;
      if (r.bezahlt_am && r.bezahlt_cent === null) r.bezahlt_cent = a.brutto_cent;
      db.aendern('abrechnungen', id, r);
      neuLaden();
    },
    loeschen: async () => {
      if (!(await bestaetigen(`Abrechnung ${a.nummer} löschen? Erfasste Zeiten werden wieder als „offen“ markiert. Die Nummer wird nicht erneut vergeben.`, { gefahr: true, ja: 'Löschen' }))) return;
      db.transaktion(() => { db.ausfuehren('UPDATE leistungen SET abrechnung_id = NULL WHERE abrechnung_id = ?', [id]); db.loeschen('abrechnungen', id); });
      toast('Gelöscht');
      gehe(`/klient/${k.id}/abrechnung`);
    },
  });
}
