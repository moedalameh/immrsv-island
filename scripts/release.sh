#!/bin/bash
# Makes what people download, in build/release: Island.dmg to install from, and Island.zip with Info.plist for the Update button.
# For Apple silicon and Intel in one app. It uploads nothing; at the end it says how to.
#
# With a "Developer ID Application" certificate in the keychain (Apple Developer Program), it signs with that. With
# NOTARY=<keychain profile made by "xcrun notarytool store-credentials"> it also asks Apple to check it. Only then does the
# app open without a warning. Otherwise it is signed for no one, and people allow it once in System Settings.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/check-brand.sh
OUT=build/release APP=build/release/app/Island.app
rm -rf "$OUT"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# Two builds, each in its own folder so they can run at once. One for both processors needs Xcode, and this only the Command Line Tools.
swift build -c release --arch arm64 & A=$!
swift build -c release --arch x86_64 --scratch-path .build/intel > build/intel.log 2>&1 & B=$!
wait $A; wait $B || { tail -25 build/intel.log; echo "fail: the Intel build did not work"; exit 1; }
lipo -create -output "$APP/Contents/MacOS/Island" "$(swift build -c release --arch arm64 --show-bin-path)/Island" "$(swift build -c release --arch x86_64 --scratch-path .build/intel --show-bin-path)/Island"
strip -x "$APP/Contents/MacOS/Island"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns Resources/agents/* LICENSE BRAND.md "$APP/Contents/Resources/"
cp -R Resources/add-ons "$APP/Contents/Resources/"
V=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)

DEV=$(security find-identity -v -p codesigning 2>/dev/null | awk '/Developer ID Application/{print $2; exit}')
if [ -n "$DEV" ]; then
  codesign --force --timestamp --options runtime --entitlements Resources/Island.entitlements --sign "$DEV" "$APP"
else
  codesign --force --sign - "$APP"
fi
codesign --verify --strict "$APP"
zipped() { ditto -c -k --keepParent "$APP" "$OUT/Island.zip"; }
if [ -n "$DEV" ] && [ -n "${NOTARY:-}" ]; then
  zipped; xcrun notarytool submit "$OUT/Island.zip" --keychain-profile "$NOTARY" --wait; xcrun stapler staple "$APP"
fi
zipped
cp Resources/Info.plist "$OUT/Info.plist"

ln -s /Applications "$OUT/app/Applications"
[ -n "$DEV" ] || cp Resources/first-open.txt "$OUT/app/If macOS blocks Island.txt"
hdiutil create -quiet -volname Island -srcfolder "$OUT/app" -fs HFS+ -format UDZO "$OUT/Island.dmg"
rm -rf "$OUT/app"
echo "ok: Island $V is in $OUT, $([ -n "$DEV" ] && echo "signed with your Developer ID" || echo "not signed with a Developer ID")"
echo "To put it online: gh release create v$V $OUT/Island.dmg $OUT/Island.zip $OUT/Info.plist --title \"Island $V\""
