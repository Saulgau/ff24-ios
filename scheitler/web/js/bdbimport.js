// Übernahme der Daten aus „BdB at work“.
// Eingabe: alle Dateien des Datenordners (Name -> Bytes). Gelesen werden die
// .dbf-Tabellen mit ihren .fpt-Memodateien. Jeder Alt-Datensatz wird zusätzlich
// unverändert in der Tabelle „altdaten“ abgelegt, damit nichts verloren geht.

import { leseDbf, rtfZuText } from './dbf.js';
import * as db from './db.js';
import { heute, neueId, istDatum } from './util.js';

const DM_KURS = 1.95583;

function s(v) {
  if (v === null || v === undefined) return null;
  const t = rtfZuText(String(v)).trim();
  return t === '' ? null : t;
}

function datum(v) {
  if (!v) return null;
  const d = String(v).slice(0, 10);
  return istDatum(d) && d > '1850-01-01' ? d : null;
}

function cent(betrag, euroKennz, datumIso) {
  if (betrag === null || betrag === undefined || Number.isNaN(Number(betrag))) return 0;
  let b = Number(betrag);
  // Beträge in DM (vor 2002, Kennzeichen „euro“ = 0) umrechnen
  if (euroKennz === 0 && datumIso && datumIso < '2002-01-01') b = b / DM_KURS;
  return Math.round(b * 100);
}

function fallartAus(text) {
  const t = String(text || '').toLowerCase();
  if (t.includes('ehrenamt')) return 'ehrenamt';
  if (t.includes('verfahrenspfleg')) return 'verfahrenspflegschaft';
  if (t.includes('verfahrensbeist')) return 'verfahrensbeistand';
  if (t.includes('nachlass')) return 'nachlasspflegschaft';
  if (t.includes('vormund')) return 'vormundschaft';
  if (t.includes('ergänzung') || t.includes('ergaenzung')) return 'ergaenzung';
  if (t.includes('verhinder')) return 'verhinderung';
  return 'betreuung';
}

function zusammen(...teile) {
  return teile.map(s).filter(Boolean).join('\n\n') || null;
}

export function tabellenImOrdner(dateien) {
  const namen = Object.keys(dateien).map((n) => n.toLowerCase());
  return namen.filter((n) => n.endsWith('.dbf')).map((n) => n.replace(/\.dbf$/, ''));
}

export function istBdbOrdner(dateien) {
  const t = tabellenImOrdner(dateien);
  return t.includes('klient') && (t.includes('gericht') || t.includes('adress') || t.includes('konten'));
}

function tabelle(dateien, name) {
  const finde = (endung) => {
    const key = Object.keys(dateien).find((k) => k.toLowerCase() === `${name}.${endung}`);
    return key ? dateien[key] : null;
  };
  const dbf = finde('dbf');
  if (!dbf) return [];
  const memo = finde('fpt') || finde('dbt');
  return leseDbf(dbf, memo).zeilen;
}

/**
 * Führt die Übernahme aus. Gibt einen Bericht zurück.
 * @param {Record<string, Uint8Array>} dateien
 */
