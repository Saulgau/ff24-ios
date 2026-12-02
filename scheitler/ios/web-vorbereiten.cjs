// Kopiert die gemeinsame Oberfläche nach www/ und bindet die Capacitor-Skripte ein
// (Kern, Synapse, Dateisystem, Teilen, Drucken), damit die App die iPhone-Funktionen nutzen kann.
const fs = require('fs');
const path = require('path');

fs.rmSync('www', { recursive: true, force: true });
fs.cpSync('../web', 'www', { recursive: true });
const ziel = path.join('www', 'vendor', 'cap');
fs.mkdirSync(ziel, { recursive: true });

const dateien = [
  ['@capacitor/core/dist/capacitor.js', 'capacitor.js'],
  ['@capacitor/synapse/dist/synapse.js', 'synapse.js'],
  ['@capacitor/filesystem/dist/plugin.js', 'filesystem.js'],
  ['@capacitor/share/dist/plugin.js', 'share.js'],
  ['@capgo/capacitor-printer/dist/plugin.js', 'printer.js'],
];
for (const [quelle, name] of dateien) {
  const voll = path.join(__dirname, 'node_modules', quelle);
  if (!fs.existsSync(voll)) throw new Error(`Fehlt: ${voll}`);
  fs.copyFileSync(voll, path.join(ziel, name));
}
// Das Dateisystem-Plugin erwartet die globale Variable „synapse“
fs.writeFileSync(path.join(ziel, 'synapse-name.js'), 'window.synapse = window.outsystemsSynapse;\n');

const reihenfolge = ['capacitor.js', 'synapse.js', 'synapse-name.js', 'filesystem.js', 'share.js', 'printer.js'];
const tags = reihenfolge.map((n) => `  <script src="vendor/cap/${n}"></script>`).join('\n');
const index = path.join('www', 'index.html');
const html = fs.readFileSync(index, 'utf8');
if (!html.includes('<script src="vendor/sql-wasm.js"></script>')) throw new Error('Einfügestelle in index.html nicht gefunden');
fs.writeFileSync(index, html.replace('<script src="vendor/sql-wasm.js"></script>', `${tags}\n  <script src="vendor/sql-wasm.js"></script>`));
console.log('www vorbereitet:', reihenfolge.length, 'Capacitor-Skripte eingebunden');
