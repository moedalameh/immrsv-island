#!/bin/bash
# Builds build/Island.app. To install it, use ./setup.sh.
#   --certificate   sign with your own Apple Development certificate. Without it, no certificate or keychain is touched.
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-}" in ""|--certificate) ;; *) echo "$1 is not an option"; exit 1 ;; esac
scripts/check-brand.sh
# A terminal can run translated on Apple silicon; build for the real processor anyway.
ARCH=x86_64; [ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" = 1 ] && ARCH=arm64
swift build -c release --arch $ARCH
APP=build/Island.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --arch $ARCH --show-bin-path)/Island" "$APP/Contents/MacOS/Island"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns Resources/agents/* LICENSE BRAND.md "$APP/Contents/Resources/"
cp -R Resources/add-ons "$APP/Contents/Resources/"
# With changes of your own in the code, the Update button asks first: it would put the official app in place of yours.
if scripts/is-changed.sh; then plutil -insert IslandChanged -bool true "$APP/Contents/Info.plist"; fi
# Signed for this Mac only, which is all it needs here.
ID=-
if [ "${1:-}" = --certificate ]; then
  # Only when asked. With one, macOS keeps the permission for Spotify and Music when Island is updated. Ones that look valid in the
  # keychain can still be revoked by Apple, and macOS blocks apps signed with those as malware, so this asks Apple first.
  TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
  for sha in $(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/{print $2}'); do
    security find-certificate -a -c "Apple Development" -Z -p |
      awk -v h="$sha" '/^SHA-1 hash:/{on=($3==h)} on && /BEGIN CERT/{p=1} p{print} /END CERT/{p=0}' > "$TMP/cert.pem"
    if security verify-cert -c "$TMP/cert.pem" -p codeSign -R ocsp -R require >/dev/null 2>&1; then ID=$sha; break; fi
  done
  [ $ID != - ] || { echo "fail: no valid Apple Development certificate was found. Build without --certificate."; exit 1; }
fi
codesign --force --sign "$ID" "$APP"
echo "Built $APP ($ARCH)"
