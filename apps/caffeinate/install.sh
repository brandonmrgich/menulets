#!/bin/bash
# ---
# label: menubar-caffeinate install
# role: Builds the app, copies it to ~/Applications, and installs a user
#   LaunchAgent so it starts at login. `--uninstall` removes the agent and app.
# invariants:
#   - The agent runs the bundle's executable directly (RunAtLoad, no KeepAlive):
#     choosing Quit in the menu keeps it quit until the next login.
#   - Any running copy is stopped before the agent starts one, so only one
#     instance runs. The app also quits itself if a copy is already running.
# gotchas:
#   - Writes ~/Applications and ~/Library/LaunchAgents, which the Claude Code
#     sandbox denies. Run it from a normal shell (or `!` in Claude Code).
# last-touched: 2026-12-28
# ---
set -euo pipefail
cd "$(dirname "$0")"

LABEL=local.menubar-caffeinate
APP="$HOME/Applications/Caffeinate.app"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DOMAIN="gui/$(id -u)"

launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
pkill -x Caffeinate 2>/dev/null || true

if [[ "${1:-}" == "--uninstall" ]]; then
  rm -f "$PLIST"
  rm -rf "$APP"
  echo "removed login agent and $APP"
  exit 0
fi

./build.sh
mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -rf "$APP"
cp -R build/Caffeinate.app "$APP"

cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>                  <string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>$APP/Contents/MacOS/Caffeinate</string>
  </array>
  <key>RunAtLoad</key>              <true/>
  <key>LimitLoadToSessionType</key> <string>Aqua</string>
  <key>ProcessType</key>            <string>Interactive</string>
</dict>
</plist>
PLIST
plutil -lint "$PLIST" >/dev/null

launchctl bootstrap "$DOMAIN" "$PLIST"
echo "installed $APP; starts at login (agent $LABEL)"
