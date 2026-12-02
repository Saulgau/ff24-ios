// Druck- und PDF-Vorlagen (A4). Briefe nach DIN 5008 Form B.

import * as db from './db.js';
import { esc, euro, datumDE, heute, vollerName, anschriftZeilen, ibanFormat, alterAm } from './util.js';
import { FALLARTEN } from './listen.js';
import { RECHTSSTAND } from './vbvg.js';
import { monatsbetrag } from './vermoegen.js';

const CSS = `
@page { size: A4; margin: 12mm 20mm 22mm 25mm; }
* { box-sizing: border-box; }
html, body { margin: 0; padding: 0; }
body { font-family: "Segoe UI", Arial, Helvetica, sans-serif; font-size: 10.5pt; color: #111; line-height: 1.4; }
.seite { position: relative; page-break-after: always; }
.seite:last-child { page-break-after: auto; }
.kopf { text-align: right; font-size: 9pt; color: #333; min-height: 27mm; border-bottom: 0.4pt solid #999; padding-bottom: 2mm; }
.kopf .name { font-size: 14pt; font-weight: 600; color: #1f3d5c; }
.brief .anschrift { position: absolute; top: 33mm; left: 0; width: 85mm; height: 40mm; }
.brief .ruecksende { font-size: 7pt; color: #444; border-bottom: 0.3pt solid #999; margin-bottom: 2mm; padding-bottom: .5mm; white-space: nowrap; overflow: hidden; }
.brief .infoblock { position: absolute; top: 38mm; left: 100mm; width: 65mm; font-size: 9pt; }
.brief .infoblock td { padding: 0 2mm 0 0; vertical-align: top; }
.brief .text { margin-top: 58mm; }
.betreff { font-weight: 700; margin: 0 0 6mm; }
h1 { font-size: 15pt; margin: 6mm 0 2mm; color: #1f3d5c; }
h2 { font-size: 12pt; margin: 6mm 0 2mm; color: #1f3d5c; }
h3 { font-size: 11pt; margin: 4mm 0 1mm; }
p { margin: 0 0 3mm; }
table.daten { width: 100%; border-collapse: collapse; margin: 2mm 0 4mm; font-size: 9.5pt; }
table.daten th, table.daten td { border-bottom: 0.4pt solid #bbb; padding: 1.3mm 1.5mm; text-align: left; vertical-align: top; }
table.daten th { background: #eef2f6; font-weight: 600; }
table.daten td.betrag, table.daten th.betrag { text-align: right; white-space: nowrap; }
table.daten td:first-child { min-width: 42mm; }
table.daten tr.summe td { font-weight: 700; border-top: 1pt solid #333; border-bottom: none; }
table.daten tr.zwischensumme td { font-weight: 600; background: #f6f8fa; }
table.kv td { border: none; padding: .6mm 2mm .6mm 0; }
table.kv td:first-child { color: #555; width: 55mm; }
.fuss { display: none; }
.unterschrift { margin-top: 14mm; display: flex; gap: 20mm; }
.unterschrift div { border-top: 0.5pt solid #333; padding-top: 1mm; width: 70mm; font-size: 9pt; }
.hinweis { font-size: 8.5pt; color: #444; }
mark.fehlt { background: #ffe08a; }
.klein { font-size: 8.5pt; color: #555; }
`;

function e() { return db.einstellungenAlle(); }

function briefkopf(ei) {
  const zeilen = [ei.buero_name2, ei.buero_strasse, [ei.buero_plz, ei.buero_ort].filter(Boolean).join(' '), ei.buero_telefon ? `Tel. ${ei.buero_telefon}` : '', ei.buero_email].filter(Boolean);
  return `<div class="kopf"><div class="name">${esc(ei.buero_name || 'Betreuungsbüro')}</div>${zeilen.map(esc).join('<br>')}</div>`;
}

