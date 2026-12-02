// Briefvorlagen verwalten.

import * as db from '../db.js';
import { kopf, tabelle, aktionen, knopf, toast, dialog, bestaetigen } from '../ui.js';
import { esc } from '../util.js';
import { editorHtml, editorVerdrahten } from '../editor.js';
import { STANDARD_VORLAGEN } from '../platzhalter.js';
import { neuLaden } from '../main.js';

export async function anzeigen(w) {
  const liste = db.alle('SELECT * FROM vorlagen ORDER BY kategorie, name');
  w.innerHTML = `<div class="innen">
    ${kopf('Vorlagen', `${knopf('+ Neue Vorlage', 'neu', 'haupt')}${knopf('Mitgelieferte wiederherstellen', 'standard')}`, 'Vorlagen für Briefe. Platzhalter wie {{Klient.Name}} werden beim Erstellen eines Schreibens automatisch mit Daten aus der Akte gefüllt.')}
    <section class="karte">${tabelle([
      { titel: 'Kategorie', wert: (v) => `<span class="marke-chip">${esc(v.kategorie)}</span>` },
      { titel: 'Name', wert: (v) => `<b>${esc(v.name)}</b>${v.betreff ? `<div class="klein">${esc(v.betreff)}</div>` : ''}` },
      { titel: '', klasse: 'rechts', wert: (v) => `<button class="knopf klein" data-aktion="kopie" data-id="${v.id}">Kopieren</button>` },
    ], liste, { leer: 'Keine Vorlagen.', zeilenAttr: (v) => `data-vorlage="${v.id}" data-link` })}</section></div>`;
  aktionen(w, {
    neu: () => bearbeiten({ kategorie: 'Brief', inhalt: '<p>{{Empfaenger.Anrede}}</p><p></p><p>Mit freundlichen Grüßen</p><p><br>{{Betreuer.Name}}</p>' }),
    kopie: (d) => { const v = db.holen('vorlagen', d.id); db.einfuegen('vorlagen', { ...v, id: null, name: `${v.name} (Kopie)`, system: 0 }); toast('Kopiert'); neuLaden(); },
    standard: async () => {
      let n = 0;
      for (const v of STANDARD_VORLAGEN) if (!db.wert('SELECT 1 FROM vorlagen WHERE name = ?', [v.name])) { db.einfuegen('vorlagen', { ...v, system: 1 }); n++; }
      toast(n ? `${n} Vorlagen wiederhergestellt` : 'Alle mitgelieferten Vorlagen sind vorhanden.');
      neuLaden();
    },
  });
  w.addEventListener('click', (e) => { if (e.target.closest('button')) return; const tr = e.target.closest('tr[data-vorlage]'); if (tr) bearbeiten(db.holen('vorlagen', tr.dataset.vorlage)); });
}

async function bearbeiten(v) {
  const neu = !v.id;
  let hole = null;
  let werte = null;
  const { wert } = await dialog({
    titel: neu ? 'Neue Vorlage' : 'Vorlage bearbeiten', breit: true,
    inhalt: `<div class="formular">
      <div class="feld"><label class="label" for="v_name">Name <span class="pflicht">*</span></label><input id="v_name" type="text" value="${esc(v.name || '')}"></div>
      <div class="feld"><label class="label" for="v_kat">Kategorie</label><input id="v_kat" type="text" list="v_kats" value="${esc(v.kategorie || 'Brief')}"><datalist id="v_kats"><option>Brief</option><option>Gericht</option><option>Vermögen</option><option>Gesundheit</option><option>Behörde</option><option>Wohnen</option></datalist></div>
      <div class="feld voll"><label class="label" for="v_betreff">Betreff</label><input id="v_betreff" type="text" value="${esc(v.betreff || '')}"></div>
      <div class="feld voll">${editorHtml(v.inhalt, { platzhalter: true })}<small class="hilfe">Tipp: Über „+ Platzhalter einfügen“ an der Cursorposition einsetzen.</small></div></div>`,
    knoepfe: [
      ...(neu ? [] : [{ text: 'Löschen', wert: 'loeschen', art: 'gefahr links' }]),
      { text: 'Abbrechen', wert: '__abbruch' },
      { text: 'Speichern', wert: 'ok', art: 'haupt', pruefen: (box) => {
        const name = box.querySelector('#v_name').value.trim();
        if (!name) { toast('Bitte einen Namen eingeben.', 'fehler'); return false; }
        werte = { name, kategorie: box.querySelector('#v_kat').value.trim() || 'Brief', betreff: box.querySelector('#v_betreff').value.trim(), inhalt: hole() };
        return true;
      } },
    ],
    beimOeffnen: (box) => { hole = editorVerdrahten(box); },
  });
  if (wert === 'loeschen') { if (await bestaetigen(`Vorlage „${v.name}“ löschen?`, { gefahr: true, ja: 'Löschen' })) { db.loeschen('vorlagen', v.id); neuLaden(); } return; }
  if (wert !== 'ok') return;
  if (neu) db.einfuegen('vorlagen', werte); else db.aendern('vorlagen', v.id, werte);
  toast('Gespeichert');
  neuLaden();
}
