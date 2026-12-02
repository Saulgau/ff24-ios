// Platzhalter für Briefe und Vorlagen: {{Klient.Name}}, {{Gericht.Aktenzeichen}} …
// Unbekannte oder leere Platzhalter werden beim Erstellen gemeldet, nie stillschweigend leer gedruckt.

import * as db from './db.js';
import { datumDE, heute, vollerName, alterAm, euro, ibanFormat } from './util.js';
import { FALLARTEN } from './listen.js';

export const PLATZHALTER = [
  ['Klient', [
    ['Anrede', 'Anrede (Frau/Herr)'], ['Vorname', 'Vorname'], ['Nachname', 'Nachname'], ['Name', 'Vor- und Nachname'],
    ['Geburtsdatum', 'Geburtsdatum'], ['Alter', 'Alter in Jahren'], ['Geburtsort', 'Geburtsort'],
    ['Strasse', 'Straße'], ['PLZ', 'PLZ'], ['Ort', 'Ort'], ['Anschrift', 'Anschrift einzeilig'],
    ['Telefon', 'Telefon'], ['Krankenkasse', 'Krankenkasse'], ['Versichertennummer', 'Versichertennummer'],
    ['Rentenversicherungsnummer', 'Rentenversicherungsnummer'], ['Aktennummer', 'Interne Aktennummer'], ['Fallart', 'Fallart'],
  ]],
  ['Gericht', [
    ['Name', 'Name des Gerichts'], ['Abteilung', 'Abteilung'], ['Strasse', 'Straße'], ['PLZ', 'PLZ'], ['Ort', 'Ort'],
    ['Aktenzeichen', 'Aktenzeichen'], ['Rechtspfleger', 'Rechtspfleger/in'], ['Beginn', 'Beginn der Betreuung'],
    ['Bestellt', 'Bestellt am'], ['Ueberpruefung', 'Überprüfung bis'], ['Aufgabenkreise', 'Aufgabenkreise'],
  ]],
  ['Betreuer', [['Name', 'Name'], ['Vorname', 'Vorname'], ['Nachname', 'Nachname'], ['Telefon', 'Telefon'], ['Email', 'E-Mail']]],
  ['Buero', [
    ['Name', 'Name des Büros'], ['Strasse', 'Straße'], ['PLZ', 'PLZ'], ['Ort', 'Ort'], ['Telefon', 'Telefon'], ['Email', 'E-Mail'],
    ['IBAN', 'IBAN'], ['Bank', 'Bank'], ['Steuernummer', 'Steuernummer'],
  ]],
  ['Empfaenger', [['Name', 'Name / Firma'], ['Anrede', 'Briefanrede (Sehr geehrte …)'], ['Aktenzeichen', 'Aktenzeichen beim Empfänger']]],
  ['Datum', [['Heute', 'Heutiges Datum']]],
];

function briefanrede(p) {
  if (!p) return 'Sehr geehrte Damen und Herren,';
  const name = [p.titel, p.nachname].filter(Boolean).join(' ');
  if (p.anrede === 'Frau' && p.nachname) return `Sehr geehrte Frau ${name},`;
  if (p.anrede === 'Herr' && p.nachname) return `Sehr geehrter Herr ${name},`;
  if (p.nachname && p.vorname && p.anrede === 'Divers') return `Guten Tag ${p.vorname} ${p.nachname},`;
  return 'Sehr geehrte Damen und Herren,';
}

