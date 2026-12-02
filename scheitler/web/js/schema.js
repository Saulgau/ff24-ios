// Datenbankschema der Scheitler Software (SQLite).
// Jede Änderung am Schema bekommt eine neue Migration am Ende der Liste – bestehende nie ändern.

export const MIGRATIONEN = [
  // 1: Grundaufbau
  `
  CREATE TABLE einstellungen (schluessel TEXT PRIMARY KEY, wert TEXT);

  CREATE TABLE betreuer (
    id TEXT PRIMARY KEY,
    anrede TEXT, titel TEXT, vorname TEXT, nachname TEXT NOT NULL, kuerzel TEXT,
    email TEXT, telefon TEXT, registriernummer TEXT,
    qualifikation TEXT NOT NULL DEFAULT 'hochschule',  -- ohne | lehre | hochschule (für Stundensätze)
    aktiv INTEGER NOT NULL DEFAULT 1,
    notiz TEXT, erstellt TEXT, geaendert TEXT
  );

  -- Vergütungsstufe nach § 8 VBVG, mit Verlauf (Feststellung wirkt ab Antragstellung)
  CREATE TABLE betreuer_stufe (
    id TEXT PRIMARY KEY,
    betreuer_id TEXT NOT NULL REFERENCES betreuer(id) ON DELETE CASCADE,
    ab TEXT NOT NULL, stufe INTEGER NOT NULL CHECK (stufe IN (1,2))
  );

  CREATE TABLE adressen (
    id TEXT PRIMARY KEY,
    kategorie TEXT NOT NULL DEFAULT 'Sonstige',
    firma TEXT, abteilung TEXT, anrede TEXT, titel TEXT, vorname TEXT, nachname TEXT,
    zusatz TEXT, strasse TEXT, plz TEXT, ort TEXT,
    telefon TEXT, mobil TEXT, fax TEXT, email TEXT, web TEXT,
    iban TEXT, bic TEXT, bank TEXT,
    notiz TEXT, erstellt TEXT, geaendert TEXT, alt_id TEXT
  );

  CREATE TABLE klienten (
    id TEXT PRIMARY KEY,
    nummer TEXT,                               -- interne Aktennummer
    fallart TEXT NOT NULL DEFAULT 'betreuung', -- betreuung | ehrenamt | verfahrenspflegschaft | verfahrensbeistand | vormundschaft | ergaenzung | verhinderung | nachlasspflegschaft
    status TEXT NOT NULL DEFAULT 'aktiv',      -- anfrage | aktiv | beendet | archiviert
    betreuer_id TEXT REFERENCES betreuer(id),
    anrede TEXT, titel TEXT, vorname TEXT, nachname TEXT NOT NULL, geburtsname TEXT,
    geschlecht TEXT, geburtsdatum TEXT, geburtsort TEXT, staatsangehoerigkeit TEXT,
    familienstand TEXT, religion TEXT, beruf TEXT, sterbedatum TEXT,
    strasse TEXT, plz TEXT, ort TEXT, adresszusatz TEXT,
    einrichtung_id TEXT REFERENCES adressen(id),
    telefon TEXT, mobil TEXT, email TEXT, notfallkontakt TEXT,
    krankenkasse TEXT, versichertennummer TEXT, rentenversicherungsnummer TEXT,
    steuer_id TEXT, sozialversicherung TEXT, pflegegrad TEXT, schwerbehinderung TEXT,
    personalausweis TEXT, personalausweis_bis TEXT,
    notiz TEXT,
    erstellt TEXT, geaendert TEXT, alt_id TEXT
  );
  CREATE INDEX klienten_name ON klienten(nachname, vorname);

  -- Betreuungs-/Verfahrensdaten (eine Akte kann mehrere Verfahren nacheinander haben)
  CREATE TABLE verfahren (
    id TEXT PRIMARY KEY,
    klient_id TEXT NOT NULL REFERENCES klienten(id) ON DELETE CASCADE,
    gericht_id TEXT REFERENCES adressen(id),
    rechtspfleger_id TEXT REFERENCES adressen(id),
    aktenzeichen TEXT,
    betreuung_beginn TEXT,      -- erstmalige Anordnung der Betreuung (für die Dauer nach § 9 Abs. 2 VBVG)
    bestellt_am TEXT,           -- Bestellung dieses Betreuers (bei Betreuerwechsel später als Beginn)
    ende TEXT,                  -- Aufhebung / Entlassung / Tod
    ueberpruefung_bis TEXT,     -- Überprüfungsfrist (§ 294 FamFG)
    einwilligungsvorbehalt TEXT,
    aufgabenkreise TEXT,        -- JSON-Liste
    verhinderung INTEGER NOT NULL DEFAULT 0,
    bemerkung TEXT, erstellt TEXT, geaendert TEXT
  );

  -- Vergütungsrelevanter Status: Wohnform + Vermögensstatus mit Verlauf (§ 9 Abs. 3, 4 VBVG)
  CREATE TABLE verguetungsstatus (
    id TEXT PRIMARY KEY,
    klient_id TEXT NOT NULL REFERENCES klienten(id) ON DELETE CASCADE,
    ab TEXT NOT NULL,
    stationaer INTEGER NOT NULL DEFAULT 0,
    mittellos INTEGER NOT NULL DEFAULT 0,
    bemerkung TEXT
  );

  CREATE TABLE beteiligte (
    id TEXT PRIMARY KEY,
    klient_id TEXT NOT NULL REFERENCES klienten(id) ON DELETE CASCADE,
    adresse_id TEXT NOT NULL REFERENCES adressen(id),
    rolle TEXT, aktenzeichen TEXT, von TEXT, bis TEXT, bemerkung TEXT
  );

  CREATE TABLE notizen (
    id TEXT PRIMARY KEY,
    klient_id TEXT REFERENCES klienten(id) ON DELETE CASCADE,
    datum TEXT NOT NULL, uhrzeit TEXT,
    art TEXT NOT NULL DEFAULT 'Aktennotiz',  -- Aktennotiz | Telefonat | Besuch | Termin | Schreiben | E-Mail
    betreff TEXT, text TEXT,
    minuten INTEGER, kilometer REAL,
    betreuer_id TEXT REFERENCES betreuer(id),
    erstellt TEXT, geaendert TEXT
  );
  CREATE INDEX notizen_klient ON notizen(klient_id, datum);

  CREATE TABLE wiedervorlagen (
    id TEXT PRIMARY KEY,
    klient_id TEXT REFERENCES klienten(id) ON DELETE CASCADE,
    faellig TEXT NOT NULL, betreff TEXT NOT NULL, text TEXT,
    prioritaet INTEGER NOT NULL DEFAULT 2,  -- 1 hoch, 2 normal, 3 niedrig
    erledigt_am TEXT, betreuer_id TEXT REFERENCES betreuer(id),
    erstellt TEXT, geaendert TEXT
  );
  CREATE INDEX wv_faellig ON wiedervorlagen(erledigt_am, faellig);

  CREATE TABLE termine (
    id TEXT PRIMARY KEY,
    klient_id TEXT REFERENCES klienten(id) ON DELETE SET NULL,
    datum TEXT NOT NULL, von TEXT, bis TEXT, titel TEXT NOT NULL, ort TEXT, notiz TEXT,
    betreuer_id TEXT REFERENCES betreuer(id),
    erstellt TEXT, geaendert TEXT
  );
  CREATE INDEX termine_datum ON termine(datum);

  -- Abrechnungen / Vergütungsanträge / Rechnungen
  CREATE TABLE abrechnungen (
    id TEXT PRIMARY KEY,
    klient_id TEXT NOT NULL REFERENCES klienten(id) ON DELETE CASCADE,
    nummer TEXT NOT NULL UNIQUE,
    art TEXT NOT NULL,          -- vbvg | stunden | vp_pauschal | verfahrensbeistand | ehrenamt | frei
    von TEXT, bis TEXT,
    zahler TEXT,                -- staatskasse | betreuter | gemischt | sonstige
    empfaenger_id TEXT REFERENCES adressen(id),
    positionen TEXT NOT NULL,   -- JSON
    netto_cent INTEGER NOT NULL DEFAULT 0, ust_cent INTEGER NOT NULL DEFAULT 0, brutto_cent INTEGER NOT NULL DEFAULT 0,
    datum TEXT NOT NULL, eingereicht_am TEXT, bezahlt_am TEXT, bezahlt_cent INTEGER,
    erloeschen_am TEXT, bemerkung TEXT,
    erstellt TEXT, geaendert TEXT
  );

  -- Erfasste Zeiten/Auslagen für Stundenabrechnungen
  CREATE TABLE leistungen (
    id TEXT PRIMARY KEY,
    klient_id TEXT NOT NULL REFERENCES klienten(id) ON DELETE CASCADE,
    datum TEXT NOT NULL, taetigkeit TEXT NOT NULL,
    minuten INTEGER NOT NULL DEFAULT 0, sonderzeit INTEGER NOT NULL DEFAULT 0,
    kilometer REAL NOT NULL DEFAULT 0, auslagen_cent INTEGER NOT NULL DEFAULT 0,
    abrechnung_id TEXT REFERENCES abrechnungen(id) ON DELETE SET NULL,
    betreuer_id TEXT REFERENCES betreuer(id),
    erstellt TEXT, geaendert TEXT
  );

  -- Vermögensverwaltung
  CREATE TABLE konten (
    id TEXT PRIMARY KEY,
    klient_id TEXT NOT NULL REFERENCES klienten(id) ON DELETE CASCADE,
    bezeichnung TEXT NOT NULL,
    art TEXT NOT NULL DEFAULT 'Girokonto',  -- Girokonto | Sparkonto | Tagesgeld | Festgeld | Depot | Barkasse | Taschengeld | Sonstiges
    bank TEXT, iban TEXT, bic TEXT, inhaber TEXT,
    anfangsdatum TEXT NOT NULL, anfangsbestand_cent INTEGER NOT NULL DEFAULT 0,
    aufgeloest_am TEXT, notiz TEXT,
    erstellt TEXT, geaendert TEXT, alt_id TEXT
  );

  CREATE TABLE buchungen (
    id TEXT PRIMARY KEY,
    konto_id TEXT NOT NULL REFERENCES konten(id) ON DELETE CASCADE,
    datum TEXT NOT NULL, betrag_cent INTEGER NOT NULL,
    gegenpartei TEXT, verwendungszweck TEXT, kategorie TEXT, beleg TEXT,
    gegenbuchung_id TEXT,       -- Umbuchung zwischen zwei Konten des Klienten
    import_schluessel TEXT,     -- Dublettenschutz beim Bankimport
    erstellt TEXT, geaendert TEXT
  );
  CREATE INDEX buchungen_konto ON buchungen(konto_id, datum);
  CREATE UNIQUE INDEX buchungen_import ON buchungen(konto_id, import_schluessel) WHERE import_schluessel IS NOT NULL;

  -- Sonstige Vermögenswerte und Schulden (Vermögensverzeichnis)
  CREATE TABLE vermoegen (
    id TEXT PRIMARY KEY,
    klient_id TEXT NOT NULL REFERENCES klienten(id) ON DELETE CASCADE,
    art TEXT NOT NULL,           -- Grundbesitz | Fahrzeug | Wertgegenstand | Forderung | Versicherung | Beteiligung | Sonstiges | Verbindlichkeit
    bezeichnung TEXT NOT NULL, wert_cent INTEGER NOT NULL DEFAULT 0,
    bewertet_am TEXT, erworben_am TEXT, abgang_am TEXT, notiz TEXT,
    erstellt TEXT, geaendert TEXT
  );

  -- Regelmäßige Einnahmen/Ausgaben (Rente, Miete, Heimkosten …)
  CREATE TABLE zahlungen (
    id TEXT PRIMARY KEY,
    klient_id TEXT NOT NULL REFERENCES klienten(id) ON DELETE CASCADE,
    richtung TEXT NOT NULL,      -- einnahme | ausgabe
    art TEXT NOT NULL, betrag_cent INTEGER NOT NULL, rhythmus TEXT NOT NULL DEFAULT 'monatlich',
    von TEXT, bis TEXT, zahler_empfaenger TEXT, notiz TEXT,
    erstellt TEXT, geaendert TEXT
  );

  CREATE TABLE vorlagen (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL, kategorie TEXT NOT NULL DEFAULT 'Brief',
    empfaenger TEXT NOT NULL DEFAULT 'frei',  -- frei | klient | gericht | beteiligter
    betreff TEXT, inhalt TEXT NOT NULL,
    system INTEGER NOT NULL DEFAULT 0,
    erstellt TEXT, geaendert TEXT
  );

  CREATE TABLE schreiben (
    id TEXT PRIMARY KEY,
    klient_id TEXT REFERENCES klienten(id) ON DELETE CASCADE,
    vorlage_id TEXT, empfaenger_id TEXT, datum TEXT NOT NULL,
    betreff TEXT, inhalt TEXT NOT NULL,
    erstellt TEXT, geaendert TEXT
  );

  CREATE TABLE dokumente (
    id TEXT PRIMARY KEY,
    klient_id TEXT REFERENCES klienten(id) ON DELETE CASCADE,
    titel TEXT NOT NULL, dateiname TEXT NOT NULL, mime TEXT, groesse INTEGER,
    pfad TEXT NOT NULL, kategorie TEXT, datum TEXT,
    erstellt TEXT, geaendert TEXT
  );

  -- Unveränderte Datensätze aus „BdB at work“, damit beim Umstieg nichts verloren geht
  CREATE TABLE altdaten (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    tabelle TEXT NOT NULL, alt_id TEXT, klient_id TEXT, daten TEXT NOT NULL
  );
  CREATE INDEX altdaten_klient ON altdaten(klient_id);

  CREATE TABLE protokoll (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    zeit TEXT NOT NULL, aktion TEXT NOT NULL, tabelle TEXT, datensatz TEXT, info TEXT
  );
  `,
];
