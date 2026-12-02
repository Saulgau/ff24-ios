// Akte › Vermögen: Konten, Buchungen, Bankimport, Vermögenswerte, regelmäßige Zahlungen, Berichte.

import * as db from '../db.js';
import { tabelle, aktionen, formularDialog, knopf, anzeige, toast, dialog, bestaetigen, meldung } from '../ui.js';
import { esc, euro, datumDE, heute, ibanFormat, neueId, vollerName } from '../util.js';
import { KONTO_ARTEN, VERMOEGEN_ARTEN, BUCHUNGS_KATEGORIEN, ZAHLUNGS_ARTEN, RHYTHMUS } from '../listen.js';
import { kontenMitStand, rechnungslegung, vermoegensverzeichnis, monatsbetrag } from '../vermoegen.js';
import { dateiEinlesen, kategorieVorschlag } from '../bankimport.js';
import { neuLaden, app } from '../main.js';

const ALLE_KATEGORIEN = [...BUCHUNGS_KATEGORIEN.einnahme, ...BUCHUNGS_KATEGORIEN.ausgabe, ...BUCHUNGS_KATEGORIEN.neutral];
const betragKlasse = (c) => (c < 0 ? 'betrag-minus' : c > 0 ? 'betrag-plus' : '');

export async function anzeigen(z, k) {
  const konten = kontenMitStand(k.id);
  const offenId = sessionStorage.getItem(`konto_${k.id}`);
  const offen = konten.find((x) => x.id === offenId) || null;
  const werte = db.alle("SELECT * FROM vermoegen WHERE klient_id = ? ORDER BY abgang_am IS NOT NULL, art = 'Verbindlichkeit', art, bezeichnung", [k.id]);
  const zahlungen = db.alle('SELECT * FROM zahlungen WHERE klient_id = ? ORDER BY richtung, art', [k.id]);
  const aktiveZ = zahlungen.filter((x) => !x.bis || x.bis >= heute());
  const ein = aktiveZ.filter((x) => x.richtung === 'einnahme').reduce((s, x) => s + monatsbetrag(x), 0);
  const aus = aktiveZ.filter((x) => x.richtung === 'ausgabe').reduce((s, x) => s + monatsbetrag(x), 0);
  const summeKonten = konten.filter((x) => !x.aufgeloest_am).reduce((s, x) => s + x.stand, 0);
  const summeWerte = werte.filter((x) => !x.abgang_am && x.art !== 'Verbindlichkeit').reduce((s, x) => s + x.wert_cent, 0);
  const summeSchulden = werte.filter((x) => !x.abgang_am && x.art === 'Verbindlichkeit').reduce((s, x) => s + x.wert_cent, 0);
  const ohneKat = db.wert('SELECT COUNT(*) FROM buchungen b JOIN konten k ON k.id = b.konto_id WHERE k.klient_id = ? AND b.kategorie IS NULL', [k.id]);

  z.innerHTML = `
    <div class="kennzahlen">
      <div class="kennzahl"><b>${euro(summeKonten)}</b><span>auf Konten</span></div>
      <div class="kennzahl"><b>${euro(summeWerte)}</b><span>sonstige Werte</span></div>
      <div class="kennzahl ${summeSchulden ? 'warnung' : ''}"><b>${euro(summeSchulden)}</b><span>Verbindlichkeiten</span></div>
      <div class="kennzahl"><b>${euro(ein - aus)}</b><span>monatlich frei (${euro(ein)} − ${euro(aus)})</span></div>
    </div>
    <div class="aktionen" style="margin-bottom:16px">${knopf('Rechnungslegung', 'rechnungslegung', 'haupt')}${knopf('Vermögensverzeichnis', 'verzeichnis')}</div>
    ${ohneKat ? `<div class="box warn">${ohneKat} Buchungen haben noch keine Kategorie. Für eine saubere Rechnungslegung bitte zuordnen (Konto öffnen › „Kategorien vorschlagen“).</div>` : ''}
    <section class="karte"><header><h2>Konten & Bargeld</h2><div class="aktionen">${knopf('+ Konto', 'kontoNeu', 'klein haupt')}${konten.length ? knopf('Kontoauszug einlesen', 'importieren', 'klein') : ''}</div></header>
      ${tabelle([
        { titel: 'Konto', wert: (x) => `<b>${esc(x.bezeichnung)}</b>${x.aufgeloest_am ? ' <span class="marke-chip">aufgelöst</span>' : ''}<div class="klein">${esc(x.art)}${x.bank ? ` · ${esc(x.bank)}` : ''}${x.iban ? ` · ${esc(ibanFormat(x.iban))}` : ''}</div>` },
        { titel: 'Stand heute', klasse: 'rechts', wert: (x) => `<span class="${betragKlasse(x.stand)}">${euro(x.stand)}</span>` },
        { titel: '', klasse: 'rechts', wert: (x) => `<button class="knopf klein" data-aktion="kontoOeffnen" data-id="${x.id}">${offen?.id === x.id ? 'Schließen' : 'Buchungen'}</button> <button class="knopf klein" data-aktion="kontoBearbeiten" data-id="${x.id}">…</button>` },
      ], konten, { leer: 'Noch keine Konten. Legen Sie Girokonto, Sparbuch, Barkasse … an.' })}
    </section>
    ${offen ? kontoBereich(offen) : ''}
    <section class="karte"><header><h2>Sonstige Vermögenswerte & Schulden</h2>${knopf('+ Eintrag', 'wertNeu', 'klein haupt')}</header>
      ${tabelle([
        { titel: 'Art', wert: (x) => `<span class="marke-chip ${x.art === 'Verbindlichkeit' ? 'rot' : ''}">${esc(x.art)}</span>` },
        { titel: 'Bezeichnung', wert: (x) => `${x.abgang_am ? '<s>' : ''}<b>${esc(x.bezeichnung)}</b>${x.abgang_am ? `</s> <span class="klein">Abgang ${datumDE(x.abgang_am)}</span>` : ''}${x.notiz ? `<div class="klein">${esc(x.notiz)}</div>` : ''}` },
        { titel: 'Wert', klasse: 'rechts', wert: (x) => `${euro(x.wert_cent)}${x.bewertet_am ? `<div class="klein">Stand ${datumDE(x.bewertet_am)}</div>` : ''}` },
      ], werte, { leer: 'Keine Einträge (Immobilien, Fahrzeuge, Versicherungen, Forderungen, Schulden …).', zeilenAttr: (x) => `data-wert="${x.id}" data-link` })}
    </section>
    <section class="karte"><header><h2>Regelmäßige Einnahmen & Ausgaben</h2>${knopf('+ Eintrag', 'zahlungNeu', 'klein haupt')}</header>
      ${tabelle([
        { titel: '', wert: (x) => `<span class="marke-chip ${x.richtung === 'einnahme' ? 'gruen' : 'rot'}">${x.richtung === 'einnahme' ? 'Einnahme' : 'Ausgabe'}</span>` },
        { titel: 'Art', wert: (x) => `<b>${esc(x.art)}</b>${x.zahler_empfaenger ? `<div class="klein">${esc(x.zahler_empfaenger)}</div>` : ''}` },
        { titel: 'Betrag', klasse: 'rechts', wert: (x) => `${euro(x.betrag_cent)} <span class="klein">${esc(RHYTHMUS[x.rhythmus] || x.rhythmus)}</span>` },
        { titel: 'Zeitraum', wert: (x) => (x.von || x.bis ? `${x.von ? `ab ${datumDE(x.von)}` : ''}${x.bis ? ` bis ${datumDE(x.bis)}` : ''}` : '<span class="leer">laufend</span>') },
      ], zahlungen, { leer: 'Keine Einträge (Rente, Grundsicherung, Miete, Heimkosten …).', zeilenAttr: (x) => `data-zahlung="${x.id}" data-link` })}
    </section>`;

  aktionen(z, {
    kontoNeu: () => kontoBearbeiten(k, {}),
    kontoBearbeiten: (d) => kontoBearbeiten(k, db.holen('konten', d.id)),
    kontoOeffnen: (d) => { sessionStorage.setItem(`konto_${k.id}`, offen?.id === d.id ? '' : d.id); neuLaden(); },
    buchungNeu: (d) => buchungBearbeiten(k, db.holen('konten', d.id), {}),
    umbuchung: (d) => umbuchen(k, db.holen('konten', d.id)),
    importieren: (d) => bankImport(k, d.id ? db.holen('konten', d.id) : null),
    kategorien: (d) => kategorienVorschlagen(d.id),
    wertNeu: () => wertBearbeiten(k, {}),
    zahlungNeu: () => zahlungBearbeiten(k, {}),
    rechnungslegung: () => rechnungslegungStarten(k),
    verzeichnis: () => verzeichnisStarten(k),
    kontoDrucken: async (d) => {
      const konto = db.holen('konten', d.id);
      const { listeDokument } = await import('../druck.js');
      let stand = konto.anfangsbestand_cent;
      const zeilen = [['', 'Anfangsbestand', '', datumDE(konto.anfangsdatum), euro(stand)]];
      for (const b of db.alle('SELECT * FROM buchungen WHERE konto_id = ? ORDER BY datum, erstellt', [d.id])) { stand += b.betrag_cent; zeilen.push([datumDE(b.datum), [b.gegenpartei, b.verwendungszweck].filter(Boolean).join(' – '), b.kategorie || '', euro(b.betrag_cent), euro(stand)]); }
      await app.plattform.drucken(listeDokument(`Kontoblatt ${konto.bezeichnung} – ${vollerName(k)}`, ['Datum', 'Text', 'Kategorie', 'Betrag', 'Saldo'], zeilen), 'Kontoblatt');
    },
  });
  z.addEventListener('click', (e) => {
    if (e.target.closest('button, a')) return;
    const tr = e.target.closest('tr[data-wert], tr[data-zahlung], tr[data-buchung]');
    if (!tr) return;
    if (tr.dataset.wert) wertBearbeiten(k, db.holen('vermoegen', tr.dataset.wert));
    if (tr.dataset.zahlung) zahlungBearbeiten(k, db.holen('zahlungen', tr.dataset.zahlung));
    if (tr.dataset.buchung) { const b = db.holen('buchungen', tr.dataset.buchung); buchungBearbeiten(k, db.holen('konten', b.konto_id), b); }
  });
}

