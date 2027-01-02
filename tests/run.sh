#!/bin/bash
# Checks the IMMRSV brand, the rules for arranging widgets and looking after a pet, how agents are found, when an update is offered, what add-ons may say, and how much of the clipboard is kept. Takes a few seconds.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/check-brand.sh
# What needs a yes is off until there is one, and everything setup.sh can set exists.
S=Sources/Island/Core/Settings.swift
for k in watchesAgents asksUsage clipboardEnabled showsMusic checksSpeed hasChosen; do
  grep -q "\"$k\": false" $S && ! grep -q "\"$k\": true" $S || { echo "fail: $k has to be off by default"; exit 1; }
done
for k in $(sed -n '/^KEYS="/,/"$/p' setup.sh | tr -d '"' | tr ' ' '\n' | sed -n 's/^.*://p'); do
  grep -q "forKey: \"$k\"" $S || { echo "fail: setup.sh sets $k, which Settings does not know"; exit 1; }
done
grep -q '"addOns": \[String\]()' $S || { echo "fail: add-ons have to be off by default"; exit 1; }
echo "ok: asks first"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/a" "$T/b" "$T/c" "$T/d" "$T/e" "$T/f"
cp tests/layout.swift "$T/a/main.swift"; cp tests/care.swift "$T/b/main.swift"; cp tests/agents.swift "$T/c/main.swift"; cp tests/updates.swift "$T/d/main.swift"; cp tests/addons.swift "$T/e/main.swift"; cp tests/clipboard.swift "$T/f/main.swift"
swiftc -O Sources/Island/Core/HomeLayout.swift "$T/a/main.swift" -o "$T/layout" & A=$!
swiftc -O Sources/Island/Pets/PetCare.swift "$T/b/main.swift" -o "$T/care" & B=$!
swiftc -O Sources/Island/Core/{Agent,Support}.swift Sources/Island/Services/AgentTools.swift "$T/c/main.swift" -o "$T/agents" & C=$!
swiftc -O Sources/Island/Services/Release.swift "$T/d/main.swift" -o "$T/updates" & D=$!
swiftc -O Sources/Island/Core/AddOn.swift "$T/e/main.swift" -o "$T/addons" & E=$!
swiftc -O Sources/Island/Core/ClipFolder.swift "$T/f/main.swift" -o "$T/clipboard" & F=$!
wait $A; wait $B; wait $C; wait $D; wait $E; wait $F
"$T/layout"
"$T/care"
"$T/agents"
"$T/updates" Resources/Info.plist
"$T/addons" Resources/add-ons "$T"
"$T/clipboard" "$T"
