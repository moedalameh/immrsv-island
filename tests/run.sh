#!/bin/bash
# Checks the IMMRSV brand and the rules for arranging widgets and looking after a pet. Takes a few seconds.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/check-brand.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/a" "$T/b"
cp tests/layout.swift "$T/a/main.swift"; cp tests/care.swift "$T/b/main.swift"
swiftc -O Sources/Island/Core/HomeLayout.swift "$T/a/main.swift" -o "$T/layout" & A=$!
swiftc -O Sources/Island/Pets/PetCare.swift "$T/b/main.swift" -o "$T/care" & B=$!
wait $A; wait $B
"$T/layout"
"$T/care"