function kontoBereich(konto) {
  const buchungen = db.alle('SELECT * FROM buchungen WHERE konto_id = ? ORDER BY datum DESC, erstellt DESC LIMIT 1000', [konto.id]);
  let saldo = konto.stand;
  const mitSaldo = buchungen.map((b) => { const s = saldo; saldo -= b.betrag_cent; return { ...b, saldo: s }; });
  return `<section class="karte"><header><h2>Buchungen: ${esc(konto.bezeichnung)}</h2>
    <div class="aktionen">${knopf('+ Buchung', 'buchungNeu', 'klein haupt', `data-id="${konto.id}"`)}${knopf('Umbuchung', 'umbuchung', 'klein', `data-id="${konto.id}"`)}${knopf('Kontoauszug einlesen', 'importieren', 'klein', `data-id="${konto.id}"`)}${knopf('Kategorien vorschlagen', 'kategorien', 'klein', `data-id="${konto.id}"`)}${knopf('Drucken', 'kontoDrucken', 'klein', `data-id="${konto.id}"`)}</div></header>
    <p class="klein">Anfangsbestand am ${datumDE(konto.anfangsdatum)}: ${euro(konto.anfangsbestand_cent)}${buchungen.length >= 1000 ? ' · Es werden die neuesten 1000 Buchungen angezeigt.' : ''}</p>
    ${tabelle([
      { titel: 'Datum', wert: (b) => datumDE(b.datum) },
      { titel: 'Gegenpartei / Zweck', wert: (b) => `${b.gegenpartei ? `<b>${esc(b.gegenpartei)}</b>` : ''}${b.verwendungszweck ? `<div class="klein">${esc(b.verwendungszweck)}</div>` : ''}${!b.gegenpartei && !b.verwendungszweck ? anzeige(null) : ''}` },
      { titel: 'Kategorie', wert: (b) => (b.kategorie ? `<span class="marke-chip">${esc(b.kategorie)}</span>` : '<span class="marke-chip gelb">ohne</span>') },
      { titel: 'Betrag', klasse: 'rechts', wert: (b) => `<span class="${betragKlasse(b.betrag_cent)}">${euro(b.betrag_cent)}</span>` },
      { titel: 'Saldo', klasse: 'rechts', wert: (b) => euro(b.saldo) },
    ], mitSaldo, { leer: 'Noch keine Buchungen.', zeilenAttr: (b) => `data-buchung="${b.id}" data-link` })}
  </section>`;
}

