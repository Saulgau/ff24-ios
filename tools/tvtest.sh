#!/bin/bash
# 2026-12-27: Apple-TV-Fernbedienungstest im Simulator (Owner: „alles durchklicken, Video aufnehmen“).
# Pfeiltasten = Wischen, Return = OK, Escape = Zurück/Menü. Nimmt ein Video auf + Foto nach jedem Schritt.
set -u
mkdir -p shots
APP=build/Build/Products/Release-appletvsimulator/FilmFrei24TV.app; BID=com.filmfrei24.tv
# 2026-12-29: neue Xcode-Bilder auf GitHub bringen die tvOS-Laufzeit nicht immer mit → nachladen
if ! xcrun simctl list runtimes | grep -q "tvOS"; then echo "tvOS-Laufzeit fehlt, lade nach"; perl -e "alarm 1500; exec @ARGV" xcodebuild -downloadPlatform tvOS 2>&1 | tail -3; fi
xcrun simctl list runtimes | grep -i tvos
RT=$(xcrun simctl list runtimes -j | python3 -c "import json,sys;r=[x for x in json.load(sys.stdin)['runtimes'] if x['platform']=='tvOS' and x['isAvailable']];print(r[-1]['identifier'])")
DT=$(xcrun simctl list devicetypes -j | python3 -c "import json,sys;d=[x for x in json.load(sys.stdin)['devicetypes'] if 'Apple TV 4K' in x['name']];print(d[-1]['identifier'])")
echo "Laufzeit $RT Gerät $DT"
DEV=$(xcrun simctl create tvtest "$DT" "$RT"); xcrun simctl boot "$DEV"; xcrun simctl bootstatus "$DEV" -b >/dev/null
open -a Simulator --args -CurrentDeviceUDID "$DEV"; sleep 8
xcrun simctl install "$DEV" "$APP"
N=0
shot() { N=$((N+1)); xcrun simctl io "$DEV" screenshot "shots/$(printf %02d $N)-$1.png" >/dev/null 2>shots/shot.err || { echo "Foto $N fehlgeschlagen:"; head -3 shots/shot.err; }; echo "Foto $N $1"; }
key() { # key <code> [anzahl] [pause]
  local c=$1 n=${2:-1} p=${3:-0.8}
  for ((i=0;i<n;i++)); do perl -e 'alarm 10; exec @ARGV' osascript -e 'tell application "Simulator" to activate' -e "tell application \"System Events\" to key code $c" >/dev/null 2>&1; sleep $p; done
}
L=123; R=124; D=125; U=126; OK=36; BACK=53
run() { # run <name> <launch-args...>
  xcrun simctl terminate "$DEV" "$BID" 2>/dev/null
  perl -e 'alarm 60; exec @ARGV' xcrun simctl launch "$DEV" "$BID" -ff24screen "$@" >/dev/null
}
# Hintergrundjobs erben in nicht-interaktiver bash ein ignoriertes SIGINT → perl setzt es zurück, sonst wird das Video nie abgeschlossen
perl -e '$SIG{INT}="DEFAULT"; exec @ARGV' xcrun simctl io "$DEV" recordVideo --codec=h264 --force shots/tvtest.mp4 > shots/video.log 2>&1 &
VID=$!
sleep 2
# 2026-12-30 Live TV (LiveTV6.swift): Übersicht, ▲▼ Sender, ▶ Programm, Zurück, OK Vollbild, ▲▼ umschalten, OK zurück
run live; sleep 22; shot live-start
key $D 2 0.8; sleep 2; shot live-sender3
key $R 1 1.2; shot live-programm
key $R 3 0.9; shot live-spaeter
key $D 1 1.2; shot live-spaeter-runter
key $BACK 1 1.5; shot live-zurueck-senderliste
key $OK 1 1.5; shot live-vollbild
sleep 7; shot live-vollbild-ohne-leiste
key $D 1 1.5; shot live-umgeschaltet
key $D 3 1.2; shot live-umgeschaltet3
key $OK 1 3; shot live-zurueck-uebersicht
key $L 1 1.5; shot live-leiste
if [ "${ONLY_LIVE:-0}" = 1 ]; then
  kill -INT $VID; for i in $(seq 30); do kill -0 $VID 2>/dev/null || break; sleep 1; done
  xcrun simctl shutdown "$DEV"; xcrun simctl delete "$DEV"; ls -la shots; exit 0
