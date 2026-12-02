// Einstellungen: Büro, Betreuer, Sicherung, Datenübernahme, Darstellung, Info.

import * as db from '../db.js';
import { kopf, tabelle, aktionen, formularDialog, knopf, anzeige, toast, bestaetigen, formular, formularLesen, formularVerdrahten, meldung, dialog } from '../ui.js';
import { esc, euro, datumDE, heute, vollerName } from '../util.js';
import { ANREDEN } from '../listen.js';
import { pauschalenTabelle, RECHTSSTAND, STUNDENSAETZE, EHRENAMT_PAUSCHALE_CENT, VERFAHRENSBEISTAND_CENT, VERFAHRENSBEISTAND_WEITERES_KIND_CENT } from '../vbvg.js';
import { importieren, istBdbOrdner } from '../bdbimport.js';
import { sicherungErstellen, sicherungEinspielen } from '../sicherung.js';
import { neuLaden, app, gehe } from '../main.js';

const REITER = [['hilfe', 'Erste Schritte'], ['buero', 'Büro'], ['betreuer', 'Betreuer'], ['sicherung', 'Sicherung'], ['uebernahme', 'Datenübernahme'], ['darstellung', 'Darstellung'], ['info', 'Info & Recht']];

export async function anzeigen(w, { reiter = 'buero' }) {
  w.innerHTML = `<div class="innen">${kopf('Einstellungen')}
    <nav class="reiter">${REITER.map(([r, t]) => `<a href="#/einstellungen/${r}" class="${r === reiter ? 'aktiv' : ''}">${t}</a>`).join('')}</nav>
    <div id="einst"></div></div>`;
  const z = w.querySelector('#einst');
  ({ hilfe, buero, betreuer, sicherung, uebernahme, darstellung, info }[reiter] || buero)(z);
}

function hilfe(z) {
  const schritt = (n, titel, text, link) => `<li><b>${titel}</b><br>${text}${link ? ` <a href="${link}">→ öffnen</a>` : ''}</li>`;
  z.innerHTML = `<section class="karte"><header><h2>Erste Schritte</h2></header><ol class="anleitung">
    ${schritt(1, 'Büro und Betreuer prüfen', 'Briefkopf, Bankverbindung und bei jedem Betreuer die Vergütungsstufe (1 oder 2) mit Datum eintragen.', '#/einstellungen/betreuer')}
    ${schritt(2, 'Alte Daten übernehmen (falls bisher „BdB at work“)', 'Einmalig den alten Datenordner wählen – alles wird übernommen, nichts geht verloren.', '#/einstellungen/uebernahme')}
    ${schritt(3, 'Klienten anlegen oder prüfen', 'In jeder Akte unter „Betreuung“: Gericht, Aktenzeichen, Beginn, Aufgabenkreise und den Vergütungsstatus (Wohnform, mittellos ja/nein).', '#/klienten')}
    ${schritt(4, 'Täglich: Übersicht', 'Zeigt fällige Wiedervorlagen, Termine, ablaufende Überprüfungsfristen und abrechenbare Quartale.', '#/start')}
    ${schritt(5, 'Alle drei Monate: Abrechnen', 'Unter „Abrechnung“ stehen alle abrechenbaren Quartale, sortiert nach Ablauf der 15-Monats-Frist. Ein Klick berechnet die Fallpauschalen und erstellt den Antrag als PDF.', '#/abrechnung')}
    ${schritt(6, 'Vermögen', 'Konten anlegen, Kontoauszüge (CSV oder CAMT von der Bank) einlesen, Kategorien vorschlagen lassen – die Rechnungslegung und das Vermögensverzeichnis entstehen dann auf Knopfdruck.', '')}
    ${schritt(7, 'Briefe', 'In der Akte unter „Schreiben“ eine Vorlage wählen – Name, Anschrift, Aktenzeichen usw. werden automatisch eingesetzt. Fehlende Angaben werden gelb markiert.', '#/vorlagen')}
    ${schritt(8, 'Sicherung', 'Gespeichert wird automatisch. Zusätzlich regelmäßig „Sicherung jetzt erstellen“ auf einen USB-Stick oder ein Netzlaufwerk.', '#/einstellungen/sicherung')}
  </ol></section>
  <section class="karte"><header><h2>Gut zu wissen</h2></header><ul>
    <li>Pflichtfelder sind mit <span class="pflicht">*</span> markiert. Ohne sie wird nicht gespeichert – so entstehen keine unvollständigen Akten.</li>
    <li>Leere Angaben werden überall als „–“ angezeigt.</li>
    <li>Ein Klick auf eine Tabellenzeile öffnet den Eintrag zum Bearbeiten.</li>
    <li>Auf dem iPhone sind die Daten getrennt von Windows. Übertragen geht über „Sicherung erstellen“ und „Sicherung zurückspielen“.</li>
    <li>Mehrere Arbeitsplätze: den Datenordner auf ein Netzlaufwerk legen (Einstellungen › Sicherung). Immer nur an einem PC gleichzeitig arbeiten – das Programm warnt, wenn der Ordner schon geöffnet ist.</li>
  </ul></section>`;
}