async function kontoBearbeiten(k, konto) {
  const neu = !konto.id;
  const felder = [
    { name: 'bezeichnung', label: 'Bezeichnung', pflicht: true, platzhalter: 'z. B. Girokonto Sparkasse' },
    { name: 'art', label: 'Art', typ: 'auswahl', pflicht: true, optionen: KONTO_ARTEN },
    { name: 'bank', label: 'Bank' }, { name: 'inhaber', label: 'Kontoinhaber' },
    { name: 'iban', label: 'IBAN', typ: 'iban' }, { name: 'bic', label: 'BIC' },
    { name: 'anfangsdatum', label: 'Erfasst ab (Stichtag)', typ: 'datum', pflicht: true, hilfe: 'Meist der Tag der Bestellung' },
    { name: 'anfangsbestand_cent', label: 'Bestand an diesem Tag', typ: 'geld', pflicht: true },
    { name: 'aufgeloest_am', label: 'Aufgelöst am', typ: 'datum' },
    { name: 'notiz', label: 'Notiz', typ: 'mehrzeilig', breite: 'voll', zeilen: 2 },
  ];
  const v = db.eins('SELECT betreuung_beginn, bestellt_am FROM verfahren WHERE klient_id = ? ORDER BY betreuung_beginn DESC LIMIT 1', [k.id]);
  const r = await formularDialog(neu ? 'Neues Konto' : 'Konto bearbeiten', felder, { art: 'Girokonto', anfangsdatum: v?.bestellt_am || v?.betreuung_beginn || heute(), anfangsbestand_cent: 0, inhaber: vollerName(k), ...konto }, { loeschen: !neu, breit: true });
  if (!r) return;
  if (r === '__loeschen') {
    const n = db.wert('SELECT COUNT(*) FROM buchungen WHERE konto_id = ?', [konto.id]);
    if (n && !(await bestaetigen(`Das Konto hat ${n} Buchungen. Alles löschen? Besser: „Aufgelöst am“ eintragen.`, { ja: 'Trotzdem löschen', gefahr: true }))) return;
    db.loeschen('konten', konto.id);
  } else if (neu) {
    const id = db.einfuegen('konten', { ...r, klient_id: k.id });
    sessionStorage.setItem(`konto_${k.id}`, id);
  } else {
    const frueher = db.wert('SELECT MIN(datum) FROM buchungen WHERE konto_id = ?', [konto.id]);
    if (frueher && frueher < r.anfangsdatum) { toast(`Es gibt Buchungen vor dem Stichtag (${datumDE(frueher)}). Bitte Stichtag früher setzen.`, 'fehler'); return; }
    db.aendern('konten', konto.id, r);
  }
  toast('Gespeichert');
  neuLaden();
}

