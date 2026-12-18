#!/bin/sh
# Linux-Test der Player-Fokus-Kette (PlayerFocus.swift), siehe focus-test.swift
set -e
T=$(mktemp -d); cp "$(dirname "$0")/focus-test.swift" "$T/main.swift"
"${SWIFTC:-$HOME/tools/swift-5.10.1-RELEASE-ubuntu24.04/usr/bin/swiftc}" -o "$T/ft" "$(dirname "$0")/focus-test-stub.swift" "$(dirname "$0")/../Shared/PlayerFocus.swift" "$T/main.swift"
"$T/ft"; rm -rf "$T"