function fusszeile(ei) {
  const links = [ei.buero_name, [ei.buero_strasse, [ei.buero_plz, ei.buero_ort].filter(Boolean).join(' ')].filter(Boolean).join(', ')].filter(Boolean).join(' · ');
  const mitte = [ei.buero_bank, ei.buero_iban ? `IBAN ${ibanFormat(ei.buero_iban)}` : '', ei.buero_bic ? `BIC ${ei.buero_bic}` : ''].filter(Boolean).join(' · ');
  const rechts = [ei.buero_steuernummer ? `St.-Nr. ${ei.buero_steuernummer}` : '', ei.buero_ustid ? `USt-IdNr. ${ei.buero_ustid}` : ''].filter(Boolean).join(' · ');
  return `<div class="fuss"><span>${esc(links)}</span><span>${esc(mitte)}</span><span>${esc(rechts)}</span></div>`;
}

function cssText(t) {
  return `"${String(t || '').replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, ' ')}"`;
}

// Fußzeile auf jeder Seite: Büro | Bank | Seite x / y
function seitenrand(ei) {
  const links = [ei.buero_name, [ei.buero_strasse, [ei.buero_plz, ei.buero_ort].filter(Boolean).join(' ')].filter(Boolean).join(', ')].filter(Boolean).join(' · ');
  const mitte = [ei.buero_bank, ei.buero_iban ? `IBAN ${ibanFormat(ei.buero_iban)}` : '', ei.buero_steuernummer ? `St.-Nr. ${ei.buero_steuernummer}` : ''].filter(Boolean).join(' · ');
  const box = 'font-family: Arial, Helvetica, sans-serif; font-size: 7.5pt; color: #555; border-top: 0.4pt solid #999; vertical-align: top; padding-top: 2mm; padding-right: 4mm;';
  const text = [links, mitte].filter(Boolean).join('  ·  ');
  return `@page { @bottom-left { content: ${cssText(text)}; ${box} width: 86%; }
    @bottom-right { content: "Seite " counter(page) " / " counter(pages); ${box} text-align: right; width: 14%; padding-right: 0; } }`;
}

export function dokument(titel, seitenHtml) {
  return `<!doctype html><html lang="de"><head><meta charset="utf-8"><title>${esc(titel)}</title><style>${CSS}${seitenrand(e())}</style></head><body>${seitenHtml}</body></html>`;
}

/**
 * Brief nach DIN 5008.
 * @param {object} p {empfaenger: adresse|klient-Objekt|string[], betreff, inhaltHtml, datum, zeichen: [[label, wert]], betreuer}
 */
export function brief(p) {
  const ei = e();
  const empfZeilen = Array.isArray(p.empfaenger) ? p.empfaenger : anschriftZeilen(p.empfaenger || {});
  const ruecksende = [ei.buero_name, ei.buero_strasse, [ei.buero_plz, ei.buero_ort].filter(Boolean).join(' ')].filter(Boolean).join(' · ');
  const info = [...(p.zeichen || []), ['Datum', datumDE(p.datum || heute())]];
  if (p.betreuer) info.unshift(['Bearbeitet von', vollerName(p.betreuer)]);
  const html = `<div class="seite brief">
    ${briefkopf(ei)}
    <div class="anschrift"><div class="ruecksende">${esc(ruecksende)}</div>${empfZeilen.map(esc).join('<br>')}</div>
    <table class="infoblock">${info.filter(([, w]) => w).map(([l, w]) => `<tr><td>${esc(l)}:</td><td>${esc(w)}</td></tr>`).join('')}</table>
    <div class="text"><p class="betreff">${esc(p.betreff || '')}</p>${p.inhaltHtml}</div>
    ${fusszeile(ei)}
  </div>`;
  return dokument(p.betreff || 'Brief', html);
}

export function bericht(titel, inhaltHtml) {
  const ei = e();
  return dokument(titel, `<div class="seite">${briefkopf(ei)}<h1>${esc(titel)}</h1>${inhaltHtml}${fusszeile(ei)}</div>`);
}

// ---------- Vergütungsantrag / Rechnung ----------