async function buchungBearbeiten(k, konto, b) {
  const neu = !b.id;
  if (b.gegenbuchung_id) {
    // Umbuchungen bestehen aus zwei verbundenen Buchungen – nur gemeinsam löschen, dann neu anlegen
    if (!(await bestaetigen('Umbuchungen können nicht einzeln geändert werden. Diese Umbuchung (beide Konten) löschen, um sie neu anzulegen?', { gefahr: true, ja: 'Umbuchung löschen' }))) return;
    db.transaktion(() => { db.loeschen('buchungen', b.gegenbuchung_id); db.loeschen('buchungen', b.id); });
    neuLaden();
    return;
  }
  const felder = [
    { name: 'datum', label: 'Datum', typ: 'datum', pflicht: true, breite: 'drittel', pruefen: (d) => (d < konto.anfangsdatum ? `Vor dem Stichtag des Kontos (${datumDE(konto.anfangsdatum)})` : null) },
    { name: 'richtung', label: 'Art', typ: 'auswahl', pflicht: true, breite: 'drittel', optionen: { ein: 'Einnahme (+)', aus: 'Ausgabe (−)' } },
    { name: 'betrag', label: 'Betrag', typ: 'geld', pflicht: true, breite: 'drittel', pruefen: (c) => (c <= 0 ? 'Bitte einen positiven Betrag eingeben (die Art bestimmt das Vorzeichen).' : null) },
    { name: 'gegenpartei', label: 'Von / an', breite: 'voll' },
    { name: 'verwendungszweck', label: 'Verwendungszweck', breite: 'voll' },
    { name: 'kategorie', label: 'Kategorie', typ: 'auswahl', pflicht: true, optionen: ALLE_KATEGORIEN.filter((x) => x !== 'Umbuchung') },
    { name: 'beleg', label: 'Beleg-Nr. / Auszug' },
  ];
  const r = await formularDialog(neu ? `Buchung: ${konto.bezeichnung}` : 'Buchung bearbeiten', felder,
    { datum: heute(), richtung: b.betrag_cent > 0 ? 'ein' : 'aus', betrag: b.betrag_cent ? Math.abs(b.betrag_cent) : null, ...b }, { loeschen: !neu, breit: true });
  if (!r) return;
  if (r === '__loeschen') { db.loeschen('buchungen', b.id); neuLaden(); return; }
  const daten = { datum: r.datum, betrag_cent: r.richtung === 'ein' ? r.betrag : -r.betrag, gegenpartei: r.gegenpartei, verwendungszweck: r.verwendungszweck, kategorie: r.kategorie, beleg: r.beleg };
  if (neu) db.einfuegen('buchungen', { ...daten, konto_id: konto.id }); else db.aendern('buchungen', b.id, daten);
  toast('Gebucht');
  neuLaden();
}

