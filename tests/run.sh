#!/bin/bash
# Checks the IMMRSV brand and the rules for arranging widgets. Takes a few seconds.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/check-brand.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cp tests/layout.swift "$T/main.swift"
swiftc -O Sources/Island/Core/HomeLayout.swift "$T/main.swift" -o "$T/layout"
"$T/layout"
