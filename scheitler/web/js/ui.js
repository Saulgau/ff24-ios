// Bausteine der Oberfläche: Formulare, Dialoge, Hinweise, Tabellen.

import { esc, centAusText, zahlFeld, istDatum, ibanGueltig, ibanFormat, datumDE, euro } from './util.js';

export const LEER = '<span class="leer">–</span>';

export function anzeige(wert, art = 'text') {
  if (wert === null || wert === undefined || wert === '') return LEER;
  if (art === 'datum') return esc(datumDE(wert));
  if (art === 'geld') return esc(euro(wert));
  if (art === 'janein') return wert ? 'Ja' : 'Nein';
  return esc(wert).replace(/\n/g, '<br>');
}

// ---------- Formulare ----------
// Feld: { name, label, typ, pflicht, optionen, breite, hilfe, platzhalter, min, max, schritt, nurLesen }
// typ: text | mehrzeilig | datum | zeit | zahl | geld | auswahl | ja | email | tel | iban | mehrfach | hinweis

export function formular(felder, werte = {}) {
  return `<div class="formular">${felder.map((f) => feldHtml(f, werte)).join('')}</div>`;
}

function optionenListe(f) {
  if (Array.isArray(f.optionen)) return f.optionen.map((o) => (typeof o === 'object' ? o : { wert: o, text: o }));
  return Object.entries(f.optionen || {}).map(([wert, text]) => ({ wert, text }));
}

function feldHtml(f, werte) {
  if (f.typ === 'hinweis') return `<div class="feld voll hinweis-feld">${f.html ?? esc(f.text)}</div>`;
  if (f.typ === 'ueberschrift') return `<h4 class="feld voll form-ueberschrift">${esc(f.text)}</h4>`;
  const w = werte[f.name];
  const id = `f_${f.name}`;
  const pflicht = f.pflicht ? ' <span class="pflicht" title="Pflichtfeld">*</span>' : '';
  const ro = f.nurLesen ? ' disabled' : '';
  const ph = f.platzhalter ? ` placeholder="${esc(f.platzhalter)}"` : '';
  let eingabe;
  switch (f.typ) {
    case 'mehrzeilig':
      eingabe = `<textarea id="${id}" name="${f.name}" rows="${f.zeilen || 4}"${ph}${ro}>${esc(w ?? '')}</textarea>`;
      break;
    case 'datum':
      eingabe = `<input id="${id}" name="${f.name}" type="date" value="${esc(w ?? '')}"${ro}${f.min ? ` min="${f.min}"` : ''}${f.max ? ` max="${f.max}"` : ''}>`;
      break;
    case 'zeit':
      eingabe = `<input id="${id}" name="${f.name}" type="time" value="${esc(w ?? '')}"${ro}>`;
      break;
    case 'zahl':
      eingabe = `<input id="${id}" name="${f.name}" type="number" inputmode="decimal" value="${esc(w ?? '')}"${ph}${ro}${f.min !== undefined ? ` min="${f.min}"` : ''}${f.max !== undefined ? ` max="${f.max}"` : ''} step="${f.schritt ?? 'any'}">`;
      break;
    case 'geld':
      eingabe = `<div class="mit-einheit"><input id="${id}" name="${f.name}" type="text" inputmode="decimal" value="${esc(zahlFeld(w))}"${ph || ' placeholder="0,00"'}${ro}><span>€</span></div>`;
      break;
    case 'auswahl': {
      const opts = optionenListe(f);
      const leerOpt = f.pflicht && w ? '' : `<option value="">${esc(f.leerText || '– bitte wählen –')}</option>`;
      eingabe = `<select id="${id}" name="${f.name}"${ro}>${leerOpt}${opts.map((o) => `<option value="${esc(o.wert)}"${String(o.wert) === String(w ?? '') ? ' selected' : ''}>${esc(o.text)}</option>`).join('')}</select>`;
      break;
    }
    case 'ja':
      eingabe = `<label class="schalter"><input id="${id}" name="${f.name}" type="checkbox"${w ? ' checked' : ''}${ro}><span>${esc(f.text || 'Ja')}</span></label>`;
      break;
    case 'mehrfach': {
      const gewaehlt = new Set(Array.isArray(w) ? w : (() => { try { return JSON.parse(w || '[]'); } catch { return []; } })());
      const alle = [...new Set([...optionenListe(f).map((o) => o.wert), ...gewaehlt])];
      eingabe = `<div class="mehrfach" id="${id}" data-name="${f.name}">${alle.map((o) => `<label class="chip-wahl"><input type="checkbox" value="${esc(o)}"${gewaehlt.has(o) ? ' checked' : ''}${ro}><span>${esc(o)}</span></label>`).join('')}
        ${f.eigene ? `<input type="text" class="mehrfach-neu" placeholder="Eigenen Eintrag hinzufügen + Enter">` : ''}</div>`;
      break;
    }
    case 'iban':
      eingabe = `<input id="${id}" name="${f.name}" type="text" autocomplete="off" spellcheck="false" value="${esc(ibanFormat(w ?? ''))}"${ph || ' placeholder="DE00 0000 0000 0000 0000 00"'}${ro}>`;
      break;
    default:
      eingabe = `<input id="${id}" name="${f.name}" type="${f.typ === 'email' ? 'email' : f.typ === 'tel' ? 'tel' : 'text'}" value="${esc(w ?? '')}"${ph}${ro}${f.liste ? ` list="${id}_liste"` : ''}>${f.liste ? `<datalist id="${id}_liste">${f.liste.map((o) => `<option value="${esc(o)}">`).join('')}</datalist>` : ''}`;
  }
  const label = f.typ === 'ja' ? `<label class="label">${esc(f.label || '')}${pflicht}</label>` : `<label class="label" for="${id}">${esc(f.label)}${pflicht}</label>`;
  return `<div class="feld ${f.breite || 'halb'}" data-feld="${f.name}">${label}${eingabe}${f.hilfe ? `<small class="hilfe">${esc(f.hilfe)}</small>` : ''}<small class="fehlertext"></small></div>`;
}