const BUERO_FELDER = [
  { name: 'buero_name', label: 'Name des Büros', pflicht: true, breite: 'voll' },
  { name: 'buero_name2', label: 'Zusatz (z. B. „Rechtliche Betreuungen“)', breite: 'voll' },
  { name: 'buero_strasse', label: 'Straße und Hausnummer', pflicht: true },
  { name: 'buero_plz', label: 'PLZ', pflicht: true, breite: 'drittel', pruefen: (v) => (v && !/^\d{5}$/.test(v) ? 'Fünf Ziffern' : null) },
  { name: 'buero_ort', label: 'Ort', pflicht: true, breite: 'drittel' },
  { name: 'buero_telefon', label: 'Telefon', typ: 'tel' },
  { name: 'buero_email', label: 'E-Mail', typ: 'email' },
  { typ: 'ueberschrift', text: 'Bankverbindung für Vergütungen' },
  { name: 'buero_bank', label: 'Bank' },
  { name: 'buero_iban', label: 'IBAN', typ: 'iban' },
  { name: 'buero_bic', label: 'BIC' },
  { typ: 'ueberschrift', text: 'Steuer & Rechnungen' },
  { name: 'buero_steuernummer', label: 'Steuernummer' },
  { name: 'buero_ustid', label: 'USt-IdNr.' },
  { name: 'rechnung_praefix', label: 'Kürzel vor Rechnungsnummern', hilfe: 'z. B. „R“ ergibt R2026-0001', breite: 'drittel' },
  { name: 'ust_stundensatz', label: 'Umsatzsteuer auf Stundensätze in %', typ: 'zahl', min: 0, max: 19, breite: 'drittel', hilfe: '0 bei Befreiung (§ 4 Nr. 16 UStG) oder Kleinunternehmer' },
];

function buero(z) {
  const e = db.einstellungenAlle();
  z.innerHTML = `<section class="karte"><header><h2>Büro & Briefkopf</h2></header>${formular(BUERO_FELDER, { rechnung_praefix: 'R', ust_stundensatz: '0', ...e })}
    <div class="aktionen" style="margin-top:16px">${knopf('Speichern', 'speichern', 'haupt')}</div></section>`;
  formularVerdrahten(z);
  aktionen(z, {
    speichern: () => {
      const r = formularLesen(z, BUERO_FELDER);
      if (!r.ok) { toast('Bitte die markierten Felder prüfen.', 'fehler'); return; }
      db.transaktion(() => { for (const [k, v] of Object.entries(r.werte)) db.einstellungSetzen(k, v === null ? '' : String(v)); });
      toast('Gespeichert');
    },
  });
}

