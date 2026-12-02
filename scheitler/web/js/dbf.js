// Leser für Visual-FoxPro-/dBase-Tabellen (.dbf) mit Memo-Dateien (.fpt/.dbt).
// Wird für die Übernahme der Daten aus „BdB at work“ gebraucht.

const dekoder = new TextDecoder('windows-1252');

function u16(b, o) { return b[o] | (b[o + 1] << 8); }
function u32(b, o) { return (b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24)) >>> 0; }
function i32(b, o) { return b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24); }
function u32be(b, o) { return ((b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3]) >>> 0; }
function u16be(b, o) { return (b[o] << 8) | b[o + 1]; }

function text(b, von, laenge) {
  let ende = von + laenge;
  while (ende > von && (b[ende - 1] === 0x20 || b[ende - 1] === 0x00)) ende--;
  return dekoder.decode(b.subarray(von, ende));
}

// Julianischer Tag -> ISO-Datum
function julianZuIso(jd) {
  if (!jd) return null;
  const ms = (jd - 2440588) * 86400000;
  const d = new Date(ms);
  if (Number.isNaN(d.getTime())) return null;
  return d.toISOString().slice(0, 10);
}

export function leseKopf(bytes) {
  const b = bytes;
  if (b.length < 32) throw new Error('Datei zu kurz für eine DBF-Tabelle');
  const version = b[0];
  const anzahl = u32(b, 4);
  const kopfLaenge = u16(b, 8);
  const satzLaenge = u16(b, 10);
  const felder = [];
  let o = 32;
  let versatz = 1;
  while (o + 32 <= kopfLaenge && b[o] !== 0x0d) {
    const nameBytes = b.subarray(o, o + 11);
    const nul = nameBytes.indexOf(0);
    const name = dekoder.decode(nameBytes.subarray(0, nul === -1 ? 11 : nul)).trim().toLowerCase();
    const typ = String.fromCharCode(b[o + 11]);
    const laenge = b[o + 16];
    const dezimal = b[o + 17];
    felder.push({ name, typ, laenge, dezimal, versatz });
    versatz += laenge;
    o += 32;
  }
  return { version, anzahl, kopfLaenge, satzLaenge, felder };
}

export class Memo {
  constructor(bytes) {
    this.b = bytes;
    this.blockGroesse = bytes && bytes.length >= 8 ? u16be(bytes, 6) || 64 : 64;
  }
  lesen(block) {
    if (!this.b || !block) return null;
    const o = block * this.blockGroesse;
    if (o + 8 > this.b.length) return null;
    const typ = u32be(this.b, o);
    const laenge = u32be(this.b, o + 4);
    if (laenge > this.b.length - o - 8) return null;
    const daten = this.b.subarray(o + 8, o + 8 + laenge);
    if (typ === 1) return dekoder.decode(daten).replace(/\0+$/, '');
    return null; // Bild-/Binärmemos werden nicht übernommen
  }
}

/**
 * Liest alle Datensätze einer DBF-Datei.
 * @returns {{felder: Array, zeilen: Array<object>, geloescht: number}}
 */
export function leseDbf(bytes, memoBytes = null) {
  const kopf = leseKopf(bytes);
  const memo = new Memo(memoBytes);
  const zeilen = [];
  let geloescht = 0;
  for (let i = 0; i < kopf.anzahl; i++) {
    const s = kopf.kopfLaenge + i * kopf.satzLaenge;
    if (s + kopf.satzLaenge > bytes.length) break;
    if (bytes[s] === 0x2a) { geloescht++; continue; } // '*' = gelöscht
    const z = {};
    for (const f of kopf.felder) {
      if (f.typ === '0') continue; // _NullFlags
      z[f.name] = feldWert(bytes, s + f.versatz, f, memo);
    }
    zeilen.push(z);
  }
  return { felder: kopf.felder, zeilen, geloescht };
}