export function formularVerdrahten(wurzel) {
  wurzel.querySelectorAll('.mehrfach-neu').forEach((inp) => {
    inp.addEventListener('keydown', (e) => {
      if (e.key !== 'Enter') return;
      e.preventDefault();
      const v = inp.value.trim();
      if (!v) return;
      const l = document.createElement('label');
      l.className = 'chip-wahl';
      l.innerHTML = `<input type="checkbox" value="${esc(v)}" checked><span>${esc(v)}</span>`;
      inp.before(l);
      inp.value = '';
    });
  });
  wurzel.querySelectorAll('input[type=text][name]').forEach((inp) => {
    if (inp.closest('.mit-einheit')) inp.addEventListener('blur', () => { const c = centAusText(inp.value); if (c !== null) inp.value = zahlFeld(c); });
  });
}

export function formularLesen(wurzel, felder) {
  const werte = {};
  const fehler = {};
  for (const f of felder) {
    if (!f.name || f.typ === 'hinweis' || f.typ === 'ueberschrift') continue;
    const el = wurzel.querySelector(`[name="${f.name}"]`) || wurzel.querySelector(`[data-name="${f.name}"]`);
    if (!el) continue;
    let v;
    switch (f.typ) {
      case 'ja': v = el.checked ? 1 : 0; break;
      case 'mehrfach': v = [...el.querySelectorAll('input[type=checkbox]:checked')].map((c) => c.value); break;
      case 'geld': {
        const t = el.value.trim();
        if (t === '') v = null;
        else { v = centAusText(t); if (v === null) fehler[f.name] = 'Bitte einen Betrag wie 1.234,56 eingeben.'; }
        break;
      }
      case 'zahl': v = el.value === '' ? null : Number(el.value); if (el.value !== '' && Number.isNaN(v)) fehler[f.name] = 'Bitte eine Zahl eingeben.'; break;
      case 'iban': v = el.value.replace(/\s/g, '').toUpperCase() || null; if (v && !ibanGueltig(v)) fehler[f.name] = 'Diese IBAN ist ungültig (Prüfziffer stimmt nicht).'; break;
      case 'datum': v = el.value || null; if (v && !istDatum(v)) fehler[f.name] = 'Ungültiges Datum.'; break;
      default: v = el.value.trim() || null;
    }
    if (f.typ === 'email' && v && !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(v)) fehler[f.name] = 'Bitte eine gültige E-Mail-Adresse eingeben.';
    if (f.pflicht && (v === null || v === '' || (Array.isArray(v) && !v.length))) fehler[f.name] = 'Bitte ausfüllen.';
    if (f.pruefen && !fehler[f.name]) { const m = f.pruefen(v, werte); if (m) fehler[f.name] = m; }
    werte[f.name] = v;
  }
  wurzel.querySelectorAll('.feld').forEach((d) => { d.classList.remove('mit-fehler'); const t = d.querySelector('.fehlertext'); if (t) t.textContent = ''; });
  for (const [n, m] of Object.entries(fehler)) {
    const d = wurzel.querySelector(`[data-feld="${n}"]`);
    if (d) { d.classList.add('mit-fehler'); d.querySelector('.fehlertext').textContent = m; }
  }
  const erstes = Object.keys(fehler)[0];
  if (erstes) wurzel.querySelector(`[data-feld="${erstes}"] input, [data-feld="${erstes}"] select, [data-feld="${erstes}"] textarea`)?.focus();
  return { werte, fehler, ok: !erstes };
}

