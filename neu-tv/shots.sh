#!/bin/bash
# Simulator-Fotos der Apple-TV-Test-App (Startseite, Fokus, Detail Film/Serie).
set -u
mkdir -p shots
APP=build/Build/Products/Release-appletvsimulator/FF24NeuTV.app; BID=com.filmfrei24.neutv
RT=$(xcrun simctl list runtimes -j | python3 -c "import json,sys;r=[x for x in json.load(sys.stdin)['runtimes'] if x['platform']=='tvOS' and x['isAvailable']];print(r[-1]['identifier'] if r else '')")
DT=$(xcrun simctl list devicetypes -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devicetypes']
for w in ['Apple TV 4K (3rd','Apple TV 4K']:
  m=[x for x in d if w.lower() in x['name'].lower()]
  if m: print(m[-1]['identifier']); break")
DEV=$(xcrun simctl create neutv "$DT" "$RT"); xcrun simctl boot "$DEV"; xcrun simctl bootstatus "$DEV" -b >/dev/null
xcrun simctl install "$DEV" "$APP"
key() { perl -e 'alarm 10; exec @ARGV' osascript -e 'tell application "Simulator" to activate' -e 'delay 0.5' -e "tell application \"System Events\" to key code $1" >/dev/null 2>&1 || echo "Taste $1 nicht moeglich"; }
for sc in home detail-film detail-serie; do
  perl -e 'alarm 60; exec @ARGV' xcrun simctl launch "$DEV" "$BID" -ff24screen "$sc" >/dev/null
  sleep 22; xcrun simctl io "$DEV" screenshot "shots/$sc.png" >/dev/null 2>&1
  if [ "$sc" = home ]; then
    key 124; sleep 3; xcrun simctl io "$DEV" screenshot "shots/home-fokus.png" >/dev/null 2>&1
    key 125; sleep 3; xcrun simctl io "$DEV" screenshot "shots/home-runter.png" >/dev/null 2>&1
    key 123; key 123; key 123; key 123; sleep 2; xcrun simctl io "$DEV" screenshot "shots/home-leiste.png" >/dev/null 2>&1
  fi
  if [ "$sc" = detail-serie ]; then
    key 125; key 125; sleep 3; xcrun simctl io "$DEV" screenshot "shots/detail-serie-folgen.png" >/dev/null 2>&1
  fi
  xcrun simctl terminate "$DEV" "$BID" 2>/dev/null
done
ls -la shots