function feldWert(b, o, f, memo) {
  switch (f.typ) {
    case 'C':
    case 'V':
      return text(b, o, f.laenge);
    case 'N':
    case 'F': {
      const t = text(b, o, f.laenge).trim();
      if (!t || /^\*+$/.test(t)) return null;
      const n = Number(t);
      return Number.isFinite(n) ? n : null;
    }
    case 'D': {
      const t = text(b, o, 8).trim();
      if (!/^\d{8}$/.test(t) || t === '00000000') return null;
      return `${t.slice(0, 4)}-${t.slice(4, 6)}-${t.slice(6, 8)}`;
    }
    case 'T': {
      const tag = i32(b, o);
      const ms = i32(b, o + 4);
      const d = julianZuIso(tag);
      if (!d) return null;
      const sek = Math.round(ms / 1000);
      const hh = String(Math.floor(sek / 3600)).padStart(2, '0');
      const mm = String(Math.floor((sek % 3600) / 60)).padStart(2, '0');
      return `${d} ${hh}:${mm}`;
    }
    case 'L': {
      const c = String.fromCharCode(b[o]).toUpperCase();
      return c === 'T' || c === 'Y' ? true : c === 'F' || c === 'N' ? false : null;
    }
    case 'I':
      return i32(b, o);
    case 'Y': {
      const lo = u32(b, o);
      const hi = i32(b, o + 4);
      return (hi * 4294967296 + lo) / 10000;
    }
    case 'B': {
      const dv = new DataView(b.buffer, b.byteOffset + o, 8);
      return dv.getFloat64(0, true);
    }
    case 'M':
    case 'G':
    case 'W': {
      let block;
      if (f.laenge === 4) block = u32(b, o);
      else {
        const t = text(b, o, f.laenge).trim();
        block = t ? Number(t) : 0;
      }
      if (f.typ !== 'M') return null;
      return memo.lesen(block);
    }
    default:
      return null;
  }
}

// RTF in einfachen Text umwandeln (Notizfelder in BdB at work sind oft RTF).
export function rtfZuText(s) {
  if (typeof s !== 'string' || !s.trimStart().startsWith('{\\rtf')) return s;
  let out = '';
  let tiefe = 0;
  const ignorieren = [];
  let i = 0;
  // Solange eine ignorierte Gruppe offen ist, wird ihr gesamter Inhalt (auch verschachtelt) übersprungen.
  const zielBei = () => ignorieren.length > 0;
  while (i < s.length) {
    const c = s[i];
    if (c === '{') { tiefe++; i++; continue; }
    if (c === '}') { while (ignorieren.length && ignorieren[ignorieren.length - 1] >= tiefe) ignorieren.pop(); tiefe--; i++; continue; }
    if (c === '\\') {
      const n = s[i + 1];
      if (n === '\\' || n === '{' || n === '}') { if (!zielBei()) out += n; i += 2; continue; }
      if (n === "'") {
        const hex = s.substr(i + 2, 2);
        if (!zielBei()) out += dekoder.decode(new Uint8Array([parseInt(hex, 16)]));
        i += 4; continue;
      }
      if (n === '*') { ignorieren.push(tiefe); i += 2; continue; }
      const m = /^\\([a-z]+)(-?\d+)? ?/i.exec(s.slice(i));
      if (m) {
        const w = m[1];
        if (['fonttbl', 'colortbl', 'stylesheet', 'info', 'pict', 'header', 'footer', 'listtable', 'listoverridetable', 'generator'].includes(w)) ignorieren.push(tiefe);
        else if (!zielBei()) {
          if (w === 'par' || w === 'line') out += '\n';
          else if (w === 'tab') out += '\t';
          else if (w === 'u' && m[2]) { out += String.fromCharCode((Number(m[2]) + 65536) % 65536); i += m[0].length; if (s[i] === '?') i++; continue; }
        }
        i += m[0].length; continue;
      }
      i += 2; continue;
    }
    if (c === '\r' || c === '\n') { i++; continue; }
    if (!zielBei()) out += c;
    i++;
  }
  return out.replace(/\n{3,}/g, '\n\n').trim();
}