export function abrechnungDokument(abrechnungId) {
  const a = db.holen('abrechnungen', abrechnungId);
  const k = db.holen('klienten', a.klient_id);
  const v = db.eins("SELECT * FROM verfahren WHERE klient_id = ? ORDER BY COALESCE(ende, '9999') DESC LIMIT 1", [a.klient_id]);
  const g = v?.gericht_id ? db.holen('adressen', v.gericht_id) : null;
  const b = k.betreuer_id ? db.holen('betreuer', k.betreuer_id) : null;
  // Freie Rechnung ohne Empfänger geht an die betreute Person selbst
  const emp = a.empfaenger_id ? db.holen('adressen', a.empfaenger_id) : a.art === 'frei' ? k : g;
  const ei = e();
  const alle = JSON.parse(a.positionen || '[]');
  const pos = alle.filter((p) => !p.nachweis);
  const nachweis = alle.filter((p) => p.nachweis);
  const zahler = { staatskasse: 'aus der Staatskasse (Betreute/r ist mittellos, § 1880 BGB)', betreuter: 'aus dem Vermögen der betreuten Person', gemischt: 'teilweise aus der Staatskasse, teilweise aus dem Vermögen der betreuten Person', sonstige: '' }[a.zahler] || '';
  const istAntrag = a.art !== 'frei';
  const titel = istAntrag ? `Antrag auf Festsetzung der Vergütung – ${vollerName(k)}` : `Rechnung ${a.nummer}`;
  const kopfzeile = a.art === 'vbvg' ? '<tr><th>Zeitraum</th><th>Nr. Anlage VBVG</th><th>Berechnung</th><th class="betrag">Betrag</th></tr>' : '<tr><th>Leistung</th><th class="betrag">Betrag</th></tr>';
  const zeilen = pos.map((p) => a.art === 'vbvg'
    ? `<tr><td>Monat ${p.monatNr}: ${esc(datumDE(p.von))} – ${esc(datumDE(p.bis))}<br><span class="klein">${p.mittellos ? 'mittellos' : 'nicht mittellos'}, ${p.stationaer ? 'stationäre Einrichtung' : 'andere Wohnform'}, Stufe ${p.stufe}</span></td><td>${esc(p.nr)}</td><td>${esc(euro(p.monatsCent))} · ${esc(p.anteil)}</td><td class="betrag">${esc(euro(p.betragCent))}</td></tr>`
    : `<tr><td>${esc(p.text)}</td><td class="betrag">${esc(euro(p.cent))}</td></tr>`).join('');
  const spalten = a.art === 'vbvg' ? 3 : 1;
  const summen = `${a.ust_cent ? `<tr><td colspan="${spalten}">Zwischensumme netto</td><td class="betrag">${esc(euro(a.netto_cent))}</td></tr><tr><td colspan="${spalten}">Umsatzsteuer</td><td class="betrag">${esc(euro(a.ust_cent))}</td></tr>` : ''}
    <tr class="summe"><td colspan="${spalten}">${istAntrag ? 'Beantragter Betrag' : 'Rechnungsbetrag'}</td><td class="betrag">${esc(euro(a.brutto_cent))}</td></tr>`;
  const rechtsgrundlage = {
    vbvg: `Rechtsgrundlage: §§ 7–9, 14, 15 VBVG mit Anlage (${RECHTSSTAND}). Die Fallpauschalen gelten auch den Aufwendungsersatz ab (§ 10 VBVG).`,
    stunden: 'Rechtsgrundlage: § 3 VBVG (Stundensatz), Aufwendungsersatz nach § 1877 BGB / § 4 VBVG, Fahrtkosten nach § 5 JVEG.',
    vp_pauschal: 'Rechtsgrundlage: § 277 Abs. 3 FamFG in Verbindung mit § 3 Abs. 1 VBVG.',
    verfahrensbeistand: 'Rechtsgrundlage: § 158c Abs. 1 FamFG. Zahlung stets aus der Staatskasse (§ 158c Abs. 3 FamFG).',
    ehrenamt: 'Rechtsgrundlage: § 1878 BGB (Aufwandspauschale).',
    frei: '',
  }[a.art];
  const inhalt = `
    <p>${istAntrag ? 'Sehr geehrte Damen und Herren,</p><p>in der Betreuungssache' : 'für die Betreuungssache'} <b>${esc(vollerName(k))}</b>${k.geburtsdatum ? `, geb. ${esc(datumDE(k.geburtsdatum))}` : ''}${v?.aktenzeichen ? `, Az. ${esc(v.aktenzeichen)}` : ''},
    ${istAntrag ? `beantrage ich die Festsetzung meiner Vergütung für den Zeitraum <b>${esc(datumDE(a.von))} bis ${esc(datumDE(a.bis))}</b>${zahler ? ` ${esc(zahler)}` : ''}:` : `berechne ich für den Zeitraum ${esc(datumDE(a.von))} bis ${esc(datumDE(a.bis))}:`}</p>
    <table class="daten"><thead>${kopfzeile}</thead><tbody>${zeilen}</tbody><tfoot>${summen}</tfoot></table>
    ${a.art === 'vbvg' && v?.betreuung_beginn ? `<p class="klein">Beginn der Betreuung: ${esc(datumDE(v.betreuung_beginn))}${v.bestellt_am && v.bestellt_am !== v.betreuung_beginn ? ` · meine Bestellung: ${esc(datumDE(v.bestellt_am))}` : ''}. Wohnform und Vermögensstatus jeweils zum Ende des Abrechnungsmonats (§ 9 Abs. 4 VBVG).</p>` : ''}
    ${nachweis.length ? `<h3>Einzelnachweis</h3><table class="daten"><tbody>${nachweis.map((p) => `<tr><td>${esc(p.text)}</td></tr>`).join('')}</tbody></table>` : ''}
    ${rechtsgrundlage ? `<p class="hinweis">${esc(rechtsgrundlage)}</p>` : ''}
    ${a.bemerkung ? `<p>${esc(a.bemerkung).replace(/\n/g, '<br>')}</p>` : ''}
    <p>Ich bitte um Überweisung auf mein Konto${ei.buero_iban ? ` IBAN <b>${esc(ibanFormat(ei.buero_iban))}</b>${ei.buero_bank ? ` (${esc(ei.buero_bank)})` : ''}` : ''}, Verwendungszweck: ${esc(a.nummer)}.</p>
    ${istAntrag ? '<p>Ich versichere die Richtigkeit der Angaben.</p>' : ''}
    <p>Mit freundlichen Grüßen</p>
    <div class="unterschrift"><div>${esc(b ? vollerName(b) : ei.buero_name || '')}</div></div>`;
  return brief({
    empfaenger: emp ? anschriftZeilen({ ...emp, anrede: emp.firma ? null : emp.anrede }) : ['Amtsgericht', '– Betreuungsgericht –'],
    betreff: titel,
    inhaltHtml: inhalt,
    datum: a.datum,
    zeichen: [['Unser Zeichen', a.nummer], ['Ihr Zeichen', v?.aktenzeichen]],
    betreuer: b,
  });
}

