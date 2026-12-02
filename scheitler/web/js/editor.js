// Einfacher Texteditor für Briefe und Vorlagen.

import { esc } from './util.js';
import { PLATZHALTER } from './platzhalter.js';

export function editorHtml(inhalt, { platzhalter = false } = {}) {
  return `<div class="editor-leiste" role="toolbar" aria-label="Formatierung">
      <button type="button" data-cmd="bold" title="Fett"><b>F</b></button>
      <button type="button" data-cmd="italic" title="Kursiv"><i>K</i></button>
      <button type="button" data-cmd="underline" title="Unterstrichen"><u>U</u></button>
      <button type="button" data-cmd="insertUnorderedList" title="Aufzählung">• Liste</button>
      <button type="button" data-cmd="insertOrderedList" title="Nummerierung">1. Liste</button>
      <button type="button" data-cmd="formatBlock" data-wert="h3" title="Zwischenüberschrift">Überschrift</button>
      <button type="button" data-cmd="formatBlock" data-wert="p" title="Normaler Text">Text</button>
      <button type="button" data-cmd="removeFormat" title="Formatierung entfernen">⌫ Format</button>
      ${platzhalter ? `<select class="platzhalter-wahl" aria-label="Platzhalter einfügen"><option value="">+ Platzhalter einfügen …</option>${PLATZHALTER.map(([g, felder]) => `<optgroup label="${esc(g)}">${felder.map(([f, t]) => `<option value="{{${g}.${f}}}">${esc(t)}</option>`).join('')}</optgroup>`).join('')}</select>` : ''}
    </div>
    <div class="editor" contenteditable="true" spellcheck="true" lang="de">${inhalt || '<p><br></p>'}</div>`;
}

export function editorVerdrahten(box) {
  const ed = box.querySelector('.editor');
  box.querySelectorAll('.editor-leiste [data-cmd]').forEach((b) => b.addEventListener('mousedown', (e) => {
    e.preventDefault();
    document.execCommand(b.dataset.cmd, false, b.dataset.wert ? `<${b.dataset.wert}>` : null);
    ed.focus();
  }));
  const wahl = box.querySelector('.platzhalter-wahl');
  if (wahl) {
    let auswahl = null;
    ed.addEventListener('blur', () => { const s = window.getSelection(); if (s.rangeCount) auswahl = s.getRangeAt(0).cloneRange(); });
    wahl.addEventListener('change', () => {
      if (!wahl.value) return;
      ed.focus();
      if (auswahl) { const s = window.getSelection(); s.removeAllRanges(); s.addRange(auswahl); }
      document.execCommand('insertText', false, wahl.value);
      wahl.value = '';
    });
  }
  // Einfügen nur als Text mit Absätzen (keine fremden Formatierungen aus Word/E-Mail)
  ed.addEventListener('paste', (e) => {
    e.preventDefault();
    const t = e.clipboardData.getData('text/plain');
    document.execCommand('insertHTML', false, t.split(/\r?\n/).map((z) => esc(z)).join('<br>'));
  });
  return () => bereinigen(ed.innerHTML);
}

// Entfernt alles außer einfachen Formatierungen
export function bereinigen(html) {
  const t = document.createElement('template');
  t.innerHTML = html;
  const erlaubt = new Set(['P', 'BR', 'B', 'STRONG', 'I', 'EM', 'U', 'UL', 'OL', 'LI', 'H3', 'DIV', 'SPAN', 'SMALL', 'MARK']);
  const gehe = (n) => {
    for (const c of [...n.childNodes]) {
      if (c.nodeType === 1) {
        if (!erlaubt.has(c.tagName)) { c.replaceWith(...c.childNodes); continue; }
        for (const a of [...c.attributes]) if (!(c.tagName === 'MARK' && a.name === 'class')) c.removeAttribute(a.name);
        gehe(c);
      } else if (c.nodeType !== 3) c.remove();
    }
  };
  gehe(t.content);
  return t.innerHTML.replace(/<div>/g, '<p>').replace(/<\/div>/g, '</p>');
}
