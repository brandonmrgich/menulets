#!/bin/bash
# ---
# label: menulets build
# role: Builds one app folder (apps/<name>) into apps/<name>/build/<NAME>.app:
#   compiles every .swift file in it with swiftc (arm64, macOS 13+), writes
#   Info.plist from app.env, and signs ad-hoc with the hardened runtime.
# usage: scripts/build-app.sh apps/<name>
# invariants:
#   - app.env holds NAME (executable and .app name) and BUNDLE_ID. Bundle IDs
#     key each app's settings, menu bar positions and login agent: never
#     rename one.
#   - Every app is an accessory app (LSUIElement), signed with the hardened
#     runtime and no entitlements.
# gotchas:
#   - Calls swiftc by absolute toolchain path with an explicit SDK, because
#     xcrun fails when it cannot write its cache (Claude Code sandbox).
#     Module cache goes under $TMPDIR for the same reason.
# last-touched: 2026-12-28
# ---
set -euo pipefail

DIR="$(cd "${1:?usage: scripts/build-app.sh apps/<name>}" && pwd)"
[[ -f "$DIR/app.env" ]] || { echo "no app.env in $DIR" >&2; exit 1; }
NAME="" BUNDLE_ID=""
# shellcheck source=/dev/null
source "$DIR/app.env"
: "${NAME:?app.env must set NAME}" "${BUNDLE_ID:?app.env must set BUNDLE_ID}"

DEV=/Applications/Xcode.app/Contents/Developer
SWIFTC="$DEV/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"
SDK="$DEV/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
APP="$DIR/build/$NAME.app"

shopt -s nullglob
SOURCES=("$DIR"/*.swift)
(( ${#SOURCES[@]} )) || { echo "no .swift files in $DIR" >&2; exit 1; }

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

"$SWIFTC" -O \
  -sdk "$SDK" \
  -target arm64-apple-macos13 \
  -module-cache-path "${TMPDIR:-/tmp}/menulets-modcache" \
  -o "$APP/Contents/MacOS/$NAME" \
  "${SOURCES[@]}"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>               <string>$NAME</string>
  <key>CFBundleIdentifier</key>         <string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key>         <string>$NAME</string>
  <key>CFBundlePackageType</key>        <string>APPL</string>
  <key>CFBundleShortVersionString</key> <string>1.0</string>
  <key>CFBundleVersion</key>            <string>1</string>
  <key>LSMinimumSystemVersion</key>     <string>13.0</string>
  <key>LSUIElement</key>                <true/>
</dict>
</plist>
PLIST
plutil -lint "$APP/Contents/Info.plist" >/dev/null

codesign --force --options runtime --sign - "$APP"
echo "built $APP"
