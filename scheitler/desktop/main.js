// Scheitler Software – Windows-Programm (Electron-Hauptprozess)

const { app, BrowserWindow, ipcMain, dialog, shell, protocol, net, Menu } = require('electron');
const path = require('node:path');
const fs = require('node:fs');
const fsp = require('node:fs/promises');
const os = require('node:os');
const { pathToFileURL } = require('node:url');

const WEB = path.join(__dirname, 'web');
const KONFIG = path.join(app.getPath('userData'), 'konfiguration.json');
const SICHERUNGEN_BEHALTEN = 60;

protocol.registerSchemesAsPrivileged([{ scheme: 'app', privileges: { standard: true, secure: true, supportFetchAPI: true, corsEnabled: false } }]);

let fenster = null;
let datenordner = null;
let sperrTimer = null;
let beendenErlaubt = false;

// ---------- Konfiguration & Datenordner ----------

function konfigLesen() {
  try { return JSON.parse(fs.readFileSync(KONFIG, 'utf8')); } catch { return {}; }
}
function konfigSchreiben(k) {
  fs.mkdirSync(path.dirname(KONFIG), { recursive: true });
  fs.writeFileSync(KONFIG, JSON.stringify(k, null, 2));
}
function standardOrdner() {
  return path.join(app.getPath('documents'), 'Scheitler Software');
}
function dbPfad() { return path.join(datenordner, 'scheitler.db'); }
function dokPfad(rel) {
  const basis = path.join(datenordner, 'Dokumente');
  const ziel = path.resolve(basis, rel);
  if (!ziel.startsWith(basis + path.sep)) throw new Error('Ungültiger Dokumentpfad');
  return ziel;
}

// Sperrdatei: warnt, wenn ein anderer PC denselben Datenordner benutzt
const SPERRE = () => path.join(datenordner, 'in-benutzung.lock');
function sperreSchreiben() {
  try { fs.writeFileSync(SPERRE(), JSON.stringify({ rechner: os.hostname(), benutzer: os.userInfo().username, pid: process.pid, zeit: Date.now() })); } catch { /* Ordner evtl. nicht beschreibbar */ }
}
async function sperrePruefen() {
  try {
    const s = JSON.parse(fs.readFileSync(SPERRE(), 'utf8'));
    const frisch = Date.now() - s.zeit < 3 * 60 * 1000;
    const anderer = s.rechner !== os.hostname() || (s.pid !== process.pid && istProzessAktiv(s.pid));
    if (frisch && anderer) {
      const { response } = await dialog.showMessageBox({
        type: 'warning', buttons: ['Beenden', 'Trotzdem öffnen'], defaultId: 0, cancelId: 0, title: 'Scheitler Software',
        message: 'Die Daten werden gerade an einem anderen Platz benutzt.',
        detail: `Rechner: ${s.rechner}\nBenutzer: ${s.benutzer}\n\nWenn zwei Rechner gleichzeitig arbeiten, können Änderungen verloren gehen. Bitte das Programm dort zuerst beenden.`,
      });
      if (response === 0) return false;
    }
  } catch { /* keine Sperre */ }
  sperreSchreiben();
  sperrTimer = setInterval(sperreSchreiben, 60 * 1000);
  return true;
}
function istProzessAktiv(pid) {
  try { process.kill(pid, 0); return true; } catch { return false; }
}
function sperreFreigeben() {
  clearInterval(sperrTimer);
  try { const s = JSON.parse(fs.readFileSync(SPERRE(), 'utf8')); if (s.pid === process.pid && s.rechner === os.hostname()) fs.unlinkSync(SPERRE()); } catch { /* egal */ }
}

// ---------- Speichern ----------

async function atomarSchreiben(ziel, bytes) {
  const tmp = `${ziel}.neu`;
  const fh = await fsp.open(tmp, 'w');
  try { await fh.writeFile(bytes); await fh.sync(); } finally { await fh.close(); }
  await fsp.rename(tmp, ziel);
}

