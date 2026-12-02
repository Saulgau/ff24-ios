# Erzeugt Test-Tabellen im Format von "BdB at work" (Visual FoxPro) anhand des Original-Schemas.
# Aufruf: python3 erzeuge_bdb_testdaten.py <schema.json> <zielordner>
import sys, json, os, datetime, dbf
schema = json.load(open(sys.argv[1])); ziel = sys.argv[2]; os.makedirs(ziel, exist_ok=True)
TYP = {'C': 'C({l})', 'N': 'N({l},{d})', 'D': 'D', 'T': 'T', 'L': 'L', 'M': 'M', 'I': 'I', 'Y': 'Y', 'B': 'B', 'F': 'N({l},{d})'}
def tab(name, zeilen):
    felder = []
    for f in schema[name]:
        l, d = int(f['FIELD_LEN']), min(int(f['FIELD_DEC'] or 0), max(0, int(f['FIELD_LEN']) - 2))
        felder.append(f"{f['FIELD_NAME'].lower()} " + TYP[f['FIELD_TYPE']].format(l=l, d=d))
    t = dbf.Table(os.path.join(ziel, name.lower() + '.dbf'), '; '.join(felder), dbf_type='vfp', codepage='cp1252')
    t.open(dbf.READ_WRITE)
    for z in zeilen:
        t.append(z)
    t.close()
