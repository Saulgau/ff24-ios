// Adressbuch: Gerichte, Behörden, Banken, Einrichtungen, Ärzte, Angehörige …

import * as db from '../db.js';
import { kopf, tabelle, aktionen, formularDialog, knopf, anzeige, toast, dialog } from '../ui.js';
import { esc, vollerName, ibanFormat } from '../util.js';
import { ADRESS_KATEGORIEN, ANREDEN } from '../listen.js';
import { neuLaden, app } from '../main.js';

export function adressName(a) {
  if (!a) return '';
  const person = vollerName({ titel: a.titel, vorname: a.vorname, nachname: a.nachname });
  return [a.firma, person].filter(Boolean).join(' – ') || '(ohne Namen)';
}

export function adressFelder() {
  return [
    { name: 'kategorie', label: 'Kategorie', typ: 'auswahl', pflicht: true, optionen: ADRESS_KATEGORIEN },
    { name: 'firma', label: 'Firma / Behörde / Einrichtung', pruefen: (v, w) => null },
    { name: 'abteilung', label: 'Abteilung', breite: 'voll' },
    { name: 'anrede', label: 'Anrede', typ: 'auswahl', optionen: ANREDEN, breite: 'drittel' },
    { name: 'titel', label: 'Titel', breite: 'drittel' },
    { name: 'vorname', label: 'Vorname', breite: 'drittel' },
    { name: 'nachname', label: 'Nachname (Ansprechpartner)', breite: 'zweidrittel' },
    { name: 'zusatz', label: 'Zusatz', breite: 'drittel', platzhalter: 'z. B. Zimmer 204' },
    { name: 'strasse', label: 'Straße / Postfach', breite: 'voll' },
    { name: 'plz', label: 'PLZ', breite: 'drittel', pruefen: (v) => (v && !/^\d{5}$/.test(v) ? 'Fünf Ziffern' : null) },
    { name: 'ort', label: 'Ort', breite: 'zweidrittel' },
    { name: 'telefon', label: 'Telefon', typ: 'tel', breite: 'drittel' },
    { name: 'mobil', label: 'Mobil', typ: 'tel', breite: 'drittel' },
    { name: 'fax', label: 'Fax', typ: 'tel', breite: 'drittel' },
    { name: 'email', label: 'E-Mail', typ: 'email' },
    { name: 'web', label: 'Internet' },
    { name: 'iban', label: 'IBAN (für Überweisungen)', typ: 'iban' },
    { name: 'bank', label: 'Bank' },
    { name: 'notiz', label: 'Notiz', typ: 'mehrzeilig', breite: 'voll', zeilen: 3 },
  ];
}

export async function adresseBearbeiten(a = {}) {
  const neu = !a.id;
  const benutzt = neu ? 0 : db.wert('SELECT (SELECT COUNT(*) FROM beteiligte WHERE adresse_id = ?) + (SELECT COUNT(*) FROM verfahren WHERE gericht_id = ? OR rechtspfleger_id = ?) + (SELECT COUNT(*) FROM klienten WHERE einrichtung_id = ?)', [a.id, a.id, a.id, a.id]);
  const felder = adressFelder();
  felder[1].pruefen = (v, w) => (!v && !w.nachname ? 'Bitte Firma oder Nachname angeben.' : null);
  const r = await formularDialog(neu ? 'Neue Adresse' : 'Adresse bearbeiten', felder, { kategorie: 'Sonstige', ...a }, { loeschen: !neu && !benutzt, breit: true });
  if (!r) return null;
  if (r === '__loeschen') { db.loeschen('adressen', a.id); toast('Gelöscht'); return '__geloescht'; }
  if (!r.firma && !r.nachname) return null;
  if (neu) { const id = db.einfuegen('adressen', r); toast('Adresse angelegt'); return id; }
  db.aendern('adressen', a.id, r);
  toast('Gespeichert');
  return a.id;
}

// Dialog: Adresse suchen und wählen (oder neu anlegen). Gibt die ID zurück.
export async function adresseWaehlen({ titel = 'Adresse wählen', kategorie = '' } = {}) {
  let gewaehlt = null;
  const zeichne = (box, text, kat) => {
    const t = `%${text.toLowerCase()}%`;
    const zeilen = db.alle(`SELECT * FROM adressen WHERE (? = '' OR kategorie = ?) AND lower(COALESCE(firma,'') || ' ' || COALESCE(vorname,'') || ' ' || COALESCE(nachname,'') || ' ' || COALESCE(ort,'')) LIKE ? ORDER BY kategorie, firma, nachname LIMIT 200`, [kat, kat, t]);
    box.querySelector('#wahlliste').innerHTML = tabelle([
      { titel: 'Name', wert: (a) => `<b>${esc(adressName(a))}</b>` },
      { titel: 'Kategorie', wert: (a) => esc(a.kategorie) },
      { titel: 'Ort', wert: (a) => anzeige(a.ort) },
    ], zeilen, { leer: 'Keine passende Adresse – legen Sie eine neue an.', zeilenAttr: (a) => `data-waehle="${esc(a.id)}" data-link` });
  };
  const { wert } = await dialog({
    titel, breit: true,
    inhalt: `<div class="suche"><input type="search" id="wahlsuche" placeholder="Suchen …"><select id="wahlkat"><option value="">Alle Kategorien</option>${ADRESS_KATEGORIEN.map((k) => `<option${k === kategorie ? ' selected' : ''}>${esc(k)}</option>`).join('')}</select></div><div id="wahlliste"></div>`,
    knoepfe: [{ text: 'Abbrechen', wert: '__abbruch' }, { text: '+ Neue Adresse', wert: 'neu', art: 'haupt' }],
    beimOeffnen: (box) => {
      const s = box.querySelector('#wahlsuche');
      const k = box.querySelector('#wahlkat');
      const neuZeichnen = () => zeichne(box, s.value, k.value);
      s.addEventListener('input', neuZeichnen);
      k.addEventListener('change', neuZeichnen);
      box.querySelector('#wahlliste').addEventListener('click', (e) => {
        const tr = e.target.closest('[data-waehle]');
        if (!tr) return;
        gewaehlt = tr.dataset.waehle;
        box.querySelector('[data-wert="__abbruch"]').click();
      });
      neuZeichnen();
    },
  });
  if (gewaehlt) return gewaehlt;
  if (wert === 'neu') {
    const id = await adresseBearbeiten({ kategorie: kategorie || 'Sonstige' });
    return id && id !== '__geloescht' ? id : null;
  }
  return null;
}

