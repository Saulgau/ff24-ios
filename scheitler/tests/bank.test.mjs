import test from 'node:test';
import assert from 'node:assert/strict';
import { csvEinlesen, camtEinlesen, kategorieVorschlag } from '../web/js/bankimport.js';

const enc = (s) => new TextEncoder().encode(s);
const cp1252 = (s) => Uint8Array.from([...s].map((c) => ({ ä: 0xe4, ö: 0xf6, ü: 0xfc, Ä: 0xc4, ß: 0xdf, '€': 0x80 }[c] ?? c.charCodeAt(0))));

test('Sparkasse CSV-CAMT-Format (Windows-1252, Semikolon)', () => {
  const csv = '"Auftragskonto";"Buchungstag";"Valutadatum";"Buchungstext";"Verwendungszweck";"Beguenstigter/Zahlungspflichtiger";"Kontonummer/IBAN";"BIC (SWIFT-Code)";"Betrag";"Waehrung";"Info"\n'
    + '"DE89370400440532013000";"01.12.26";"01.12.26";"GUTSCHRIFT";"Rente 12/2026";"Deutsche Rentenversicherung";"DE00";"X";"1.234,56";"EUR";"Umsatz gebucht"\n'
    + '"DE89370400440532013000";"03.12.26";"03.12.26";"LASTSCHRIFT";"Heimkosten Dezember";"Pflegeheim Sonnenhof";"DE00";"X";"-980,00";"EUR";"Umsatz gebucht"\n'
    + '"DE89370400440532013000";"03.12.26";"03.12.26";"LASTSCHRIFT";"Heimkosten Dezember";"Pflegeheim Sonnenhof";"DE00";"X";"-980,00";"EUR";"Umsatz gebucht"\n';
  const r = csvEinlesen(cp1252(csv));
  assert.deepEqual(r.fehler, []);
  assert.equal(r.buchungen.length, 3);
  assert.equal(r.buchungen[0].datum, '2026-12-01');
  assert.equal(r.buchungen[0].betrag_cent, 123456);
  assert.equal(r.buchungen[0].gegenpartei, 'Deutsche Rentenversicherung');
  assert.equal(r.buchungen[1].betrag_cent, -98000);
  // zwei gleiche Buchungen bleiben zwei Buchungen, mit unterschiedlichem Schlüssel
  assert.notEqual(r.buchungen[1].import_schluessel, r.buchungen[2].import_schluessel);
  assert.equal(kategorieVorschlag(r.buchungen[0]), 'Rente');
  assert.equal(kategorieVorschlag(r.buchungen[1]), 'Heimkosten');
});

test('Volksbank/DKB mit Vorspann und Umlauten (UTF-8)', () => {
  const csv = 'Kontonummer:;DE12 5001 0517 0648 4898 90\nZeitraum:;01.11.2026 - 30.11.2026\n\n'
    + 'Buchungsdatum;Wertstellung;Status;Zahlungspflichtige*r;Zahlungsempfänger*in;Verwendungszweck;Umsatztyp;IBAN;Betrag (€);Gläubiger-ID\n'
    + '15.11.26;15.11.26;Gebucht;Max Mustermann;Stadtwerke Ulm;Abschlag Strom;Ausgang;DE00;-45,00;\n';
  const r = csvEinlesen(enc(csv));
  assert.equal(r.buchungen.length, 1);
  assert.equal(r.buchungen[0].betrag_cent, -4500);
  assert.equal(r.buchungen[0].datum, '2026-11-15');
  assert.equal(r.buchungen[0].gegenpartei, 'Stadtwerke Ulm');
});

test('Soll/Haben getrennt', () => {
  const csv = 'Datum;Text;Soll;Haben\n02.01.2026;Barabhebung;50,00;\n05.01.2026;Erstattung;;12,30\n';
  const r = csvEinlesen(enc(csv));
  assert.deepEqual(r.buchungen.map((b) => b.betrag_cent), [-5000, 1230]);
});

test('CAMT.053', () => {
  const xml = `<?xml version="1.0" encoding="UTF-8"?>
<Document xmlns="urn:iso:std:iso:20022:tech:xsd:camt.053.001.02"><BkToCstmrStmt><Stmt>
<Acct><Id><IBAN>DE89370400440532013000</IBAN></Id></Acct>
<Ntry><Amt Ccy="EUR">1234.56</Amt><CdtDbtInd>CRDT</CdtDbtInd><Sts>BOOK</Sts><BookgDt><Dt>2026-12-01</Dt></BookgDt><AcctSvcrRef>REF1</AcctSvcrRef>
<NtryDtls><TxDtls><RltdPties><Dbtr><Nm>Deutsche Rentenversicherung</Nm></Dbtr></RltdPties><RmtInf><Ustrd>Rente 12/2026</Ustrd></RmtInf></TxDtls></NtryDtls></Ntry>
<Ntry><Amt Ccy="EUR">80.00</Amt><CdtDbtInd>DBIT</CdtDbtInd><Sts>BOOK</Sts><BookgDt><Dt>2026-12-02</Dt></BookgDt>
<NtryDtls><TxDtls><RltdPties><Cdtr><Nm>Apotheke am Markt &amp; Co</Nm></Cdtr></RltdPties><RmtInf><Ustrd>Zuzahlung</Ustrd></RmtInf></TxDtls></NtryDtls></Ntry>
<Ntry><Amt Ccy="EUR">5.00</Amt><CdtDbtInd>DBIT</CdtDbtInd><Sts>PDNG</Sts><BookgDt><Dt>2026-12-03</Dt></BookgDt></Ntry>
</Stmt></BkToCstmrStmt></Document>`;
  const r = camtEinlesen(enc(xml));
  assert.equal(r.iban, 'DE89370400440532013000');
  assert.equal(r.buchungen.length, 2);
  assert.equal(r.buchungen[1].betrag_cent, -8000);
  assert.equal(r.buchungen[1].gegenpartei, 'Apotheke am Markt & Co');
  assert.equal(kategorieVorschlag(r.buchungen[1]), 'Krankheit / Pflege');
});
