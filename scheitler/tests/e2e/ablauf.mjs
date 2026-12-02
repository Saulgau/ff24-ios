// Kompletter Arbeitsablauf im echten Browser (Chromium = Windows-Engine, WebKit = iPhone-Engine).
// Aufruf: node tests/e2e/ablauf.mjs <playwright-modulpfad> <screenshot-ordner>
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';

const hier = path.dirname(fileURLToPath(import.meta.url));
const WEB = path.resolve(hier, '../../web');
const FIX = path.resolve(hier, '../fixtures');
const require = createRequire(import.meta.url);
const { chromium, webkit } = require(process.argv[2]);
const SHOTS = process.argv[3];
fs.mkdirSync(SHOTS, { recursive: true });

const MIME = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.wasm': 'application/wasm', '.png': 'image/png', '.json': 'application/json' };
const server = http.createServer((req, res) => {
  const p = path.join(WEB, decodeURIComponent(new URL(req.url, 'http://x').pathname === '/' ? '/index.html' : new URL(req.url, 'http://x').pathname));
  if (!p.startsWith(WEB) || !fs.existsSync(p)) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { 'Content-Type': MIME[path.extname(p)] || 'application/octet-stream' });
  fs.createReadStream(p).pipe(res);
}).listen(0);
const URL0 = `http://127.0.0.1:${server.address().port}/`;

let fehlerGesamt = 0;
function pruefe(bed, text) {
  if (!bed) { fehlerGesamt++; console.log(`  ✗ ${text}`); } else console.log(`  ✓ ${text}`);
}