async function umbuchen(k, konto) {
  const andere = db.alle('SELECT id, bezeichnung FROM konten WHERE klient_id = ? AND id != ? AND aufgeloest_am IS NULL', [k.id, konto.id]);
  if (!andere.length) { toast('Für eine Umbuchung braucht es ein zweites Konto.', 'fehler'); return; }
  const r = await formularDialog(`Umbuchung von ${konto.bezeichnung}`, [
    { name: 'ziel', label: 'Auf Konto', typ: 'auswahl', pflicht: true, optionen: andere.map((a) => ({ wert: a.id, text: a.bezeichnung })) },
    { name: 'datum', label: 'Datum', typ: 'datum', pflicht: true },
    { name: 'betrag', label: 'Betrag', typ: 'geld', pflicht: true, pruefen: (c) => (c <= 0 ? 'Positiver Betrag' : null) },
    { name: 'zweck', label: 'Text', breite: 'voll', platzhalter: 'z. B. Barabhebung Taschengeld' },
  ], { datum: heute() });
  if (!r) return;
  const ziel = db.holen('konten', r.ziel);
  if (r.datum < konto.anfangsdatum || r.datum < ziel.anfangsdatum) { toast('Das Datum liegt vor dem Stichtag eines der Konten.', 'fehler'); return; }
  db.transaktion(() => {
    const a = neueId(); const b = neueId();
    db.einfuegen('buchungen', { id: a, konto_id: konto.id, datum: r.datum, betrag_cent: -r.betrag, gegenpartei: ziel.bezeichnung, verwendungszweck: r.zweck, kategorie: 'Umbuchung', gegenbuchung_id: b });
    db.einfuegen('buchungen', { id: b, konto_id: ziel.id, datum: r.datum, betrag_cent: r.betrag, gegenpartei: konto.bezeichnung, verwendungszweck: r.zweck, kategorie: 'Umbuchung', gegenbuchung_id: a });
  });
  toast('Umgebucht');
  neuLaden();
}

function kategorienVorschlagen(kontoId) {
  const ohne = db.alle('SELECT * FROM buchungen WHERE konto_id = ? AND kategorie IS NULL', [kontoId]);
  if (!ohne.length) { toast('Alle Buchungen haben bereits eine Kategorie.'); return; }
  db.transaktion(() => { for (const b of ohne) db.aendern('buchungen', b.id, { kategorie: kategorieVorschlag(b) }, { still: true }); });
  toast(`${ohne.length} Buchungen zugeordnet – bitte stichprobenartig prüfen.`);
  neuLaden();
}

