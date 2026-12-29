#!/bin/bash
# Checks the IMMRSV brand and the rules for arranging widgets and looking after a pet. Takes a few seconds.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/check-brand.sh
# What needs a yes is off until there is one, and everything setup.sh can set exists.
S=Sources/Island/Core/Settings.swift
for k in watchesAgents clipboardEnabled showsMusic checksSpeed hasChosen; do
  grep -q "\"$k\": false" $S && ! grep -q "\"$k\": true" $S || { echo "fail: $k has to be off by default"; exit 1; }
done
for k in $(sed -n '/^KEYS="/,/"$/p' setup.sh | tr -d '"' | tr ' ' '\n' | sed -n 's/^.*://p'); do
  grep -q "forKey: \"$k\"" $S || { echo "fail: setup.sh sets $k, which Settings does not know"; exit 1; }
done
echo "ok: asks first"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/a" "$T/b"
cp tests/layout.swift "$T/a/main.swift"; cp tests/care.swift "$T/b/main.swift"
swiftc -O Sources/Island/Core/HomeLayout.swift "$T/a/main.swift" -o "$T/layout" & A=$!
swiftc -O Sources/Island/Pets/PetCare.swift "$T/b/main.swift" -o "$T/care" & B=$!
wait $A; wait $B
"$T/layout"
"$T/care"
