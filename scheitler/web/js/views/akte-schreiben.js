// Akte › Schreiben: Briefe aus Vorlagen erstellen, bearbeiten, drucken.

import * as db from '../db.js';
import { tabelle, aktionen, formularDialog, knopf, toast, dialog, bestaetigen } from '../ui.js';
import { esc, datumDE, heute, vollerName, anschriftZeilen } from '../util.js';
import { kontext, fuellen } from '../platzhalter.js';
import { editorHtml, editorVerdrahten } from '../editor.js';
import { brief } from '../druck.js';
import { aktuellesVerfahren } from '../abrechnen.js';
import { adressName } from './adressen.js';
import { neuLaden, app } from '../main.js';

function empfaengerListe(k) {
  const v = aktuellesVerfahren(k.id);
  const liste = [{ wert: 'klient', text: `${vollerName(k)} (Klient)` }];
  if (v?.gericht_id) { const g = db.holen('adressen', v.gericht_id); liste.push({ wert: g.id, text: `${adressName(g)} (Gericht)` }); }
  for (const b of db.alle('SELECT a.*, b.rolle FROM beteiligte b JOIN adressen a ON a.id = b.adresse_id WHERE b.klient_id = ? ORDER BY b.rolle', [k.id])) {
    if (!liste.some((x) => x.wert === b.id)) liste.push({ wert: b.id, text: `${adressName(b)}${b.rolle ? ` (${b.rolle})` : ''}` });
  }
  return liste;
}

function empfaengerZeilen(k, empId) {
  if (!empId || empId === 'klient') return anschriftZeilen(k);
  const a = db.holen('adressen', empId);
  return a ? anschriftZeilen(a) : anschriftZeilen(k);
}

export async function anzeigen(z, k) {
  const liste = db.alle('SELECT * FROM schreiben WHERE klient_id = ? ORDER BY datum DESC, erstellt DESC', [k.id]);
  const empName = (s) => (s.empfaenger_id === 'klient' || !s.empfaenger_id ? vollerName(k) : adressName(db.holen('adressen', s.empfaenger_id)));
  z.innerHTML = `<section class="karte"><header><h2>Schreiben</h2>${knopf('+ Neues Schreiben', 'neu', 'haupt klein')}</header>
    ${tabelle([
      { titel: 'Datum', wert: (s) => datumDE(s.datum) },
      { titel: 'Betreff', wert: (s) => `<b>${esc(s.betreff || '(ohne Betreff)')}</b>` },
      { titel: 'An', wert: (s) => esc(empName(s)) },
      { titel: '', klasse: 'rechts', wert: (s) => `<button class="knopf klein" data-aktion="drucken" data-id="${s.id}">Drucken / PDF</button>` },
    ], liste, { leer: 'Noch keine Schreiben. Wählen Sie „Neues Schreiben“ und eine Vorlage.', zeilenAttr: (s) => `data-schreiben="${s.id}" data-link` })}</section>`;
  aktionen(z, {
    neu: async () => {
      const vorlagen = db.alle('SELECT id, name, kategorie FROM vorlagen ORDER BY kategorie, name');
      const r = await formularDialog('Neues Schreiben', [
        { name: 'vorlage', label: 'Vorlage', typ: 'auswahl', pflicht: true, optionen: [{ wert: 'leer', text: '– leeres Schreiben –' }, ...vorlagen.map((v) => ({ wert: v.id, text: `${v.kategorie}: ${v.name}` }))], breite: 'voll' },
        { name: 'empfaenger', label: 'Empfänger', typ: 'auswahl', pflicht: true, optionen: empfaengerListe(k), breite: 'voll', hilfe: 'Weitere Empfänger zuerst im Reiter „Beteiligte“ hinzufügen.' },
      ], { vorlage: 'leer', empfaenger: 'klient' }, { speichernText: 'Weiter' });
      if (!r) return;
      const v = r.vorlage === 'leer' ? { betreff: '', inhalt: '<p>{{Empfaenger.Anrede}}</p><p></p><p>Mit freundlichen Grüßen</p><p><br>{{Betreuer.Name}}</p>' } : db.holen('vorlagen', r.vorlage);
      const ctx = kontext(k.id, r.empfaenger === 'klient' ? null : r.empfaenger);
      if (r.empfaenger === 'klient') ctx.Empfaenger = { Name: vollerName(k), Anrede: k.anrede === 'Frau' ? `Sehr geehrte Frau ${k.nachname},` : k.anrede === 'Herr' ? `Sehr geehrter Herr ${k.nachname},` : `Guten Tag ${vollerName(k)},`, Aktenzeichen: null };
      const betreff = fuellen(v.betreff || '', ctx);
      const inhalt = fuellen(v.inhalt, ctx);
      await bearbeiten(k, { klient_id: k.id, vorlage_id: r.vorlage === 'leer' ? null : r.vorlage, empfaenger_id: r.empfaenger, datum: heute(), betreff: betreff.text.replace(/<[^>]+>/g, ''), inhalt: inhalt.text }, [...new Set([...betreff.fehlend, ...inhalt.fehlend])]);
    },
    drucken: (d) => drucken(k, db.holen('schreiben', d.id)),
  });
  z.addEventListener('click', (e) => {
    if (e.target.closest('button')) return;
    const tr = e.target.closest('tr[data-schreiben]');
    if (tr) bearbeiten(k, db.holen('schreiben', tr.dataset.schreiben), []);
  });
}