async function bankImport(k, kontoVorgabe) {
  const [datei] = await app.plattform.dateienWaehlen({ accept: '.csv,.txt,.xml,text/csv,text/xml,application/xml' });
  if (!datei) return;
  let erg = dateiEinlesen(datei.name, datei.bytes);
  const konten = db.alle('SELECT * FROM konten WHERE klient_id = ? AND aufgeloest_am IS NULL', [k.id]);
  let konto = kontoVorgabe;
  if (erg.iban) konto = konten.find((x) => x.iban === erg.iban) || konto;

  if (erg.art === 'csv' && !erg.buchungen.length && erg.rohzeilen) {
    // Spalten selbst zuordnen
    const kopfzeilen = erg.rohzeilen;
    const opts = (kopfzeilen[0] || []).map((t, i) => ({ wert: String(i), text: `Spalte ${i + 1}: ${t}` }));
    const r = await formularDialog('Spalten zuordnen', [
      { typ: 'hinweis', html: `<p>${esc(erg.fehler[0])}</p><div class="tabelle-huelle"><table class="tabelle">${kopfzeilen.slice(0, 5).map((z) => `<tr>${z.map((c) => `<td class="klein">${esc(c)}</td>`).join('')}</tr>`).join('')}</table></div>` },
      { name: 'kopfzeile', label: 'Überschriften stehen in Zeile', typ: 'zahl', pflicht: true, min: 1 },
      { name: 'datum', label: 'Spalte Datum', typ: 'auswahl', pflicht: true, optionen: opts },
      { name: 'betrag', label: 'Spalte Betrag', typ: 'auswahl', pflicht: true, optionen: opts },
      { name: 'gegenpartei', label: 'Spalte Name', typ: 'auswahl', optionen: opts },
      { name: 'zweck', label: 'Spalte Verwendungszweck', typ: 'auswahl', optionen: opts },
    ], { kopfzeile: 1 }, { breit: true, speichernText: 'Einlesen' });
    if (!r) return;
    const n = (x) => (x === null || x === undefined || x === '' ? -1 : Number(x));
    erg = dateiEinlesen(datei.name, datei.bytes, { zuordnung: { kopfzeile: r.kopfzeile - 1, datum: n(r.datum), betrag: n(r.betrag), gegenpartei: n(r.gegenpartei), zweck: n(r.zweck), zweck2: -1, soll: -1, haben: -1, zahler: -1, empfaenger: -1 } });
  }
  if (!erg.buchungen.length) { await meldung('Kontoauszug', `<p>In der Datei wurden keine Buchungen gefunden.</p>${erg.fehler.length ? `<ul>${erg.fehler.map((f) => `<li>${esc(f)}</li>`).join('')}</ul>` : ''}`); return; }

  const vorhandeneSchluessel = (kid) => new Set(db.alle('SELECT import_schluessel FROM buchungen WHERE konto_id = ? AND import_schluessel IS NOT NULL', [kid]).map((x) => x.import_schluessel));
  const zeichneVorschau = (box) => {
    const kid = box.querySelector('#importkonto').value;
    const vorh = kid ? vorhandeneSchluessel(kid) : new Set();
    const kt = konten.find((x) => x.id === kid);
    box.querySelector('#vorschau').innerHTML = `<div class="tabelle-huelle"><table class="tabelle"><thead><tr><th><input type="checkbox" id="alle" checked></th><th>Datum</th><th>Name / Zweck</th><th>Kategorie</th><th class="rechts">Betrag</th></tr></thead><tbody>
      ${erg.buchungen.map((b, i) => {
        const doppelt = vorh.has(b.import_schluessel);
        const zuFrueh = kt && b.datum < kt.anfangsdatum;
        return `<tr><td><input type="checkbox" class="imp" data-i="${i}" ${doppelt || zuFrueh ? 'disabled' : 'checked'}></td><td>${datumDE(b.datum)}</td>
        <td>${esc(b.gegenpartei || '')}<div class="klein">${esc(b.verwendungszweck || '')}</div>${doppelt ? '<span class="marke-chip">schon vorhanden</span>' : ''}${zuFrueh ? '<span class="marke-chip gelb">vor Stichtag des Kontos</span>' : ''}</td>
        <td><select class="impkat" data-i="${i}">${ALLE_KATEGORIEN.map((c) => `<option${c === kategorieVorschlag(b) ? ' selected' : ''}>${esc(c)}</option>`).join('')}</select></td>
        <td class="rechts ${betragKlasse(b.betrag_cent)}">${euro(b.betrag_cent)}</td></tr>`;
      }).join('')}</tbody></table></div>`;
    box.querySelector('#alle').addEventListener('change', (e) => box.querySelectorAll('.imp:not(:disabled)').forEach((c) => { c.checked = e.target.checked; }));
  };
  let auswahl = null;
  const { wert } = await dialog({
    titel: `Kontoauszug: ${datei.name}`, breit: true,
    inhalt: `${erg.iban && !konten.some((x) => x.iban === erg.iban) ? `<div class="box warn">Die Datei gehört zur IBAN ${esc(ibanFormat(erg.iban))}, die bei keinem Konto dieses Klienten eingetragen ist. Bitte das richtige Konto wählen.</div>` : ''}
      ${erg.fehler.length ? `<div class="box warn"><ul>${erg.fehler.map((f) => `<li>${esc(f)}</li>`).join('')}</ul></div>` : ''}
      <div class="formular"><div class="feld voll"><label class="label" for="importkonto">In Konto einlesen</label><select id="importkonto">${konten.map((x) => `<option value="${x.id}"${x.id === konto?.id ? ' selected' : ''}>${esc(x.bezeichnung)}${x.iban ? ` (${esc(ibanFormat(x.iban))})` : ''}</option>`).join('')}</select></div></div>
      <p class="klein">${erg.buchungen.length} Buchungen gefunden. Bereits eingelesene Buchungen werden automatisch übersprungen.</p><div id="vorschau"></div>`,
    knoepfe: [{ text: 'Abbrechen', wert: '__abbruch' }, {
      text: 'Ausgewählte übernehmen', wert: 'ok', art: 'haupt',
      pruefen: (box) => {
        auswahl = { konto: box.querySelector('#importkonto').value, zeilen: [...box.querySelectorAll('.imp:checked')].map((c) => ({ ...erg.buchungen[Number(c.dataset.i)], kategorie: box.querySelector(`.impkat[data-i="${c.dataset.i}"]`).value })) };
        return true;
      },
    }],
    beimOeffnen: (box) => { zeichneVorschau(box); box.querySelector('#importkonto').addEventListener('change', () => zeichneVorschau(box)); },
  });
  if (wert !== 'ok' || !auswahl?.zeilen.length) return;
  const vorh = vorhandeneSchluessel(auswahl.konto);
  let n = 0;
  db.transaktion(() => {
    for (const b of auswahl.zeilen) {
      if (vorh.has(b.import_schluessel)) continue;
      db.einfuegen('buchungen', { ...b, konto_id: auswahl.konto }, { still: true });
      n++;
    }
  });
  sessionStorage.setItem(`konto_${k.id}`, auswahl.konto);
  toast(`${n} Buchungen übernommen`);
  neuLaden();
}