async function tagesSicherung(bytes) {
  const ordner = path.join(datenordner, 'Sicherungen');
  await fsp.mkdir(ordner, { recursive: true });
  const heute = new Date().toISOString().slice(0, 10);
  const ziel = path.join(ordner, `scheitler-${heute}.db`);
  if (!fs.existsSync(ziel)) {
    await fsp.writeFile(ziel, bytes);
    const alle = (await fsp.readdir(ordner)).filter((f) => /^scheitler-\d{4}-\d{2}-\d{2}\.db$/.test(f)).sort();
    for (const alt of alle.slice(0, Math.max(0, alle.length - SICHERUNGEN_BEHALTEN))) await fsp.unlink(path.join(ordner, alt)).catch(() => {});
  }
}

// ---------- Druck & PDF ----------

async function htmlFenster(html) {
  const datei = path.join(os.tmpdir(), `scheitler-druck-${process.pid}-${Date.now()}.html`);
  await fsp.writeFile(datei, html, 'utf8');
  const w = new BrowserWindow({ show: false, webPreferences: { sandbox: true, javascript: false } });
  await w.loadFile(datei);
  return { w, aufraeumen: () => { w.destroy(); fsp.unlink(datei).catch(() => {}); } };
}

// ---------- IPC ----------

function filterAus(accept) {
  if (!accept) return [{ name: 'Alle Dateien', extensions: ['*'] }];
  const ext = accept.split(',').map((a) => a.trim()).filter((a) => a.startsWith('.')).map((a) => a.slice(1));
  return ext.length ? [{ name: 'Passende Dateien', extensions: ext }, { name: 'Alle Dateien', extensions: ['*'] }] : [{ name: 'Alle Dateien', extensions: ['*'] }];
}

