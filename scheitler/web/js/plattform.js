// Plattform-Anbindung: Windows (Electron), iPhone/iPad (Capacitor) oder Browser (Entwicklung).
// Alle Funktionen haben auf jeder Plattform dieselbe Form.

const DB_DATEI = 'scheitler.db';

function base64ZuBytes(b64) {
  const bin = atob(b64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

function bytesZuBase64(bytes) {
  let s = '';
  const block = 0x8000;
  for (let i = 0; i < bytes.length; i += block) s += String.fromCharCode.apply(null, bytes.subarray(i, i + block));
  return btoa(s);
}

// Dateien über den Browser-Dialog wählen (iPhone + Browser)
function dateienPerInput({ accept = '', mehrere = false, ordner = false } = {}) {
  return new Promise((resolve) => {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = accept;
    input.multiple = mehrere || ordner;
    if (ordner) input.webkitdirectory = true;
    input.style.display = 'none';
    input.addEventListener('change', async () => {
      const liste = [];
      for (const f of input.files) liste.push({ name: f.name, pfad: f.webkitRelativePath || f.name, mime: f.type, bytes: new Uint8Array(await f.arrayBuffer()) });
      input.remove();
      resolve(liste);
    });
    input.addEventListener('cancel', () => { input.remove(); resolve([]); });
    document.body.appendChild(input);
    input.click();
  });
}

function herunterladen(name, bytes, mime = 'application/octet-stream') {
  const url = URL.createObjectURL(new Blob([bytes], { type: mime }));
  const a = document.createElement('a');
  a.href = url;
  a.download = name;
  document.body.appendChild(a);
  a.click();
  setTimeout(() => { URL.revokeObjectURL(url); a.remove(); }, 2000);
}

// Druck im Browser über verstecktes iframe
function druckenPerIframe(html) {
  return new Promise((resolve) => {
    const f = document.createElement('iframe');
    f.style.cssText = 'position:fixed;right:0;bottom:0;width:0;height:0;border:0';
    document.body.appendChild(f);
    f.contentDocument.open();
    f.contentDocument.write(html);
    f.contentDocument.close();
    setTimeout(() => {
      f.contentWindow.focus();
      f.contentWindow.print();
      setTimeout(() => { f.remove(); resolve(); }, 1000);
    }, 300);
  });
}

// ---------------- Windows (Electron) ----------------
function desktop() {
  const api = window.scheitlerDesktop;
  return {
    name: 'windows',
    bezeichnung: 'Windows',
    datenbankLaden: async () => { const b = await api.datenbankLaden(); return b ? new Uint8Array(b) : null; },
    datenbankSpeichern: (bytes) => api.datenbankSpeichern(bytes),
    sicherungSpeichern: (name, bytes) => api.dateiSpeichernUnter(name, bytes, [{ name: 'Scheitler-Sicherung', extensions: ['scheitler'] }]),
    sicherungOeffnen: async () => { const f = await api.dateiOeffnen([{ name: 'Scheitler-Sicherung', extensions: ['scheitler', 'db'] }]); return f ? new Uint8Array(f.bytes) : null; },
    dateienWaehlen: async (opt = {}) => (await api.dateienWaehlen(opt)).map((f) => ({ ...f, bytes: new Uint8Array(f.bytes) })),
    ordnerLesen: async () => { const r = await api.ordnerLesen(); if (!r) return null; const o = {}; for (const [k, v] of Object.entries(r.dateien)) o[k] = new Uint8Array(v); return { pfad: r.pfad, dateien: o }; },
    dokumentSpeichern: (pfad, bytes) => api.dokumentSpeichern(pfad, bytes),
    dokumentOeffnen: (pfad) => api.dokumentOeffnen(pfad),
    dokumentLesen: async (pfad) => { const b = await api.dokumentLesen(pfad); return b ? new Uint8Array(b) : null; },
    dokumentLoeschen: (pfad) => api.dokumentLoeschen(pfad),
    exportieren: (name, bytes, filter) => api.dateiSpeichernUnter(name, bytes, filter),
    drucken: (html, titel) => api.drucken(html, titel),
    pdfSpeichern: (html, dateiname) => api.pdfSpeichern(html, dateiname),
    info: () => api.info(),
    datenordnerOeffnen: () => api.datenordnerOeffnen(),
    datenordnerWechseln: () => api.datenordnerWechseln(),
    externOeffnen: (url) => api.externOeffnen(url),
  };
}

// ---------------- iPhone / iPad (Capacitor) ----------------
function ios() {
  const alt = window.Capacitor.Plugins || {};
  const P = {
    Filesystem: window.capacitorFilesystemPluginCapacitor?.Filesystem || alt.Filesystem,
    Share: window.capacitorShare?.Share || alt.Share,
    Printer: window.capacitorPrinter?.Printer || alt.Printer,
  };
  for (const [name, plugin] of Object.entries(P)) {
    if (!plugin) throw new Error(`iPhone-Funktion „${name}“ fehlt in dieser App-Version.`);
  }
  const FS = P.Filesystem;
  const DIR = 'DOCUMENTS';
  const lesen = async (path) => {
    try { const r = await FS.readFile({ path, directory: DIR }); return base64ZuBytes(r.data); } catch { return null; }
  };
  const schreiben = async (path, bytes) => {
    await FS.writeFile({ path, directory: DIR, data: bytesZuBase64(bytes), recursive: true });
  };
  const teilen = async (name, bytes) => {
    await FS.writeFile({ path: `Export/${name}`, directory: 'CACHE', data: bytesZuBase64(bytes), recursive: true });
    const { uri } = await FS.getUri({ path: `Export/${name}`, directory: 'CACHE' });
    await P.Share.share({ title: name, files: [uri] });
    return true;
  };
  return {
    name: 'ios',
    bezeichnung: 'iPhone / iPad',
    datenbankLaden: () => lesen(DB_DATEI),
    datenbankSpeichern: async (bytes) => {
      await schreiben(`${DB_DATEI}.neu`, bytes);
      try { await FS.deleteFile({ path: DB_DATEI, directory: DIR }); } catch { /* erste Speicherung */ }
      await FS.rename({ from: `${DB_DATEI}.neu`, to: DB_DATEI, directory: DIR, toDirectory: DIR });
      const tag = new Date().toISOString().slice(0, 10);
      const sicherung = `Sicherungen/scheitler-${tag}.db`;
      try { await FS.stat({ path: sicherung, directory: DIR }); } catch { await schreiben(sicherung, bytes); }
    },
    sicherungSpeichern: (name, bytes) => teilen(name, bytes),
    sicherungOeffnen: async () => { const [f] = await dateienPerInput({ accept: '.scheitler,.db,application/octet-stream' }); return f ? f.bytes : null; },
    dateienWaehlen: (opt = {}) => dateienPerInput(opt),
    ordnerLesen: async () => {
      const liste = await dateienPerInput({ mehrere: true });
      if (!liste.length) return null;
      const o = {};
      for (const f of liste) o[f.name] = f.bytes;
      return { pfad: 'Ausgewählte Dateien', dateien: o };
    },
    dokumentSpeichern: (pfad, bytes) => schreiben(`Dokumente/${pfad}`, bytes),
    dokumentOeffnen: async (pfad) => {
      const { uri } = await FS.getUri({ path: `Dokumente/${pfad}`, directory: DIR });
      await P.Share.share({ files: [uri] });
    },
    dokumentLesen: (pfad) => lesen(`Dokumente/${pfad}`),
    dokumentLoeschen: async (pfad) => { try { await FS.deleteFile({ path: `Dokumente/${pfad}`, directory: DIR }); } catch { /* schon weg */ } },
    exportieren: (name, bytes) => teilen(name, bytes),
    drucken: (html, titel) => P.Printer.printHtml({ html, name: titel || 'Scheitler Software' }),
    pdfSpeichern: (html, dateiname) => P.Printer.printHtml({ html, name: dateiname || 'Dokument' }),
    info: async () => ({ version: window.SCHEITLER_VERSION, datenordner: 'In der App (Dateien › Auf meinem iPhone › Scheitler)' }),
    datenordnerOeffnen: null,
    datenordnerWechseln: null,
    externOeffnen: (url) => window.open(url, '_blank'),
  };
}

// ---------------- Browser (Entwicklung / Vorschau) ----------------
function browser() {
  const idb = () => new Promise((res, rej) => {
    const r = indexedDB.open('scheitler', 1);
    r.onupgradeneeded = () => { r.result.createObjectStore('dateien'); };
    r.onsuccess = () => res(r.result);
    r.onerror = () => rej(r.error);
  });
  const get = async (k) => { const d = await idb(); return new Promise((res) => { const t = d.transaction('dateien').objectStore('dateien').get(k); t.onsuccess = () => res(t.result || null); t.onerror = () => res(null); }); };
  const put = async (k, v) => { const d = await idb(); return new Promise((res, rej) => { const t = d.transaction('dateien', 'readwrite'); t.objectStore('dateien').put(v, k); t.oncomplete = () => res(); t.onerror = () => rej(t.error); }); };
  const del = async (k) => { const d = await idb(); return new Promise((res) => { const t = d.transaction('dateien', 'readwrite'); t.objectStore('dateien').delete(k); t.oncomplete = () => res(); }); };
  return {
    name: 'browser',
    bezeichnung: 'Browser',
    datenbankLaden: () => get(DB_DATEI),
    datenbankSpeichern: (bytes) => put(DB_DATEI, bytes),
    sicherungSpeichern: async (name, bytes) => { herunterladen(name, bytes); return true; },
    sicherungOeffnen: async () => { const [f] = await dateienPerInput({ accept: '.scheitler,.db' }); return f ? f.bytes : null; },
    dateienWaehlen: (opt = {}) => dateienPerInput(opt),
    ordnerLesen: async () => {
      const liste = await dateienPerInput({ ordner: true });
      if (!liste.length) return null;
      const o = {};
      for (const f of liste) o[f.name] = f.bytes;
      return { pfad: liste[0].pfad.split('/')[0], dateien: o };
    },
    dokumentSpeichern: (pfad, bytes) => put(`dok:${pfad}`, bytes),
    dokumentOeffnen: async (pfad) => { const b = await get(`dok:${pfad}`); if (b) herunterladen(pfad.split('/').pop(), b); },
    dokumentLesen: (pfad) => get(`dok:${pfad}`),
    dokumentLoeschen: (pfad) => del(`dok:${pfad}`),
    exportieren: async (name, bytes) => { herunterladen(name, bytes); return true; },
    drucken: (html) => druckenPerIframe(html),
    pdfSpeichern: (html) => druckenPerIframe(html),
    info: async () => ({ version: window.SCHEITLER_VERSION, datenordner: 'Browser-Speicher (nur zum Testen)' }),
    datenordnerOeffnen: null,
    datenordnerWechseln: null,
    externOeffnen: (url) => window.open(url, '_blank'),
  };
}

export function plattformErkennen() {
  if (window.scheitlerDesktop) return desktop();
  if (window.Capacitor?.isNativePlatform?.()) return ios();
  return browser();
}
