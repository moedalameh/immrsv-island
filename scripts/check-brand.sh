#!/bin/bash
# Fails when the IMMRSV logo or credit has been changed or is no longer shown. The build and CI run it.
# Island's license (CPAL-1.0, section 14 and Exhibit B) asks every copy to keep them. See BRAND.md.
set -uo pipefail
cd "$(dirname "$0")/.."
bad=0
shasum -a 256 --status -c scripts/brand.sha256 2>/dev/null || {
  shasum -a 256 -c scripts/brand.sha256 2>/dev/null | grep -v ': OK$' || true
  bad=1
}
has() { grep -qF -- "$2" "$1" 2>/dev/null || { echo "$1 no longer has: $2"; bad=1; }; }
has Sources/Island/main.swift 'Brand.requireIntact()'
has Sources/Island/Core/IslandStage.swift 'Slot(Intro(model: model))'
has Sources/Island/Core/IslandController.swift 'model.beginIntro()'
has Sources/Island/Views/SettingsWindow.swift 'BrandCredit()'
has Resources/Info.plist 'Made by IMMRSV, https://moe-alameh.immrsv.app/'
has README.md 'docs/immrsv.svg'
has README.md 'https://moe-alameh.immrsv.app/'
if [ $bad = 1 ]; then
  echo "fail: the IMMRSV logo or credit was changed or removed. The license does not allow that (LICENSE, Exhibit B)."
  echo "      Put the files back as they were (git checkout), then try again."
  exit 1
fi
echo "ok: IMMRSV brand"