// ---------- Rechnungslegung ----------

export function rechnungslegungDokument(klientId, r) {
  const k = db.holen('klienten', klientId);
  const v = db.eins("SELECT * FROM verfahren WHERE klient_id = ? ORDER BY COALESCE(ende, '9999') DESC LIMIT 1", [klientId]);
  const b = k.betreuer_id ? db.holen('betreuer', k.betreuer_id) : null;
  const katTabelle = (obj, titel) => {
    const eintraege = Object.entries(obj).sort((x, y) => Math.abs(y[1]) - Math.abs(x[1]));
    if (!eintraege.length) return `<h3>${esc(titel)}</h3><p class="klein">Keine.</p>`;
    const summe = eintraege.reduce((s, [, c]) => s + c, 0);
    return `<h3>${esc(titel)}</h3><table class="daten"><tbody>${eintraege.map(([n, c]) => `<tr><td>${esc(n)}</td><td class="betrag">${esc(euro(Math.abs(c)))}</td></tr>`).join('')}<tr class="summe"><td>Summe</td><td class="betrag">${esc(euro(Math.abs(summe)))}</td></tr></tbody></table>`;
  };
  const kontenTab = `<table class="daten"><thead><tr><th>Konto</th><th class="betrag">Anfang ${esc(datumDE(r.von))}</th><th class="betrag">Einnahmen</th><th class="betrag">Ausgaben</th><th class="betrag">Umbuchungen</th><th class="betrag">Ende ${esc(datumDE(r.bis))}</th></tr></thead><tbody>
    ${r.konten.map((z) => `<tr><td>${esc(z.konto.bezeichnung)}${z.konto.iban ? `<br><span class="klein">${esc(ibanFormat(z.konto.iban))}</span>` : ''}</td><td class="betrag">${esc(euro(z.anfang))}</td><td class="betrag">${esc(euro(z.einnahmen))}</td><td class="betrag">${esc(euro(Math.abs(z.ausgaben)))}</td><td class="betrag">${esc(euro(z.umbuchungen))}</td><td class="betrag">${esc(euro(z.ende))}</td></tr>`).join('')}
    <tr class="summe"><td>Gesamt</td><td class="betrag">${esc(euro(r.summen.anfang))}</td><td class="betrag">${esc(euro(r.summen.einnahmen))}</td><td class="betrag">${esc(euro(Math.abs(r.summen.ausgaben)))}</td><td class="betrag">${esc(euro(r.summen.umbuchungen))}</td><td class="betrag">${esc(euro(r.summen.ende))}</td></tr></tbody></table>`;
  const einzel = r.konten.filter((z) => z.buchungen.length).map((z) => `<h3>Einzelaufstellung ${esc(z.konto.bezeichnung)}</h3><table class="daten"><thead><tr><th>Datum</th><th>Gegenpartei / Zweck</th><th>Kategorie</th><th class="betrag">Betrag</th></tr></thead><tbody>
    ${z.buchungen.map((x) => `<tr><td>${esc(datumDE(x.datum))}</td><td>${esc(x.gegenpartei || '')}${x.verwendungszweck ? `<br><span class="klein">${esc(x.verwendungszweck)}</span>` : ''}</td><td>${esc(x.kategorie || '')}</td><td class="betrag">${esc(euro(x.betrag_cent))}</td></tr>`).join('')}</tbody></table>`).join('');
  const inhalt = `
    <table class="kv"><tr><td>Betreute Person</td><td><b>${esc(vollerName(k))}</b>${k.geburtsdatum ? `, geb. ${esc(datumDE(k.geburtsdatum))}` : ''}</td></tr>
    <tr><td>Aktenzeichen</td><td>${esc(v?.aktenzeichen || '')}</td></tr>
    <tr><td>Rechnungszeitraum</td><td>${esc(datumDE(r.von))} bis ${esc(datumDE(r.bis))}</td></tr></table>
    <h2>1. Übersicht der Konten</h2>${kontenTab}
    <h2>2. Geordnete Zusammenstellung</h2>${katTabelle(r.einnahmen, 'Einnahmen')}${katTabelle(r.ausgaben, 'Ausgaben')}
    <h2>3. Einzelaufstellung</h2>${einzel || '<p class="klein">Keine Buchungen im Zeitraum.</p>'}
    <p>Ich versichere die Richtigkeit und Vollständigkeit der Angaben.</p>
    <div class="unterschrift"><div>Ort, Datum</div><div>${esc(b ? vollerName(b) : '')}</div></div>`;
  return bericht('Rechnungslegung nach § 1865 BGB', inhalt);
}