// ---------- Dialoge ----------

let dialogZaehler = 0;

export function dialog({ titel, inhalt, knoepfe = [], breit = false, beimOeffnen = null }) {
  return new Promise((resolve) => {
    const id = `dlg${++dialogZaehler}`;
    const huelle = document.createElement('div');
    huelle.className = 'dialog-huelle';
    huelle.innerHTML = `<div class="dialog${breit ? ' breit' : ''}" role="dialog" aria-modal="true" aria-labelledby="${id}t">
      <header><h3 id="${id}t">${esc(titel)}</h3><button class="symbol schliessen" aria-label="Schließen" data-wert="__abbruch">✕</button></header>
      <div class="dialog-inhalt">${inhalt}</div>
      <footer>${knoepfe.map((k) => `<button class="knopf ${k.art || ''}" data-wert="${esc(k.wert)}">${esc(k.text)}</button>`).join('')}</footer>
    </div>`;
    document.body.appendChild(huelle);
    const box = huelle.querySelector('.dialog');
    const schliessen = (wert) => { huelle.remove(); document.removeEventListener('keydown', taste); resolve({ wert, box }); };
    const taste = (e) => { if (e.key === 'Escape') schliessen('__abbruch'); };
    document.addEventListener('keydown', taste);
    huelle.addEventListener('mousedown', (e) => { if (e.target === huelle) huelle.dataset.aussen = '1'; });
    huelle.addEventListener('mouseup', (e) => { if (e.target === huelle && huelle.dataset.aussen) schliessen('__abbruch'); delete huelle.dataset.aussen; });
    box.addEventListener('click', async (e) => {
      const b = e.target.closest('[data-wert]');
      if (!b) return;
      const k = knoepfe.find((x) => x.wert === b.dataset.wert);
      if (k?.pruefen) {
        const ok = await k.pruefen(box);
        if (!ok) return;
      }
      schliessen(b.dataset.wert);
    });
    formularVerdrahten(box);
    if (beimOeffnen) beimOeffnen(box);
    setTimeout(() => box.querySelector('input:not([type=checkbox]):not([disabled]), select, textarea')?.focus(), 30);
  });
}

