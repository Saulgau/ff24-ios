#!/bin/bash
# 2026-12-27: Apple-TV-Fernbedienungstest im Simulator (Owner: „alles durchklicken, Video aufnehmen“).
# Pfeiltasten = Wischen, Return = OK, Escape = Zurück/Menü. Nimmt ein Video auf + Foto nach jedem Schritt.
set -u
mkdir -p shots
APP=build/Build/Products/Release-appletvsimulator/FilmFrei24TV.app; BID=com.filmfrei24.tv
RT=$(xcrun simctl list runtimes -j | python3 -c "import json,sys;r=[x for x in json.load(sys.stdin)['runtimes'] if x['platform']=='tvOS' and x['isAvailable']];print(r[-1]['identifier'])")
DT=$(xcrun simctl list devicetypes -j | python3 -c "import json,sys;d=[x for x in json.load(sys.stdin)['devicetypes'] if 'Apple TV 4K' in x['name']];print(d[-1]['identifier'])")
DEV=$(xcrun simctl create tvtest "$DT" "$RT"); xcrun simctl boot "$DEV"; xcrun simctl bootstatus "$DEV" -b >/dev/null
open -a Simulator --args -CurrentDeviceUDID "$DEV"; sleep 8
xcrun simctl install "$DEV" "$APP"
N=0
shot() { N=$((N+1)); xcrun simctl io "$DEV" screenshot "shots/$(printf %02d $N)-$1.png" >/dev/null 2>&1; echo "Foto $N $1"; }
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
# 1) Startseite
run none; sleep 18; shot start
key $R 1; shot hero-rechts
key $D 1 1.5; shot reihe1
sleep 4; shot reihe1-breit
sleep 8; shot reihe1-kein-trailer
key $R 2 1; shot reihe1-rechts2
sleep 4; shot reihe1-rechts2-breit
key $R 6 0.7; sleep 4; shot rand-karte-breit
key $L 8 0.4; key $D 1 1.5; shot reihe2
key $D 1 1.5; shot reihe3
key $U 3 1; shot zurueck-oben
# 2) Leiste links (Betreten → aktueller Punkt „Startseite“)
key $L 1 1; shot leiste-1x-links
key $L 6 0.8; shot leiste-ganz-links
key $D 1 1; shot leiste-filme-markiert
key $OK 1 3; shot filme-seite
key $D 1 1.5; shot filme-reihe
key $BACK 1 2; shot filme-zurueck-oben
key $BACK 1 3; shot filme-zurueck-startseite
key $D 1 1.5; key $L 4 0.6; shot leiste-wieder
key $R 1 1.5; shot leiste-rechts-zurueck
# 3) Detail Film über Reihe
key $OK 1 4; shot detail-film
key $D 1 1.5; shot detail-reiter
key $R 1 1.5; shot detail-reiter-2
key $R 1 1.5; shot detail-reiter-3
key $L 2 1; key $D 1 1.5; shot detail-empfehlungen
key $R 2 1; sleep 4; shot detail-empfehlungen-rechts
key $BACK 1 2; shot detail-zurueck-oben
key $BACK 1 3; shot zur-startseite
# 4) Player über ABSPIELEN im Titelbild
key $U 3 1; shot titelbild
key $OK 1 14; shot player-laeuft
key $OK 1 2; shot player-pause
key $U 1 1; shot player-oben-zurueck
key $R 1 1; shot player-oben-rechts
key $D 1 1; shot player-play
key $D 1 1; shot player-leiste
key $R 1 2; shot player-steuerung
key $OK 1 3; shot player-weiter
key $BACK 1 4; shot player-zu
# 5) Serie: Folgen
run detail-serie; sleep 18; shot serie
key $D 1 1.5; shot serie-reiter
key $D 1 1.5; shot serie-staffeln
key $D 1 1.5; shot serie-folgen
key $R 2 1; shot serie-folgen-rechts
key $OK 1 14; shot serie-folge-player
key $D 1 1.5; shot serie-player-pille
key $BACK 1 4; shot serie-player-zu
key $BACK 1 2; key $BACK 1 3; shot serie-zurueck
# 6) Suche
run suche; sleep 15; shot suche
key $D 1 1.5; shot suche-raster
# 7) Profil (im Simulator abgemeldet → Anmelden/Konto erstellen)
run konto; sleep 12; shot profil
key $R 1; shot profil-rechts
key $L 3 0.8; shot profil-leiste
sleep 2
kill -INT $VID; for i in $(seq 30); do kill -0 $VID 2>/dev/null || break; sleep 1; done; ls -la shots/tvtest.mp4
xcrun simctl shutdown "$DEV"; xcrun simctl delete "$DEV"
ls -la shots