async function wertBearbeiten(k, w) {
  const neu = !w.id;
  const r = await formularDialog(neu ? 'Vermögenswert / Schuld' : 'Eintrag bearbeiten', [
    { name: 'art', label: 'Art', typ: 'auswahl', pflicht: true, optionen: VERMOEGEN_ARTEN },
    { name: 'bezeichnung', label: 'Bezeichnung', pflicht: true, platzhalter: 'z. B. Eigentumswohnung Ulm, Sterbegeldversicherung …' },
    { name: 'wert_cent', label: 'Wert / Höhe', typ: 'geld', pflicht: true },
    { name: 'bewertet_am', label: 'Wert ermittelt am', typ: 'datum' },
    { name: 'erworben_am', label: 'Vorhanden seit', typ: 'datum', hilfe: 'Leer = schon bei Bestellung vorhanden' },
    { name: 'abgang_am', label: 'Abgang (verkauft, getilgt …)', typ: 'datum' },
    { name: 'notiz', label: 'Notiz', typ: 'mehrzeilig', breite: 'voll', zeilen: 2 },
  ], { art: 'Sonstiges', bewertet_am: heute(), ...w }, { loeschen: !neu, breit: true });
  if (!r) return;
  if (r === '__loeschen') db.loeschen('vermoegen', w.id);
  else if (neu) db.einfuegen('vermoegen', { ...r, wert_cent: Math.abs(r.wert_cent), klient_id: k.id });
  else db.aendern('vermoegen', w.id, { ...r, wert_cent: Math.abs(r.wert_cent) });
  neuLaden();
}

async function zahlungBearbeiten(k, z) {
  const neu = !z.id;
  const r = await formularDialog(neu ? 'Regelmäßige Zahlung' : 'Zahlung bearbeiten', [
    { name: 'richtung', label: 'Richtung', typ: 'auswahl', pflicht: true, optionen: { einnahme: 'Einnahme', ausgabe: 'Ausgabe' } },
    { name: 'art', label: 'Art', pflicht: true, liste: [...ZAHLUNGS_ARTEN.einnahme, ...ZAHLUNGS_ARTEN.ausgabe] },
    { name: 'betrag_cent', label: 'Betrag', typ: 'geld', pflicht: true },
    { name: 'rhythmus', label: 'Rhythmus', typ: 'auswahl', pflicht: true, optionen: RHYTHMUS },
    { name: 'zahler_empfaenger', label: 'Zahler / Empfänger', breite: 'voll' },
    { name: 'von', label: 'Ab', typ: 'datum' }, { name: 'bis', label: 'Bis', typ: 'datum' },
    { name: 'notiz', label: 'Notiz', breite: 'voll' },
  ], { richtung: 'einnahme', rhythmus: 'monatlich', ...z }, { loeschen: !neu, breit: true });
  if (!r) return;
  if (r === '__loeschen') db.loeschen('zahlungen', z.id);
  else if (neu) db.einfuegen('zahlungen', { ...r, betrag_cent: Math.abs(r.betrag_cent), klient_id: k.id });
  else db.aendern('zahlungen', z.id, { ...r, betrag_cent: Math.abs(r.betrag_cent) });
  neuLaden();
}