// Formular im Dialog. Gibt die Werte zurück, null bei Abbruch, '__loeschen' wenn Löschen gewählt.
export async function formularDialog(titel, felder, werte = {}, { loeschen = false, breit = false, speichernText = 'Speichern', zusatz = '', beimOeffnen = null } = {}) {
  let ergebnis = null;
  const knoepfe = [];
  if (loeschen) knoepfe.push({ text: 'Löschen', wert: 'loeschen', art: 'gefahr links' });
  knoepfe.push({ text: 'Abbrechen', wert: '__abbruch' });
  knoepfe.push({
    text: speichernText, wert: 'ok', art: 'haupt',
    pruefen: (box) => { const r = formularLesen(box, felder); if (r.ok) ergebnis = r.werte; return r.ok; },
  });
  const { wert } = await dialog({ titel, inhalt: zusatz + formular(felder, werte), knoepfe, breit, beimOeffnen });
  if (wert === 'loeschen') {
    if (await bestaetigen('Wirklich löschen? Das kann nicht rückgängig gemacht werden.', { ja: 'Ja, löschen', gefahr: true })) return '__loeschen';
    return null;
  }
  return wert === 'ok' ? ergebnis : null;
}

export async function bestaetigen(text, { ja = 'Ja', nein = 'Abbrechen', gefahr = false, titel = 'Bitte bestätigen' } = {}) {
  const { wert } = await dialog({ titel, inhalt: `<p>${esc(text)}</p>`, knoepfe: [{ text: nein, wert: 'nein' }, { text: ja, wert: 'ja', art: gefahr ? 'gefahr' : 'haupt' }] });
  return wert === 'ja';
}

export async function meldung(titel, html) {
  await dialog({ titel, inhalt: html, knoepfe: [{ text: 'OK', wert: 'ok', art: 'haupt' }] });
}

// ---------- Hinweise ----------

export function toast(text, art = 'ok') {
  let box = document.getElementById('toasts');
  if (!box) { box = document.createElement('div'); box.id = 'toasts'; document.body.appendChild(box); }
  const t = document.createElement('div');
  t.className = `toast ${art}`;
  t.setAttribute('role', 'status');
  t.textContent = text;
  box.appendChild(t);
  setTimeout(() => t.classList.add('weg'), art === 'fehler' ? 6000 : 3000);
  setTimeout(() => t.remove(), art === 'fehler' ? 6500 : 3500);
}

// ---------- Tabellen ----------
// spalten: [{titel, wert: (zeile) => html, klasse}]
export function tabelle(spalten, zeilen, { leer = 'Noch keine Einträge.', zeilenAttr = null, fuss = '' } = {}) {
  if (!zeilen.length) return `<div class="leerhinweis">${esc(leer)}</div>`;
  return `<div class="tabelle-huelle"><table class="tabelle karten">
    <thead><tr>${spalten.map((s) => `<th class="${s.klasse || ''}">${esc(s.titel)}</th>`).join('')}</tr></thead>
    <tbody>${zeilen.map((z) => `<tr ${zeilenAttr ? zeilenAttr(z) : ''}>${spalten.map((s) => `<td class="${s.klasse || ''}" data-titel="${esc(s.titel)}"><div class="zelle">${s.wert(z)}</div></td>`).join('')}</tr>`).join('')}</tbody>
    ${fuss ? `<tfoot>${fuss}</tfoot>` : ''}
  </table></div>`;
}

export function kopf(titel, aktionen = '', unter = '') {
  return `<div class="seitenkopf"><div><h1>${esc(titel)}</h1>${unter ? `<p class="unter">${unter}</p>` : ''}</div><div class="aktionen">${aktionen}</div></div>`;
}

export function knopf(text, aktion, art = '', attr = '') {
  return `<button class="knopf ${art}" data-aktion="${esc(aktion)}" ${attr}>${esc(text)}</button>`;
}

// Delegiert Klicks auf [data-aktion] an Funktionen
export function aktionen(wurzel, handler) {
  wurzel.addEventListener('click', (e) => {
    const el = e.target.closest('[data-aktion]');
    if (!el || !wurzel.contains(el)) return;
    const fn = handler[el.dataset.aktion];
    if (fn) { e.preventDefault(); Promise.resolve(fn(el.dataset, el, e)).catch(fehlerAnzeigen); }
  });
}

export function fehlerAnzeigen(e) {
  console.error(e);
  toast(e?.message || String(e), 'fehler');
}
