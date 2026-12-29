#!/bin/bash
# ---
# label: menulets install
# role: Builds one app (scripts/build-app.sh), copies it to ~/Applications,
#   and installs a user LaunchAgent so it starts now and at every login.
#   `--uninstall` removes the agent and the app (never the app's data).
# usage: scripts/install-app.sh apps/<name> [--uninstall]
# invariants:
#   - The agent label is the app's BUNDLE_ID and runs the bundle's executable
#     directly (RunAtLoad, no KeepAlive): Quit keeps it quit until next login.
#   - Any running copy is stopped before the agent starts one.
# gotchas:
#   - Writes ~/Applications and ~/Library/LaunchAgents, which the Claude Code
#     sandbox denies. Run it from a normal shell (or `!` in Claude Code).
# last-touched: 2026-12-28
# ---
set -euo pipefail

DIR="$(cd "${1:?usage: scripts/install-app.sh apps/<name> [--uninstall]}" && pwd)"
NAME="" BUNDLE_ID=""
# shellcheck source=/dev/null
source "$DIR/app.env"
: "${NAME:?app.env must set NAME}" "${BUNDLE_ID:?app.env must set BUNDLE_ID}"

APP="$HOME/Applications/$NAME.app"
PLIST="$HOME/Library/LaunchAgents/$BUNDLE_ID.plist"
DOMAIN="gui/$(id -u)"

launchctl bootout "$DOMAIN/$BUNDLE_ID" 2>/dev/null || true
pkill -x "$NAME" 2>/dev/null || true

if [[ "${2:-}" == "--uninstall" ]]; then
  rm -f "$PLIST"
  rm -rf "$APP"
  echo "removed login agent and $APP"
  exit 0
fi

"$(dirname "$0")/build-app.sh" "$DIR"
mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -rf "$APP"
cp -R "$DIR/build/$NAME.app" "$APP"

cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>                  <string>$BUNDLE_ID</string>
  <key>ProgramArguments</key>
  <array>
    <string>$APP/Contents/MacOS/$NAME</string>
  </array>
  <key>RunAtLoad</key>              <true/>
  <key>LimitLoadToSessionType</key> <string>Aqua</string>
  <key>ProcessType</key>            <string>Interactive</string>
</dict>
</plist>
PLIST
plutil -lint "$PLIST" >/dev/null

launchctl bootstrap "$DOMAIN" "$PLIST"
echo "installed $APP; starts at login (agent $BUNDLE_ID)"