fi
# 2026-12-29 Neue Apple-TV-Oberfläche (TV6.swift): alle Seiten wie Website ?tv=1
# 1) Startseite: Titelbild-Karte, Reihen, Leiste
run none; sleep 20; shot start
key $R 1 1.5; shot hero-rechts
key $L 1 1.5; shot hero-zurueck
key $D 1 1.5; shot reihe1
key $R 3 0.8; shot reihe1-rechts
key $D 1 1.5; shot reihe2
key $D 1 1.5; shot reihe3
key $U 3 1; shot wieder-oben
key $L 1 1.5; shot leiste-offen
key $U 3 0.8; shot leiste-profil
key $D 3 0.8; shot leiste-meine-liste
key $D 1 0.8; shot leiste-filme
key $OK 1 3; shot filme-ueber-leiste
key $BACK 1 3; shot zurueck-start
# 2) Filme / Serien / Dokus / Meine Liste
run filme; sleep 15; shot filme
key $D 1 1.2; shot filme-raster
key $R 2 0.8; shot filme-raster-rechts
key $U 1 1.2; shot filme-pillen
key $R 2 0.8; key $OK 1 1.5; shot filme-genre
run serien; sleep 15; shot serien
run doku; sleep 15; shot dokus
run merkliste; sleep 12; shot meine-liste
# 3) Detail Film
run detail-film; sleep 16; shot detail-film
key $R 1 1; shot detail-film-rund1
key $R 1 1; shot detail-film-rund2
key $L 3 0.6; key $D 1 1.8; shot detail-film-reiter
key $D 1 1.5; shot detail-film-empfehlungen
key $U 1 1.5; key $R 2 1; shot detail-film-details-reiter
key $D 1 1.5; shot detail-film-details
key $U 2 1.5; shot detail-film-wieder-oben
# 4) Detail Serie: Staffeln links, Folgen rechts
run detail-serie; sleep 16; shot detail-serie
key $D 1 1.8; shot serie-reiter
key $D 1 1.5; shot serie-staffeln
key $D 1 1.2; shot serie-staffel2
key $R 1 1.2; shot serie-folgen
key $D 2 1; shot serie-folgen-runter
# 5) Suche (Apple-Tastatur)
run suche; sleep 15; shot suche
key $U 1 1; shot suche-hoch
perl -e 'alarm 10; exec @ARGV' osascript -e 'tell application "Simulator" to activate' -e 'tell application "System Events" to keystroke "batman"' >/dev/null 2>&1; sleep 3; shot suche-batman
key $D 3 1; shot suche-treffer
# 6) Einstellungen
run konto; sleep 12; shot einstellungen
key $D 1 1; shot einst-app
key $OK 1 2; shot app-einstellungen
key $D 1 1; key $OK 1 1.5; shot schnee-aus
key $U 1 1; key $OK 1 1.5; shot schnee-an
key $BACK 1 2; shot einst-zurueck
key $U 1 1; key $OK 1 5; shot qr-anmeldung
key $BACK 1 2
# 7) Player
run player-film; sleep 22; shot player-laeuft
key $D 1 1.5; shot player-leiste
key $U 1 1.2; shot player-zahnrad
key $L 1 1.2; shot player-anfang
key $R 1 1; key $OK 1 2; shot player-einstellungen
key $D 1 1; shot player-einst-2
key $R 1 1.5; shot player-unterliste
key $BACK 1 1.5; shot player-zurueck-hauptliste
key $BACK 1 1.5; shot player-einst-zu
key $D 1 1; key $R 3 0.4; sleep 0.5; shot player-spulen
sleep 3; key $OK 1 2; shot player-pause
key $BACK 1 2; shot player-zurueck1
key $BACK 1 4; shot player-zu
run player-ende; sleep 25; shot serie-player
sleep 2
kill -INT $VID; for i in $(seq 30); do kill -0 $VID 2>/dev/null || break; sleep 1; done; ls -la shots/tvtest.mp4
xcrun simctl shutdown "$DEV"; xcrun simctl delete "$DEV"
ls -la shots