export function kontext(klientId, empfaengerId = null) {
  const e = db.einstellungenAlle();
  const k = klientId ? db.holen('klienten', klientId) : null;
  const v = klientId ? db.eins(`SELECT * FROM verfahren WHERE klient_id = ? ORDER BY COALESCE(ende, '9999') DESC, betreuung_beginn DESC LIMIT 1`, [klientId]) : null;
  const g = v?.gericht_id ? db.holen('adressen', v.gericht_id) : null;
  const rp = v?.rechtspfleger_id ? db.holen('adressen', v.rechtspfleger_id) : null;
  const b = k?.betreuer_id ? db.holen('betreuer', k.betreuer_id) : null;
  const emp = empfaengerId ? db.holen('adressen', empfaengerId) : null;
  const empAz = emp && klientId ? db.wert('SELECT aktenzeichen FROM beteiligte WHERE klient_id = ? AND adresse_id = ? LIMIT 1', [klientId, empfaengerId]) : null;
  let aufgaben = [];
  try { aufgaben = JSON.parse(v?.aufgabenkreise || '[]'); } catch { aufgaben = []; }
  return {
    Klient: k && {
      Anrede: k.anrede, Vorname: k.vorname, Nachname: k.nachname, Name: vollerName(k), Geburtsdatum: datumDE(k.geburtsdatum),
      Alter: alterAm(k.geburtsdatum)?.toString(), Geburtsort: k.geburtsort, Strasse: k.strasse, PLZ: k.plz, Ort: k.ort,
      Anschrift: [k.strasse, [k.plz, k.ort].filter(Boolean).join(' ')].filter(Boolean).join(', '),
      Telefon: k.telefon || k.mobil, Krankenkasse: k.krankenkasse, Versichertennummer: k.versichertennummer,
      Rentenversicherungsnummer: k.rentenversicherungsnummer, Aktennummer: k.nummer, Fallart: FALLARTEN[k.fallart],
    },
    Gericht: v && {
      Name: g?.firma, Abteilung: g?.abteilung, Strasse: g?.strasse, PLZ: g?.plz, Ort: g?.ort, Aktenzeichen: v.aktenzeichen,
      Rechtspfleger: rp ? vollerName(rp) : null, Beginn: datumDE(v.betreuung_beginn), Bestellt: datumDE(v.bestellt_am),
      Ueberpruefung: datumDE(v.ueberpruefung_bis), Aufgabenkreise: aufgaben.join(', ') || null,
    },
    Betreuer: b && { Name: vollerName(b), Vorname: b.vorname, Nachname: b.nachname, Telefon: b.telefon || e.buero_telefon, Email: b.email || e.buero_email },
    Buero: {
      Name: e.buero_name, Strasse: e.buero_strasse, PLZ: e.buero_plz, Ort: e.buero_ort, Telefon: e.buero_telefon, Email: e.buero_email,
      IBAN: e.buero_iban ? ibanFormat(e.buero_iban) : null, Bank: e.buero_bank, Steuernummer: e.buero_steuernummer,
    },
    Empfaenger: { Name: emp ? (emp.firma || vollerName(emp)) : null, Anrede: briefanrede(emp && emp.nachname ? emp : null), Aktenzeichen: empAz },
    Datum: { Heute: datumDE(heute()) },
    _euro: euro,
  };
}

