#!/bin/bash
#
# install-auto-refresh.sh — run refresh-kalima.sh automatically every day, so
# the free 7-day signing never runs out. Uses a per-user launchd agent (no sudo).
#
# Usage:   bash scripts/install-auto-refresh.sh            # daily at 21:30
#          bash scripts/install-auto-refresh.sh 7 45       # daily at 07:45
#          bash scripts/install-auto-refresh.sh --uninstall
#
# If the Mac is asleep at that time, macOS runs the job when it wakes up.
# Log: ~/Library/Logs/kalima-refresh.log

set -euo pipefail

LABEL="com.shabbirjamal.kalima.refresh"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
SUPPORT="$HOME/Library/Application Support/Kalima"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [[ "${1:-}" == "--uninstall" ]]; then
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
  rm -f "$PLIST" "$SUPPORT/refresh-kalima.sh" "$SUPPORT/run.sh"
  echo "Auto-refresh removed."
  exit 0
fi

HOUR="${1:-21}"
MINUTE="${2:-30}"

# launchd starts a tiny wrapper that lives off the external drive. It runs the
# repo's refresh script (so script fixes apply without reinstalling) and falls
# back to a saved copy that reports a missing project if an external drive is unplugged.
mkdir -p "$SUPPORT" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
cp "$SCRIPT_DIR/refresh-kalima.sh" "$SUPPORT/refresh-kalima.sh"
cat > "$SUPPORT/run.sh" <<'WRAPPER'
#!/bin/bash
SCRIPT="$KALIMA_PROJECT_DIR/scripts/refresh-kalima.sh"
[[ -f "$SCRIPT" ]] || SCRIPT="$HOME/Library/Application Support/Kalima/refresh-kalima.sh"
exec /bin/bash "$SCRIPT"
WRAPPER
chmod +x "$SUPPORT/refresh-kalima.sh" "$SUPPORT/run.sh"

cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>$SUPPORT/run.sh</string>
    </array>
    <key>EnvironmentVariables</key>
    <dict>
        <key>KALIMA_PROJECT_DIR</key>
        <string>$PROJECT_DIR</string>
        <key>PATH</key>
        <string>/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin:/opt/homebrew/bin</string>
    </dict>
    <key>StartCalendarInterval</key>
    <dict>
        <key>Hour</key>
        <integer>$HOUR</integer>
        <key>Minute</key>
        <integer>$MINUTE</integer>
    </dict>
    <key>StandardOutPath</key>
    <string>$HOME/Library/Logs/kalima-refresh.log</string>
    <key>StandardErrorPath</key>
    <string>$HOME/Library/Logs/kalima-refresh.log</string>
</dict>
</plist>
PLIST

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"

printf 'Installed. Kalima will refresh daily at %02d:%02d.\n' "$HOUR" "$MINUTE"
echo "Project: $PROJECT_DIR"
echo "Test it now:  launchctl kickstart -k gui/$(id -u)/$LABEL   (then: tail -f ~/Library/Logs/kalima-refresh.log)"
