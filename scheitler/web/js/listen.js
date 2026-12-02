// Auswahllisten für Eingabefelder. Bewusst kurz und verständlich gehalten.

export const FALLARTEN = {
  betreuung: 'Rechtliche Betreuung (beruflich)',
  ehrenamt: 'Ehrenamtliche Betreuung',
  verhinderung: 'Verhinderungsbetreuung',
  ergaenzung: 'Ergänzungs-/Sterilisationsbetreuung',
  verfahrenspflegschaft: 'Verfahrenspflegschaft',
  verfahrensbeistand: 'Verfahrensbeistandschaft',
  vormundschaft: 'Vormundschaft / Pflegschaft',
  nachlasspflegschaft: 'Nachlasspflegschaft',
};

export const STATUS = {
  anfrage: 'Anfrage',
  aktiv: 'Aktiv',
  beendet: 'Beendet',
  archiviert: 'Archiviert',
};

export const ANREDEN = ['Frau', 'Herr', 'Divers', 'Familie', 'Firma'];
export const GESCHLECHT = ['weiblich', 'männlich', 'divers'];
export const FAMILIENSTAND = ['ledig', 'verheiratet', 'eingetragene Lebenspartnerschaft', 'getrennt lebend', 'geschieden', 'verwitwet'];

export const AUFGABENKREISE = [
  'Alle Angelegenheiten', 'Aufenthaltsbestimmung', 'Behördenangelegenheiten', 'Entgegennahme und Öffnen der Post',
  'Erbschaftsangelegenheiten', 'Geltendmachung von Ansprüchen', 'Gesundheitssorge', 'Rentenangelegenheiten',
  'Unterbringung', 'Vermögenssorge', 'Versicherungsangelegenheiten', 'Vertretung gegenüber Einrichtungen',
  'Vertretung gegenüber Pflegediensten', 'Wohnungsangelegenheiten', 'Telekommunikation',
];

export const ADRESS_KATEGORIEN = [
  'Gericht', 'Betreuungsbehörde', 'Behörde', 'Sozialamt', 'Jobcenter', 'Rentenversicherung', 'Krankenkasse',
  'Pflegekasse', 'Versicherung', 'Bank', 'Einrichtung', 'Pflegedienst', 'Arzt', 'Krankenhaus', 'Apotheke',
  'Vermieter', 'Versorger', 'Gläubiger', 'Rechtsanwalt', 'Notar', 'Angehörige', 'Arbeitgeber', 'Sonstige',
];

export const NOTIZ_ARTEN = ['Aktennotiz', 'Telefonat', 'Hausbesuch', 'Heimbesuch', 'Klinikbesuch', 'Gespräch im Büro', 'Schreiben', 'E-Mail', 'Textnachricht'];

export const KONTO_ARTEN = ['Girokonto', 'Sparkonto', 'Tagesgeld', 'Festgeld', 'Depot', 'Barkasse', 'Taschengeld', 'Sonstiges'];

export const VERMOEGEN_ARTEN = ['Grundbesitz', 'Fahrzeug', 'Wertgegenstand', 'Wertpapiere', 'Forderung', 'Versicherung', 'Beteiligung', 'Sonstiges', 'Verbindlichkeit'];

export const BUCHUNGS_KATEGORIEN = {
  einnahme: ['Rente', 'Grundsicherung / Sozialhilfe', 'Bürgergeld', 'Wohngeld', 'Pflegegeld', 'Lohn / Gehalt', 'Kindergeld', 'Unterhalt', 'Zinsen / Erträge', 'Erstattung', 'Verkaufserlös', 'Sonstige Einnahme'],
  ausgabe: ['Miete / Nebenkosten', 'Heimkosten', 'Barbetrag / Taschengeld', 'Lebensunterhalt', 'Strom / Gas / Wasser', 'Telefon / Internet / Rundfunk', 'Versicherungen', 'Krankheit / Pflege', 'Kleidung', 'Schuldentilgung', 'Betreuervergütung', 'Bankgebühren', 'Sonstige Ausgabe'],
  neutral: ['Umbuchung'],
};

export const ZAHLUNGS_ARTEN = {
  einnahme: ['Altersrente', 'Erwerbsminderungsrente', 'Witwen-/Waisenrente', 'Betriebsrente', 'Grundsicherung', 'Bürgergeld', 'Sozialhilfe', 'Wohngeld', 'Pflegegeld', 'Blindengeld', 'Arbeitseinkommen', 'Werkstattlohn (WfbM)', 'Kindergeld', 'Unterhalt', 'Kapitalerträge', 'Mieteinnahmen', 'Sonstiges'],
  ausgabe: ['Miete', 'Heimkosten (Eigenanteil)', 'Nebenkosten', 'Strom', 'Telefon/Internet', 'Rundfunkbeitrag', 'Versicherung', 'Kredit/Raten', 'Barbetrag', 'Zuzahlungen', 'Sonstiges'],
};

export const RHYTHMUS = { monatlich: 'monatlich', vierteljaehrlich: 'vierteljährlich', halbjaehrlich: 'halbjährlich', jaehrlich: 'jährlich', einmalig: 'einmalig' };

export const WV_VORLAGEN = ['Abrechnung VBVG', 'Überprüfungsfrist', 'Jahresbericht', 'Rechnungslegung', 'Antrag verlängern', 'Ausweis läuft ab', 'Zuzahlungsbefreiung', 'Geburtstag', 'Rückruf', 'Sonstiges'];