function ipcEinrichten() {
  ipcMain.handle('db:laden', async () => (fs.existsSync(dbPfad()) ? fsp.readFile(dbPfad()) : null));
  ipcMain.handle('db:speichern', async (_e, bytes) => {
    const b = Buffer.from(bytes);
    await atomarSchreiben(dbPfad(), b);
    await tagesSicherung(b).catch(() => {});
    return true;
  });
  ipcMain.handle('datei:speichernUnter', async (_e, name, bytes, filter) => {
    const r = await dialog.showSaveDialog(fenster, { defaultPath: path.join(app.getPath('documents'), name), filters: filter || [{ name: 'Alle Dateien', extensions: ['*'] }] });
    if (r.canceled || !r.filePath) return false;
    await fsp.writeFile(r.filePath, Buffer.from(bytes));
    return true;
  });
  ipcMain.handle('datei:oeffnen', async (_e, filter) => {
    const r = await dialog.showOpenDialog(fenster, { properties: ['openFile'], filters: filter });
    if (r.canceled || !r.filePaths[0]) return null;
    return { name: path.basename(r.filePaths[0]), bytes: await fsp.readFile(r.filePaths[0]) };
  });
  ipcMain.handle('dateien:waehlen', async (_e, opt = {}) => {
    const r = await dialog.showOpenDialog(fenster, { properties: opt.mehrere ? ['openFile', 'multiSelections'] : ['openFile'], filters: filterAus(opt.accept) });
    if (r.canceled) return [];
    const out = [];
    for (const p of r.filePaths) out.push({ name: path.basename(p), pfad: p, mime: '', bytes: await fsp.readFile(p) });
    return out;
  });
  ipcMain.handle('ordner:lesen', async () => {
    const r = await dialog.showOpenDialog(fenster, { title: 'Datenordner von BdB at work wählen (dort liegt KLIENT.DBF)', properties: ['openDirectory'] });
    if (r.canceled || !r.filePaths[0]) return null;
    const ordner = r.filePaths[0];
    const dateien = {};
    for (const f of await fsp.readdir(ordner)) {
      if (!/\.(dbf|fpt|dbt)$/i.test(f)) continue;
      const voll = path.join(ordner, f);
      if ((await fsp.stat(voll)).isFile()) dateien[f] = await fsp.readFile(voll);
    }
    return { pfad: ordner, dateien };
  });
  ipcMain.handle('dok:speichern', async (_e, rel, bytes) => { const z = dokPfad(rel); await fsp.mkdir(path.dirname(z), { recursive: true }); await fsp.writeFile(z, Buffer.from(bytes)); return true; });
  ipcMain.handle('dok:lesen', async (_e, rel) => { try { return await fsp.readFile(dokPfad(rel)); } catch { return null; } });
  ipcMain.handle('dok:oeffnen', async (_e, rel) => { const f = await shell.openPath(dokPfad(rel)); if (f) throw new Error(`Die Datei konnte nicht geöffnet werden: ${f}`); return true; });
  ipcMain.handle('dok:loeschen', async (_e, rel) => { await fsp.unlink(dokPfad(rel)).catch(() => {}); return true; });
  ipcMain.handle('drucken', async (_e, html) => {
    const { w, aufraeumen } = await htmlFenster(html);
    return new Promise((resolve) => {
      w.webContents.print({ silent: false, printBackground: true }, (ok, grund) => { aufraeumen(); resolve(ok || grund === 'cancelled'); });
    });
  });
  ipcMain.handle('pdf', async (_e, html, name) => {
    const r = await dialog.showSaveDialog(fenster, { defaultPath: path.join(app.getPath('documents'), name || 'Dokument.pdf'), filters: [{ name: 'PDF', extensions: ['pdf'] }] });
    if (r.canceled || !r.filePath) return false;
    const { w, aufraeumen } = await htmlFenster(html);
    try {
      const pdf = await w.webContents.printToPDF({ pageSize: 'A4', printBackground: true, margins: { marginType: 'none' }, preferCSSPageSize: true });
      await fsp.writeFile(r.filePath, pdf);
    } finally { aufraeumen(); }
    await shell.openPath(r.filePath);
    return true;
  });
  ipcMain.handle('info', async () => ({ version: app.getVersion(), datenordner }));
  ipcMain.handle('ordner:oeffnen', async () => { await shell.openPath(datenordner); return true; });
  ipcMain.handle('ordner:wechseln', async () => {
    const r = await dialog.showOpenDialog(fenster, { title: 'Neuen Datenordner wählen', properties: ['openDirectory', 'createDirectory'] });
    if (r.canceled || !r.filePaths[0]) return false;
    const neu = r.filePaths[0];
    if (path.resolve(neu) === path.resolve(datenordner)) return false;
    if (fs.existsSync(path.join(neu, 'scheitler.db'))) {
      const { response } = await dialog.showMessageBox(fenster, { type: 'question', buttons: ['Abbrechen', 'Vorhandene Daten dort benutzen'], defaultId: 0, cancelId: 0, message: 'Im gewählten Ordner gibt es bereits Daten der Scheitler Software.', detail: 'Sollen diese Daten benutzt werden? Die bisherigen Daten bleiben im alten Ordner liegen.' });
      if (response === 0) return false;
    } else {
      await fsp.cp(datenordner, neu, { recursive: true, filter: (q) => !q.endsWith('.lock') });
    }
    konfigSchreiben({ ...konfigLesen(), datenordner: neu });
    sperreFreigeben();
    beendenErlaubt = true;
    app.relaunch();
    app.exit(0);
    return true;
  });
  ipcMain.handle('extern', async (_e, url) => { if (/^(https?:|mailto:|tel:)/i.test(url)) await shell.openExternal(url); return true; });
}

// ---------- Fenster ----------