async function rechnungslegungStarten(k) {
  const j = Number(heute().slice(0, 4)) - 1;
  const r = await formularDialog('Rechnungslegung (§ 1865 BGB)', [
    { typ: 'hinweis', text: 'Das Rechnungsjahr bestimmt das Gericht – meist das Kalenderjahr oder ab Bestellung.' },
    { name: 'von', label: 'Von', typ: 'datum', pflicht: true }, { name: 'bis', label: 'Bis', typ: 'datum', pflicht: true, pruefen: (b, w) => (b < w.von ? '„Bis“ liegt vor „Von“' : null) },
  ], { von: `${j}-01-01`, bis: `${j}-12-31` }, { speichernText: 'Erstellen' });
  if (!r) return;
  const erg = rechnungslegung(k.id, r.von, r.bis);
  if (!erg.konten.length) { toast('Im Zeitraum gibt es keine Konten.', 'fehler'); return; }
  const probleme = [];
  if (!erg.stimmt) probleme.push('Bei mindestens einem Konto stimmen Anfangsbestand + Bewegungen nicht mit dem Endbestand überein.');
  if (erg.umbuchungsHinweis) probleme.push(erg.umbuchungsHinweis);
  if (erg.ohneKategorie) probleme.push(`${erg.ohneKategorie} Buchungen ohne Kategorie (erscheinen als „Sonstige“).`);
  const { wert } = await dialog({
    titel: `Rechnungslegung ${datumDE(r.von)} – ${datumDE(r.bis)}`, breit: true,
    inhalt: `${probleme.length ? `<div class="box warn"><b>Bitte prüfen:</b><ul>${probleme.map((p) => `<li>${esc(p)}</li>`).join('')}</ul></div>` : '<div class="box ok">Alle Konten sind schlüssig (Anfang + Bewegungen = Ende).</div>'}
      <dl class="kv"><dt>Anfangsbestand</dt><dd>${euro(erg.summen.anfang)}</dd><dt>Einnahmen</dt><dd class="betrag-plus">${euro(erg.summen.einnahmen)}</dd><dt>Ausgaben</dt><dd class="betrag-minus">${euro(erg.summen.ausgaben)}</dd><dt>Endbestand</dt><dd><b>${euro(erg.summen.ende)}</b></dd></dl>`,
    knoepfe: [{ text: 'Schließen', wert: '__abbruch' }, { text: 'Drucken / PDF', wert: 'druck', art: 'haupt' }],
  });
  if (wert === 'druck') {
    const { rechnungslegungDokument } = await import('../druck.js');
    await app.plattform.pdfSpeichern(rechnungslegungDokument(k.id, erg), `Rechnungslegung ${vollerName(k)} ${r.von.slice(0, 4)}.pdf`);
  }
}

async function verzeichnisStarten(k) {
  const v = db.eins('SELECT betreuung_beginn, bestellt_am FROM verfahren WHERE klient_id = ? ORDER BY betreuung_beginn DESC LIMIT 1', [k.id]);
  const r = await formularDialog('Vermögensverzeichnis (§ 1835 BGB)', [
    { typ: 'hinweis', text: 'Stichtag ist zu Beginn der Tag der Bestellung; später für Ergänzungen das aktuelle Datum.' },
    { name: 'stichtag', label: 'Stichtag', typ: 'datum', pflicht: true },
  ], { stichtag: v?.bestellt_am || v?.betreuung_beginn || heute() }, { speichernText: 'Erstellen' });
  if (!r) return;
  const vv = vermoegensverzeichnis(k.id, r.stichtag);
  const { vermoegensverzeichnisDokument } = await import('../druck.js');
  await app.plattform.pdfSpeichern(vermoegensverzeichnisDokument(k.id, vv), `Vermögensverzeichnis ${vollerName(k)} ${r.stichtag}.pdf`);
}

