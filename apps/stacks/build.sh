#!/bin/bash
# ---
# label: menubar-stacks build
# role: Compiles main.swift and Editor.swift into build/Stacks.app (arm64, macOS 13+) and
#   ad-hoc signs it. No Xcode project.
# gotchas:
#   - Calls swiftc by absolute toolchain path with an explicit SDK, because
#     xcrun fails when it cannot write its cache (Claude Code sandbox).
#   - Module cache goes under $TMPDIR for the same reason.
#   - Signs ad-hoc with the hardened runtime (no entitlements).
# last-touched: 2026-12-28
# ---
set -euo pipefail
cd "$(dirname "$0")"

DEV=/Applications/Xcode.app/Contents/Developer
SWIFTC="$DEV/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"
SDK="$DEV/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
APP=build/Stacks.app

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

"$SWIFTC" -O \
  -sdk "$SDK" \
  -target arm64-apple-macos13 \
  -module-cache-path "${TMPDIR:-/tmp}/menubar-stacks-modcache" \
  -o "$APP/Contents/MacOS/Stacks" \
  main.swift Editor.swift

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>            <string>Stacks</string>
  <key>CFBundleIdentifier</key>      <string>local.menubar-stacks</string>
  <key>CFBundleExecutable</key>      <string>Stacks</string>
  <key>CFBundlePackageType</key>     <string>APPL</string>
  <key>CFBundleShortVersionString</key> <string>1.0</string>
  <key>CFBundleVersion</key>         <string>1</string>
  <key>LSMinimumSystemVersion</key>  <string>13.0</string>
  <key>LSUIElement</key>             <true/>
</dict>
</plist>
PLIST

codesign --force --options runtime --sign - "$APP"
echo "built $APP"