function fensterOeffnen() {
  fenster = new BrowserWindow({
    width: 1360, height: 900, minWidth: 900, minHeight: 600, show: false, title: 'Scheitler Software',
    icon: path.join(__dirname, 'build', 'icon.png'), autoHideMenuBar: true, backgroundColor: '#f3f6f9',
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, nodeIntegration: false, sandbox: true, spellcheck: true },
  });
  fenster.webContents.session.setSpellCheckerLanguages(['de-DE']);
  fenster.once('ready-to-show', () => { fenster.maximize(); fenster.show(); });
  fenster.webContents.setWindowOpenHandler(({ url }) => { if (/^(https?:|mailto:|tel:)/i.test(url)) shell.openExternal(url); return { action: 'deny' }; });
  fenster.webContents.on('will-navigate', (e, url) => { if (!url.startsWith('app://')) { e.preventDefault(); if (/^(https?:|mailto:|tel:)/i.test(url)) shell.openExternal(url); } });
  fenster.on('close', async (e) => {
    if (beendenErlaubt) return;
    e.preventDefault();
    try { await fenster.webContents.executeJavaScript('window.scheitlerVorBeenden ? window.scheitlerVorBeenden().then(() => true) : true', true); } catch { /* Seite evtl. nicht geladen */ }
    beendenErlaubt = true;
    fenster.close();
  });
  fenster.loadURL('app://scheitler/index.html');
}

function menue() {
  Menu.setApplicationMenu(Menu.buildFromTemplate([
    { label: 'Datei', submenu: [{ role: 'quit', label: 'Beenden' }] },
    { label: 'Bearbeiten', submenu: [{ role: 'undo', label: 'Rückgängig' }, { role: 'redo', label: 'Wiederholen' }, { type: 'separator' }, { role: 'cut', label: 'Ausschneiden' }, { role: 'copy', label: 'Kopieren' }, { role: 'paste', label: 'Einfügen' }, { role: 'selectAll', label: 'Alles markieren' }] },
    { label: 'Ansicht', submenu: [{ role: 'reload', label: 'Neu laden' }, { role: 'zoomIn', label: 'Größer' }, { role: 'zoomOut', label: 'Kleiner' }, { role: 'resetZoom', label: 'Normale Größe' }, { role: 'togglefullscreen', label: 'Vollbild' }, { type: 'separator' }, { role: 'toggleDevTools', label: 'Entwicklerwerkzeuge' }] },
  ]));
}

if (!app.requestSingleInstanceLock()) {
  app.quit();
} else {
  app.on('second-instance', () => { if (fenster) { if (fenster.isMinimized()) fenster.restore(); fenster.focus(); } });
  app.whenReady().then(async () => {
    const k = konfigLesen();
    datenordner = k.datenordner && fs.existsSync(k.datenordner) ? k.datenordner : standardOrdner();
    if (k.datenordner && !fs.existsSync(k.datenordner)) {
      await dialog.showMessageBox({ type: 'error', title: 'Scheitler Software', message: 'Der eingestellte Datenordner ist nicht erreichbar.', detail: `${k.datenordner}\n\nIst das Netzlaufwerk verbunden? Das Programm wird beendet, damit keine Daten am falschen Ort entstehen.` });
      app.exit(1);
      return;
    }
    await fsp.mkdir(path.join(datenordner, 'Dokumente'), { recursive: true });
    if (!(await sperrePruefen())) { app.exit(0); return; }
    protocol.handle('app', (req) => {
      const { pathname } = new URL(req.url);
      const ziel = path.normalize(path.join(WEB, decodeURIComponent(pathname)));
      if (!ziel.startsWith(WEB)) return new Response('Verboten', { status: 403 });
      return net.fetch(pathToFileURL(ziel).toString());
    });
    ipcEinrichten();
    menue();
    fensterOeffnen();
  });
  app.on('window-all-closed', () => { sperreFreigeben(); app.quit(); });
  app.on('before-quit', sperreFreigeben);
}