// ---------- Vermögensverzeichnis ----------

export function vermoegensverzeichnisDokument(klientId, vv) {
  const k = db.holen('klienten', klientId);
  const v = db.eins("SELECT * FROM verfahren WHERE klient_id = ? ORDER BY COALESCE(ende, '9999') DESC LIMIT 1", [klientId]);
  const b = k.betreuer_id ? db.holen('betreuer', k.betreuer_id) : null;
  const tab = (titel, zeilen, summe) => `<h2>${esc(titel)}</h2>${zeilen.length ? `<table class="daten"><tbody>${zeilen.join('')}<tr class="summe"><td colspan="2">Summe</td><td class="betrag">${esc(euro(summe))}</td></tr></tbody></table>` : '<p class="klein">Keine.</p>'}`;
  const ein = vv.zahlungen.filter((z) => z.richtung === 'einnahme');
  const aus = vv.zahlungen.filter((z) => z.richtung === 'ausgabe');
  const zTab = (liste) => liste.length ? `<table class="daten"><thead><tr><th>Art</th><th>Zahler / Empfänger</th><th>Rhythmus</th><th class="betrag">Betrag</th><th class="betrag">monatlich</th></tr></thead><tbody>${liste.map((z) => `<tr><td>${esc(z.art)}</td><td>${esc(z.zahler_empfaenger || '')}</td><td>${esc(z.rhythmus)}</td><td class="betrag">${esc(euro(z.betrag_cent))}</td><td class="betrag">${esc(euro(monatsbetrag(z)))}</td></tr>`).join('')}<tr class="summe"><td colspan="4">Summe monatlich</td><td class="betrag">${esc(euro(liste.reduce((s, z) => s + monatsbetrag(z), 0)))}</td></tr></tbody></table>` : '<p class="klein">Keine.</p>';
  const inhalt = `
    <table class="kv"><tr><td>Betreute Person</td><td><b>${esc(vollerName(k))}</b>${k.geburtsdatum ? `, geb. ${esc(datumDE(k.geburtsdatum))}` : ''}</td></tr>
    <tr><td>Anschrift</td><td>${esc([k.strasse, [k.plz, k.ort].filter(Boolean).join(' ')].filter(Boolean).join(', '))}</td></tr>
    <tr><td>Aktenzeichen</td><td>${esc(v?.aktenzeichen || '')}</td></tr>
    <tr><td>Stichtag</td><td><b>${esc(datumDE(vv.stichtag))}</b></td></tr></table>
    ${tab('1. Konten und Bargeld', vv.konten.map((x) => `<tr><td>${esc(x.bezeichnung)}<br><span class="klein">${esc(x.art)}${x.bank ? ` · ${esc(x.bank)}` : ''}${x.iban ? ` · ${esc(ibanFormat(x.iban))}` : ''}</span></td><td></td><td class="betrag">${esc(euro(x.stand))}</td></tr>`), vv.summeKonten)}
    ${tab('2. Sonstige Vermögenswerte', vv.aktiva.map((x) => `<tr><td>${esc(x.bezeichnung)}${x.notiz ? `<br><span class="klein">${esc(x.notiz)}</span>` : ''}</td><td>${esc(x.art)}</td><td class="betrag">${esc(euro(x.wert_cent))}</td></tr>`), vv.summeAktiva)}
    ${tab('3. Verbindlichkeiten', vv.schulden.map((x) => `<tr><td>${esc(x.bezeichnung)}${x.notiz ? `<br><span class="klein">${esc(x.notiz)}</span>` : ''}</td><td></td><td class="betrag">${esc(euro(x.wert_cent))}</td></tr>`), vv.summeSchulden)}
    <h2>4. Reinvermögen</h2><table class="daten"><tbody><tr class="summe"><td>Konten + Vermögenswerte − Verbindlichkeiten</td><td class="betrag">${esc(euro(vv.rein))}</td></tr></tbody></table>
    <h2>5. Regelmäßige Einnahmen</h2>${zTab(ein)}
    <h2>6. Regelmäßige Ausgaben</h2>${zTab(aus)}
    <p>Ich versichere die Richtigkeit und Vollständigkeit dieses Verzeichnisses (§ 1835 Abs. 1 BGB).</p>
    <div class="unterschrift"><div>Ort, Datum</div><div>${esc(b ? vollerName(b) : '')}</div></div>`;
  return bericht('Vermögensverzeichnis', inhalt);
}

