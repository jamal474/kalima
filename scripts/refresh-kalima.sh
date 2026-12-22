#!/bin/bash
#
# refresh-kalima.sh — rebuild Kalima with your free Apple ID and reinstall it
# on your iPhone over Wi-Fi. This restarts the 7-day free-signing clock.
# Reinstalling over the existing app keeps all your words and progress.
#
# Usage:   bash scripts/refresh-kalima.sh            # renew if < 48 h left, then install
#          bash scripts/refresh-kalima.sh --force    # always renew the profile
#
# Needs: Xcode signed in to your Apple ID (Settings → Accounts), the iPhone
# paired with this Mac once over USB, same Wi-Fi, Developer Mode on.
# Optional env: KALIMA_PROJECT_DIR, KALIMA_DEVICE (name or UDID), RENEW_WITHIN_HOURS

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="${KALIMA_PROJECT_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"
SCHEME="Kalima"
CONFIGURATION="Release"
DERIVED="$HOME/Library/Developer/Kalima-AutoRefresh"
LOG="$HOME/Library/Logs/kalima-refresh.log"
BUILD_LOG="$HOME/Library/Logs/kalima-build.log"     # full xcodebuild output of the last run
RENEW_WITHIN_HOURS="${RENEW_WITHIN_HOURS:-48}"
FORCE=0
[[ "${1:-}" == "--force" ]] && FORCE=1

