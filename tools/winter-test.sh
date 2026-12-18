#!/bin/sh
# Prüft Winter.inSeason aus Shared/Snow.swift unter Linux (ohne SwiftUI: Funktion wird herausgelöst)
set -e
T=$(mktemp -d); D=$(dirname "$0")
{ echo 'import Foundation'; echo 'func inSeasonBerlin(_ d: Date) -> Bool {';
  sed -n '/static func inSeason/,/^    }/p' "$D/../Shared/Snow.swift" | sed '1d;$d' | sed 's/zone/TimeZone(identifier: "Europe\/Berlin")!/'; echo '}'; } > "$T/w.swift"
cp "$D/winter-test.swift" "$T/main.swift"
"${SWIFTC:-$HOME/tools/swift-5.10.1-RELEASE-ubuntu24.04/usr/bin/swiftc}" -o "$T/wt" "$T/w.swift" "$T/main.swift"
"$T/wt"; rm -rf "$T"