async function ablauf(browserTyp, name, kontextOpt) {
  console.log(`\n=== ${name} ===`);
  const browser = await browserTyp.launch();
  const ctx = await browser.newContext({ locale: 'de-DE', acceptDownloads: true, ...kontextOpt });
  const page = await ctx.newPage();
  const jsFehler = [];
  page.on('pageerror', (e) => jsFehler.push(`pageerror: ${e.message}`));
  page.on('console', (m) => { if (m.type() === 'error') jsFehler.push(`console: ${m.text()}`); });
  page.on('dialog', (d) => d.accept());
  const shot = (n) => page.screenshot({ path: path.join(SHOTS, `${name}-${n}.png`), fullPage: false });
  const dlg = () => page.locator('.dialog').last();
  const fuelle = async (feld, wert) => {
    const el = dlg().locator(`[name="${feld}"]`);
    const tag = await el.evaluate((e) => e.tagName);
    if (tag === 'SELECT') await el.selectOption(String(wert)); else await el.fill(String(wert));
  };
  const knopfDlg = (text) => dlg().locator('footer button').filter({ hasText: new RegExp(`^\\s*${text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}\\s*$`) }).click();
  const toastDa = async () => { await page.locator('.toast').first().waitFor({ timeout: 5000 }); };

  await page.goto(URL0);
  // 1. Ersteinrichtung
  await dlg().waitFor();
  await knopfDlg('Los geht’s');
  pruefe(await dlg().locator('.mit-fehler').count() >= 3, 'Pflichtfelder werden bei leerer Ersteinrichtung markiert');
  await fuelle('buero_name', 'Betreuungsbüro Scheitler');
  await fuelle('buero_strasse', 'Hauptstraße 5');
  await fuelle('buero_plz', '88348');
  await fuelle('buero_ort', 'Bad Saulgau');
  await fuelle('vorname', 'Maria');
  await fuelle('nachname', 'Scheitler');
  await fuelle('anrede', 'Frau');
  await fuelle('stufe', '2');
  await fuelle('stufe_ab', '2023-01-01');
  await knopfDlg('Los geht’s');
  await page.locator('h1', { hasText: 'Übersicht' }).waitFor();
  pruefe(true, 'Ersteinrichtung abgeschlossen, Übersicht sichtbar');
  await shot('01-uebersicht');

  // 2. Klient anlegen
  await page.locator('#navigation a[data-nav="klienten"]').click();
  await page.locator('button', { hasText: 'Neuer Klient' }).click();
  await fuelle('anrede', 'Herr');
  await fuelle('vorname', 'Jürgen');
  await fuelle('nachname', 'Österreicher');
  await fuelle('geburtsdatum', '1950-05-17');
  await fuelle('strasse', 'Am Park 3');
  await fuelle('plz', '88348');
  await fuelle('ort', 'Bad Saulgau');
  await knopfDlg('Anlegen');
  await page.locator('h1', { hasText: 'Jürgen Österreicher' }).waitFor();
  pruefe(true, 'Klient angelegt, Akte geöffnet');
  await shot('02-akte');

  // 3. Betreuung erfassen + Gericht neu anlegen
  await page.locator('.reiter a', { hasText: 'Betreuung' }).click();
  await page.locator('button', { hasText: 'Betreuungsdaten erfassen' }).click();
  await fuelle('aktenzeichen', 'XVII 123/26');
  await fuelle('betreuung_beginn', '2026-01-10');
  await fuelle('ueberpruefung_bis', '2033-01-09');
  await dlg().locator('.chip-wahl', { hasText: 'Vermögenssorge' }).click();
  await dlg().locator('.chip-wahl', { hasText: 'Gesundheitssorge' }).click();
  await knopfDlg('Speichern');
  await dlg().locator('h3', { hasText: 'Betreuungsgericht' }).waitFor();
  await knopfDlg('+ Neue Adresse');
  await fuelle('firma', 'Amtsgericht Sigmaringen');
  await fuelle('abteilung', 'Betreuungsgericht');
  await fuelle('strasse', 'Karlstraße 17');
  await fuelle('plz', '72488');
  await fuelle('ort', 'Sigmaringen');
  await knopfDlg('Speichern');
  await page.locator('dd', { hasText: 'Amtsgericht Sigmaringen' }).waitFor();
  pruefe(await page.locator('.marke-chip', { hasText: 'Vermögenssorge' }).count() === 1, 'Aufgabenkreise gespeichert');

  // 4. Vergütungsstatus
  await page.locator('button', { hasText: 'Änderung eintragen' }).click();
  await fuelle('ab', '2026-01-10');
  await fuelle('stationaer', '0');
  await fuelle('mittellos', '0');
  await knopfDlg('Speichern');
  await page.locator('td', { hasText: 'Andere Wohnform' }).waitFor();
  pruefe(true, 'Vergütungsstatus gespeichert');
  await shot('03-betreuung');

  // 5. VBVG-Abrechnung erstes Quartal
  await page.locator('.reiter a', { hasText: 'Abrechnung' }).click();
  const abrKnopf = page.locator('button[data-aktion="vbvg"][data-von="2026-01-11"]');
  await abrKnopf.click();
  await dlg().locator('.summenzeile').waitFor();
  const summe = await dlg().locator('.summenzeile b').innerText();
  pruefe(summe.replace(/\s/g, '') === '1.281,00€', `VBVG Q1 = 3 × 427 € (ist: ${summe})`);
  await shot('04-vbvg');
  await knopfDlg('Abrechnung erstellen');
  await dlg().locator('h3', { hasText: 'Bitte bestätigen' }).waitFor();
  await knopfDlg('Später');
  await page.locator('h1', { hasText: 'Abrechnung R2026-0001' }).waitFor();
  pruefe(true, 'Abrechnung R2026-0001 angelegt');
  await page.locator('button', { hasText: 'Zahlung erfassen' }).click();
  await knopfDlg('Speichern');
  await page.locator('.marke-chip', { hasText: 'Bezahlt' }).waitFor();
  pruefe(true, 'Zahlung erfasst');

  // 6. Vermögen: Konto + Buchung + Bankimport
  await page.goto(`${URL0}#/klient/${await page.evaluate(() => location.hash.split('/')[2]) || ''}`);
  await page.locator('a.zurueck').first().click().catch(() => {});
  await page.locator('#navigation a[data-nav="klienten"]').click();
  await page.locator('tr[data-link]').first().click();
  await page.locator('.reiter a', { hasText: 'Vermögen' }).click();
  await page.locator('button', { hasText: '+ Konto' }).click();
  await fuelle('bezeichnung', 'Girokonto Sparkasse');
  await fuelle('iban', 'DE89 3704 0044 0532 0130 01');
  await fuelle('anfangsbestand_cent', '1500,50');
  await knopfDlg('Speichern');
  pruefe(await dlg().locator('.mit-fehler').count() === 1, 'Ungültige IBAN wird abgelehnt');
  await fuelle('iban', 'DE89 3704 0044 0532 0130 00');
  await fuelle('anfangsdatum', '2026-01-10');
  await knopfDlg('Speichern');
  await page.locator('h2', { hasText: 'Buchungen: Girokonto Sparkasse' }).waitFor();
  await page.locator('button', { hasText: '+ Buchung' }).click();
  await fuelle('datum', '2026-02-01');
  await fuelle('richtung', 'ein');
  await fuelle('betrag', '1234,56');
  await fuelle('gegenpartei', 'Deutsche Rentenversicherung');
  await fuelle('kategorie', 'Rente');
  await knopfDlg('Speichern');
  await page.locator('td', { hasText: 'Deutsche Rentenversicherung' }).waitFor();
  const csv = 'Buchungstag;Valutadatum;Buchungstext;Verwendungszweck;Beguenstigter/Zahlungspflichtiger;Betrag;Waehrung\n03.02.26;03.02.26;LASTSCHRIFT;Heimkosten Februar;Pflegeheim Sonnenhof;-980,00;EUR\n05.02.26;05.02.26;LASTSCHRIFT;Strom Abschlag;Stadtwerke;-45,00;EUR\n';
  const csvPfad = path.join(SHOTS, 'auszug.csv');
  fs.writeFileSync(csvPfad, csv);
  const [chooser] = await Promise.all([page.waitForEvent('filechooser'), page.locator('section button', { hasText: 'Kontoauszug einlesen' }).last().click()]);
  await chooser.setFiles(csvPfad);
  await dlg().locator('#vorschau tbody tr').first().waitFor();
  pruefe(await dlg().locator('#vorschau tbody tr').count() === 2, 'Bankimport-Vorschau zeigt 2 Buchungen');
  await shot('05-bankimport');
  await knopfDlg('Ausgewählte übernehmen');
  await page.locator('td', { hasText: 'Stadtwerke' }).waitFor();
  const stand = await page.locator('tr', { hasText: 'Girokonto Sparkasse' }).first().locator('td').nth(1).innerText();
  pruefe(stand.replace(/\s/g, '') === '1.710,06€', `Kontostand 1.500,50 + 1.234,56 − 980 − 45 = 1.710,06 (ist: ${stand})`);
  // erneuter Import -> Dubletten
  const [chooser2] = await Promise.all([page.waitForEvent('filechooser'), page.locator('section button', { hasText: 'Kontoauszug einlesen' }).last().click()]);
  await chooser2.setFiles(csvPfad);
  await dlg().locator('#vorschau tbody tr').first().waitFor();
  pruefe(await dlg().locator('.marke-chip', { hasText: 'schon vorhanden' }).count() === 2, 'Doppelter Import wird erkannt');
  await knopfDlg('Abbrechen');
  await shot('06-vermoegen');

  // 7. Schreiben aus Vorlage
  await page.locator('.reiter a', { hasText: 'Schreiben' }).click();
  await page.locator('button', { hasText: 'Neues Schreiben' }).click();
  const vorlageWert = await dlg().locator('select[name="vorlage"] option', { hasText: 'Kontoanfrage an die Bank' }).getAttribute('value');
  await fuelle('vorlage', vorlageWert);
  await knopfDlg('Weiter');
  await dlg().locator('.editor').waitFor();
  const text = await dlg().locator('.editor').innerText();
  pruefe(text.includes('Jürgen Österreicher'), 'Platzhalter mit Klientendaten gefüllt');
  await shot('07-schreiben');
  await knopfDlg('Speichern');
  await page.locator('td', { hasText: 'Konten von Jürgen Österreicher' }).waitFor();
  pruefe(true, 'Schreiben gespeichert');

  // 8. Notiz
  await page.locator('.reiter a', { hasText: 'Notizen' }).click();
  await page.locator('button', { hasText: '+ Notiz' }).click();
  await fuelle('text', 'Heimbesuch, Klient wirkt zufrieden.');
  await fuelle('minuten', '45');
  await knopfDlg('Speichern');
  await page.locator('td', { hasText: 'Heimbesuch, Klient wirkt zufrieden.' }).waitFor();
  pruefe(true, 'Notiz gespeichert');

  // 9. Datenübernahme aus BdB at work
  await page.goto(`${URL0}#/einstellungen/uebernahme`);
  await page.locator('h2', { hasText: 'Daten aus „BdB at work“' }).waitFor();
  const [chooser3] = await Promise.all([page.waitForEvent('filechooser'), page.locator('button', { hasText: 'Datenordner wählen' }).click()]);
  const dateien = fs.readdirSync(path.join(FIX, 'bdb')).map((f) => path.join(FIX, 'bdb', f));
  await chooser3.setFiles(path.join(FIX, 'bdb'));
  await page.locator('.box.ok', { hasText: 'Übernahme abgeschlossen' }).waitFor({ timeout: 20000 });
  await shot('08-uebernahme');
  pruefe((await page.locator('.box.ok').innerText()).includes('Klienten: 2'), 'Import: 2 Klienten übernommen');
  await page.locator('button', { hasText: 'Zu den Klienten' }).click();
  await page.locator('#statusfilter').selectOption('');
  await page.locator('td', { hasText: 'Schmidt' }).waitFor();
  pruefe(await page.locator('tbody tr').count() === 3, 'Klientenliste enthält 3 Klienten');

  // 10. Übersicht + Fristen + Abrechnungsseite + Adressen + Vorlagen + Einstellungen öffnen ohne Fehler
  for (const r of ['#/einstellungen/hilfe', '#/start', '#/fristen', '#/abrechnung', '#/adressen', '#/vorlagen', '#/einstellungen/betreuer', '#/einstellungen/sicherung', '#/einstellungen/info', '#/einstellungen/buero']) {
    await page.goto(URL0 + r);
    await page.locator('h1').first().waitFor();
    pruefe(await page.locator('.box.fehler', { hasText: 'konnte nicht angezeigt' }).count() === 0, `Seite ${r} öffnet`);
  }
  await page.goto(`${URL0}#/fristen`);
  await shot('09-fristen');
  await page.goto(`${URL0}#/abrechnung`);
  await shot('10-abrechnung');

  // 11. Sicherung herunterladen
  await page.goto(`${URL0}#/einstellungen/sicherung`);
  const [download] = await Promise.all([page.waitForEvent('download'), page.locator('button', { hasText: 'Sicherung jetzt erstellen' }).click()]);
  const sPfad = path.join(SHOTS, `${name}.scheitler`);
  await download.saveAs(sPfad);
  pruefe(fs.statSync(sPfad).size > 10000, 'Sicherungsdatei erstellt');

  // 12. Neu laden -> Daten bleiben
  await page.reload();
  await page.goto(`${URL0}#/klienten`);
  await page.locator('#statusfilter').selectOption('');
  await page.locator('td', { hasText: 'Österreicher' }).first().waitFor();
  pruefe(await page.locator('tbody tr').count() === 3, 'Nach Neuladen sind alle Daten noch da');
  await page.goto(`${URL0}#/start`);
  await page.locator('h1').first().waitFor();
  await shot('11-start-nachher');

  pruefe(jsFehler.length === 0, `Keine JavaScript-Fehler${jsFehler.length ? `: ${jsFehler.join(' | ')}` : ''}`);
  await browser.close();
}

try {
  if (process.env.NUR !== 'iphone') await ablauf(chromium, 'windows', { viewport: { width: 1366, height: 860 } });
  if (process.env.NUR !== 'windows') await ablauf(webkit, 'iphone', { viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
} catch (e) {
  fehlerGesamt++;
  console.log('ABBRUCH:', e.message.split('\n').slice(0, 6).join('\n'));
} finally {
  server.close();
  console.log(`\n${fehlerGesamt ? `❌ ${fehlerGesamt} Fehler` : '✅ Alles bestanden'}`);
  process.exit(fehlerGesamt ? 1 : 0);
}