async function drucken(k, s) {
  const fehlt = /class="fehlt"/.test(s.inhalt) || /\[\w+\.\w+ fehlt\]/.test(s.betreff || '');
  if (fehlt && !(await bestaetigen('Im Schreiben sind noch gelb markierte fehlende Angaben. Trotzdem drucken?', { ja: 'Trotzdem drucken' }))) return;
  const b = k.betreuer_id ? db.holen('betreuer', k.betreuer_id) : null;
  const v = aktuellesVerfahren(k.id);
  const az = s.empfaenger_id && s.empfaenger_id !== 'klient' ? db.wert('SELECT aktenzeichen FROM beteiligte WHERE klient_id = ? AND adresse_id = ?', [k.id, s.empfaenger_id]) : null;
  const istGericht = v?.gericht_id && s.empfaenger_id === v.gericht_id;
  const html = brief({ empfaenger: empfaengerZeilen(k, s.empfaenger_id), betreff: s.betreff, inhaltHtml: s.inhalt, datum: s.datum, betreuer: b, zeichen: [['Ihr Zeichen', istGericht ? v.aktenzeichen : az]] });
  await app.plattform.pdfSpeichern(html, `${datumDE(s.datum)} ${s.betreff || 'Schreiben'}.pdf`.replace(/[\\/:*?"<>|]/g, '-'));
}

async function bearbeiten(k, s, fehlend) {
  const neu = !s.id;
  let holeInhalt = null;
  let werte = null;
  const { wert } = await dialog({
    titel: neu ? 'Neues Schreiben' : 'Schreiben bearbeiten', breit: true,
    inhalt: `${fehlend.length ? `<div class="box warn"><b>Diese Angaben fehlen in der Akte</b> (im Text gelb markiert – bitte ergänzen oder überschreiben):<ul>${fehlend.map((f) => `<li>${esc(f)}</li>`).join('')}</ul></div>` : ''}
      <div class="formular"><div class="feld"><label class="label" for="s_emp">An</label><select id="s_emp">${empfaengerListe(k).map((o) => `<option value="${esc(o.wert)}"${o.wert === s.empfaenger_id ? ' selected' : ''}>${esc(o.text)}</option>`).join('')}</select></div>
      <div class="feld"><label class="label" for="s_datum">Datum</label><input id="s_datum" type="date" value="${esc(s.datum)}"></div>
      <div class="feld voll"><label class="label" for="s_betreff">Betreff</label><input id="s_betreff" type="text" value="${esc(s.betreff || '')}"></div>
      <div class="feld voll">${editorHtml(s.inhalt)}</div></div>`,
    knoepfe: [
      ...(neu ? [] : [{ text: 'Löschen', wert: 'loeschen', art: 'gefahr links' }]),
      { text: 'Abbrechen', wert: '__abbruch' },
      { text: 'Speichern', wert: 'ok', pruefen: (box) => { werte = lesen(box); return !!werte; } },
      { text: 'Speichern & Drucken', wert: 'druck', art: 'haupt', pruefen: (box) => { werte = lesen(box); return !!werte; } },
    ],
    beimOeffnen: (box) => { holeInhalt = editorVerdrahten(box); },
  });
  function lesen(box) {
    const betreff = box.querySelector('#s_betreff').value.trim();
    const datum = box.querySelector('#s_datum').value;
    if (!betreff) { toast('Bitte einen Betreff eingeben.', 'fehler'); box.querySelector('#s_betreff').focus(); return null; }
    if (!datum) { toast('Bitte ein Datum eingeben.', 'fehler'); return null; }
    return { betreff, datum, empfaenger_id: box.querySelector('#s_emp').value, inhalt: holeInhalt() };
  }
  if (wert === 'loeschen') { if (await bestaetigen('Dieses Schreiben löschen?', { gefahr: true, ja: 'Löschen' })) { db.loeschen('schreiben', s.id); neuLaden(); } return; }
  if (!['ok', 'druck'].includes(wert)) return;
  let id = s.id;
  if (neu) id = db.einfuegen('schreiben', { ...s, ...werte }); else db.aendern('schreiben', s.id, werte);
  toast('Gespeichert');
  if (wert === 'druck') await drucken(k, db.holen('schreiben', id));
  neuLaden();
}