function betreuer(z) {
  const liste = db.alle('SELECT * FROM betreuer ORDER BY aktiv DESC, nachname');
  z.innerHTML = `<section class="karte"><header><h2>Betreuerinnen & Betreuer</h2>${knopf('+ Neu', 'neu', 'haupt klein')}</header>
    ${tabelle([
      { titel: 'Name', wert: (b) => `<b>${esc(vollerName(b))}</b>${b.kuerzel ? ` <span class="klein">(${esc(b.kuerzel)})</span>` : ''}${b.aktiv ? '' : ' <span class="marke-chip">inaktiv</span>'}` },
      { titel: 'Vergütungsstufe', wert: (b) => {
        const s = db.alle('SELECT * FROM betreuer_stufe WHERE betreuer_id = ? ORDER BY ab DESC', [b.id]);
        return s.length ? s.map((x, i) => `<span class="marke-chip ${i === 0 ? 'blau' : ''}">Stufe ${x.stufe} ab ${datumDE(x.ab)}</span>`).join(' ') : '<span class="marke-chip rot">fehlt – keine VBVG-Abrechnung möglich</span>';
      } },
      { titel: 'Stundensatz', wert: (b) => esc(euro(STUNDENSAETZE[b.qualifikation]?.cent)) },
      { titel: 'Klienten', klasse: 'rechts', wert: (b) => String(db.wert("SELECT COUNT(*) FROM klienten WHERE betreuer_id = ? AND status = 'aktiv'", [b.id])) },
    ], liste, { zeilenAttr: (b) => `data-betreuer="${b.id}" data-link` })}</section>`;
  aktionen(z, { neu: () => bearbeiten({ aktiv: 1, qualifikation: 'hochschule' }) });
  z.addEventListener('click', (e) => { const tr = e.target.closest('tr[data-betreuer]'); if (tr) bearbeiten(db.holen('betreuer', tr.dataset.betreuer)); });

  async function bearbeiten(b) {
    const neu = !b.id;
    const stufen = neu ? [] : db.alle('SELECT * FROM betreuer_stufe WHERE betreuer_id = ? ORDER BY ab', [b.id]);
    const felder = [
      { name: 'anrede', label: 'Anrede', typ: 'auswahl', optionen: ANREDEN, breite: 'drittel' },
      { name: 'titel', label: 'Titel', breite: 'drittel' },
      { name: 'kuerzel', label: 'Kürzel', breite: 'drittel' },
      { name: 'vorname', label: 'Vorname', pflicht: true }, { name: 'nachname', label: 'Nachname', pflicht: true },
      { name: 'telefon', label: 'Telefon', typ: 'tel' }, { name: 'email', label: 'E-Mail', typ: 'email' },
      { name: 'registriernummer', label: 'Registrierung (§ 24 BtOG)', hilfe: 'Stammbehörde / Registriernummer' },
      { name: 'qualifikation', label: 'Qualifikation für Stundensätze (§ 3 VBVG)', typ: 'auswahl', pflicht: true, optionen: Object.fromEntries(Object.entries(STUNDENSAETZE).map(([k, s]) => [k, `${euro(s.cent)} – ${s.text}`])) },
      { name: 'aktiv', label: 'Status', typ: 'ja', text: 'Aktiv' },
      { typ: 'ueberschrift', text: 'Vergütungsstufe nach § 8 VBVG' },
      { typ: 'hinweis', html: stufen.length ? `Bisher: ${stufen.map((s) => `Stufe ${s.stufe} ab ${datumDE(s.ab)}`).join(', ')}. Eine neue Feststellung unten eintragen, eine falsche über „Stufen bearbeiten“ korrigieren.` : 'Noch keine Stufe eingetragen.' },
      { name: 'neue_stufe', label: neu ? 'Vergütungsstufe' : 'Neue Feststellung: Stufe', typ: 'auswahl', pflicht: neu, optionen: { 2: 'Stufe 2 – Hochschulabschluss oder vergleichbar', 1: 'Stufe 1 – übrige' } },
      { name: 'neue_stufe_ab', label: 'gilt ab (Antragstellung)', typ: 'datum', pflicht: neu, pruefen: (v, w) => (w.neue_stufe && !v ? 'Bitte Datum angeben' : null) },
      { name: 'notiz', label: 'Notiz', typ: 'mehrzeilig', breite: 'voll', zeilen: 2 },
    ];
    const r = await formularDialog(neu ? 'Neuer Betreuer' : 'Betreuer bearbeiten', felder, b, { breit: true, loeschen: !neu && !db.wert('SELECT COUNT(*) FROM klienten WHERE betreuer_id = ?', [b.id]) });
    if (!r) return;
    if (r === '__loeschen') { db.loeschen('betreuer', b.id); neuLaden(); return; }
    const { neue_stufe: st, neue_stufe_ab: ab, ...rest } = r;
    let id = b.id;
    if (neu) id = db.einfuegen('betreuer', rest); else db.aendern('betreuer', b.id, rest);
    if (st && ab) {
      if (db.wert('SELECT 1 FROM betreuer_stufe WHERE betreuer_id = ? AND ab = ?', [id, ab])) db.ausfuehren('UPDATE betreuer_stufe SET stufe = ? WHERE betreuer_id = ? AND ab = ?', [Number(st), id, ab]);
      else db.einfuegen('betreuer_stufe', { betreuer_id: id, ab, stufe: Number(st) });
    }
    if (!neu && stufen.length && await bestaetigen('Möchten Sie eingetragene Stufen korrigieren oder löschen?', { ja: 'Stufen bearbeiten', nein: 'Nein, fertig' })) await stufenBearbeiten(id);
    toast('Gespeichert');
    neuLaden();
  }

  async function stufenBearbeiten(id) {
    const stufen = db.alle('SELECT * FROM betreuer_stufe WHERE betreuer_id = ? ORDER BY ab', [id]);
    const { wert, box } = await dialog({
      titel: 'Vergütungsstufen korrigieren', breit: true,
      inhalt: `<p class="klein">Häkchen entfernen = Eintrag löschen.</p>${stufen.map((s) => `<div class="formular" style="margin-bottom:8px"><div class="feld drittel"><label class="schalter"><input type="checkbox" class="behalten" data-id="${s.id}" checked><span>behalten</span></label></div><div class="feld drittel"><select class="st" data-id="${s.id}"><option value="1"${s.stufe === 1 ? ' selected' : ''}>Stufe 1</option><option value="2"${s.stufe === 2 ? ' selected' : ''}>Stufe 2</option></select></div><div class="feld drittel"><input type="date" class="ab" data-id="${s.id}" value="${s.ab}"></div></div>`).join('')}`,
      knoepfe: [{ text: 'Abbrechen', wert: '__abbruch' }, { text: 'Übernehmen', wert: 'ok', art: 'haupt' }],
    });
    if (wert !== 'ok') return;
    db.transaktion(() => {
      for (const s of stufen) {
        if (!box.querySelector(`.behalten[data-id="${s.id}"]`).checked) { db.loeschen('betreuer_stufe', s.id); continue; }
        const ab = box.querySelector(`.ab[data-id="${s.id}"]`).value || s.ab;
        db.aendern('betreuer_stufe', s.id, { stufe: Number(box.querySelector(`.st[data-id="${s.id}"]`).value), ab });
      }
    });
  }
}