export function importieren(dateien, { fortschritt = () => {} } = {}) {
  if (!istBdbOrdner(dateien)) {
    throw new Error('In diesem Ordner wurden keine Daten von „BdB at work“ gefunden. Bitte den Datenordner wählen, in dem KLIENT.DBF liegt.');
  }
  const bericht = { anzahl: {}, hinweise: [], pruefen: [] };
  const zaehle = (k, n = 1) => { bericht.anzahl[k] = (bericht.anzahl[k] || 0) + n; };
  const karte = { betreuer: new Map(), gericht: new Map(), gerichtPerson: new Map(), adresse: new Map(), ansprech: new Map(), klient: new Map(), konto: new Map() };

  const alt = (tab, altId, klientId, zeile) => {
    db.ausfuehren('INSERT INTO altdaten (tabelle, alt_id, klient_id, daten) VALUES (?,?,?,?)', [tab, altId ?? null, klientId ?? null, JSON.stringify(zeile)]);
  };
  const neu = (tab, daten) => db.einfuegen(tab, daten, { still: true });

  db.transaktion(() => {
    // ---- Büro (Mandant) ----
    fortschritt('Büro-Daten');
    const mandant = tabelle(dateien, 'mandant')[0];
    if (mandant) {
      const setze = (k, v) => { if (s(v) && !db.einstellung(k)) db.einstellungSetzen(k, s(v)); };
      setze('buero_name', mandant.fname1);
      setze('buero_name2', mandant.fname2);
      setze('buero_strasse', mandant.fstrasse);
      setze('buero_plz', mandant.fplz);
      setze('buero_ort', mandant.fort);
      setze('buero_steuernummer', mandant.fstnr);
      setze('buero_ustid', mandant.ustnr);
      setze('buero_bank', mandant.fbank1);
      setze('buero_iban', mandant.fiban1);
      setze('buero_bic', mandant.fbic1);
      alt('mandant', mandant.mid, null, mandant);
    }

    // ---- Betreuer / Mitarbeiter ----
    fortschritt('Betreuer');
    let betreuerZeilen = tabelle(dateien, 'betreuer');
    if (!betreuerZeilen.length) betreuerZeilen = tabelle(dateien, 'user');
    for (const b of betreuerZeilen) {
      const nachname = s(b.name) || s(b.uname) || s(b.kzeichen);
      if (!nachname) continue;
      const id = neu('betreuer', {
        anrede: s(b.anrede), titel: s(b.titel), vorname: s(b.vorname), nachname, kuerzel: s(b.kzeichen),
        email: s(b.email1), telefon: s(b.telefon), aktiv: b.inactive ? 0 : 1, notiz: s(b.memo),
        qualifikation: /lehre|ausbildung|kauf|fachang/i.test(`${b.ausbild || ''}`) && !/hochschul|studium|diplom|bachelor|master/i.test(`${b.ausbild || ''}`) ? 'lehre' : 'hochschule',
      });
      if (b.usernr) karte.betreuer.set(String(b.usernr).trim(), id);
      if (b.kzeichen) karte.betreuer.set(String(b.kzeichen).trim(), id);
      alt('betreuer', b.usernr, null, b);
      zaehle('Betreuer');
    }
    if (betreuerZeilen.length) bericht.pruefen.push('Bitte bei jedem Betreuer unter Einstellungen › Betreuer die Vergütungsstufe (1 oder 2) und das Datum der Feststellung eintragen. Ohne Stufe kann keine VBVG-Abrechnung erstellt werden.');

    // ---- Gerichte + Rechtspfleger ----
    fortschritt('Gerichte');
    for (const g of tabelle(dateien, 'gericht')) {
      const id = neu('adressen', {
        kategorie: 'Gericht', firma: s(g.name1) || 'Gericht (ohne Namen)', abteilung: s(g.name2), strasse: s(g.strasse), plz: s(g.plz), ort: s(g.ort),
        telefon: s(g.tel), fax: s(g.fax), email: s(g.email), web: s(g.http), notiz: s(g.bemerkung), alt_id: `G:${g.gnr}`,
      });
      karte.gericht.set(String(g.gnr).trim(), { id, name: s(g.name1), strasse: s(g.strasse), plz: s(g.plz), ort: s(g.ort) });
      alt('gericht', g.gnr, null, g);
      zaehle('Gerichte');
    }
    for (const p of tabelle(dateien, 'gerichta')) {
      const ger = karte.gericht.get(String(p.gnr || '').trim());
      const id = neu('adressen', {
        kategorie: 'Gericht', firma: ger?.name || null, abteilung: s(p.abteilung) || s(p.funktion), anrede: s(p.anrede), titel: s(p.titel),
        vorname: s(p.vorname), nachname: s(p.name) || s(p.funktion) || 'Ansprechpartner', zusatz: s(p.zimmer) ? `Zimmer ${s(p.zimmer)}` : null,
        strasse: ger?.strasse, plz: ger?.plz, ort: ger?.ort, telefon: s(p.tel), mobil: s(p.handy), fax: s(p.fax), email: s(p.email), notiz: s(p.bemerkung), alt_id: `GA:${p.gnra}`,
      });
      karte.gerichtPerson.set(String(p.gnra).trim(), id);
      alt('gerichta', p.gnra, null, p);
      zaehle('Ansprechpartner bei Gerichten');
    }

    // ---- Adressen + Ansprechpartner ----
    fortschritt('Adressen');
    const adressInfo = new Map();
    for (const a of tabelle(dateien, 'adress')) {
      const id = neu('adressen', {
        kategorie: s(a.kat) || 'Sonstige', firma: s(a.name1) || 'Ohne Namen', zusatz: s(a.name2), strasse: s(a.strasse), plz: s(a.plz), ort: s(a.ort),
        telefon: s(a.tel), mobil: s(a.handy), fax: s(a.fax), email: s(a.email1), web: s(a.http), iban: s(a.iban), bic: s(a.bic), bank: s(a.bank),
        notiz: s(a.memo), alt_id: `A:${a.id}`,
      });
      karte.adresse.set(String(a.id).trim(), id);
      adressInfo.set(String(a.id).trim(), a);
      alt('adress', a.id, null, a);
      zaehle('Adressen');
    }
    for (const p of tabelle(dateien, 'adressa')) {
      const a = adressInfo.get(String(p.aid || '').trim());
      const id = neu('adressen', {
        kategorie: s(a?.kat) || 'Sonstige', firma: s(a?.name1), abteilung: s(p.abteilung), anrede: s(p.anrede), titel: s(p.titel),
        vorname: s(p.vorname), nachname: s(p.name) || s(p.funktion) || 'Ansprechpartner', zusatz: s(p.zusatz),
        strasse: s(a?.strasse), plz: s(a?.plz), ort: s(a?.ort), telefon: s(p.tel) || s(a?.tel), mobil: s(p.handy), fax: s(p.fax), email: s(p.email),
        notiz: s(p.anmerkung), alt_id: `AP:${p.pid}`,
      });
      karte.ansprech.set(String(p.pid).trim(), id);
      alt('adressa', p.pid, null, p);
      zaehle('Ansprechpartner');
    }

    // ---- Klienten + Betreuungsdaten ----
    fortschritt('Klienten');
    const klientX = new Map(tabelle(dateien, 'klient_x').map((x) => [String(x.id).trim(), x]));
    for (const k of tabelle(dateien, 'klient')) {
      const altId = String(k.id).trim();
      const ende = datum(k.g_ende);
      const tod = datum(k.toddat);
      let status = 'aktiv';
      if (k.archiv) status = 'archiviert';
      else if ((ende && ende < heute()) || tod) status = 'beendet';
      const id = neu('klienten', {
        nummer: s(k.klientnr) || s(k.aktenz), fallart: fallartAus(k.art), status,
        betreuer_id: karte.betreuer.get(String(k.pnr1 || '').trim()) || karte.betreuer.get(String(k.vonuser || '').trim()) || null,
        anrede: s(k.anrede), titel: s(k.titel), vorname: s(k.vorname), nachname: s(k.name) || 'Ohne Namen', geburtsname: s(k.gebname),
        geschlecht: k.geschlecht === 1 ? 'männlich' : k.geschlecht === 2 ? 'weiblich' : null,
        geburtsdatum: datum(k.gebdat), geburtsort: s(k.gebort), staatsangehoerigkeit: s(k.heimland), religion: s(k.religion), beruf: s(k.beruf),
        sterbedatum: tod, strasse: s(k.strasse), plz: s(k.plz), ort: s(k.ort), adresszusatz: s(k.adr_zusatz),
        telefon: s(k.tel), mobil: s(k.handy), email: s(k.email1), notfallkontakt: s(k.nottel),
        notiz: zusammen(k.info, k.bemerk, k.aktennot), alt_id: altId,
      });
      karte.klient.set(altId, id);
      alt('klient', altId, id, k);
      const x = klientX.get(altId);
      if (x) alt('klient_x', altId, id, x);

      const beginn = datum(k.g_beginn);
      if (beginn || s(k.g_geschnr) || k.gnr) {
        neu('verfahren', {
          klient_id: id,
          gericht_id: karte.gericht.get(String(k.gnr || '').trim())?.id || null,
          rechtspfleger_id: karte.gerichtPerson.get(String(k.gnra1 || '').trim()) || null,
          aktenzeichen: s(k.g_geschnr), betreuung_beginn: beginn, bestellt_am: beginn, ende,
          ueberpruefung_bis: datum(x?.g_npruef),
          aufgabenkreise: JSON.stringify([]),
          bemerkung: zusammen(x?.g_wirkung, x?.g_bemerk),
        });
        zaehle('Betreuungsverfahren');
      }
      if (beginn && fallartAus(k.art) === 'betreuung') {
        const mittellos = k.entnahme === 1;
        const stationaer = k.heim === 1;
        neu('verguetungsstatus', { klient_id: id, ab: beginn, mittellos: mittellos ? 1 : 0, stationaer: stationaer ? 1 : 0, bemerkung: 'Aus BdB at work übernommen – bitte prüfen' });
        if (status === 'aktiv') bericht.pruefen.push(`${s(k.name)}, ${s(k.vorname) || ''}: Wohnform „${stationaer ? 'stationär' : 'andere Wohnform'}“, ${mittellos ? 'mittellos' : 'nicht mittellos'} – bitte in der Akte bestätigen.`);
      }
      zaehle('Klienten');
    }
    const kid = (v) => karte.klient.get(String(v || '').trim()) || null;

    // ---- Beteiligte / Beziehungen ----
    fortschritt('Beteiligte');
    for (const c of tabelle(dateien, 'klient_c')) {
      const klient = kid(c.kid);
      const adresse = karte.ansprech.get(String(c.pid || '').trim()) || karte.adresse.get(String(c.aid || '').trim());
      if (!klient || !adresse) { alt('klient_c', c.cid, klient, c); continue; }
      neu('beteiligte', { klient_id: klient, adresse_id: adresse, rolle: s(c.art) || s(c.kat), aktenzeichen: s(c.az) || s(c.vwnr), von: datum(c.startdat), bis: datum(c.enddat), bemerkung: s(c.bemerkung) });
      alt('klient_c', c.cid, klient, c);
      zaehle('Beteiligte');
    }

    // ---- Notizen ----
    fortschritt('Aktennotizen');
    for (const n of tabelle(dateien, 'klient_d')) {
      const klient = kid(n.id);
      const text = s(n.inhalt);
      if (!klient || !text) { alt('klient_d', n.did, klient, n); continue; }
      neu('notizen', { klient_id: klient, datum: datum(n.lastdate) || datum(n.moddate) || heute(), art: 'Aktennotiz', betreff: s(n.thema), text });
      alt('klient_d', n.did, klient, n);
      zaehle('Aktennotizen');
    }
    for (const n of tabelle(dateien, 'klient_n')) {
      const klient = kid(n.id);
      const text = s(n.inhalt) || s(n.pkinhalt);
      if (!klient || !text) { alt('klient_n', n.nid, klient, n); continue; }
      neu('notizen', { klient_id: klient, datum: datum(n.datum) || datum(n.moddate) || heute(), uhrzeit: s(n.zeit)?.slice(0, 5) || null, art: 'Aktennotiz', betreff: s(n.bericht), text });
      alt('klient_n', n.nid, klient, n);
      zaehle('Aktennotizen');
    }

    // ---- Wiedervorlagen ----
    fortschritt('Wiedervorlagen');
    for (const v of tabelle(dateien, 'vorlage')) {
      const klient = kid(v.id);
      const faellig = datum(v.frist) || datum(v.datum) || datum(v.beginn);
      const betreff = s(v.betreff) || s(v.text)?.slice(0, 60);
      if (!faellig || !betreff) { alt('vorlage', v.vnr, klient, v); continue; }
      neu('wiedervorlagen', {
        klient_id: klient, faellig, betreff, text: zusammen(v.text, v.notizen),
        prioritaet: v.prio === 1 ? 1 : v.prio === 3 ? 3 : 2,
        erledigt_am: Number(v.proz) >= 100 ? (datum(v.moddate) || faellig) : null,
        betreuer_id: karte.betreuer.get(String(v.user || '').trim()) || null,
      });
      alt('vorlage', v.vnr, klient, v);
      zaehle('Wiedervorlagen');
    }

    // ---- Termine ----
    fortschritt('Termine');
    const zeit = (min) => (min === null || min === undefined || min < 0 || min >= 1440) ? null : `${String(Math.floor(min / 60)).padStart(2, '0')}:${String(min % 60).padStart(2, '0')}`;
    for (const t of tabelle(dateien, 'termine')) {
      const d = datum(t.datum);
      const titel = s(t.betreff) || s(t.text)?.slice(0, 60);
      if (!d || !titel) { alt('termine', t.id, kid(t.klient), t); continue; }
      neu('termine', {
        klient_id: kid(t.klient), datum: d, von: zeit(t.start), bis: t.dauer ? zeit((t.start || 0) + t.dauer) : null, titel, notiz: s(t.text),
        betreuer_id: karte.betreuer.get(String(t.user || '').trim()) || null,
      });
      alt('termine', t.id, kid(t.klient), t);
      zaehle('Termine');
    }

    // ---- Konten + Buchungen ----
    fortschritt('Konten und Buchungen');
    const buchungen = tabelle(dateien, 'buchung');
    const ersteBuchung = new Map();
    for (const b of buchungen) {
      const d = datum(b.datum) || datum(b.valuta);
      const k = String(b.ktoid || '').trim();
      if (d && (!ersteBuchung.has(k) || d < ersteBuchung.get(k))) ersteBuchung.set(k, d);
    }
    for (const k of tabelle(dateien, 'konten')) {
      const klient = kid(k.id);
      const ktoid = String(k.ktoid).trim();
      if (!klient) { alt('konten', ktoid, null, k); continue; }
      const anfang = datum(k.anlage) || ersteBuchung.get(ktoid) || '2000-01-01';
      const id = neu('konten', {
        klient_id: klient, bezeichnung: s(k.bezeich) || s(k.kurzbez) || s(k.bank) || 'Konto', art: k.type === 2 ? 'Barkasse' : 'Girokonto',
        bank: s(k.bank), iban: s(k.iban)?.replace(/\s/g, '') || null, bic: s(k.bic), inhaber: s(k.inhaber),
        anfangsdatum: anfang, anfangsbestand_cent: cent(k.anfsaldo, k.euro, anfang), aufgeloest_am: k.off ? (datum(k.abgleich) || null) : null,
        notiz: zusammen(k.memo, s(k.ktonr) ? `Alte Kontonummer ${s(k.ktonr)}, BLZ ${s(k.blz) || '–'}` : null), alt_id: ktoid,
      });
      karte.konto.set(ktoid, id);
      alt('konten', ktoid, klient, k);
      zaehle('Konten');
    }
    for (const b of buchungen) {
      const konto = karte.konto.get(String(b.ktoid || '').trim());
      const d = datum(b.datum) || datum(b.valuta);
      if (!konto || !d) continue;
      neu('buchungen', {
        konto_id: konto, datum: d, betrag_cent: cent(b.betrag, b.euro, d), gegenpartei: s(b.ename),
        verwendungszweck: [s(b.buchtext), s(b.vwz1), s(b.vwz2), s(b.memoonl)].filter(Boolean).join(' ') || null,
        kategorie: b.umbuch ? 'Umbuchung' : null, beleg: s(b.beleg) || s(b.auszug), import_schluessel: `bdb:${b.bid}`,
      });
      zaehle('Buchungen');
    }
    db.ausfuehren("INSERT INTO altdaten (tabelle, alt_id, daten) VALUES ('buchung', NULL, ?)", [JSON.stringify({ anzahl: buchungen.length, hinweis: 'Buchungen vollständig in Tabelle buchungen übernommen (import_schluessel bdb:<bid>)' })]);

    // ---- Vermögensverzeichnis ----
    fortschritt('Vermögen');
    for (const v of tabelle(dateien, 'vermverz')) {
      const klient = kid(v.id);
      const bez = s(v.text) || s(v.feld1);
      if (!klient || !bez) { alt('vermverz', v.vid, klient, v); continue; }
      const c = cent(v.betrag, v.euro, datum(v.datum));
      neu('vermoegen', {
        klient_id: klient, art: c < 0 || String(v.vae || '').toUpperCase() === 'S' ? 'Verbindlichkeit' : 'Sonstiges',
        bezeichnung: bez, wert_cent: Math.abs(c), bewertet_am: datum(v.datum), notiz: zusammen(v.info, v.feld2),
      });
      alt('vermverz', v.vid, klient, v);
      zaehle('Vermögenswerte');
    }

    // ---- Regelmäßige Einnahmen / Ausgaben ----
    for (const h of tabelle(dateien, 'klient_h')) {
      const klient = kid(h.id);
      const art = s(h.art) || s(h.kategorie);
      if (!klient || !art) { alt('klient_h', h.hid, klient, h); continue; }
      neu('zahlungen', {
        klient_id: klient, richtung: h.einnahme ? 'einnahme' : 'ausgabe', art, betrag_cent: Math.abs(cent(h.betrag, h.euro, datum(h.von))),
        rhythmus: 'monatlich', von: datum(h.von), bis: datum(h.bis), notiz: s(h.info),
      });
      alt('klient_h', h.hid, klient, h);
      zaehle('Regelmäßige Zahlungen');
    }

    // ---- Leistungen (Zeiterfassung) ----
    for (const l of tabelle(dateien, 'klient_l')) {
      const klient = kid(l.kid) || kid(l.id);
      const d = datum(l.datum);
      if (!klient || !d) { alt('klient_l', l.leis_id, klient, l); continue; }
      neu('leistungen', {
        klient_id: klient, datum: d, taetigkeit: [s(l.leistung), s(l.text)].filter(Boolean).join(' – ') || 'Tätigkeit',
        minuten: Math.max(0, Math.round(Number(l.min) || 0)), kilometer: Math.max(0, Number(l.km) || 0),
        betreuer_id: karte.betreuer.get(String(l.user || '').trim()) || null,
      });
      alt('klient_l', l.leis_id, klient, l);
      zaehle('Leistungen');
    }

    // ---- Alte Rechnungen ----
    fortschritt('Rechnungen');
    for (const r of tabelle(dateien, 'rechnung')) {
      const klient = kid(r.patnr);
      const d = datum(r.redatum) || datum(r.bis);
      if (!klient || !d) { alt('rechnung', r.nr, klient, r); continue; }
      const brutto = cent(r.rebrutto, r.reuro, d);
      let nummer = s(r.crenummer) || (r.renummer ? String(r.renummer) : null) || `ALT-${r.nr}`;
      if (db.wert('SELECT 1 FROM abrechnungen WHERE nummer = ?', [nummer])) nummer = `ALT-${r.nr}-${neueId().slice(0, 4)}`;
      neu('abrechnungen', {
        klient_id: klient, nummer, art: 'frei', von: datum(r.von), bis: datum(r.bis), zahler: 'sonstige',
        positionen: JSON.stringify([{ text: `Übernommen aus BdB at work (${s(r.abrtype) || 'Rechnung'})`, cent: brutto }]),
        netto_cent: cent(r.renetto, r.reuro, d), ust_cent: cent(r.reust, r.reuro, d), brutto_cent: brutto,
        datum: d, bezahlt_am: datum(r.bezdat), bezahlt_cent: r.bezahlt ? cent(r.bezahlt, r.bezeuro, datum(r.bezdat)) : null,
        bemerkung: s(r.memo),
      });
      alt('rechnung', r.nr, klient, r);
      zaehle('Rechnungen');
    }

    // ---- Alles Übrige nur als Altdaten sichern ----
    const bekannt = new Set(['mandant', 'betreuer', 'user', 'gericht', 'gerichta', 'adress', 'adressa', 'klient', 'klient_x', 'klient_c', 'klient_d', 'klient_n', 'vorlage', 'termine', 'konten', 'buchung', 'vermverz', 'klient_h', 'klient_l', 'rechnung']);
    for (const t of tabellenImOrdner(dateien)) {
      if (bekannt.has(t)) continue;
      let zeilen;
      try { zeilen = tabelle(dateien, t); } catch (e) { bericht.hinweise.push(`Tabelle ${t.toUpperCase()} konnte nicht gelesen werden: ${e.message}`); continue; }
      for (const z of zeilen) alt(t, z.id ?? null, kid(z.id) || kid(z.kid), z);
      if (zeilen.length) zaehle('Weitere Alt-Datensätze (nur gesichert)', zeilen.length);
    }
    db.einstellungSetzen('bdb_import_am', heute());
  });

  return bericht;
}
