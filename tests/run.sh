#!/bin/bash
# Checks the IMMRSV brand, the rules for arranging widgets and looking after a pet, and how agents are found. Takes a few seconds.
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
echo "ok: asks first"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/a" "$T/b" "$T/c"
cp tests/layout.swift "$T/a/main.swift"; cp tests/care.swift "$T/b/main.swift"; cp tests/agents.swift "$T/c/main.swift"
swiftc -O Sources/Island/Core/HomeLayout.swift "$T/a/main.swift" -o "$T/layout" & A=$!
swiftc -O Sources/Island/Pets/PetCare.swift "$T/b/main.swift" -o "$T/care" & B=$!
swiftc -O Sources/Island/Core/{Agent,Support}.swift Sources/Island/Services/AgentTools.swift "$T/c/main.swift" -o "$T/agents" & C=$!
wait $A; wait $B; wait $C
"$T/layout"
"$T/care"
"$T/agents"