let SQL = null;
async function sqlFabrik() {
  if (!SQL) SQL = await window.initSqlJs({ locateFile: (f) => `vendor/${f}` });
  return SQL;
}

async function sicherung(z) {
  const inf = await app.plattform.info();
  const letzte = db.einstellung('letzte_sicherung');
  z.innerHTML = `
    <section class="karte"><header><h2>Automatische Sicherung</h2></header>
      <p>Die Daten werden nach jeder Änderung sofort gespeichert. ${app.plattform.name === 'windows' ? 'Zusätzlich legt das Programm jeden Tag automatisch eine Sicherungskopie im Datenordner an (die letzten 60 Tage werden aufbewahrt).' : app.plattform.name === 'ios' ? 'Zusätzlich wird jeden Tag eine Sicherungskopie in der App abgelegt.' : ''}</p>
      <dl class="kv"><dt>Datenordner</dt><dd>${esc(inf.datenordner || '')}</dd><dt>Letzte eigene Sicherung</dt><dd>${letzte ? esc(datumDE(letzte)) : '<span class="marke-chip gelb">noch nie</span>'}</dd></dl>
      ${app.plattform.datenordnerOeffnen ? `<div class="aktionen" style="margin-top:10px">${knopf('Datenordner öffnen', 'ordner', 'klein')}${knopf('Datenordner verlegen …', 'verlegen', 'klein')}</div>` : ''}
    </section>
    <section class="karte"><header><h2>Sicherung auf USB-Stick, Netzlaufwerk oder in die Cloud</h2></header>
      <p>Erstellt <b>eine einzige Datei</b> mit allen Daten und Dokumenten. Damit können Sie den Bestand auch auf einen anderen PC oder aufs iPhone übertragen.</p>
      <div class="aktionen">${knopf('Sicherung jetzt erstellen', 'sichern', 'haupt')}</div>
    </section>
    <section class="karte"><header><h2>Sicherung zurückspielen</h2></header>
      <div class="box warn">Achtung: Alle aktuellen Daten werden durch den Stand der Sicherung ersetzt.</div>
      <div class="aktionen">${knopf('Sicherung auswählen und zurückspielen …', 'zurueck', 'gefahr')}</div>
    </section>`;
  aktionen(z, {
    ordner: () => app.plattform.datenordnerOeffnen(),
    verlegen: async () => {
      if (!(await bestaetigen('Den Datenordner an einen anderen Ort verlegen (z. B. auf ein Netzlaufwerk)? Das Programm startet danach neu. Wichtig: Immer nur an einem PC gleichzeitig mit demselben Datenordner arbeiten.', { ja: 'Ordner wählen' }))) return;
      await db.jetztSpeichern();
      await app.plattform.datenordnerWechseln();
    },
    sichern: async () => {
      await db.jetztSpeichern();
      const { bytes, fehlend } = await sicherungErstellen(app.plattform, await sqlFabrik());
      const ok = await app.plattform.sicherungSpeichern(`Scheitler-Sicherung-${heute()}.scheitler`, bytes);
      if (ok === false) return;
      db.einstellungSetzen('letzte_sicherung', heute());
      toast(fehlend ? `Sicherung erstellt – ${fehlend} Dokument(e) fehlten auf der Festplatte.` : 'Sicherung erstellt', fehlend ? 'fehler' : 'ok');
      neuLaden();
    },
    zurueck: async () => {
      const bytes = await app.plattform.sicherungOeffnen();
      if (!bytes) return;
      if (!db.istGueltigeSicherung(bytes)) { toast('Die Datei ist keine Sicherung der Scheitler Software.', 'fehler'); return; }
      if (!(await bestaetigen('Wirklich alle aktuellen Daten durch die Sicherung ersetzen?', { gefahr: true, ja: 'Ja, ersetzen' }))) return;
      const r = await sicherungEinspielen(app.plattform, await sqlFabrik(), bytes);
      toast(`Sicherung zurückgespielt (${r.dokumente} Dokumente)`);
      gehe('/start');
    },
  });
}