// ---------- Datenblatt ----------

export function datenblattDokument(klientId) {
  const k = db.holen('klienten', klientId);
  const verf = db.alle('SELECT * FROM verfahren WHERE klient_id = ? ORDER BY betreuung_beginn', [klientId]);
  const bet = db.alle('SELECT b.rolle, b.aktenzeichen, a.* FROM beteiligte b JOIN adressen a ON a.id = b.adresse_id WHERE b.klient_id = ? ORDER BY b.rolle', [klientId]);
  const zeile = (l, w) => (w ? `<tr><td>${esc(l)}</td><td>${esc(w)}</td></tr>` : '');
  const inhalt = `
    <h2>Person</h2><table class="kv">
      ${zeile('Name', vollerName(k))}${zeile('Geburtsname', k.geburtsname)}${zeile('Geburtsdatum', k.geburtsdatum ? `${datumDE(k.geburtsdatum)} (${alterAm(k.geburtsdatum)} Jahre)` : '')}
      ${zeile('Geburtsort', k.geburtsort)}${zeile('Staatsangehörigkeit', k.staatsangehoerigkeit)}${zeile('Familienstand', k.familienstand)}
      ${zeile('Anschrift', [k.strasse, [k.plz, k.ort].filter(Boolean).join(' ')].filter(Boolean).join(', '))}${zeile('Telefon', k.telefon)}${zeile('Mobil', k.mobil)}
      ${zeile('Krankenkasse', k.krankenkasse)}${zeile('Versichertennummer', k.versichertennummer)}${zeile('Rentenvers.-Nr.', k.rentenversicherungsnummer)}
      ${zeile('Pflegegrad', k.pflegegrad)}${zeile('Schwerbehinderung', k.schwerbehinderung)}${zeile('Fallart', FALLARTEN[k.fallart])}${zeile('Aktennummer', k.nummer)}
    </table>
    <h2>Betreuung</h2>${verf.map((v) => {
      const g = v.gericht_id ? db.holen('adressen', v.gericht_id) : null;
      let auf = []; try { auf = JSON.parse(v.aufgabenkreise || '[]'); } catch { auf = []; }
      return `<table class="kv">${zeile('Gericht', g?.firma)}${zeile('Aktenzeichen', v.aktenzeichen)}${zeile('Beginn', datumDE(v.betreuung_beginn))}${zeile('Bestellt am', datumDE(v.bestellt_am))}${zeile('Ende', datumDE(v.ende))}${zeile('Überprüfung bis', datumDE(v.ueberpruefung_bis))}${zeile('Aufgabenkreise', auf.join(', '))}${zeile('Einwilligungsvorbehalt', v.einwilligungsvorbehalt)}</table>`;
    }).join('') || '<p class="klein">Keine Angaben.</p>'}
    <h2>Beteiligte</h2>${bet.length ? `<table class="daten"><thead><tr><th>Rolle</th><th>Name</th><th>Telefon</th><th>Aktenzeichen</th></tr></thead><tbody>${bet.map((x) => `<tr><td>${esc(x.rolle || x.kategorie)}</td><td>${esc(x.firma || '')}${x.nachname ? `<br>${esc(vollerName(x))}` : ''}</td><td>${esc(x.telefon || '')}</td><td>${esc(x.aktenzeichen || '')}</td></tr>`).join('')}</tbody></table>` : '<p class="klein">Keine.</p>'}
    ${k.notiz ? `<h2>Notiz</h2><p>${esc(k.notiz).replace(/\n/g, '<br>')}</p>` : ''}`;
  return bericht(`Datenblatt ${vollerName(k)}`, inhalt);
}

export function listeDokument(titel, kopfzeilen, zeilen) {
  return bericht(titel, `<table class="daten"><thead><tr>${kopfzeilen.map((k) => `<th>${esc(k)}</th>`).join('')}</tr></thead><tbody>${zeilen.map((z) => `<tr>${z.map((w) => `<td>${esc(w ?? '')}</td>`).join('')}</tr>`).join('')}</tbody></table>`);
}
