#!/bin/bash
# Builds build/Island.app. To install it, use ./setup.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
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
# With an Apple Development certificate, macOS keeps the app's permissions between builds. "Valid" ones in the
# keychain can still be revoked by Apple, and macOS blocks apps signed with those as malware, so ask Apple first.
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
ID=""
for sha in $(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/{print $2}'); do
  security find-certificate -a -c "Apple Development" -Z -p |
    awk -v h="$sha" '/^SHA-1 hash:/{on=($3==h)} on && /BEGIN CERT/{p=1} p{print} /END CERT/{p=0}' > "$TMP/cert.pem"
  if security verify-cert -c "$TMP/cert.pem" -p codeSign -R ocsp -R require >/dev/null 2>&1; then ID=$sha; break; fi
done
# Without one it is signed for this Mac only, which is all it needs here.
codesign --force --sign "${ID:--}" "$APP" 2>/dev/null || codesign --force --sign - "$APP"
echo "Built $APP ($ARCH)"