export async function anzeigen(w) {
  const filter = JSON.parse(sessionStorage.getItem('adressfilter') || '{"text":"","kat":""}');
  w.innerHTML = `<div class="innen">
    ${kopf('Adressen', `${knopf('+ Neue Adresse', 'neu', 'haupt')}${knopf('Liste drucken', 'drucken')}`)}
    <div class="suche"><input type="search" id="suchtext" placeholder="Suchen nach Name, Ort, Telefon …" value="${esc(filter.text)}">
    <select id="kat"><option value="">Alle Kategorien</option>${ADRESS_KATEGORIEN.map((k) => `<option${filter.kat === k ? ' selected' : ''}>${esc(k)}</option>`).join('')}</select></div>
    <div id="liste"></div></div>`;
  let zeilen = [];
  const laden = () => {
    const t = `%${filter.text.trim().toLowerCase()}%`;
    zeilen = db.alle(`SELECT a.*, (SELECT COUNT(*) FROM beteiligte b WHERE b.adresse_id = a.id) AS anzahl FROM adressen a
      WHERE (? = '' OR kategorie = ?) AND lower(COALESCE(firma,'') || ' ' || COALESCE(abteilung,'') || ' ' || COALESCE(vorname,'') || ' ' || COALESCE(nachname,'') || ' ' || COALESCE(ort,'') || ' ' || COALESCE(telefon,'') || ' ' || COALESCE(email,'')) LIKE ?
      ORDER BY kategorie, firma COLLATE NOCASE, nachname COLLATE NOCASE LIMIT 1000`, [filter.kat, filter.kat, t]);
    w.querySelector('#liste').innerHTML = `<p class="klein">${zeilen.length} Adressen</p>` + tabelle([
      { titel: 'Name', wert: (a) => `<b>${esc(a.firma || vollerName(a))}</b>${a.firma && a.nachname ? `<div class="klein">${esc(vollerName(a))}</div>` : ''}${a.abteilung ? `<div class="klein">${esc(a.abteilung)}</div>` : ''}` },
      { titel: 'Kategorie', wert: (a) => `<span class="marke-chip">${esc(a.kategorie)}</span>` },
      { titel: 'Anschrift', wert: (a) => anzeige([a.strasse, [a.plz, a.ort].filter(Boolean).join(' ')].filter(Boolean).join(', ')) },
      { titel: 'Telefon', wert: (a) => anzeige(a.telefon || a.mobil) },
      { titel: 'E-Mail', wert: (a) => (a.email ? `<a href="mailto:${esc(a.email)}">${esc(a.email)}</a>` : anzeige(null)) },
      { titel: 'Klienten', klasse: 'rechts', wert: (a) => String(a.anzahl) },
    ], zeilen, { leer: 'Keine Adressen gefunden.', zeilenAttr: (a) => `data-adresse="${esc(a.id)}" data-link` });
  };
  const sp = () => sessionStorage.setItem('adressfilter', JSON.stringify(filter));
  w.querySelector('#suchtext').addEventListener('input', (e) => { filter.text = e.target.value; sp(); laden(); });
  w.querySelector('#kat').addEventListener('change', (e) => { filter.kat = e.target.value; sp(); laden(); });
  w.querySelector('#liste').addEventListener('click', async (e) => {
    if (e.target.closest('a')) return;
    const tr = e.target.closest('[data-adresse]');
    if (tr && await adresseBearbeiten(db.holen('adressen', tr.dataset.adresse))) neuLaden();
  });
  laden();
  aktionen(w, {
    neu: async () => { if (await adresseBearbeiten({ kategorie: filter.kat || 'Sonstige' })) neuLaden(); },
    drucken: async () => {
      const { listeDokument } = await import('../druck.js');
      await app.plattform.drucken(listeDokument('Adressen', ['Name', 'Kategorie', 'Anschrift', 'Telefon', 'E-Mail', 'IBAN'],
        zeilen.map((a) => [adressName(a), a.kategorie, [a.strasse, [a.plz, a.ort].filter(Boolean).join(' ')].filter(Boolean).join(', '), a.telefon, a.email, a.iban ? ibanFormat(a.iban) : ''])), 'Adressen');
    },
  });
}