mkdir -p "$(dirname "$LOG")"
log()    { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG"; }
notify() { osascript -e "display notification \"$2\" with title \"$1\"" >/dev/null 2>&1 || true; }
fail()   { log "ERROR: $*"; notify "Kalima refresh failed" "$*"; exit 1; }

log "──── Kalima refresh started"

# 1. Preconditions ───────────────────────────────────────────────────────────
[[ -d "$PROJECT_DIR/Kalima.xcodeproj" ]] \
  || fail "Project not found at $PROJECT_DIR — is the external drive connected?"

# Use the full Xcode even when xcode-select points at the Command Line Tools.
# DEVELOPER_DIR only affects this script — no sudo, no global change.
if [[ -z "${DEVELOPER_DIR:-}" || "$DEVELOPER_DIR" != *".app/Contents/Developer"* ]]; then
  DEV_DIR="$(xcode-select -p 2>/dev/null)"
  if [[ "$DEV_DIR" == *".app/Contents/Developer"* ]]; then
    export DEVELOPER_DIR="$DEV_DIR"
  else
    XCODE_APP=""
    for candidate in /Applications/Xcode.app /Applications/Xcode*.app "$HOME/Applications/Xcode.app"; do
      if [[ -d "$candidate/Contents/Developer" ]]; then XCODE_APP="$candidate"; break; fi
    done
    if [[ -z "$XCODE_APP" ]]; then
      XCODE_APP="$(mdfind "kMDItemCFBundleIdentifier == 'com.apple.dt.Xcode'" 2>/dev/null | head -n 1)"
    fi
    [[ -n "$XCODE_APP" && -d "$XCODE_APP/Contents/Developer" ]] \
      || fail "Xcode not found. Install it from the App Store (the Command Line Tools alone can't sign apps)."
    export DEVELOPER_DIR="$XCODE_APP/Contents/Developer"
  fi
fi
log "Xcode: ${DEVELOPER_DIR%/Contents/Developer}"

# The bundle ID depends on Config/Local.xcconfig and the team picked in Xcode.
APP_BUNDLE_ID="$(xcodebuild -project "$PROJECT_DIR/Kalima.xcodeproj" -target Kalima \
  -configuration "$CONFIGURATION" -showBuildSettings 2>/dev/null \
  | awk '$1 == "PRODUCT_BUNDLE_IDENTIFIER" { print $3; exit }')"
[[ -n "$APP_BUNDLE_ID" ]] || fail "Couldn't read the project settings. Open Kalima.xcodeproj in Xcode once."
BUNDLE_IDS=("$APP_BUNDLE_ID" "$APP_BUNDLE_ID.KalimaWidgetExtension")

# 2. Find the iPhone ─────────────────────────────────────────────────────────
DEVICES_JSON="$(mktemp)"
xcrun devicectl list devices --json-output "$DEVICES_JSON" >/dev/null 2>&1 \
  || fail "devicectl couldn't list devices."

read -r DEVICE_ID DEVICE_UDID DEVICE_NAME < <(/usr/bin/python3 - "$DEVICES_JSON" "${KALIMA_DEVICE:-}" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
wanted = sys.argv[2].lower()
best = None
for d in data.get("result", {}).get("devices", []):
    hw, props, conn = d.get("hardwareProperties", {}), d.get("deviceProperties", {}), d.get("connectionProperties", {})
    if hw.get("platform") != "iOS" or conn.get("pairingState") != "paired":
        continue
    name, udid = props.get("name", ""), hw.get("udid", "")
    if wanted and wanted not in (name.lower(), udid.lower(), d.get("identifier", "").lower()):
        continue
    score = 1 if conn.get("tunnelState") == "connected" else 0
    if best is None or score > best[0]:
        best = (score, d.get("identifier", ""), udid, name.replace(" ", "_"))
print(" ".join(best[1:]) if best else "")
PY
)
rm -f "$DEVICES_JSON"
[[ -n "${DEVICE_ID:-}" ]] || fail "No paired iPhone found. Pair it once over USB in Xcode (Window → Devices)."
log "Device: ${DEVICE_NAME//_/ } ($DEVICE_UDID)"

# 3. Renew the free provisioning profile when it's close to expiring ─────────
APP_PATH="$DERIVED/Build/Products/$CONFIGURATION-iphoneos/Kalima.app"

expiry_epoch() {   # prints the profile expiry (epoch seconds) of a built app, or 0
  local profile="$1/embedded.mobileprovision"
  [[ -f "$profile" ]] || { echo 0; return; }
  security cms -D -i "$profile" 2>/dev/null | /usr/bin/python3 -c '
import plistlib, sys
try:
    print(int(plistlib.loads(sys.stdin.buffer.read())["ExpirationDate"].timestamp()))
except Exception:
    print(0)'
}

NOW=$(date +%s)
CURRENT_EXPIRY=$(expiry_epoch "$APP_PATH")
HOURS_LEFT=$(( (CURRENT_EXPIRY - NOW) / 3600 ))
if [[ $FORCE -eq 1 || $CURRENT_EXPIRY -eq 0 || $HOURS_LEFT -lt $RENEW_WITHIN_HOURS ]]; then
  log "Profile has ${HOURS_LEFT}h left — removing cached profiles so Xcode issues fresh 7-day ones."
  for dir in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles" \
             "$HOME/Library/MobileDevice/Provisioning Profiles"; do
    [[ -d "$dir" ]] || continue
    for profile in "$dir"/*.mobileprovision; do
      [[ -f "$profile" ]] || continue
      appid=$(security cms -D -i "$profile" 2>/dev/null | /usr/bin/python3 -c '
import plistlib, sys
try:
    print(plistlib.loads(sys.stdin.buffer.read())["Entitlements"]["application-identifier"])
except Exception:
    print("")')
      for bid in "${BUNDLE_IDS[@]}"; do
        if [[ "$appid" == *".$bid" ]]; then
          rm -f "$profile" && log "  removed profile for $bid"
        fi
      done
    done
  done
else
  log "Profile still has ${HOURS_LEFT}h left — reinstalling without renewing."
fi

# 4. Build ───────────────────────────────────────────────────────────────────
log "Building ($CONFIGURATION)…"
if ! xcodebuild \
      -project "$PROJECT_DIR/Kalima.xcodeproj" \
      -scheme "$SCHEME" \
      -configuration "$CONFIGURATION" \
      -destination "generic/platform=iOS" \
      -derivedDataPath "$DERIVED" \
      -allowProvisioningUpdates \
      -allowProvisioningDeviceRegistration \
      build > "$BUILD_LOG" 2>&1; then
  ERRORS="$(grep -E "error:|Signing for|requires a provisioning profile|No Account" "$BUILD_LOG" | sort -u | head -n 25)"
  log "Build errors:"
  echo "${ERRORS:-(none matched — see $BUILD_LOG)}" | tee -a "$LOG"
  fail "Build failed — full output in $BUILD_LOG"
fi

NEW_EXPIRY=$(expiry_epoch "$APP_PATH")
[[ $NEW_EXPIRY -gt 0 ]] && log "Signed until $(date -r "$NEW_EXPIRY" '+%a %d %b %H:%M')"

# 5. Install over Wi-Fi ──────────────────────────────────────────────────────
log "Installing on ${DEVICE_NAME//_/ }…"
INSTALL_OUT="$(xcrun devicectl device install app --device "$DEVICE_ID" "$APP_PATH" 2>&1)"
INSTALL_STATUS=$?
echo "$INSTALL_OUT" >> "$LOG"
if [[ $INSTALL_STATUS -ne 0 ]]; then
  echo "$INSTALL_OUT" | grep -iE "error|unable|failed" | head -n 5
  fail "Couldn't install on the iPhone. Keep it unlocked on the same Wi-Fi and try again."
fi

log "Done ✅"
notify "Kalima refreshed" "Works until $(date -r "${NEW_EXPIRY:-$NOW}" '+%a %H:%M')."
exit 0