// Ersetzt Platzhalter. Gibt Text und Liste fehlender Angaben zurück.
export function fuellen(text, ctx) {
  const fehlend = new Set();
  const out = String(text || '').replace(/\{\{\s*([A-Za-zÄÖÜäöü]+)\.([A-Za-zÄÖÜäöü]+)\s*\}\}/g, (ganz, gruppe, feld) => {
    const g = ctx[gruppe];
    const w = g ? g[feld] : undefined;
    if (w === undefined || w === null || w === '') {
      const bekannt = PLATZHALTER.find(([n]) => n === gruppe)?.[1].find(([f]) => f === feld);
      fehlend.add(bekannt ? `${gruppe}: ${bekannt[1]}` : `Unbekannter Platzhalter ${ganz}`);
      return `<mark class="fehlt">[${gruppe}.${feld} fehlt]</mark>`;
    }
    return String(w).replace(/[&<>]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;' }[c]));
  });
  return { text: out, fehlend: [...fehlend] };
}

// Mitgelieferte Vorlagen (eigene Formulierungen der Scheitler Software)
export const STANDARD_VORLAGEN = [
  {
    name: 'Allgemeiner Brief', kategorie: 'Brief', empfaenger: 'beteiligter',
    betreff: 'Betreuungssache {{Klient.Name}}, geb. {{Klient.Geburtsdatum}}',
    inhalt: '<p>{{Empfaenger.Anrede}}</p><p>als rechtliche Betreuerin / rechtlicher Betreuer von {{Klient.Name}} wende ich mich in folgender Angelegenheit an Sie:</p><p>…</p><p>Für Rückfragen stehe ich Ihnen gerne zur Verfügung.</p><p>Mit freundlichen Grüßen</p><p><br>{{Betreuer.Name}}</p>',
  },
  {
    name: 'Bestellung anzeigen (Betreuerausweis)', kategorie: 'Brief', empfaenger: 'beteiligter',
    betreff: 'Anzeige der Betreuung – {{Klient.Name}}, geb. {{Klient.Geburtsdatum}}',
    inhalt: '<p>{{Empfaenger.Anrede}}</p><p>hiermit teile ich Ihnen mit, dass ich durch gerichtlichen Beschluss ({{Gericht.Name}}, Az. {{Gericht.Aktenzeichen}}) zur rechtlichen Betreuerin / zum rechtlichen Betreuer von {{Klient.Name}}, wohnhaft {{Klient.Anschrift}}, bestellt wurde.</p><p>Die Betreuung umfasst folgende Aufgabenkreise: {{Gericht.Aufgabenkreise}}.</p><p>Eine Kopie des Betreuerausweises liegt bei. Ich bitte Sie, Schriftverkehr künftig an meine Anschrift zu richten.</p><p>Mit freundlichen Grüßen</p><p><br>{{Betreuer.Name}}</p><p><small>Anlage: Kopie Betreuerausweis</small></p>',
  },
  {
    name: 'Anschreiben an das Betreuungsgericht', kategorie: 'Gericht', empfaenger: 'gericht',
    betreff: 'Betreuungssache {{Klient.Name}} – Az. {{Gericht.Aktenzeichen}}',
    inhalt: '<p>Sehr geehrte Damen und Herren,</p><p>in der oben genannten Betreuungssache übersende ich Ihnen anliegend …</p><p>Mit freundlichen Grüßen</p><p><br>{{Betreuer.Name}}</p>',
  },
  {
    name: 'Jahresbericht (Gliederung)', kategorie: 'Gericht', empfaenger: 'gericht',
    betreff: 'Jahresbericht nach § 1863 Abs. 3 BGB – {{Klient.Name}}, Az. {{Gericht.Aktenzeichen}}',
    inhalt: '<p>Sehr geehrte Damen und Herren,</p><p>für den Berichtszeitraum von … bis … berichte ich wie folgt:</p><h3>1. Persönliche Kontakte</h3><p>Art, Umfang und Häufigkeit der persönlichen Kontakte und der persönliche Eindruck:</p><p>…</p><h3>2. Umsetzung der Betreuungsziele und Maßnahmen</h3><p>…</p><h3>3. Gründe für die Fortführung der Betreuung</h3><p>…</p><h3>4. Sichtweise der betreuten Person</h3><p>…</p><h3>5. Unterbringung / freiheitsentziehende Maßnahmen</h3><p>…</p><p>Mit freundlichen Grüßen</p><p><br>{{Betreuer.Name}}</p>',
  },
  {
    name: 'Antrag auf Verlängerung der Betreuung', kategorie: 'Gericht', empfaenger: 'gericht',
    betreff: 'Überprüfung der Betreuung – {{Klient.Name}}, Az. {{Gericht.Aktenzeichen}}',
    inhalt: '<p>Sehr geehrte Damen und Herren,</p><p>die Überprüfungsfrist der Betreuung läuft am {{Gericht.Ueberpruefung}} ab. Nach meiner Einschätzung ist eine Fortführung der Betreuung in den Aufgabenkreisen {{Gericht.Aufgabenkreise}} weiterhin erforderlich, weil …</p><p>Ich rege daher an, die Betreuung zu verlängern.</p><p>Mit freundlichen Grüßen</p><p><br>{{Betreuer.Name}}</p>',
  },
  {
    name: 'Kontoanfrage an die Bank', kategorie: 'Vermögen', empfaenger: 'beteiligter',
    betreff: 'Konten von {{Klient.Name}}, geb. {{Klient.Geburtsdatum}}',
    inhalt: '<p>{{Empfaenger.Anrede}}</p><p>ich bin rechtliche Betreuerin / rechtlicher Betreuer von {{Klient.Name}} mit dem Aufgabenkreis Vermögenssorge. Der Betreuerausweis liegt in Kopie bei.</p><p>Bitte teilen Sie mir mit, welche Konten, Depots, Schließfächer und Verträge für die betreute Person bei Ihnen geführt werden, jeweils mit aktuellem Stand. Bitte richten Sie die Kontoauszüge künftig an meine Anschrift.</p><p>Mit freundlichen Grüßen</p><p><br>{{Betreuer.Name}}</p>',
  },
  {
    name: 'Befreiung von Zuzahlungen (Krankenkasse)', kategorie: 'Gesundheit', empfaenger: 'beteiligter',
    betreff: 'Antrag auf Befreiung von Zuzahlungen – {{Klient.Name}}, Vers.-Nr. {{Klient.Versichertennummer}}',
    inhalt: '<p>{{Empfaenger.Anrede}}</p><p>für {{Klient.Name}}, geb. {{Klient.Geburtsdatum}}, beantrage ich die Befreiung von Zuzahlungen nach § 62 SGB V. Die Einkommensnachweise und Quittungen liegen bei.</p><p>Mit freundlichen Grüßen</p><p><br>{{Betreuer.Name}}</p>',
  },
];