D = datetime.date; DT = datetime.datetime
tab('MANDANT', [{'mid': 'M1', 'fname1': 'Betreuungsbüro Müller', 'fstrasse': 'Hauptstraße 1', 'fplz': '88348', 'fort': 'Bad Saulgau', 'fiban1': 'DE89370400440532013000'}])
tab('BETREUER', [{'usernr': 'U1', 'vorname': 'Anna', 'name': 'Müller', 'kzeichen': 'AM', 'ausbild': 'Diplom-Sozialpädagogin'}, {'usernr': 'U2', 'vorname': 'Bernd', 'name': 'Schäfer', 'kzeichen': 'BS', 'ausbild': 'Ausbildung Bankkaufmann', 'inactive': True}])
tab('GERICHT', [{'gnr': 'G1', 'name1': 'Amtsgericht Sigmaringen', 'name2': 'Betreuungsgericht', 'strasse': 'Karlstraße 17', 'plz': '72488', 'ort': 'Sigmaringen', 'bemerkung': 'Öffnungszeiten 8–12 Uhr'}])
tab('GERICHTA', [{'gnra': 'GA1', 'gnr': 'G1', 'anrede': 'Frau', 'name': 'Weber', 'funktion': 'Rechtspflegerin', 'zimmer': '204'}])
tab('ADRESS', [{'id': 'A1', 'kat': 'Bank', 'name1': 'Sparkasse Oberschwaben', 'ort': 'Bad Saulgau'}, {'id': 'A2', 'kat': 'Einrichtung', 'name1': 'Seniorenheim Sonnenhof', 'strasse': 'Am Park 3', 'plz': '88348', 'ort': 'Bad Saulgau'}])
tab('ADRESSA', [{'pid': 'P1', 'aid': 'A2', 'name': 'Klein', 'vorname': 'Sabine', 'funktion': 'Heimleitung'}])
rtf = r'{\rtf1\ansi{\fonttbl{\f0 Arial;}}\f0 Klient ist h\'f6rbehindert.\par Bitte laut sprechen.}'
tab('KLIENT', [
  {'id': 'K1', 'art': 'Betreuung', 'anrede': 'Herr', 'name': 'Österreicher', 'vorname': 'Jürgen', 'gebdat': D(1950, 5, 17), 'strasse': 'Am Park 3', 'plz': '88348', 'ort': 'Bad Saulgau', 'heim': 1, 'entnahme': 1, 'info': rtf, 'gnr': 'G1', 'gnra1': 'GA1', 'g_geschnr': 'XVII 123/25', 'g_beginn': D(2025, 3, 14), 'pnr1': 'U1', 'geschlecht': 1},
  {'id': 'K2', 'art': 'Ehrenamtliche Betreuung', 'name': 'Schmidt', 'vorname': 'Erika', 'gebdat': D(1938, 1, 2), 'g_beginn': D(2019, 1, 1), 'g_ende': D(2024, 12, 31), 'pnr1': 'U2'},
  {'id': 'K3', 'art': 'Betreuung', 'name': 'Gelöscht', 'vorname': 'X'},
])
tab('KLIENT_X', [{'id': 'K1', 'g_npruef': D(2032, 3, 13), 'g_wirkung': 'Vermögenssorge, Gesundheitssorge'}])
tab('KLIENT_C', [{'cid': 'C1', 'kid': 'K1', 'aid': 'A2', 'pid': 'P1', 'art': 'Pflegeheim'}, {'cid': 'C2', 'kid': 'K1', 'aid': 'A1', 'art': 'Bank', 'az': 'Konto 4711'}])
tab('KLIENT_D', [{'did': 'D1', 'id': 'K1', 'thema': 'Erstgespräch', 'inhalt': 'Gespräch im Heim geführt.', 'lastdate': D(2025, 3, 20)}])
tab('KLIENT_N', [{'nid': 'N1', 'id': 'K1', 'datum': D(2025, 4, 2), 'zeit': '10:15:00', 'bericht': 'Telefonat Sozialamt', 'inhalt': 'Antrag Grundsicherung besprochen.'}])
tab('VORLAGE', [{'vnr': 'V1', 'id': 'K1', 'betreff': 'Jahresbericht', 'frist': DT(2026, 3, 14, 9, 0), 'prio': 1}, {'vnr': 'V2', 'id': 'K1', 'betreff': 'Erledigt', 'frist': DT(2025, 5, 1), 'proz': 100}])
tab('TERMINE', [{'id': 'T1', 'datum': D(2026, 12, 3), 'start': 600, 'dauer': 90, 'betreff': 'Heimbesuch', 'klient': 'K1'}])
tab('KONTEN', [{'ktoid': 'KT1', 'id': 'K1', 'bezeich': 'Girokonto Sparkasse', 'bank': 'Sparkasse Oberschwaben', 'iban': 'DE89 3704 0044 0532 0130 00', 'anfsaldo': 1500.5, 'anlage': D(2025, 3, 14), 'euro': 1}, {'ktoid': 'KT2', 'id': 'K2', 'bezeich': 'Altes Sparbuch', 'anfsaldo': 1955.83, 'anlage': D(1999, 1, 1), 'euro': 0}])
tab('BUCHUNG', [
  {'bid': 'B1', 'ktoid': 'KT1', 'datum': D(2025, 4, 1), 'betrag': 1234.56, 'ename': 'Deutsche Rentenversicherung', 'vwz1': 'Rente 04/2025', 'euro': 1},
  {'bid': 'B2', 'ktoid': 'KT1', 'datum': D(2025, 4, 3), 'betrag': -980.0, 'ename': 'Sonnenhof', 'vwz1': 'Heimkosten', 'euro': 1},
  {'bid': 'B3', 'ktoid': 'KT2', 'datum': D(2000, 6, 1), 'betrag': 195.58, 'buchtext': 'Zinsen', 'euro': 0},
])
tab('VERMVERZ', [{'vid': 'VV1', 'id': 'K1', 'text': 'Pkw VW Golf', 'betrag': 3500, 'datum': D(2025, 3, 14), 'euro': 1}])
tab('KLIENT_H', [{'hid': 'H1', 'id': 'K1', 'art': 'Altersrente', 'einnahme': True, 'betrag': 1234.56, 'von': D(2025, 1, 1), 'euro': 1}])
tab('KLIENT_L', [{'leis_id': 'L1', 'kid': 'K1', 'datum': D(2025, 4, 2), 'leistung': 'Telefonat', 'min': 15, 'km': 0}])
tab('RECHNUNG', [{'nr': 'R1', 'patnr': 'K1', 'renummer': 17, 'redatum': D(2025, 7, 1), 'von': D(2025, 3, 15), 'bis': D(2025, 6, 14), 'rebrutto': 1281.0, 'renetto': 1281.0, 'reuro': 1}])
tab('RSS', [{'ident': 'X1', 'title': 'Nachricht'}])
# gelöschter Datensatz K3
t = dbf.Table(os.path.join(ziel, 'klient.dbf')); t.open(dbf.READ_WRITE)
for r in t:
    if r.id.strip() == 'K3': dbf.delete(r)
t.close()
print('ok', sorted(os.listdir(ziel)))
