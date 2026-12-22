#!/bin/bash
#
# build-ipa.sh — build build/Kalima.ipa for sideloading.
#
# The IPA carries no Apple signature: SideStore, AltStore or iloader signs it
# with the Apple Account of whoever installs it. It gets an ad-hoc signature only
# because those tools read the entitlements (the widget's App Group) from there.
#
# Usage: bash scripts/build-ipa.sh

set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

# Fixed for every release: changing it would make updates install as a new app.
BUNDLE_ID="sh.sabo.kalima"
OUT="$PWD/build"
DERIVED="$OUT/DerivedData"
rm -rf "$OUT"
mkdir -p "$OUT/Payload"

xcodebuild build \
  -project Kalima.xcodeproj -scheme Kalima -configuration Release \
  -destination "generic/platform=iOS" -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO \
  KALIMA_BUNDLE_ID="$BUNDLE_ID" KALIMA_APP_GROUP="group.$BUNDLE_ID"

ditto "$DERIVED/Build/Products/Release-iphoneos/Kalima.app" "$OUT/Payload/Kalima.app"
APP="$OUT/Payload/Kalima.app"
WIDGET="$APP/PlugIns/KalimaWidgetExtension.appex"

# Never ship the builder's own keys or cloud project.
rm -f "$APP/Secrets.plist" "$APP/GoogleService-Info.plist"
if grep -rqE 'AIza[0-9A-Za-z_-]{35}|gsk_[0-9A-Za-z]{20,}' "$APP"; then
  echo "error: the app contains something that looks like an API key" >&2
  exit 1
fi

sign() {   # <bundle> <entitlements>
  sed "s/\$(KALIMA_APP_GROUP)/group.$BUNDLE_ID/" "$2" > "$OUT/signing.entitlements"
  codesign --force --sign - --generate-entitlement-der --entitlements "$OUT/signing.entitlements" "$1"
}
sign "$WIDGET" KalimaWidget/KalimaWidget.entitlements   # inside out: the widget first
sign "$APP" Kalima/Kalima.entitlements

for bundle in "$APP" "$WIDGET"; do
  codesign -d --entitlements - --xml "$bundle" 2>/dev/null | grep -q "group.$BUNDLE_ID" \
    || { echo "error: $bundle lost its App Group" >&2; exit 1; }
done

(cd "$OUT" && zip -qry Kalima.ipa Payload)
rm -rf "$OUT/Payload" "$OUT/signing.entitlements"
echo "Built build/Kalima.ipa"
