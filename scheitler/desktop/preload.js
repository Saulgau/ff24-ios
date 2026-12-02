// Sichere Brücke zwischen Oberfläche und Windows-Funktionen.
const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('scheitlerDesktop', {
  datenbankLaden: () => ipcRenderer.invoke('db:laden'),
  datenbankSpeichern: (bytes) => ipcRenderer.invoke('db:speichern', bytes),
  dateiSpeichernUnter: (name, bytes, filter) => ipcRenderer.invoke('datei:speichernUnter', name, bytes, filter),
  dateiOeffnen: (filter) => ipcRenderer.invoke('datei:oeffnen', filter),
  dateienWaehlen: (opt) => ipcRenderer.invoke('dateien:waehlen', opt),
  ordnerLesen: () => ipcRenderer.invoke('ordner:lesen'),
  dokumentSpeichern: (pfad, bytes) => ipcRenderer.invoke('dok:speichern', pfad, bytes),
  dokumentLesen: (pfad) => ipcRenderer.invoke('dok:lesen', pfad),
  dokumentOeffnen: (pfad) => ipcRenderer.invoke('dok:oeffnen', pfad),
  dokumentLoeschen: (pfad) => ipcRenderer.invoke('dok:loeschen', pfad),
  drucken: (html, titel) => ipcRenderer.invoke('drucken', html, titel),
  pdfSpeichern: (html, name) => ipcRenderer.invoke('pdf', html, name),
  info: () => ipcRenderer.invoke('info'),
  datenordnerOeffnen: () => ipcRenderer.invoke('ordner:oeffnen'),
  datenordnerWechseln: () => ipcRenderer.invoke('ordner:wechseln'),
  externOeffnen: (url) => ipcRenderer.invoke('extern', url),
});