let vorImport = null;
function uebernahme(z) {
  const schon = db.einstellung('bdb_import_am');
  z.innerHTML = `<section class="karte"><header><h2>Daten aus „BdB at work“ übernehmen</h2></header>
    <ol>
      <li>„BdB at work“ auf allen Rechnern <b>beenden</b>.</li>
      <li>Den Datenordner von BdB at work suchen – das ist der Ordner, in dem die Datei <b>KLIENT.DBF</b> liegt (im Windows-Explorer nach „KLIENT.DBF“ suchen, oft auf dem Server oder unter C:\\ProgramData).</li>
      <li>Hier auf „Datenordner wählen“ klicken und genau diesen Ordner auswählen.${app.plattform.name === 'ios' ? ' Auf dem iPhone: alle Dateien des Ordners (*.dbf und *.fpt) auswählen.' : ''}</li>
    </ol>
    <p>Übernommen werden: Büro, Betreuer, Gerichte und Rechtspfleger, Adressen und Ansprechpartner, Klienten mit Betreuungsdaten, Beteiligte, Aktennotizen, Wiedervorlagen, Termine, Konten mit allen Buchungen (DM-Beträge werden in Euro umgerechnet), Vermögensverzeichnis, regelmäßige Einnahmen/Ausgaben, Zeiterfassung und alte Rechnungen. <b>Alle übrigen Angaben</b> werden unverändert in der Akte unter „Altdaten“ gespeichert – es geht nichts verloren.</p>
    <p class="klein">Das alte Programm und seine Daten werden dabei nicht verändert.</p>
    ${schon ? `<div class="box warn">Am ${esc(datumDE(schon))} wurden bereits Daten übernommen. Eine zweite Übernahme würde alle Klienten doppelt anlegen. Bitte nur fortfahren, wenn Sie vorher eine Sicherung zurückgespielt haben.</div>` : ''}
    <div class="aktionen">${knopf('Datenordner wählen …', 'start', 'haupt')}${vorImport ? knopf('Letzte Übernahme rückgängig machen', 'rueckgaengig', 'gefahr') : ''}</div>
    <div id="importstatus" style="margin-top:14px"></div></section>`;
  const status = z.querySelector('#importstatus');
  aktionen(z, {
    start: async () => {
      const ordner = await app.plattform.ordnerLesen();
      if (!ordner) return;
      if (!istBdbOrdner(ordner.dateien)) { await meldung('Kein BdB-Datenordner', `<p>Im gewählten Ordner <b>${esc(ordner.pfad)}</b> liegt keine Datei KLIENT.DBF.</p><p>Bitte den Ordner wählen, in dem KLIENT.DBF, GERICHT.DBF, KONTEN.DBF usw. liegen.</p>`); return; }
      if (schon && !(await bestaetigen('Es wurden schon einmal Daten übernommen. Trotzdem noch einmal übernehmen?', { gefahr: true, ja: 'Trotzdem übernehmen' }))) return;
      await db.jetztSpeichern();
      vorImport = db.exportBytes();
      status.innerHTML = '<div class="box info">Daten werden übernommen … bitte warten.</div>';
      await new Promise((r) => setTimeout(r, 30));
      try {
        const bericht = importieren(ordner.dateien, { fortschritt: (t) => { status.innerHTML = `<div class="box info">Übernehme: ${esc(t)} …</div>`; } });
        await db.jetztSpeichern();
        status.innerHTML = `<div class="box ok"><b>Übernahme abgeschlossen.</b><ul>${Object.entries(bericht.anzahl).map(([k, v]) => `<li>${esc(k)}: ${v}</li>`).join('')}</ul></div>
          ${bericht.pruefen.length ? `<div class="box warn"><b>Bitte prüfen:</b><ul>${bericht.pruefen.map((p) => `<li>${esc(p)}</li>`).join('')}</ul></div>` : ''}
          ${bericht.hinweise.length ? `<div class="box info"><ul>${bericht.hinweise.map((p) => `<li>${esc(p)}</li>`).join('')}</ul></div>` : ''}
          <div class="aktionen">${knopf('Zu den Klienten', 'klienten', 'haupt')}${knopf('Übernahme rückgängig machen', 'rueckgaengig', 'gefahr')}</div>`;
      } catch (e) {
        status.innerHTML = `<div class="box fehler"><b>Die Übernahme ist fehlgeschlagen.</b> Es wurde nichts verändert.<br>${esc(e.message)}</div>`;
      }
    },
    klienten: () => gehe('/klienten'),
    rueckgaengig: async () => {
      if (!vorImport || !(await bestaetigen('Den Stand vor der Übernahme wiederherstellen?', { ja: 'Wiederherstellen', gefahr: true }))) return;
      await db.ersetzenDurch(vorImport);
      vorImport = null;
      toast('Übernahme rückgängig gemacht');
      neuLaden();
    },
  });
}

function darstellung(z) {
  const t = db.einstellung('thema', 'auto');
  z.innerHTML = `<section class="karte"><header><h2>Darstellung</h2></header>
    <div class="formular"><div class="feld"><label class="label" for="thema">Farben</label><select id="thema">
      <option value="auto"${t === 'auto' ? ' selected' : ''}>Wie das Betriebssystem</option><option value="light"${t === 'light' ? ' selected' : ''}>Hell</option><option value="dark"${t === 'dark' ? ' selected' : ''}>Dunkel</option></select></div></div></section>`;
  z.querySelector('#thema').addEventListener('change', (e) => {
    db.einstellungSetzen('thema', e.target.value);
    if (e.target.value === 'auto') delete document.documentElement.dataset.theme; else document.documentElement.dataset.theme = e.target.value;
  });
}

async function info(z) {
  const inf = await app.plattform.info();
  z.innerHTML = `<section class="karte"><header><h2>Scheitler Software</h2></header>
      <dl class="kv"><dt>Version</dt><dd>${esc(inf.version || window.SCHEITLER_VERSION)}</dd><dt>Plattform</dt><dd>${esc(app.plattform.bezeichnung)}</dd>
      <dt>Klienten</dt><dd>${db.wert('SELECT COUNT(*) FROM klienten')}</dd><dt>Buchungen</dt><dd>${db.wert('SELECT COUNT(*) FROM buchungen')}</dd>
      <dt>Rechtsstand</dt><dd>${esc(RECHTSSTAND)}</dd></dl>
      <p class="klein">Kein Konto, kein Abo, keine Internetverbindung nötig. Alle Daten bleiben auf Ihrem Gerät.</p></section>
    <section class="karte"><header><h2>Fallpauschalen (Anlage zu § 8 Abs. 1 VBVG)</h2></header>
      ${tabelle([
        { titel: 'Nr.', wert: (r) => esc(r.nr) }, { titel: 'Stufe', wert: (r) => String(r.stufe) },
        { titel: 'Vermögen', wert: (r) => (r.mittellos ? 'mittellos' : 'nicht mittellos') }, { titel: 'Wohnform', wert: (r) => (r.stationaer ? 'stationär' : 'andere') },
        { titel: 'Dauer', wert: (r) => (r.ab13 ? 'ab 13. Monat' : 'Monat 1–12') }, { titel: 'Monat', klasse: 'rechts', wert: (r) => euro(r.cent) },
      ], pauschalenTabelle())}
      <p class="klein">Stundensätze § 3 VBVG: ${Object.values(STUNDENSAETZE).map((s) => euro(s.cent)).join(' / ')} · Aufwandspauschale § 1878 BGB: ${euro(EHRENAMT_PAUSCHALE_CENT)} pro Jahr · Verfahrensbeistand § 158c FamFG: ${euro(VERFAHRENSBEISTAND_CENT)}, jedes weitere Kind ${euro(VERFAHRENSBEISTAND_WEITERES_KIND_CENT)} · Fahrtkosten § 5 JVEG: 0,42 €/km</p>
    </section>`;
}
